// Copyright 2022-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Adapted from yt-dlp's cookies module.
// https://github.com/yt-dlp/yt-dlp/blob/master/yt_dlp/cookies.py
module cookies

import crypto.pbkdf2
import crypto.sha1
import encoding.binary
import math
import os
import gallery_dl.aes
import gallery_dl.http
import gallery_dl.logging
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, v }

pub const supported_browsers_chromium = ['brave', 'chrome', 'chromium', 'edge', 'opera', 'thorium',
	'vivaldi']
pub const supported_browsers_firefox = ['firefox', 'librewolf', 'zen', 'floorp']
pub const supported_browsers_webkit = ['safari', 'orion']

const logger = logging.get_logger('cookies')

@[heap]
struct State {
mut:
	platform  string // Python's sys.platform
	log_cache map[string]bool
}

const state = &State{
	platform: match os.user_os() {
		'windows' { 'win32' }
		'macos' { 'darwin' }
		else { os.user_os() }
	}
}

// load_cookies loads the cookies of a browser. Its argument is a list: the name of the browser, and
// optionally a profile, a keyring, a container, and a domain.
pub fn load_cookies(browser_specification Value) ![]http.Cookie {
	browser_name, profile, keyring, container, domain :=
		parse_browser_specification(browser_specification)!
	if browser_name in supported_browsers_firefox {
		return load_cookies_firefox(browser_name, profile, container, domain)
	} else if browser_name in supported_browsers_webkit {
		return load_cookies_webkit(browser_name, profile, domain)
	} else {
		return load_cookies_chromium(browser_name, profile, keyring, domain)
	}
}

pub fn load_cookies_firefox(browser_name string, profile ?string, container string, domain string) ![]http.Cookie {
	path, container_id := firefox_cookies_database(browser_name, profile, container)!

	mut query := 'SELECT name, value, host, path, isSecure, expiry FROM moz_cookies'
	mut conditions := []string{}
	mut parameters := []string{}

	if container_id.is_bool() && !container_id.truthy() {
		conditions << "NOT INSTR(originAttributes,'userContextId=')"
	} else if container_id.truthy() {
		uid := '%userContextId=${container_id}'
		conditions << 'originAttributes LIKE ? OR originAttributes LIKE ?'
		parameters << [uid, uid + '&%']
	}

	if domain != '' {
		if domain[0] == `.` {
			conditions << 'host == ? OR host LIKE ?'
			parameters << [domain[1..], '%' + domain]
		} else {
			conditions << 'host == ? OR host == ?'
			parameters << [domain, '.' + domain]
		}
	}

	if conditions.len > 0 {
		query = '${query} WHERE ( ${conditions.join(' ) AND ( ')} )'
	}

	mut db := open_database(path)!
	defer {
		db.close()
	}
	version := db.execute('PRAGMA user_version;', [], 'str')![0][0].int()
	log_debug('Cookies database version: ${version}')
	ms := version >= 16

	mut cookies := []http.Cookie{}
	for row in db.execute(query, parameters, 'str')! {
		expires := if ms && !row[5].is_none() { v(row[5].int() / 1000) } else { row[5] }
		cookies << new_cookie(row[0].str(), row[1].str(), row[2].str(), row[3].str(), row[4].truthy(), expires)
	}

	log_info('Extracted ${cookies.len} cookies from ${browser_name.capitalize()}')
	return cookies
}

// load_cookies_webkit loads cookies from a binarycookies file.
//
// Ref.: https://github.com/libyal/dtformats/blob
//       /main/documentation/Safari%20Cookies.asciidoc
// - This data appears to be out of date
//   but the important parts of the database structure is the same
// - There are a few bytes here and there
//   which are skipped during parsing
pub fn load_cookies_webkit(browser_name string, profile ?string, domain string) ![]http.Cookie {
	data := match browser_name {
		'safari' { safari_cookies_database()! }
		'orion' { orion_cookies_database()! }
		else { return value.new_error('ValueError', "unknown webkit browser '${browser_name}'") }
	}

	page_sizes, body_start := webkit_parse_cookies_header(data)!
	mut p := DataParser{
		data: data[body_start..]
	}

	mut cookies := []http.Cookie{}
	for page_size in page_sizes {
		webkit_parse_cookies_page(p.read_bytes(page_size)!, mut cookies, '')!
	}
	log_info('Extracted ${cookies.len} cookies from ${browser_name.capitalize()}')

	return cookies
}

pub fn load_cookies_chromium(browser_name string, profile ?string, keyring string, domain string) ![]http.Cookie {
	mut config := chromium_browser_settings(browser_name)
	path := chromium_cookies_database(profile, mut config)!
	log_debug('Extracting cookies from ${path}')

	mut condition := ''
	mut parameters := []string{}
	if domain != '' {
		if domain[0] == `.` {
			condition = ' WHERE host_key == ? OR host_key LIKE ?'
			parameters = [domain[1..], '%' + domain]
		} else {
			condition = ' WHERE host_key == ? OR host_key == ?'
			parameters = [domain, '.' + domain]
		}
	}

	mut db := open_database(path)!
	defer {
		db.close()
	}

	meta_version := chromium_meta_version(db) or {
		log_warning('Failed to get cookie database meta version (%s: %s)',
			'Failed to get cookie database meta version (${value.error_name(err)}: ${err.msg()})')
		0
	}

	columns := 'SELECT host_key, name, value, encrypted_value, path, expires_utc, '
	rows := db.execute(columns + 'is_secure FROM cookies' + condition, parameters, 'bytes') or {
		if value.error_name(err) != 'OperationalError' {
			return err
		}
		db.execute(columns + 'secure FROM cookies' + condition, parameters, 'bytes')!
	}

	mut failed_cookies := 0
	mut unencrypted_cookies := 0
	decryptor := chromium_cookie_decryptor(config.directories, config.keyring, keyring, meta_version)!

	mut cookies := []http.Cookie{}
	for row in rows {
		mut cookie_value := ''
		if !row[2].truthy() && row[3].truthy() { // encrypted
			decrypted := decryptor.decrypt(row[3].to_bytes())!
			if decrypted.is_none() {
				failed_cookies++
				continue
			}
			cookie_value = decrypted.str()
		} else {
			cookie_value = decode(row[2].to_bytes())!
			unencrypted_cookies++
		}

		mut expires := value.none_
		if row[5].truthy() {
			// https://stackoverflow.com/a/43520042
			expires = v(i64(f64(row[5].to_int()!.int()) / 1_000_000) - 11_644_473_600)
		}

		cookie_domain := decode(row[0].to_bytes())!
		cookie_path := decode(row[4].to_bytes())!
		name := decode(row[1].to_bytes())!

		cookies << new_cookie(name, cookie_value, cookie_domain, cookie_path, row[6].truthy(), expires)
	}

	failed_message := if failed_cookies > 0 {
		' (${failed_cookies} could not be decrypted)'
	} else {
		''
	}

	log_info('Extracted ${cookies.len} cookies from ${browser_name.capitalize()}${failed_message}')
	counts := decryptor.cookie_counts
	counts.set('unencrypted', unencrypted_cookies)
	log_debug('version breakdown: ${counts}')
	return cookies
}

fn chromium_meta_version(db &DatabaseConnection) !i64 {
	rows := db.execute("SELECT value FROM meta WHERE key = 'version'", [], 'bytes')!
	if rows.len == 0 {
		return value.new_error('TypeError', "'NoneType' object is not subscriptable")
	}
	return rows[0][0].to_int()!.int()
}

// --------------------------------------------------------------------
// firefox

// firefox_cookies_database returns the path of the database, and the ID of the container: False for
// cookies without a container, and None for all cookies.
fn firefox_cookies_database(browser_name string, profile ?string, container string) !(string, Value) {
	profile_ := profile or { '' }
	search_root := if profile_ == '' {
		firefox_browser_directory(browser_name)
	} else if is_path(profile_) {
		[profile_]
	} else {
		firefox_browser_directory(browser_name).map(join(it, profile_))
	}

	path := find_most_recently_used_file(search_root, 'cookies.sqlite') or {
		return value.new_error('FileNotFoundError', 'Unable to find ${browser_name.capitalize()} cookies database')
	}

	log_debug('Extracting cookies from ${path}')

	mut container_id := value.none_
	if container == '' || container == 'none' {
		container_id = v(false)
		log_debug('Only loading cookies not belonging to any container')
	} else if container != 'all' {
		containers_path := join(dirname(path), 'containers.json')

		data := os.read_file(containers_path) or {
			log_error("Unable to read Firefox container database at '%s'", "Unable to read Firefox container database at '${containers_path}'")
			return os_error(err, containers_path)
		}
		identities := util.json_loads(data)!.at('identities') or {
			if value.error_name(err) != 'KeyError' {
				return err
			}
			value.new_list()
		}

		mut found := false
		for context in identities.iter()! {
			if is_container(context, container) {
				container_id = context.at('userContextId')!
				found = true
				break
			}
		}
		if !found {
			return value.new_error('ValueError', "Unable to find Firefox container '${container}'")
		}
		log_debug("Only loading cookies from container '${container}' (ID ${container_id})")
	}

	return path, container_id
}

// is_container tells whether a container has a name. Those that Firefox itself has made have the ID
// of a translated text instead.
fn is_container(context Value, container string) bool {
	name := context.get('name')
	if name.truthy() {
		return name.str() == container
	}
	id := context.get('l10nId')
	if id.truthy() {
		s := id.str()
		return (s.starts_with('user-context-') && s[13..] == container)
			|| s.all_after_last('-') == container
	}
	old_id := context.get('l10nID')
	return old_id.truthy() && text.extr(old_id.str(), 'userContext', '.label') == container
}

fn firefox_browser_directory(browser_name string) []string {
	match state.platform {
		'win32' {
			appdata := getenv_or_name('APPDATA')
			return [
				join(appdata, match browser_name {
					'firefox' { r'Mozilla\Firefox\Profiles' }
					'librewolf' { r'librewolf\Profiles' }
					'zen' { r'zen\Profiles' }
					else { r'Floorp\Profiles' }
				}),
			]
		}
		'darwin' {
			appdata := util.expand_user('~/Library/Application Support')
			return [
				join(appdata, match browser_name {
					'firefox' { 'Firefox/Profiles' }
					'librewolf' { 'librewolf/Profiles' }
					'zen' { 'zen/Profiles' }
					else { 'Floorp/Profiles' }
				}),
			]
		}
		else {
			home := util.expand_user('~')
			if browser_name == 'firefox' {
				return [
					// versions >= 147
					join(config_home(), 'mozilla/firefox'),
					// versions <= 146
					home + '/.mozilla/firefox',
					// Flatpak
					home + '/.var/app/org.mozilla.firefox/config/mozilla/firefox',
					home + '/.var/app/org.mozilla.firefox/.mozilla/firefox',
					// Snap
					home + '/snap/firefox/common/.mozilla/firefox',
				]
			}
			return [
				join(config_home(), browser_name),
				'${home}/.${browser_name}',
			]
		}
	}
}

// --------------------------------------------------------------------
// safari/orion/webkit

fn safari_cookies_database() ![]u8 {
	path := util.expand_user('~/Library/Cookies/Cookies.binarycookies')
	return os.read_bytes(path) or {
		first := os_error(err, path)
		if value.error_name(first) != 'FileNotFoundError' {
			return first
		}
		log_debug('Trying secondary cookie location')
		second :=
			util.expand_user('~/Library/Containers/com.apple.Safari/Data/Library/Cookies/Cookies.binarycookies')
		return os.read_bytes(second) or { return os_error(err, second) }
	}
}

fn orion_cookies_database() ![]u8 {
	path := util.expand_user('~/Library/HTTPStorages/com.kagi.kagimacOS.binarycookies')
	return os.read_bytes(path) or { return os_error(err, path) }
}

fn webkit_parse_cookies_header(data []u8) !([]i64, int) {
	mut p := DataParser{
		data: data
	}
	p.expect_bytes('cook'.bytes(), 'database signature')!
	number_of_pages := p.read_uint(big_endian: true)!
	mut page_sizes := []i64{}
	for _ in 0 .. number_of_pages {
		page_sizes << p.read_uint(big_endian: true)!
	}
	return page_sizes, int(p.cursor)
}

fn webkit_parse_cookies_page(data []u8, mut cookies []http.Cookie, domain string) ! {
	mut p := DataParser{
		data: data
	}
	p.expect_bytes([u8(0), 0, 1, 0], 'page signature')!
	number_of_cookies := p.read_uint()!
	mut record_offsets := []i64{}
	for _ in 0 .. number_of_cookies {
		record_offsets << p.read_uint()!
	}
	if number_of_cookies == 0 {
		log_debug('Cookies page of size ${data.len} has no cookies')
		return
	}

	p.skip_to(record_offsets[0], 'unknown page header field')!

	for record_offset in record_offsets {
		p.skip_to(record_offset, 'space between records')!
		record_length := webkit_parse_cookies_record(data[int(record_offset)..], mut cookies, domain)!
		p.read_bytes(record_length)!
	}
	p.skip_to_end('space in between pages')!
}

fn webkit_parse_cookies_record(data []u8, mut cookies []http.Cookie, host string) !i64 {
	mut p := DataParser{
		data: data
	}
	record_size := p.read_uint()!
	p.skip(4, 'unknown record field 1')!
	flags := p.read_uint()!
	is_secure := flags & 0x0001 != 0
	p.skip(4, 'unknown record field 2')!
	domain_offset := p.read_uint()!
	name_offset := p.read_uint()!
	path_offset := p.read_uint()!
	value_offset := p.read_uint()!
	p.skip(8, 'unknown record field 3')!
	expiration_date := mac_absolute_time_to_posix(p.read_double()!)!
	_ := mac_absolute_time_to_posix(p.read_double()!)! // creation date

	mut strings := []string{cap: 4}
	for offset in [domain_offset, name_offset, path_offset, value_offset] {
		p.skip_to(offset, 'unknown')!
		strings << p.read_cstring() or {
			if value.error_name(err) != 'UnicodeDecodeError' {
				return err
			}
			log_warning('Failed to parse WebKit cookie', 'Failed to parse WebKit cookie')
			return record_size
		}

		if strings.len == 1 && host != '' {
			domain := strings[0]
			if host[0] == `.` {
				if host[1..] != domain && !domain.ends_with(host) {
					return record_size
				}
			} else {
				if host != domain && '.' + host != domain {
					return record_size
				}
			}
		}
	}

	p.skip_to(record_size, 'space at the end of the record')!

	cookies << new_cookie(strings[1], strings[3], strings[0], strings[2], is_secure, expiration_date)

	return record_size
}

// --------------------------------------------------------------------
// chromium

struct ChromiumConfig {
	browser  string
	keyring  string
	profiles bool
mut:
	directories []string
}

fn chromium_cookies_database(profile ?string, mut config ChromiumConfig) !string {
	mut search_root := config.directories.clone()
	name := profile or { '' }
	if name == '' {
	} else if is_path(name) {
		search_root = [name]
		config.directories = [if config.profiles { dirname(name) } else { name }]
	} else if config.profiles {
		search_root = config.directories.map(chromium_profile(it, name))
	} else {
		log_warning('%s does not support profiles', '${config.browser} does not support profiles')
	}

	return find_most_recently_used_file(search_root, 'Cookies') or {
		// upstream has a tuple of directories, and makes a list of it for a profile
		directories := if search_root.len == 1 {
			search_root[0]
		} else if name == '' {
			value.tuple(search_root.map(v(it))).repr()
		} else {
			v(search_root).repr()
		}
		return value.new_error('FileNotFoundError', "Unable to find ${config.browser} cookies database in '${directories}'")
	}
}

// chromium_profile is the directory of a profile, which can be given by the name that the browser
// shows for it.
fn chromium_profile(directory string, profile string) string {
	name := profile_directory(join(directory, 'Local State'), profile) or {
		log_debug("Error while searching profile '${profile}' (${value.error_name(err)}: ${err.msg()})")
		profile
	}
	return join(directory, name)
}

fn profile_directory(state_path string, profile string) !string {
	profiles := util.json_loads(util.read_file(state_path)!)!.at('profile', 'info_cache')!
	for name, data in profiles.items() {
		if data.at('name')! == v(profile) {
			return name
		}
	}
	return profile
}

fn chromium_browser_settings(browser_name string) ChromiumConfig {
	// https://chromium.googlesource.com/chromium
	// /src/+/HEAD/docs/user_data_dir.md
	browser_dir := match state.platform {
		'win32' {
			appdata_local := getenv_or_name('LOCALAPPDATA')
			appdata_roaming := getenv_or_name('APPDATA')
			match browser_name {
				'brave' { join(appdata_local, r'BraveSoftware\Brave-Browser\User Data') }
				'chrome' { join(appdata_local, r'Google\Chrome\User Data') }
				'chromium' { join(appdata_local, r'Chromium\User Data') }
				'edge' { join(appdata_local, r'Microsoft\Edge\User Data') }
				'opera' { join(appdata_roaming, r'Opera Software\Opera Stable') }
				'thorium' { join(appdata_local, r'Thorium\User Data') }
				else { join(appdata_local, r'Vivaldi\User Data') }
			}
		}
		'darwin' {
			appdata := util.expand_user('~/Library/Application Support')
			match browser_name {
				'brave' { join(appdata, 'BraveSoftware/Brave-Browser') }
				'chrome' { join(appdata, 'Google/Chrome') }
				'chromium' { join(appdata, 'Chromium') }
				'edge' { join(appdata, 'Microsoft Edge') }
				'opera' { join(appdata, 'com.operasoftware.Opera') }
				'thorium' { join(appdata, 'Thorium') }
				else { join(appdata, 'Vivaldi') }
			}
		}
		else {
			config := config_home()
			match browser_name {
				'brave' { join(config, 'BraveSoftware/Brave-Browser') }
				'chrome' { join(config, 'google-chrome') }
				'chromium' { join(config, 'chromium') }
				'edge' { join(config, 'microsoft-edge') }
				'opera' { join(config, 'opera') }
				'thorium' { join(config, 'Thorium') }
				else { join(config, 'vivaldi') }
			}
		}
	}

	// Linux keyring names can be determined by snooping on dbus
	// while opening the browser in KDE:
	// dbus-monitor "interface="org.kde.KWallet"" "type=method_return"
	darwin := state.platform == 'darwin'
	keyring_name := match browser_name {
		'brave' { 'Brave' }
		'chrome' { 'Chrome' }
		'chromium' { 'Chromium' }
		'edge' {
			if darwin { 'Microsoft Edge' } else { 'Chromium' }
		}
		'opera' {
			if darwin { 'Opera' } else { 'Chromium' }
		}
		'thorium' { 'Thorium' }
		else {
			if darwin { 'Vivaldi' } else { 'Chrome' }
		}
	}

	browsers_without_profiles := ['opera']

	return ChromiumConfig{
		browser:   browser_name
		directories: if browser_name == 'brave' {
			[browser_dir, browser_dir.replace('Brave-Browser', 'Brave-Origin')]
		} else {
			[browser_dir]
		}
		keyring:   keyring_name
		profiles:  browser_name !in browsers_without_profiles
	}
}

fn chromium_cookie_decryptor(browser_roots []string, browser_keyring_name string, keyring string, meta_version i64) !ChromiumCookieDecryptor {
	match state.platform {
		'win32' { return new_windows_decryptor(browser_roots, meta_version)! }
		'darwin' { return new_mac_decryptor(browser_keyring_name, meta_version) }
		else { return new_linux_decryptor(browser_keyring_name, keyring, meta_version)! }
	}
}

// Overview:
//
//     Linux:
//     - cookies are either v10 or v11
//         - v10: AES-CBC encrypted with a fixed key
//         - v11: AES-CBC encrypted with an OS protected key (keyring)
//         - v11 keys can be stored in various places depending on the
//           activate desktop environment [2]
//
//     Mac:
//     - cookies are either v10 or not v10
//         - v10: AES-CBC encrypted with an OS protected key (keyring)
//           and more key derivation iterations than linux
//         - not v10: "old data" stored as plaintext
//
//     Windows:
//     - cookies are either v10 or not v10
//         - v10: AES-GCM encrypted with a key which is encrypted with DPAPI
//         - not v10: encrypted with DPAPI
//
// Sources:
// - [1] https://chromium.googlesource.com/chromium/src/+/refs/heads
//       /main/components/os_crypt/
// - [2] https://chromium.googlesource.com/chromium/src/+/refs/heads
//       /main/components/os_crypt/key_storage_linux.cc
//     - KeyStorageLinux::CreateService
interface ChromiumCookieDecryptor {
	cookie_counts Value
	// decrypt returns None for a value that it cannot decrypt.
	decrypt(encrypted_value []u8) !Value
}

struct LinuxChromiumCookieDecryptor {
	empty_key     []u8
	v10_key       []u8
	v11_key       ?[]u8
	cookie_counts Value
	offset        int
}

fn new_linux_decryptor(browser_keyring_name string, keyring string, meta_version i64) !ChromiumCookieDecryptor {
	password := get_linux_keyring_password(browser_keyring_name, keyring)!
	mut v11_key := ?[]u8(none)
	if !password.is_none() {
		v11_key = derive_key_linux(password.to_bytes())
	}
	return LinuxChromiumCookieDecryptor{
		empty_key:     derive_key_linux([])
		v10_key:       derive_key_linux('peanuts'.bytes())
		v11_key:       v11_key
		cookie_counts: value.dict({
			'v10':   v(0)
			'v11':   v(0)
			'other': v(0)
		})
		offset:        if meta_version >= 24 { 32 } else { 0 }
	}
}

fn derive_key_linux(password []u8) []u8 {
	// values from
	// https://chromium.googlesource.com/chromium/src/+/refs/heads
	// /main/components/os_crypt/os_crypt_linux.cc
	return pbkdf2_sha1(password, 'saltysalt'.bytes(), 1, 16)
}

fn (d &LinuxChromiumCookieDecryptor) decrypt(encrypted_value []u8) !Value {
	version := encrypted_value#[..3].bytestr()
	ciphertext := encrypted_value#[3..]

	mut result := value.none_
	if version == 'v10' {
		count(d.cookie_counts, 'v10')
		result = decrypt_aes_cbc(ciphertext, d.v10_key, d.offset)!
	} else if version == 'v11' {
		count(d.cookie_counts, 'v11')
		v11_key := d.v11_key or {
			log_warning('Unable to decrypt v11 cookies: no key found', 'Unable to decrypt v11 cookies: no key found')
			return value.none_
		}
		result = decrypt_aes_cbc(ciphertext, v11_key, d.offset)!
	} else {
		count(d.cookie_counts, 'other')
		return value.none_
	}

	if result.is_none() {
		result = decrypt_aes_cbc(ciphertext, d.empty_key, d.offset)!
		if result.is_none() {
			log_warning('Failed to decrypt cookie (AES-CBC)', 'Failed to decrypt cookie (AES-CBC)')
		}
	}
	return result
}

struct MacChromiumCookieDecryptor {
	v10_key       ?[]u8
	cookie_counts Value
	offset        int
}

fn new_mac_decryptor(browser_keyring_name string, meta_version i64) ChromiumCookieDecryptor {
	mut v10_key := ?[]u8(none)
	if password := get_mac_keyring_password(browser_keyring_name) {
		v10_key = derive_key_mac(password)
	}
	return MacChromiumCookieDecryptor{
		v10_key:       v10_key
		cookie_counts: value.dict({
			'v10':   v(0)
			'other': v(0)
		})
		offset:        if meta_version >= 24 { 32 } else { 0 }
	}
}

fn derive_key_mac(password []u8) []u8 {
	// values from
	// https://chromium.googlesource.com/chromium/src/+/refs/heads
	// /main/components/os_crypt/os_crypt_mac.mm
	return pbkdf2_sha1(password, 'saltysalt'.bytes(), 1003, 16)
}

fn (d &MacChromiumCookieDecryptor) decrypt(encrypted_value []u8) !Value {
	version := encrypted_value#[..3].bytestr()
	ciphertext := encrypted_value#[3..]

	if version == 'v10' {
		count(d.cookie_counts, 'v10')
		v10_key := d.v10_key or {
			log_warning('Unable to decrypt v10 cookies: no key found', 'Unable to decrypt v10 cookies: no key found')
			return value.none_
		}
		return decrypt_aes_cbc(ciphertext, v10_key, d.offset)
	} else {
		count(d.cookie_counts, 'other')
		// other prefixes are considered "old data",
		// which were stored as plaintext
		// https://chromium.googlesource.com/chromium/src/+/refs/heads
		// /main/components/os_crypt/os_crypt_mac.mm
		return v(encrypted_value.bytestr())
	}
}

struct WindowsChromiumCookieDecryptor {
	v10_key       ?[]u8
	cookie_counts Value
	offset        int
}

fn new_windows_decryptor(browser_roots []string, meta_version i64) !ChromiumCookieDecryptor {
	v10_key := get_windows_v10_key(browser_roots)!
	return WindowsChromiumCookieDecryptor{
		v10_key:       if v10_key.is_none() { none } else { v10_key.to_bytes() }
		cookie_counts: value.dict({
			'v10':   v(0)
			'other': v(0)
		})
		offset:        if meta_version >= 24 { 32 } else { 0 }
	}
}

fn (d &WindowsChromiumCookieDecryptor) decrypt(encrypted_value []u8) !Value {
	version := encrypted_value#[..3].bytestr()

	if version == 'v10' {
		count(d.cookie_counts, 'v10')
		v10_key := d.v10_key or {
			log_warning('Unable to decrypt v10 cookies: no key found', 'Unable to decrypt v10 cookies: no key found')
			return value.none_
		}

		// https://chromium.googlesource.com/chromium/src/+/refs/heads
		// /main/components/os_crypt/os_crypt_win.cc
		//   kNonceLength
		nonce_length := 96 / 8
		// boringssl
		//   EVP_AEAD_AES_GCM_TAG_LEN
		authentication_tag_length := 16

		raw_ciphertext := encrypted_value#[3..]
		nonce := raw_ciphertext#[..nonce_length]
		ciphertext := raw_ciphertext#[nonce_length..-authentication_tag_length]
		authentication_tag := raw_ciphertext#[-authentication_tag_length..]

		return decrypt_aes_gcm(ciphertext, v10_key, nonce, authentication_tag, d.offset)
	} else {
		count(d.cookie_counts, 'other')
		// any other prefix means the data is DPAPI encrypted
		// https://chromium.googlesource.com/chromium/src/+/refs/heads
		// /main/components/os_crypt/os_crypt_win.cc
		plaintext := decrypt_windows_dpapi(encrypted_value) or {
			return value.new_error('AttributeError', "'NoneType' object has no attribute 'decode'")
		}
		return v(decode(plaintext)!)
	}
}

fn count(cookie_counts Value, version string) {
	cookie_counts.set(version, cookie_counts.get(version).int() + 1)
}

// --------------------------------------------------------------------
// keyring

// https://chromium.googlesource.com/chromium/src/+/refs/heads
// /main/components/os_crypt/key_storage_util_linux.cc
// SelectBackend
fn choose_linux_keyring() string {
	desktop_environment := get_linux_desktop_environment(os.environ())
	log_debug('Detected desktop environment: ${desktop_environment}')
	return match desktop_environment {
		de_kde { keyring_kwallet }
		de_other { keyring_basictext }
		else { keyring_gnomekeyring }
	}
}

// get_kwallet_network_wallet is the name of the wallet used to store network passwords.
//
// https://chromium.googlesource.com/chromium/src/+/refs/heads
// /main/components/os_crypt/kwallet_dbus.cc
// KWalletDBus::NetworkWallet
// which does a dbus call to the following function:
// https://api.kde.org/frameworks/kwallet/html/classKWallet_1_1Wallet.html
// Wallet::NetworkWallet
fn get_kwallet_network_wallet() string {
	default_wallet := 'kdewallet'
	returncode, stdout := popen_communicate('dbus-send', '--session', '--print-reply=literal', '--dest=org.kde.kwalletd5',
		'/modules/kwalletd5', 'org.kde.KWallet.networkWallet') or {
		return network_wallet_error(err, default_wallet)
	}

	if returncode != 0 {
		log_warning('Failed to read NetworkWallet', 'Failed to read NetworkWallet')
		return default_wallet
	}
	network_wallet := text.strip(decode(stdout) or {
		return network_wallet_error(err, default_wallet)
	})
	log_debug("NetworkWallet = '${network_wallet}'")
	return network_wallet
}

fn network_wallet_error(err IError, default_wallet string) string {
	log_warning('Error while obtaining NetworkWallet (%s: %s)', 'Error while obtaining NetworkWallet (${value.error_name(err)}: ${err.msg()})')
	return default_wallet
}

fn get_kwallet_password(browser_keyring_name string) []u8 {
	log_debug('Using kwallet-query to obtain password from kwallet')

	if _ := os.find_abs_path_of_executable('kwallet-query') {
	} else {
		msg := 'kwallet-query command not found. KWallet and kwallet-query must be installed to read from KWallet. kwallet-query should be included in the kwallet package for your distribution'
		log_error(msg, msg)
		return []
	}

	network_wallet := get_kwallet_network_wallet()

	returncode, stdout := popen_communicate('kwallet-query', '--read-password',
		browser_keyring_name + ' Safe Storage', '--folder', browser_keyring_name + ' Keys', network_wallet) or {
		log_warning('Error when running kwallet-query (%s: %s)', 'Error when running kwallet-query (${value.error_name(err)}: ${err.msg()})')
		return []
	}

	if returncode != 0 {
		msg := 'kwallet-query failed with return code ${returncode}. Please consult the kwallet-query man page for details'
		log_error(msg, msg)
		return []
	}

	if stdout.bytestr().to_lower().starts_with('failed to read') {
		log_debug('Failed to read password from kwallet. Using empty string instead')
		// This sometimes occurs in KDE because chrome does not check
		// hasEntry and instead just tries to read the value (which
		// kwallet returns "") whereas kwallet-query checks hasEntry.
		// To verify this:
		// dbus-monitor "interface="org.kde.KWallet"" "type=method_return"
		// while starting chrome.
		// This may be a bug, as the intended behaviour is to generate a
		// random password and store it, but that doesn't matter here.
		return []
	}
	return strip_newline(stdout)
}

fn get_gnome_keyring_password(browser_keyring_name string) ![]u8 {
	// Gnome keyring does not seem to organise keys in the same way as KWallet,
	// using `dbus-monitor` during startup, it can be observed that chromium
	// lists all keys and presumably searches for its key in the list.
	// It appears that we must do the same.
	// https://github.com/jaraco/keyring/issues/556
	mut con := dbus_init()!
	defer {
		con.close()
	}
	col := con.get_default_collection()!
	label := browser_keyring_name + ' Safe Storage'
	for item in con.get_all_items(col)! {
		if con.get_label(item)! == label {
			return con.get_secret(item)
		}
	}
	log_error('Failed to read from GNOME keyring', 'Failed to read from GNOME keyring')
	return []
}

// get_linux_keyring_password returns the password as bytes, or None when there is none.
fn get_linux_keyring_password(browser_keyring_name string, keyring string) !Value {
	// Note: chrome/chromium can be run with the following flags
	// to determine which keyring backend it has chosen to use
	// - chromium --enable-logging=stderr --v=1 2>&1 | grep key_storage_
	//
	// Chromium supports --password-store=<basic|gnome|kwallet>
	// so the automatic detection will not be sufficient in all cases.

	chosen := if keyring != '' { keyring } else { choose_linux_keyring() }
	log_debug('Chosen keyring: ${chosen}')

	return match chosen {
		keyring_kwallet { value.bytes(get_kwallet_password(browser_keyring_name)) }
		keyring_gnomekeyring { value.bytes(get_gnome_keyring_password(browser_keyring_name)!) }
		// when basic text is chosen, all cookies are stored as v10
		// so no keyring password is required
		keyring_basictext { value.none_ }
		else { value.new_error('AssertionError', 'Unknown keyring ' + chosen) }
	}
}

fn get_mac_keyring_password(browser_keyring_name string) ?[]u8 {
	log_debug('Using find-generic-password to obtain password from OSX keychain')
	_, stdout := popen_communicate('security', 'find-generic-password',
		'-w', // write password to stdout
		'-a', browser_keyring_name, // match "account"
		'-s', browser_keyring_name + ' Safe Storage' // match "service"
	) or {
		log_warning('Error when using find-generic-password (%s: %s)', 'Error when using find-generic-password (${value.error_name(err)}: ${err.msg()})')
		return none
	}
	return strip_newline(stdout)
}

// get_windows_v10_key returns the key as bytes, or None.
fn get_windows_v10_key(browser_roots []string) !Value {
	path := find_most_recently_used_file(browser_roots, 'Local State') or {
		log_error('Unable to find Local State file', 'Unable to find Local State file')
		return value.none_
	}
	log_debug("Found Local State file at '${path}'")
	data := util.json_loads(os.read_file(path) or { return os_error(err, path) })!
	base64_key := data.at('os_crypt', 'encrypted_key') or {
		if value.error_name(err) != 'KeyError' {
			return err
		}
		log_error('Unable to find encrypted key in Local State', 'Unable to find encrypted key in Local State')
		return value.none_
	}
	encrypted_key := aes.a2b_base64(base64_key.str())!
	prefix := 'DPAPI'
	if !encrypted_key.bytestr().starts_with(prefix) {
		log_error('Invalid Local State key', 'Invalid Local State key')
		return value.none_
	}
	return value.bytes(decrypt_windows_dpapi(encrypted_key[prefix.len..]) or { return value.none_ })
}

// --------------------------------------------------------------------
// utility

struct DataParser {
	data []u8
mut:
	cursor i64
}

fn parser_error(message string) IError {
	return value.new_error('ParserError', message)
}

fn (mut p DataParser) read_bytes(num_bytes i64) ![]u8 {
	if num_bytes < 0 {
		return parser_error('invalid read of ${num_bytes} bytes')
	}
	end := p.cursor + num_bytes
	if end > p.data.len {
		return parser_error('reached end of input')
	}
	data := p.data[int(p.cursor)..int(end)].clone()
	p.cursor = end
	return data
}

fn (mut p DataParser) expect_bytes(expected_value []u8, message string) ! {
	val := p.read_bytes(expected_value.len)!
	if val != expected_value {
		return parser_error('unexpected value: ${value.bytes(val).repr()} != ${value.bytes(expected_value).repr()} (${message})')
	}
}

@[params]
struct Endianness {
	big_endian bool
}

fn (mut p DataParser) read_uint(e Endianness) !i64 {
	data := p.read_bytes(4)!
	return if e.big_endian {
		i64(binary.big_endian_u32(data))
	} else {
		i64(binary.little_endian_u32(data))
	}
}

fn (mut p DataParser) read_double() !f64 {
	return math.f64_from_bits(binary.little_endian_u64(p.read_bytes(8)!))
}

fn (mut p DataParser) read_cstring() !string {
	mut buffer := []u8{}
	for {
		c := p.read_bytes(1)![0]
		if c == 0 {
			return decode(buffer)
		}
		buffer << c
	}
	return ''
}

fn (mut p DataParser) skip(num_bytes i64, description string) ! {
	if num_bytes > 0 {
		log_debug('Skipping ${num_bytes} bytes (${description}): ${value.bytes(p.read_bytes(num_bytes)!).repr()}')
	} else if num_bytes < 0 {
		return parser_error('Invalid skip of ${num_bytes} bytes')
	}
}

fn (mut p DataParser) skip_to(offset i64, description string) ! {
	p.skip(offset - p.cursor, description)!
}

fn (mut p DataParser) skip_to_end(description string) ! {
	p.skip_to(p.data.len, description)!
}

// popen_communicate returns the exit code of a program, and what it writes to stdout.
fn popen_communicate(args ...string) !(int, []u8) {
	os.find_abs_path_of_executable(args[0]) or {
		return value.new_error('FileNotFoundError', "[Errno 2] No such file or directory: '${args[0]}'")
	}
	mut proc := os.new_process('/bin/sh')
	mut sh_args := ['-c', r'exec "$0" "$@" 2>/dev/null']
	sh_args << args
	proc.set_args(sh_args)
	proc.set_redirect_stdio()
	proc.run()
	proc.stdin_close()
	stdout := proc.stdout_slurp()
	proc.wait()
	code := proc.code
	proc.close()
	return code, stdout.bytes()
}

fn strip_newline(data []u8) []u8 {
	if data.len > 0 && data.last() == `\n` {
		return data[..data.len - 1]
	}
	return data
}

// https://chromium.googlesource.com/chromium/src/+/refs/heads
// /main/base/nix/xdg_util.h - DesktopEnvironment
const de_other = 'other'
const de_cinnamon = 'cinnamon'
const de_gnome = 'gnome'
const de_kde = 'kde'
const de_pantheon = 'pantheon'
const de_unity = 'unity'
const de_xfce = 'xfce'

// https://chromium.googlesource.com/chromium/src/+/refs/heads
// /main/components/os_crypt/key_storage_util_linux.h - SelectedLinuxBackend
const keyring_kwallet = 'kwallet'
const keyring_gnomekeyring = 'gnomekeyring'
const keyring_basictext = 'basictext'
pub const supported_keyrings = ['kwallet', 'gnomekeyring', 'basictext']

// Ref: https://chromium.googlesource.com/chromium/src/+/refs/heads
//      /main/base/nix/xdg_util.cc - GetDesktopEnvironment
fn get_linux_desktop_environment(env map[string]string) string {
	xdg_current_desktop := env['XDG_CURRENT_DESKTOP']
	desktop_session := env['DESKTOP_SESSION']

	if xdg_current_desktop != '' {
		match text.strip(xdg_current_desktop.all_before(':')).to_lower() {
			'unity' {
				return if desktop_session.contains('gnome-fallback') { de_gnome } else { de_unity }
			}
			'gnome' { return de_gnome }
			'x-cinnamon' { return de_cinnamon }
			'kde' { return de_kde }
			'pantheon' { return de_pantheon }
			'xfce' { return de_xfce }
			else {}
		}
	}

	if desktop_session != '' {
		if desktop_session in ['mate', 'gnome'] {
			return de_gnome
		}
		if desktop_session.contains('kde') {
			return de_kde
		}
		if desktop_session.contains('xfce') {
			return de_xfce
		}
	}

	if 'GNOME_DESKTOP_SESSION_ID' in env {
		return de_gnome
	}
	if 'KDE_FULL_SESSION' in env {
		return de_kde
	}
	return de_other
}

fn mac_absolute_time_to_posix(timestamp f64) !Value {
	// 978307200 is timestamp of 2001-01-01 00:00:00
	return v(978307200 + v(timestamp).to_int()!.int())
}

fn pbkdf2_sha1(password []u8, salt []u8, iterations int, key_length int) []u8 {
	return pbkdf2.key(password, salt, iterations, key_length, sha1.new()) or { panic(err) }
}

fn decrypt_aes_cbc(ciphertext []u8, key []u8, offset int) !Value {
	if ciphertext.len == 0 {
		return v('')
	}
	initialization_vector := []u8{len: 16, init: ` `}
	plaintext := aes.unpad_pkcs7(aes.aes_cbc_decrypt_bytes(ciphertext, key, initialization_vector)!)!
	return v(decode(plaintext#[offset..]) or { return value.none_ })
}

fn decrypt_aes_gcm(ciphertext []u8, key []u8, nonce []u8, authentication_tag []u8, offset int) !Value {
	if ciphertext.len == 0 {
		return v('')
	}
	plaintext := aes.aes_gcm_decrypt_and_verify_bytes(ciphertext, key, authentication_tag, nonce) or {
		log_warning('Failed to decrypt cookie (AES-GCM MAC)', 'Failed to decrypt cookie (AES-GCM MAC)')
		return value.none_
	}
	return v(decode(plaintext#[offset..]) or {
		log_warning('Failed to decrypt cookie (AES-GCM Unicode)', 'Failed to decrypt cookie (AES-GCM Unicode)')
		return value.none_
	})
}

fn find_most_recently_used_file(roots []string, filename string) ?string {
	// if the provided root points to an exact profile path
	// check if it contains the wanted filename
	for root in roots {
		first_choice := join(root, filename)
		if os.exists(first_choice) {
			return first_choice
		}
	}

	// if there are multiple browser profiles, take the most recently used one
	mut paths := []string{}
	for root in roots {
		walk(root, filename, mut paths)
	}
	mut newest := ?string(none)
	mut newest_mtime := i64(0)
	for path in paths {
		mtime := (os.lstat(path) or { continue }).mtime
		if newest == none || mtime > newest_mtime {
			newest = path
			newest_mtime = mtime
		}
	}
	return newest
}

// walk finds the files with a name as Python's os.walk does: links to directories are not followed.
fn walk(root string, filename string, mut paths []string) {
	entries := os.ls(root) or { return }
	mut dirs := []string{}
	for entry in entries {
		path := join(root, entry)
		if os.is_dir(path) {
			dirs << path
		} else if entry == filename {
			paths << path
		}
	}
	for dir in dirs {
		if !os.is_link(dir) {
			walk(dir, filename, mut paths)
		}
	}
}

fn is_path(path string) bool {
	return path.contains(os.path_separator)
}

fn parse_browser_specification(specification Value) !(string, ?string, string, string, string) {
	args := specification.arr()
	if args.len > 5 {
		return value.new_error('TypeError', '_parse_browser_specification() takes from 1 to 5 positional arguments but ${args.len} were given')
	}
	arg := fn [args] (i int) ?string {
		if i >= args.len || args[i].is_none() {
			return none
		}
		return args[i].str()
	}

	browser := (arg(0) or { '' }).to_lower()
	if browser !in supported_browsers_chromium && browser !in supported_browsers_firefox
		&& browser !in supported_browsers_webkit {
		return value.new_error('ValueError', "Unsupported browser '${browser}'")
	}
	keyring := arg(2) or { '' }
	if keyring != '' && keyring !in supported_keyrings {
		return value.new_error('ValueError', "Unsupported keyring '${keyring}'")
	}
	mut profile := arg(1)
	if name := profile {
		if is_path(name) {
			profile = util.expand_user(name)
		}
	}
	return browser, profile, keyring, arg(3) or { '' }, arg(4) or { '' }
}

fn log_debug(message string) {
	logger.debug(message)
}

fn log_info(message string) {
	logger.info(message)
}

// log_warning and log_error show a message only once, whatever its values are: `msg` is the message
// without them.
fn log_warning(msg string, message string) {
	if !logged(msg) {
		logger.warning(message)
	}
}

fn log_error(msg string, message string) {
	if !logged(msg) {
		logger.error(message)
	}
}

fn logged(msg string) bool {
	mut s := unsafe { state }
	if s.log_cache[msg] {
		return true
	}
	s.log_cache[msg] = true
	return false
}

// --------------------------------------------------------------------
// what Python's own modules do

fn new_cookie(name string, val string, domain string, path string, secure bool, expires Value) http.Cookie {
	return http.Cookie{
		name:               name
		value:              val
		domain:             domain
		domain_specified:   domain != ''
		domain_initial_dot: domain.starts_with('.')
		path:               path
		path_specified:     path != ''
		secure:             secure
		expires:            if expires.is_none() { none } else { expires.int() }
	}
}

// decode is Python's bytes.decode().
fn decode(data []u8) !string {
	mut i := 0
	for i < data.len {
		b := data[i]
		if b < 0x80 {
			i++
			continue
		}
		size := match true {
			b < 0xc2 || b > 0xf4 { 1 }
			b < 0xe0 { 2 }
			b < 0xf0 { 3 }
			else { 4 }
		}
		if size == 1 {
			return decode_error(data, i, i + 1, 'invalid start byte')
		}
		for n in 1 .. size {
			if i + n >= data.len {
				return decode_error(data, i, data.len, 'unexpected end of data')
			}
			// not every byte can follow the first one
			first := if n > 1 {
				u8(0x80)
			} else if b == 0xe0 {
				u8(0xa0)
			} else if b == 0xf0 {
				u8(0x90)
			} else {
				u8(0x80)
			}
			last := if n > 1 {
				u8(0xbf)
			} else if b == 0xed {
				u8(0x9f)
			} else if b == 0xf4 {
				u8(0x8f)
			} else {
				u8(0xbf)
			}
			if data[i + n] < first || data[i + n] > last {
				return decode_error(data, i, i + n, 'invalid continuation byte')
			}
		}
		i += size
	}
	return data.bytestr()
}

fn decode_error(data []u8, start int, end int, reason string) IError {
	what := if end - start == 1 {
		'byte 0x${data[start]:02x} in position ${start}'
	} else {
		'bytes in position ${start}-${end - 1}'
	}
	return value.new_error('UnicodeDecodeError', "'utf-8' codec can't decode ${what}: ${reason}")
}

// os_error is the error that Python has for a file that cannot be used.
fn os_error(err IError, path string) IError {
	code := err.code()
	name := match code {
		2 { 'FileNotFoundError' }
		13 { 'PermissionError' }
		20 { 'NotADirectoryError' }
		21 { 'IsADirectoryError' }
		else { 'OSError' }
	}
	return value.new_error(name, '[Errno ${code}] ${os.posix_get_error_msg(code)}: ${value.str_repr(path)}')
}

// join is os.path.join.
fn join(path string, name string) string {
	if path == '' || os.is_abs_path(name) {
		return name
	}
	if path.ends_with(os.path_separator) || path.ends_with('/') {
		return path + name
	}
	return path + os.path_separator + name
}

fn dirname(path string) string {
	return if path.contains_any('/\\') { os.dir(path) } else { '' }
}

// getenv_or_name is os.path.expandvars("%NAME%"): it leaves the name of a variable that is not set.
fn getenv_or_name(name string) string {
	return os.getenv_opt(name) or { '%${name}%' }
}

fn config_home() string {
	config := os.getenv('XDG_CONFIG_HOME')
	return if config != '' { config } else { util.expand_user('~/.config') }
}
