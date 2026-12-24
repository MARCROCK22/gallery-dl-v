module cookies

import crypto.sha256
import encoding.hex
import math.big
import net.unix
import os
import rand
import gallery_dl.aes
import gallery_dl.logging
import gallery_dl.value { Value, v }

// The databases, files and programs that the tests use. The expected results are those of cookies.py
// with the same files.

const firefox_sql = "CREATE TABLE moz_cookies(name TEXT, value TEXT, host TEXT, path TEXT, isSecure INTEGER, expiry INTEGER, originAttributes TEXT);
INSERT INTO moz_cookies VALUES ('sid', 'välue', '.example.org', '/', 1, 1900000000, '');
INSERT INTO moz_cookies VALUES ('a', '1', 'example.org', '/path', 0, 1800000000, '');
INSERT INTO moz_cookies VALUES ('b', '2', 'www.example.org', '', 0, 0, '^partitionKey=%28https%2Cexample.org%29');
INSERT INTO moz_cookies VALUES ('session', '', '', '/', 0, NULL, '');
INSERT INTO moz_cookies VALUES ('personal', '3', '.example.org', '/', 1, 1900000000, '^userContextId=1');
INSERT INTO moz_cookies VALUES ('personal', '4', 'other.com', '/', 1, 1900000000, '^userContextId=1&partitionKey=x');
INSERT INTO moz_cookies VALUES ('eleven', '5', '.other.com', '/', 1, 1900000000, '^userContextId=11');
INSERT INTO moz_cookies VALUES ('extra', '6', 'other.com', '/', 0, 1900000000, '^userContextId=6&firstPartyDomain=x')"

// a database with milliseconds
const firefox_sql_new = "CREATE TABLE moz_cookies(name TEXT, value TEXT, host TEXT, path TEXT, isSecure INTEGER, expiry INTEGER, originAttributes TEXT);
PRAGMA user_version = 16;
INSERT INTO moz_cookies VALUES ('new', '8', 'example.org', '/', 0, 1900000000500, '^userContextId=2');
INSERT INTO moz_cookies VALUES ('none', '9', 'example.org', '/', 0, NULL, '^userContextId=3')"

const firefox_containers = '{"version": 5, "identities": [
{"userContextId": 9, "public": false},
{"userContextId": 1, "l10nID": "userContextPersonal.label", "public": true},
{"userContextId": 6, "name": "Extra", "public": true}]}'

const firefox_containers_new = '{"version": 5, "identities": [
{"userContextId": 1, "l10nId": "user-context-personal"},
{"userContextId": 2, "l10nId": "user-context-work-2"},
{"userContextId": 3, "l10nId": "user-context-work-2", "name": "Bank"}]}'

const firefox_sql_other = "CREATE TABLE moz_cookies(name TEXT, value TEXT, host TEXT, path TEXT, isSecure INTEGER, expiry INTEGER, originAttributes TEXT);
INSERT INTO moz_cookies VALUES ('other', '7', 'example.org', '/', 0, 1900000000, '')"

const not_a_database = 'This is not a database, but it is long enough to be one. '

// version 24, where the value starts with the SHA-256 hash of the domain
const chrome_sql = "CREATE TABLE meta(key LONGVARCHAR NOT NULL UNIQUE PRIMARY KEY, value LONGVARCHAR);
INSERT INTO meta VALUES ('mmap_status', '-1'), ('version', '24');
CREATE TABLE cookies(host_key TEXT, name TEXT, value TEXT, encrypted_value BLOB, path TEXT, expires_utc INTEGER, is_secure INTEGER);
INSERT INTO cookies VALUES ('.example.org', 'v10', '', X'763130997a768d3761d0d1794ad96ed756c2d2e579b437c49fef1635f87eaa2a88d73ad57d5320144757906618dcbb0150674f2b773472977a8004bdd6360fc7b6b167', '/', 13544473600999999, 1);
INSERT INTO cookies VALUES ('example.org', 'v11', '', X'763131f7763d144d411253af80717e601358d2e0715580113fa1b01040f333e414fe3aff13f45333872546da857d0c4c7d3ac1', '/path', 13444473600000000, 0);
INSERT INTO cookies VALUES ('www.example.org', 'empty', '', X'76313048f135ea1fa97b6fa0379374c0c726873405c607a1755c0c7c0955edc20d15207b81e71e4fca7eb97d91e54e3b9d6a3fda2156e76855256c2e3cf49d16d3ae63', '/', 0, 1);
INSERT INTO cookies VALUES ('.other.com', 'plain', 'not encrypted', X'', '/', 1, 0);
INSERT INTO cookies VALUES ('other.com', 'v20', '', X'763230616263646566', '/', 0, 0);
INSERT INTO cookies VALUES ('other.com', 'nothing', '', X'', '', 0, 0)"

// a database without a version, and with an old name of the column is_secure
const chrome_sql_old = "CREATE TABLE cookies(host_key TEXT, name TEXT, value TEXT, encrypted_value BLOB, path TEXT, expires_utc INTEGER, secure INTEGER);
INSERT INTO cookies VALUES ('.example.org', 'v10', '', X'763130d9bc59adb594efa2c86f2f117a5a123bfb2e92af82d0c011278be1c0e3a4228e', '/', 13544473600999999, 1);
INSERT INTO cookies VALUES ('example.org', 'v11', '', X'76313146782143602a47f6d22153cba329ec81', '/path', 13444473600000000, 0);
INSERT INTO cookies VALUES ('www.example.org', 'empty', '', X'76313007641863296757c45ca91dda8a42bbc6905f6d61d813d7094ad585f10b189548', '/', 0, 1);
INSERT INTO cookies VALUES ('.other.com', 'plain', 'not encrypted', X'', '/', 1, 0);
INSERT INTO cookies VALUES ('other.com', 'v20', '', X'763230616263646566', '/', 0, 0);
INSERT INTO cookies VALUES ('other.com', 'nothing', '', X'', '', 0, 0)"

const chrome_sql_mac = "CREATE TABLE meta(key LONGVARCHAR NOT NULL UNIQUE PRIMARY KEY, value LONGVARCHAR);
INSERT INTO meta VALUES ('version', '18');
CREATE TABLE cookies(host_key TEXT, name TEXT, value TEXT, encrypted_value BLOB, path TEXT, expires_utc INTEGER, is_secure INTEGER);
INSERT INTO cookies VALUES ('.example.org', 'v10', '', X'763130d40a13b50987c16075033dfb8a4c8887', '/', 13544473600000000, 1);
INSERT INTO cookies VALUES ('example.org', 'old', '', X'6f6c642076c3a46c7565', '/', 0, 0)"

const kwallet_query = r'#!/bin/sh
case "$*" in
	"--read-password Chrome Safe Storage --folder Chrome Keys my wallet") echo "päss word" ;;
	"--read-password Chromium Safe Storage --folder Chromium Keys my wallet") echo "Failed to read" ;;
	*) echo "$*" && exit 4 ;;
esac'

const dbus_send = r'#!/bin/sh
[ "$*" = "--session --print-reply=literal --dest=org.kde.kwalletd5 /modules/kwalletd5 org.kde.KWallet.networkWallet" ] && echo "   my wallet  "'

const security = r'#!/bin/sh
[ "$*" = "find-generic-password -w -a Chrome -s Chrome Safe Storage" ] && echo "mac password"'

const binarycookies = '636f6f6b00000003000001150000000c0000005a0000010003000000180000006c000000bb00000000000000540000000000000005000000000000003800000045000000490000004b0000000000000000000000000060401482c5410000008093dcc4412e6578616d706c652e6f726700736964002f0076c3a46c75650000004f0000000000000000000000000000003800000044000000480000004a0000000000000000000000000000000000000000000000000000006578616d706c652e6f726700626164002f00fffe0000005a0000000000000000000000000000003c0000004c00000051000000570000000000000000000000000000000000f8bf0000000000000000616263647777772e6578616d706c652e6f7267006e616d65002f7061746800000000000001000000000000000000000001000100000010000000000000004a000000000000000100000000000000380000004200000044000000460000000000000000000000000000401482c54100000000000000006f746865722e636f6d0061002f00620000000000000000000000'

const browser_directories = r'win32 brave: %LOCALAPPDATA%/BraveSoftware\Brave-Browser\User Data %LOCALAPPDATA%/BraveSoftware\Brave-Origin\User Data Brave true
win32 chrome: %LOCALAPPDATA%/Google\Chrome\User Data Chrome true
win32 chromium: %LOCALAPPDATA%/Chromium\User Data Chromium true
win32 edge: %LOCALAPPDATA%/Microsoft\Edge\User Data Chromium true
win32 opera: %APPDATA%/Opera Software\Opera Stable Chromium false
win32 thorium: %LOCALAPPDATA%/Thorium\User Data Thorium true
win32 vivaldi: %LOCALAPPDATA%/Vivaldi\User Data Chrome true
win32 firefox: %APPDATA%/Mozilla\Firefox\Profiles
win32 librewolf: %APPDATA%/librewolf\Profiles
win32 zen: %APPDATA%/zen\Profiles
win32 floorp: %APPDATA%/Floorp\Profiles
darwin brave: TMP/home/Library/Application Support/BraveSoftware/Brave-Browser TMP/home/Library/Application Support/BraveSoftware/Brave-Origin Brave true
darwin chrome: TMP/home/Library/Application Support/Google/Chrome Chrome true
darwin chromium: TMP/home/Library/Application Support/Chromium Chromium true
darwin edge: TMP/home/Library/Application Support/Microsoft Edge Microsoft Edge true
darwin opera: TMP/home/Library/Application Support/com.operasoftware.Opera Opera false
darwin thorium: TMP/home/Library/Application Support/Thorium Thorium true
darwin vivaldi: TMP/home/Library/Application Support/Vivaldi Vivaldi true
darwin firefox: TMP/home/Library/Application Support/Firefox/Profiles
darwin librewolf: TMP/home/Library/Application Support/librewolf/Profiles
darwin zen: TMP/home/Library/Application Support/zen/Profiles
darwin floorp: TMP/home/Library/Application Support/Floorp/Profiles
linux brave: TMP/config/BraveSoftware/Brave-Browser TMP/config/BraveSoftware/Brave-Origin Brave true
linux chrome: TMP/config/google-chrome Chrome true
linux chromium: TMP/config/chromium Chromium true
linux edge: TMP/config/microsoft-edge Chromium true
linux opera: TMP/config/opera Chromium false
linux thorium: TMP/config/Thorium Thorium true
linux vivaldi: TMP/config/vivaldi Chrome true
linux firefox: TMP/config/mozilla/firefox TMP/home/.mozilla/firefox TMP/home/.var/app/org.mozilla.firefox/config/mozilla/firefox TMP/home/.var/app/org.mozilla.firefox/.mozilla/firefox TMP/home/snap/firefox/common/.mozilla/firefox
linux librewolf: TMP/config/librewolf TMP/home/.librewolf
linux zen: TMP/config/zen TMP/home/.zen
linux floorp: TMP/config/floorp TMP/home/.floorp'

const dbus_hello = '6c01000100000000010000006d00000001016f00150000002f6f72672f667265656465736b746f702f4442757300000002017300140000006f72672e667265656465736b746f702e4442757300000000030173000500000048656c6c6f00000006017300140000006f72672e667265656465736b746f702e4442757300000000'

const dbus_open_session = '6c01000133000000020000009000000001016f00180000002f6f72672f667265656465736b746f702f736563726574730000000000000000020173001e0000006f72672e667265656465736b746f702e5365637265742e536572766963650000030173000b0000004f70656e53657373696f6e000000000006017300170000006f72672e667265656465736b746f702e736563726574730008016700027376002300000064682d69657466313032342d7368613235362d6165733132382d6362632d706b637337000261790003000000010203'

const dbus_create_collection = '6c01000150000000030000009c00000001016f00180000002f6f72672f667265656465736b746f702f736563726574730000000000000000020173001e0000006f72672e667265656465736b746f702e5365637265742e5365727669636500000301730010000000437265617465436f6c6c656374696f6e000000000000000006017300170000006f72672e667265656465736b746f702e73656372657473000801670006617b73767d7300000000003c00000000000000270000006f72672e667265656465736b746f702e5365637265742e436f6c6c656374696f6e2e4c6162656c00017300000700000044656661756c74000700000064656661756c7400'

const dbus_little_endian = '6c020001f0000000090000002f000000050175000500000008016700217976626e716975787464736f67617b73767d286f617961797329616f612869622900000702616f0000000011000000020000002f610000040000002f622f630000000001000000feffffff90eefeff00286bee000efad5feffffff00bca06501000000000000000000f83f0600000068c3a96c6c6f0000020000002f6f0005617b73767d00000030000000010000007800016900000000010000000100000079000428737629000000000001000000610001620000000000000000080000002f73657373696f6e0000000002000000697600000600000073656372657400000a000000746578742f706c61696e000007000000020000002f700000100000000000000001000000010000000200000000000000'

const dbus_big_endian = '42020001000000f0000000090000002f050175000000000508016700217976626e716975787464736f67617b73767d286f617961797329616f612869622900000702616f0000000000000011000000022f610000000000042f622f630000000000000001fffefffffffeee90ee6b2800fffffffed5fa0e000000000165a0bc003ff80000000000000000000668c3a96c6c6f0000000000022f6f0005617b73767d00000000000030000000017800016900000000000000010000000179000428737629000000000000000001610001620000000000000000000000082f73657373696f6e0000000000000002697600000000000673656372657400000000000a746578742f706c61696e000000000007000000022f700000000000100000000000000001000000010000000200000000'

const dbus_values = "[7, ['ao', ['/a', '/b/c']], True, -2, 65535, -70000, 4000000000, -5000000000, 6000000000, 1.5, 'héllo', '/o', 'a{sv}', [['x', ['i', 1]], ['y', ['(sv)', ['a', ['b', False]]]]], ['/session', b'iv', b'secret', 'text/plain'], ['/p'], [[1, True], [2, False]]]"

const dh_private = 'ec89a9145e15b75149f6e16f82834d203a8efe006ca7cc024b25ebadcabe7ce05404442a4fab01dfd71bb0c6c9fbdf5ae5ef8421d3a50412e65238674d7b03992c4d4ab026677bd5321bbe40f0f1d7932e865fe2ff77f79bf23e12b656e8cdd5c756e3394f54df2afdb445d1442e77e2b2beb13cefedf33e98712e9f47d7522a'

const dh_public = 'c4806e7498c660112c3b777052c8d4f00d534a8c7896a7f1cab27bbc5d98fc8a097fd1039423d74b769ad789d32f7f53356fa896b1ee58aa062c9e4361b60833ab4fa87400bfdef20e163e5109aae3d9f89c97c7709be6f7b281a538ee12f8563a353ff3daae81625d299868ba67eb0d364beeff1e99300730b51e59a486c0ef'

const dh_server_public = 'a864c1bc9429f6a3d2548a25cefbf4d05edf154607079e271225d994bde05a35f1472f63c3298e5b4b49939a3164cb2d477e34417891dc1d369fd4277f27aaaa7aaef909f1e1c089674149c88c5fcb79d6db15a3e4809c6881048b5faf3ea24711f1c214e693b64dd68fc35e3e2d259464cd29a8f797d7548a55f879d01d9a7f'

const dh_secret = '003525b74525b0d7ee12870fa22b3cdd4e0d7d5b0ede6ee6caaf7bb3db225f7b7f0210a205de7322cef0dd6f1154e26808c1fc3019ac18ddeeabf8b6625c543712a2ac2e8d93e9a9067ef37bd39ece7fd48d5c2edcf81ba7499c1efad5fc84f9ec9f655129c3fc14d11d65c3ffff8b6c4383012f050225405164cab32e80253b'

const dh_key = '7c765360107cde82916a1479e693da48'

const tmp = os.join_path_single(os.temp_dir(), 'gallery-dl-cookies-${rand.hex(8)}')

const log_lines = value.new_list()

fn testsuite_begin() {
	os.setenv('HOME', '${tmp}/home', true)
	os.setenv('XDG_CONFIG_HOME', '${tmp}/config', true)
	os.setenv('PATH', '${tmp}/bin', true)
	for name in ['XDG_CURRENT_DESKTOP', 'DESKTOP_SESSION', 'GNOME_DESKTOP_SESSION_ID',
		'KDE_FULL_SESSION', 'DBUS_SESSION_BUS_ADDRESS', 'APPDATA', 'LOCALAPPDATA'] {
		os.unsetenv(name)
	}
	set_platform('linux')
	mut root := logging.root()
	root.level = logging.debug
	root.add_handler(&logging.Handler{
		format: fn (r &logging.Record) !string {
			return '[${r.levelname}] ${r.message}'
		}
		write:  fn (line string) ! {
			log_lines.push(line)
		}
	})
}

fn testsuite_end() {
	os.rmdir_all(tmp) or {}
}

fn write_file(name string, data string, mode int) ! {
	path := '${tmp}/${name}'
	os.mkdir_all(os.dir(path))!
	os.write_file(path, data)!
	os.chmod(path, mode)!
}

fn write_database(name string, query string, mtime i64) ! {
	path := '${tmp}/${name}'
	os.mkdir_all(os.dir(path))!
	mut db := DatabaseConnection{}
	db.connect(path, 0)!
	for statement in query.split(';\n') {
		db.execute(statement, [], 'str')!
	}
	db.close()
	os.utime(path, mtime, mtime)!
}

// check loads cookies, and compares the log, the cookies and the error with those of cookies.py.
fn check(specification string, expected string) ! {
	set_platform(state.platform)
	mut lines := []string{}
	cookies := load_cookies(value.json_loads(specification.replace('TMP/', tmp + '/'))!) or {
		lines << '${value.error_name(err)}: ${err.msg()}'
		[]
	}
	for c in cookies {
		assert c.version == 0 && c.port == none && !c.port_specified && !c.discard
		assert c.domain_specified == (c.domain != '') && c.path_specified == (c.path != '')
		assert c.domain_initial_dot == c.domain.starts_with('.')
		expires := if x := c.expires { x.str() } else { 'None' }
		lines << '${c.name}=${c.value}; Domain=${c.domain}; Path=${c.path}; Secure=${c.secure}; Expires=${expires}'
	}
	result := (taken_log() + lines.join('\n').replace(tmp, 'TMP')).trim_right('\n')
	assert '${specification}\n${result}' == '${specification}\n${expected}'
}

// taken_log returns the messages since the last call.
fn taken_log() string {
	mut lines := ''
	for {
		line := log_lines.pop_idx(0) or { break }
		lines += line.str().replace(tmp, 'TMP') + '\n'
	}
	return lines
}

fn set_platform(platform string) {
	mut s := unsafe { state }
	s.platform = platform
	s.log_cache.clear()
}

fn test_firefox() {
	firefox := 'home/.mozilla/firefox'
	write_database('${firefox}/aaaa.default/cookies.sqlite', firefox_sql, 1700000000)!
	write_file('${firefox}/aaaa.default/containers.json', firefox_containers, 0o644)!
	write_database('${firefox}/bbbb.other/cookies.sqlite', firefox_sql_other, 1600000000)!
	write_file('${firefox}/bbbb.other/containers.json', '{"version": 4}', 0o644)!
	write_database('a%41?#/cookies.sqlite', firefox_sql_other, 1600000000)!
	write_file('broken/cookies.sqlite', not_a_database.repeat(20), 0o644)!

	check('["firefox"]', '[debug] Extracting cookies from TMP/home/.mozilla/firefox/aaaa.default/cookies.sqlite
[debug] Only loading cookies not belonging to any container
[debug] Cookies database version: 0
[info] Extracted 4 cookies from Firefox
sid=välue; Domain=.example.org; Path=/; Secure=true; Expires=1900000000
a=1; Domain=example.org; Path=/path; Secure=false; Expires=1800000000
b=2; Domain=www.example.org; Path=; Secure=false; Expires=0
session=; Domain=; Path=/; Secure=false; Expires=None')!

	check('["Firefox", "aaaa.default", null, "all"]', '[debug] Extracting cookies from TMP/home/.mozilla/firefox/aaaa.default/cookies.sqlite
[debug] Cookies database version: 0
[info] Extracted 8 cookies from Firefox
sid=välue; Domain=.example.org; Path=/; Secure=true; Expires=1900000000
a=1; Domain=example.org; Path=/path; Secure=false; Expires=1800000000
b=2; Domain=www.example.org; Path=; Secure=false; Expires=0
session=; Domain=; Path=/; Secure=false; Expires=None
personal=3; Domain=.example.org; Path=/; Secure=true; Expires=1900000000
personal=4; Domain=other.com; Path=/; Secure=true; Expires=1900000000
eleven=5; Domain=.other.com; Path=/; Secure=true; Expires=1900000000
extra=6; Domain=other.com; Path=/; Secure=false; Expires=1900000000')!

	check('["firefox", "bbbb.other", "", "none"]', '[debug] Extracting cookies from TMP/home/.mozilla/firefox/bbbb.other/cookies.sqlite
[debug] Only loading cookies not belonging to any container
[debug] Cookies database version: 0
[info] Extracted 1 cookies from Firefox
other=7; Domain=example.org; Path=/; Secure=false; Expires=1900000000')!

	check('["firefox", "TMP/home/.mozilla/firefox/aaaa.default", null, "Personal"]', "[debug] Extracting cookies from TMP/home/.mozilla/firefox/aaaa.default/cookies.sqlite
[debug] Only loading cookies from container 'Personal' (ID 1)
[debug] Cookies database version: 0
[info] Extracted 2 cookies from Firefox
personal=3; Domain=.example.org; Path=/; Secure=true; Expires=1900000000
personal=4; Domain=other.com; Path=/; Secure=true; Expires=1900000000")!

	check('["firefox", "", "", "Extra"]', "[debug] Extracting cookies from TMP/home/.mozilla/firefox/aaaa.default/cookies.sqlite
[debug] Only loading cookies from container 'Extra' (ID 6)
[debug] Cookies database version: 0
[info] Extracted 1 cookies from Firefox
extra=6; Domain=other.com; Path=/; Secure=false; Expires=1900000000")!

	check('["firefox", null, null, "Unknown"]', "[debug] Extracting cookies from TMP/home/.mozilla/firefox/aaaa.default/cookies.sqlite
ValueError: Unable to find Firefox container 'Unknown'")!

	check('["firefox", "~/.mozilla/firefox/bbbb.other", null, "Personal"]', "[debug] Extracting cookies from TMP/home/.mozilla/firefox/bbbb.other/cookies.sqlite
ValueError: Unable to find Firefox container 'Personal'")!

	check('["firefox", "TMP/a%41?#", null, "Personal"]', "[debug] Extracting cookies from TMP/a%41?#/cookies.sqlite
[error] Unable to read Firefox container database at 'TMP/a%41?#/containers.json'
FileNotFoundError: [Errno 2] No such file or directory: 'TMP/a%41?#/containers.json'")!

	check('["firefox", null, null, "all", "example.org"]', '[debug] Extracting cookies from TMP/home/.mozilla/firefox/aaaa.default/cookies.sqlite
[debug] Cookies database version: 0
[info] Extracted 3 cookies from Firefox
sid=välue; Domain=.example.org; Path=/; Secure=true; Expires=1900000000
a=1; Domain=example.org; Path=/path; Secure=false; Expires=1800000000
personal=3; Domain=.example.org; Path=/; Secure=true; Expires=1900000000')!

	check('["firefox", null, null, "all", ".example.org"]', '[debug] Extracting cookies from TMP/home/.mozilla/firefox/aaaa.default/cookies.sqlite
[debug] Cookies database version: 0
[info] Extracted 4 cookies from Firefox
sid=välue; Domain=.example.org; Path=/; Secure=true; Expires=1900000000
a=1; Domain=example.org; Path=/path; Secure=false; Expires=1800000000
b=2; Domain=www.example.org; Path=; Secure=false; Expires=0
personal=3; Domain=.example.org; Path=/; Secure=true; Expires=1900000000')!

	check('["firefox", null, null, "Personal", "other.com"]', "[debug] Extracting cookies from TMP/home/.mozilla/firefox/aaaa.default/cookies.sqlite
[debug] Only loading cookies from container 'Personal' (ID 1)
[debug] Cookies database version: 0
[info] Extracted 1 cookies from Firefox
personal=4; Domain=other.com; Path=/; Secure=true; Expires=1900000000")!

	check('["firefox", "TMP/a%41?#"]', '[debug] Extracting cookies from TMP/a%41?#/cookies.sqlite
[debug] Only loading cookies not belonging to any container
[debug] Falling back to temporary database copy (OperationalError: unable to open database file)
[debug] Cookies database version: 0
[info] Extracted 1 cookies from Firefox
other=7; Domain=example.org; Path=/; Secure=false; Expires=1900000000')!

	check('["firefox", "TMP/broken"]', '[debug] Extracting cookies from TMP/broken/cookies.sqlite
[debug] Only loading cookies not belonging to any container
DatabaseError: file is not a database')!

	check('["librewolf"]', 'FileNotFoundError: Unable to find Librewolf cookies database')!

	write_database('config/librewolf/cccc.new/cookies.sqlite', firefox_sql_new, 1700000000)!
	write_file('config/librewolf/cccc.new/containers.json', firefox_containers_new, 0o644)!
	check('["librewolf", "cccc.new", null, "all"]', '[debug] Extracting cookies from TMP/config/librewolf/cccc.new/cookies.sqlite
[debug] Cookies database version: 16
[info] Extracted 2 cookies from Librewolf
new=8; Domain=example.org; Path=/; Secure=false; Expires=1900000000
none=9; Domain=example.org; Path=/; Secure=false; Expires=None')!
	check('["librewolf", null, null, "work-2"]', "[debug] Extracting cookies from TMP/config/librewolf/cccc.new/cookies.sqlite
[debug] Only loading cookies from container 'work-2' (ID 2)
[debug] Cookies database version: 16
[info] Extracted 1 cookies from Librewolf
new=8; Domain=example.org; Path=/; Secure=false; Expires=1900000000")!
	check('["librewolf", null, null, "2"]', "[debug] Extracting cookies from TMP/config/librewolf/cccc.new/cookies.sqlite
[debug] Only loading cookies from container '2' (ID 2)
[debug] Cookies database version: 16
[info] Extracted 1 cookies from Librewolf
new=8; Domain=example.org; Path=/; Secure=false; Expires=1900000000")!
	check('["librewolf", null, null, "Bank"]', "[debug] Extracting cookies from TMP/config/librewolf/cccc.new/cookies.sqlite
[debug] Only loading cookies from container 'Bank' (ID 3)
[debug] Cookies database version: 16
[info] Extracted 1 cookies from Librewolf
none=9; Domain=example.org; Path=/; Secure=false; Expires=None")!
	check('["librewolf", null, null, "work"]', "[debug] Extracting cookies from TMP/config/librewolf/cccc.new/cookies.sqlite
ValueError: Unable to find Firefox container 'work'")!
}

fn test_chromium() {
	write_database('config/google-chrome/Default/Cookies', chrome_sql, 1700000000)!
	write_database('config/google-chrome/Profile 1/Network/Cookies', chrome_sql_old, 1600000000)!
	write_database('config/opera/Cookies', chrome_sql_old, 1600000000)!
	write_file('broken/Cookies', not_a_database.repeat(20), 0o644)!

	check('["chrome"]', "[debug] Extracting cookies from TMP/config/google-chrome/Default/Cookies
[debug] Detected desktop environment: other
[debug] Chosen keyring: basictext
[warning] Unable to decrypt v11 cookies: no key found
[info] Extracted 4 cookies from Chrome (2 could not be decrypted)
[debug] version breakdown: {'v10': 2, 'v11': 1, 'other': 1, 'unencrypted': 2}
v10=value of v10 ✓; Domain=.example.org; Path=/; Secure=true; Expires=1900000000
empty=value of the empty key 6; Domain=www.example.org; Path=/; Secure=true; Expires=None
plain=not encrypted; Domain=.other.com; Path=/; Secure=false; Expires=-11644473600
nothing=; Domain=other.com; Path=; Secure=false; Expires=None")!

	check('["chrome", "", "kwallet"]', "[debug] Extracting cookies from TMP/config/google-chrome/Default/Cookies
[debug] Chosen keyring: kwallet
[debug] Using kwallet-query to obtain password from kwallet
[error] kwallet-query command not found. KWallet and kwallet-query must be installed to read from KWallet. kwallet-query should be included in the kwallet package for your distribution
[info] Extracted 5 cookies from Chrome (1 could not be decrypted)
[debug] version breakdown: {'v10': 2, 'v11': 1, 'other': 1, 'unencrypted': 2}
v10=value of v10 ✓; Domain=.example.org; Path=/; Secure=true; Expires=1900000000
v11=; Domain=example.org; Path=/path; Secure=false; Expires=1800000000
empty=value of the empty key 6; Domain=www.example.org; Path=/; Secure=true; Expires=None
plain=not encrypted; Domain=.other.com; Path=/; Secure=false; Expires=-11644473600
nothing=; Domain=other.com; Path=; Secure=false; Expires=None")!

	write_file('bin/kwallet-query', kwallet_query, 0o755)!
	check('["chrome", null, "kwallet", null, "example.org"]', "[debug] Extracting cookies from TMP/config/google-chrome/Default/Cookies
[debug] Chosen keyring: kwallet
[debug] Using kwallet-query to obtain password from kwallet
[warning] Error while obtaining NetworkWallet (FileNotFoundError: [Errno 2] No such file or directory: 'dbus-send')
[error] kwallet-query failed with return code 4. Please consult the kwallet-query man page for details
[info] Extracted 2 cookies from Chrome
[debug] version breakdown: {'v10': 1, 'v11': 1, 'other': 0, 'unencrypted': 0}
v10=value of v10 ✓; Domain=.example.org; Path=/; Secure=true; Expires=1900000000
v11=; Domain=example.org; Path=/path; Secure=false; Expires=1800000000")!

	write_file('bin/dbus-send', '#!/bin/sh\nexit 1', 0o755)!
	check('["chrome", null, "kwallet", null, "example.org"]', "[debug] Extracting cookies from TMP/config/google-chrome/Default/Cookies
[debug] Chosen keyring: kwallet
[debug] Using kwallet-query to obtain password from kwallet
[warning] Failed to read NetworkWallet
[error] kwallet-query failed with return code 4. Please consult the kwallet-query man page for details
[info] Extracted 2 cookies from Chrome
[debug] version breakdown: {'v10': 1, 'v11': 1, 'other': 0, 'unencrypted': 0}
v10=value of v10 ✓; Domain=.example.org; Path=/; Secure=true; Expires=1900000000
v11=; Domain=example.org; Path=/path; Secure=false; Expires=1800000000")!

	write_file('bin/dbus-send', dbus_send, 0o755)!
	check('["chrome", "TMP/config/google-chrome/Default", "kwallet", null, "example.org"]', "[debug] Extracting cookies from TMP/config/google-chrome/Default/Cookies
[debug] Chosen keyring: kwallet
[debug] Using kwallet-query to obtain password from kwallet
[debug] NetworkWallet = 'my wallet'
[info] Extracted 2 cookies from Chrome
[debug] version breakdown: {'v10': 1, 'v11': 1, 'other': 0, 'unencrypted': 0}
v10=value of v10 ✓; Domain=.example.org; Path=/; Secure=true; Expires=1900000000
v11=value of v11; Domain=example.org; Path=/path; Secure=false; Expires=1800000000")!

	check('["chrome", "Profile 1", "kwallet", null, ".example.org"]', "[debug] Error while searching profile 'Profile 1' (FileNotFoundError: [Errno 2] No such file or directory: 'TMP/config/google-chrome/Local State')
[debug] Extracting cookies from TMP/config/google-chrome/Profile 1/Network/Cookies
[warning] Failed to get cookie database meta version (OperationalError: no such table: meta)
[debug] Chosen keyring: kwallet
[debug] Using kwallet-query to obtain password from kwallet
[debug] NetworkWallet = 'my wallet'
[info] Extracted 3 cookies from Chrome
[debug] version breakdown: {'v10': 2, 'v11': 1, 'other': 0, 'unencrypted': 0}
v10=value of v10 ✓; Domain=.example.org; Path=/; Secure=true; Expires=1900000000
v11=value of v11; Domain=example.org; Path=/path; Secure=false; Expires=1800000000
empty=value of the empty key 1; Domain=www.example.org; Path=/; Secure=true; Expires=None")!

	check('["opera", "Profile 1", "kwallet"]', "[warning] opera does not support profiles
[debug] Extracting cookies from TMP/config/opera/Cookies
[warning] Failed to get cookie database meta version (OperationalError: no such table: meta)
[debug] Chosen keyring: kwallet
[debug] Using kwallet-query to obtain password from kwallet
[debug] NetworkWallet = 'my wallet'
[debug] Failed to read password from kwallet. Using empty string instead
[info] Extracted 5 cookies from Opera (1 could not be decrypted)
[debug] version breakdown: {'v10': 2, 'v11': 1, 'other': 1, 'unencrypted': 2}
v10=value of v10 ✓; Domain=.example.org; Path=/; Secure=true; Expires=1900000000
v11=; Domain=example.org; Path=/path; Secure=false; Expires=1800000000
empty=value of the empty key 1; Domain=www.example.org; Path=/; Secure=true; Expires=None
plain=not encrypted; Domain=.other.com; Path=/; Secure=false; Expires=-11644473600
nothing=; Domain=other.com; Path=; Secure=false; Expires=None")!

	check('["vivaldi", null, "basictext"]', "FileNotFoundError: Unable to find vivaldi cookies database in 'TMP/config/vivaldi'")!

	check('["brave", null, "basictext"]', "FileNotFoundError: Unable to find brave cookies database in '('TMP/config/BraveSoftware/Brave-Browser', 'TMP/config/BraveSoftware/Brave-Origin')'")!
	check('["brave", "Work", "basictext"]', "[debug] Error while searching profile 'Work' (FileNotFoundError: [Errno 2] No such file or directory: 'TMP/config/BraveSoftware/Brave-Browser/Local State')
[debug] Error while searching profile 'Work' (FileNotFoundError: [Errno 2] No such file or directory: 'TMP/config/BraveSoftware/Brave-Origin/Local State')
FileNotFoundError: Unable to find brave cookies database in '['TMP/config/BraveSoftware/Brave-Browser/Work', 'TMP/config/BraveSoftware/Brave-Origin/Work']'")!
	write_database('config/BraveSoftware/Brave-Origin/Profile 2/Cookies', chrome_sql_old, 1600000000)!
	write_file('config/BraveSoftware/Brave-Origin/Local State', '{"profile": {"info_cache": {"Default": {"name": "Me"}, "Profile 2": {"name": "Work"}}}}', 0o644)!
	write_file('config/BraveSoftware/Brave-Browser/Local State', '{"profile": {}}', 0o644)!
	check('["brave", null, "basictext", null, "other.com"]', "[debug] Extracting cookies from TMP/config/BraveSoftware/Brave-Origin/Profile 2/Cookies
[warning] Failed to get cookie database meta version (OperationalError: no such table: meta)
[debug] Chosen keyring: basictext
[info] Extracted 2 cookies from Brave (1 could not be decrypted)
[debug] version breakdown: {'v10': 0, 'v11': 0, 'other': 1, 'unencrypted': 2}
plain=not encrypted; Domain=.other.com; Path=/; Secure=false; Expires=-11644473600
nothing=; Domain=other.com; Path=; Secure=false; Expires=None")!
	check('["brave", "Work", "basictext", null, "other.com"]', "[debug] Error while searching profile 'Work' (KeyError: 'info_cache')
[debug] Extracting cookies from TMP/config/BraveSoftware/Brave-Origin/Profile 2/Cookies
[warning] Failed to get cookie database meta version (OperationalError: no such table: meta)
[debug] Chosen keyring: basictext
[info] Extracted 2 cookies from Brave (1 could not be decrypted)
[debug] version breakdown: {'v10': 0, 'v11': 0, 'other': 1, 'unencrypted': 2}
plain=not encrypted; Domain=.other.com; Path=/; Secure=false; Expires=-11644473600
nothing=; Domain=other.com; Path=; Secure=false; Expires=None")!
	check('["brave", "None", "basictext"]', "[debug] Error while searching profile 'None' (KeyError: 'info_cache')
FileNotFoundError: Unable to find brave cookies database in '['TMP/config/BraveSoftware/Brave-Browser/None', 'TMP/config/BraveSoftware/Brave-Origin/None']'")!

	check('["chromium", "Default", "basictext"]', "[debug] Error while searching profile 'Default' (FileNotFoundError: [Errno 2] No such file or directory: 'TMP/config/chromium/Local State')
FileNotFoundError: Unable to find chromium cookies database in 'TMP/config/chromium/Default'")!

	check('["chrome", "TMP/broken", "basictext"]', '[debug] Extracting cookies from TMP/broken/Cookies
[warning] Failed to get cookie database meta version (DatabaseError: file is not a database)
DatabaseError: file is not a database')!

	check('["chrome", null, "gnomekeyring"]', '[debug] Extracting cookies from TMP/config/google-chrome/Default/Cookies
[debug] Chosen keyring: gnomekeyring
SecretServiceNotAvailableException: Environment variable DBUS_SESSION_BUS_ADDRESS is unset')!
}

fn test_webkit() {
	safari := 'home/Library/Containers/com.apple.Safari/Data/Library/Cookies/Cookies.binarycookies'
	orion := 'home/Library/HTTPStorages/com.kagi.kagimacOS.binarycookies'
	data := hex.decode(binarycookies)!.bytestr()

	check('["safari"]', "[debug] Trying secondary cookie location
FileNotFoundError: [Errno 2] No such file or directory: 'TMP/home/Library/Containers/com.apple.Safari/Data/Library/Cookies/Cookies.binarycookies'")!

	write_file(safari, data, 0o644)!
	check('["safari"]', r"[debug] Trying secondary cookie location
[debug] Skipping 4 bytes (unknown page header field): b'\x00\x00\x00\x00'
[debug] Skipping 4 bytes (unknown record field 1): b'\x00\x00\x00\x00'
[debug] Skipping 4 bytes (unknown record field 2): b'\x00\x00\x00\x00'
[debug] Skipping 8 bytes (unknown record field 3): b'\x00\x00\x00\x00\x00\x00\x00\x00'
[debug] Skipping 2 bytes (space at the end of the record): b'\x00\x00'
[debug] Skipping 4 bytes (unknown record field 1): b'\x00\x00\x00\x00'
[debug] Skipping 4 bytes (unknown record field 2): b'\x00\x00\x00\x00'
[debug] Skipping 8 bytes (unknown record field 3): b'\x00\x00\x00\x00\x00\x00\x00\x00'
[warning] Failed to parse WebKit cookie
[debug] Skipping 4 bytes (unknown record field 1): b'\x00\x00\x00\x00'
[debug] Skipping 4 bytes (unknown record field 2): b'\x00\x00\x00\x00'
[debug] Skipping 8 bytes (unknown record field 3): b'\x00\x00\x00\x00\x00\x00\x00\x00'
[debug] Skipping 4 bytes (unknown): b'abcd'
[debug] Skipping 2 bytes (space at the end of the record): b'\x00\x00'
[debug] Cookies page of size 12 has no cookies
[debug] Skipping 4 bytes (unknown page header field): b'\x00\x00\x00\x00'
[debug] Skipping 4 bytes (unknown record field 1): b'\x00\x00\x00\x00'
[debug] Skipping 4 bytes (unknown record field 2): b'\x00\x00\x00\x00'
[debug] Skipping 8 bytes (unknown record field 3): b'\x00\x00\x00\x00\x00\x00\x00\x00'
[debug] Skipping 2 bytes (space at the end of the record): b'\x00\x00'
[info] Extracted 3 cookies from Safari
sid=välue; Domain=.example.org; Path=/; Secure=true; Expires=1700000000
name=; Domain=www.example.org; Path=/path; Secure=false; Expires=978307199
a=b; Domain=other.com; Path=/; Secure=true; Expires=1700000000")!

	write_file(orion, data[..200], 0o644)!
	check('["orion"]', 'ParserError: reached end of input')!

	write_file(orion, 'not cookies', 0o644)!
	check('["orion"]', "ParserError: unexpected value: b'not ' != b'cook' (database signature)")!
}

fn test_browser_specification() {
	check('["Netscape"]', "ValueError: Unsupported browser 'netscape'")!

	check('["chrome", null, "gnome"]', "ValueError: Unsupported keyring 'gnome'")!

	check('["chrome", null, null, null, null, "x"]', 'TypeError: _parse_browser_specification() takes from 1 to 5 positional arguments but 6 were given')!
}

fn test_macos() {
	platform := state.platform
	defer {
		set_platform(platform)
	}
	set_platform('darwin')
	write_database('home/Library/Application Support/Google/Chrome/Default/Cookies', chrome_sql_mac, 1700000000)!
	check('["chrome"]', "[debug] Extracting cookies from TMP/home/Library/Application Support/Google/Chrome/Default/Cookies
[debug] Using find-generic-password to obtain password from OSX keychain
[warning] Error when using find-generic-password (FileNotFoundError: [Errno 2] No such file or directory: 'security')
[warning] Unable to decrypt v10 cookies: no key found
[info] Extracted 1 cookies from Chrome (1 could not be decrypted)
[debug] version breakdown: {'v10': 1, 'other': 1, 'unencrypted': 0}
old=old välue; Domain=example.org; Path=/; Secure=false; Expires=None")!

	write_file('bin/security', security, 0o755)!
	check('["chrome", "Default"]', "[debug] Error while searching profile 'Default' (FileNotFoundError: [Errno 2] No such file or directory: 'TMP/home/Library/Application Support/Google/Chrome/Local State')
[debug] Extracting cookies from TMP/home/Library/Application Support/Google/Chrome/Default/Cookies
[debug] Using find-generic-password to obtain password from OSX keychain
[info] Extracted 2 cookies from Chrome
[debug] version breakdown: {'v10': 1, 'other': 1, 'unencrypted': 0}
v10=value of v10; Domain=.example.org; Path=/; Secure=true; Expires=1900000000
old=old välue; Domain=example.org; Path=/; Secure=false; Expires=None")!
}

fn test_windows() {
	platform := state.platform
	defer {
		set_platform(platform)
	}
	set_platform('win32')
	write_database('win/Default/Cookies', chrome_sql, 1700000000)!
	check('["chrome", "TMP/win/Default", null, null, "www.example.org"]', "[debug] Extracting cookies from TMP/win/Default/Cookies
[error] Unable to find Local State file
[warning] Unable to decrypt v10 cookies: no key found
[info] Extracted 0 cookies from Chrome (1 could not be decrypted)
[debug] version breakdown: {'v10': 1, 'other': 0, 'unencrypted': 0}")!

	write_file('win/Local State', '{"os_crypt": {}}', 0o644)!
	check('["chrome", "TMP/win/Default", null, null, "www.example.org"]', "[debug] Extracting cookies from TMP/win/Default/Cookies
[debug] Found Local State file at 'TMP/win/Local State'
[error] Unable to find encrypted key in Local State
[warning] Unable to decrypt v10 cookies: no key found
[info] Extracted 0 cookies from Chrome (1 could not be decrypted)
[debug] version breakdown: {'v10': 1, 'other': 0, 'unencrypted': 0}")!

	write_file('win/Local State', '{"os_crypt": {"encrypted_key": "RFBBUA=="}}', 0o644)!
	check('["chrome", "TMP/win/Default", null, null, "www.example.org"]', "[debug] Extracting cookies from TMP/win/Default/Cookies
[debug] Found Local State file at 'TMP/win/Local State'
[error] Invalid Local State key
[warning] Unable to decrypt v10 cookies: no key found
[info] Extracted 0 cookies from Chrome (1 could not be decrypted)
[debug] version breakdown: {'v10': 1, 'other': 0, 'unencrypted': 0}")!

	write_file('win/Local State', '{"os_crypt": {"encrypted_key": "RFBBUElrZXk="}}', 0o644)!
	$if !windows {
		// Here there is no DPAPI, as when it fails.
		check('["chrome", "TMP/win/Default", null, null, "www.example.org"]', "[debug] Extracting cookies from TMP/win/Default/Cookies
[debug] Found Local State file at 'TMP/win/Local State'
[warning] Failed to decrypt cookie (DPAPI)
[warning] Unable to decrypt v10 cookies: no key found
[info] Extracted 0 cookies from Chrome (1 could not be decrypted)
[debug] version breakdown: {'v10': 1, 'other': 0, 'unencrypted': 0}")!

		check('["chrome", "TMP/win/Default", null, null, "example.org"]', "[debug] Extracting cookies from TMP/win/Default/Cookies
[debug] Found Local State file at 'TMP/win/Local State'
[warning] Failed to decrypt cookie (DPAPI)
[warning] Unable to decrypt v10 cookies: no key found
AttributeError: 'NoneType' object has no attribute 'decode'")!
	}
}

fn test_windows_decryptor() {
	key := hex.decode('000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f')!
	counts := value.dict({
		'v10':   v(0)
		'other': v(0)
	})
	mut d := WindowsChromiumCookieDecryptor{
		v10_key:       key
		cookie_counts: counts
	}
	set_platform(state.platform)
	assert d.decrypt(hex.decode('763130000102030405060708090a0b31c17277b08025954307dc2aceda4a7bfbf0e870b5fb')!)! == v('välue')
	assert d.decrypt(hex.decode('763130000102030405060708090a0bf4c2db1dc38805a37b92171c5d0a81cc')!)! == v('')
	assert taken_log() == ''
	assert d.decrypt(hex.decode('763130000102030405060708090a0bb8fc852ae4118744cf27cf993d3f40bf0a4c')!)!.is_none()
	assert taken_log() == '[warning] Failed to decrypt cookie (AES-GCM Unicode)\n'
	assert d.decrypt(hex.decode('763130000102030405060708090a0b31c17277b08025954307dc2aceda4a7bfbf0e870b5fa')!)!.is_none()
	assert taken_log() == '[warning] Failed to decrypt cookie (AES-GCM MAC)\n'
	d = WindowsChromiumCookieDecryptor{
		v10_key:       key
		cookie_counts: counts
		offset:        32
	}
	assert d.decrypt(hex.decode('763130000102030405060708090a0bb8fd29e43a1a3de472be68744e1687927c2978cb0f84a083c7981a7ae296ff4d77d30a90daa453e067291a5bf924d03356805bfcb536')!)! == v('välue')
	assert counts.str() == "{'v10': 5, 'other': 0}"
}

fn test_browser_directories() {
	platform := state.platform
	defer {
		set_platform(platform)
	}
	mut lines := []string{}
	for name in ['win32', 'darwin', 'linux'] {
		set_platform(name)
		for browser in supported_browsers_chromium {
			c := chromium_browser_settings(browser)
			lines << '${name} ${c.browser}: ${c.directories.join(' ')} ${c.keyring} ${c.profiles}'
		}
		for browser in supported_browsers_firefox {
			lines << '${name} ${browser}: ${firefox_browser_directory(browser).join(' ')}'
		}
	}
	os.setenv('APPDATA', 'C:\\Roaming', true)
	os.setenv('LOCALAPPDATA', 'C:\\Local', true)
	os.unsetenv('XDG_CONFIG_HOME')
	defer {
		os.unsetenv('APPDATA')
		os.unsetenv('LOCALAPPDATA')
		os.setenv('XDG_CONFIG_HOME', '${tmp}/config', true)
	}
	assert chromium_browser_settings('vivaldi').directories == ['${tmp}/home/.config/vivaldi']
	assert firefox_browser_directory('firefox')[0] == '${tmp}/home/.config/mozilla/firefox'
	set_platform('win32')
	assert chromium_browser_settings('opera').directories == [r'C:\Roaming/Opera Software\Opera Stable']
	assert chromium_browser_settings('edge').directories == [r'C:\Local/Microsoft\Edge\User Data']
	assert firefox_browser_directory('zen') == [r'C:\Roaming/zen\Profiles']
	assert lines.join('\n').replace(tmp, 'TMP') == browser_directories
}

fn test_linux_desktop_environment() {
	for xdg_current_desktop, expected in {
		'Unity':         'unity'
		'GNOME':         'gnome'
		'X-Cinnamon':    'cinnamon'
		'KDE':           'kde'
		'Pantheon':      'pantheon'
		'XFCE':          'xfce'
		' gnome :Unity': 'gnome'
		'ubuntu:GNOME':  'other'
		'':              'other'
	} {
		assert get_linux_desktop_environment({
			'XDG_CURRENT_DESKTOP': xdg_current_desktop
		}) == expected
	}
	assert get_linux_desktop_environment({
		'XDG_CURRENT_DESKTOP': 'Unity'
		'DESKTOP_SESSION':     'gnome-fallback-compiz'
	}) == 'gnome'
	for desktop_session, expected in {
		'mate':       'gnome'
		'gnome':      'gnome'
		'kde-plasma': 'kde'
		'xfce4':      'xfce'
		'sway':       'kde'
	} {
		assert get_linux_desktop_environment({
			'XDG_CURRENT_DESKTOP': 'x'
			'DESKTOP_SESSION':     desktop_session
			'KDE_FULL_SESSION':    ''
		}) == expected
	}
	assert get_linux_desktop_environment({
		'KDE_FULL_SESSION':         ''
		'GNOME_DESKTOP_SESSION_ID': ''
	}) == 'gnome'
	assert get_linux_desktop_environment({}) == 'other'

	os.setenv('XDG_CURRENT_DESKTOP', 'KDE', true)
	assert choose_linux_keyring() == 'kwallet'
	os.setenv('XDG_CURRENT_DESKTOP', 'X-Cinnamon', true)
	assert choose_linux_keyring() == 'gnomekeyring'
	os.unsetenv('XDG_CURRENT_DESKTOP')
	assert choose_linux_keyring() == 'basictext'
	assert taken_log() == '[debug] Detected desktop environment: kde
[debug] Detected desktop environment: cinnamon
[debug] Detected desktop environment: other
'
}

fn test_decode() {
	assert decode('aé✓𝄞'.bytes())! == 'aé✓𝄞'
	for data, reason in {
		'c0':       'byte 0xc0 in position 0: invalid start byte'
		'6162ff':   'byte 0xff in position 2: invalid start byte'
		'e08080':   'byte 0xe0 in position 0: invalid continuation byte'
		'e282':     'bytes in position 0-1: unexpected end of data'
		'61eda080': 'byte 0xed in position 1: invalid continuation byte'
		'f4908080': 'byte 0xf4 in position 0: invalid continuation byte'
		'f09f98':   'bytes in position 0-2: unexpected end of data'
		'e228a1':   'byte 0xe2 in position 0: invalid continuation byte'
		'f5':       'byte 0xf5 in position 0: invalid start byte'
		'80':       'byte 0x80 in position 0: invalid start byte'
		'c328':     'byte 0xc3 in position 0: invalid continuation byte'
		'f09f2880': 'bytes in position 0-1: invalid continuation byte'
		'f0808080': 'byte 0xf0 in position 0: invalid continuation byte'
	} {
		decode(hex.decode(data)!) or {
			assert value.error_name(err) == 'UnicodeDecodeError'
			assert err.msg() == "'utf-8' codec can't decode " + reason
			continue
		}
		assert false, data
	}
}

// The messages are those of the Python module jeepney.
fn test_dbus_messages() {
	service := 'org.freedesktop.Secret.Service'
	assert serialize_call(1, 'org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus',
		'Hello', '', []).hex() == dbus_hello
	assert serialize_call(2, ss_bus_name, ss_path, service, 'OpenSession', 'sv', [
		v(algorithm_dh),
		variant('ay', value.bytes([u8(1), 2, 3])),
	]).hex() == dbus_open_session
	assert serialize_call(3, ss_bus_name, ss_path, service, 'CreateCollection', 'a{sv}s', [
		value.list([
			value.list([v('org.freedesktop.Secret.Collection.Label'), variant('s', v('Default'))]),
		]),
		v('default'),
	]).hex() == dbus_create_collection

	for data in [dbus_little_endian, dbus_big_endian] {
		bytes := hex.decode(data)!
		assert (message_size(bytes[..16]) or { 0 }) == bytes.len
		assert message_size(bytes[..15]) == none
		message := parse_message(bytes)!
		assert message.typ == 2
		assert message.fields[field_reply_serial]! == v(5)
		assert value.list(message.body).repr() == dbus_values
		if _ := parse_message(bytes[..bytes.len - 1]) {
			assert false
		}
	}
	message := parse_message(hex.decode(dbus_little_endian)!)!
	assert serialize_message(2, 9, {
		field_reply_serial: ['u', '5']
	}, message.fields[field_signature]!.str(), message.body).hex() == dbus_little_endian
}

fn test_dbus_address() {
	assert get_connectable_address('unix:path=/run/user/1000/bus')! == '/run/user/1000/bus'
	assert get_connectable_address('unix:path=/tmp/a%20b%2c,guid=1f')! == '/tmp/a b,'
	assert get_connectable_address('tcp:host=x,port=1;unix:abstract=/tmp/dbus-x,guid=1f')! == '\0/tmp/dbus-x'
	get_connectable_address('tcp:host=x,port=1') or {
		assert value.error_name(err) == 'RuntimeError'
		assert err.msg() == "DBus transports ({'tcp'}) not supported. Supported: ('unix',)"
	}
	get_connectable_address('unix') or {
		assert value.error_name(err) == 'ValueError'
		assert err.msg() == 'not enough values to unpack (expected 2, got 1)'
		return
	}
	assert false
}

// The keys are those of the Python module secretstorage.
fn test_session_key() {
	private := big.integer_from_radix(dh_private, 16)!
	assert mod_pow(big.integer_from_int(2), private).hex() == dh_public
	secret := mod_pow(big.integer_from_radix(dh_server_public, 16)!, private)
	assert secret.hex() == dh_secret // starts with a zero
	assert session_key(secret).hex() == dh_key
}

// FakeSecretService is one side of a connection to a Secret Service.
struct FakeSecretService {
	encrypted     bool // it can encrypt a session
	no_collection bool // there is no default collection yet
	dismissed     bool // the user dismisses the prompt
	locked        bool // the item is locked
	labels        []string
mut:
	con     DBusConnection
	aes_key []u8
	log     []string
}

fn (mut s FakeSecretService) serve(mut listener unix.StreamListener) {
	s.con.conn = listener.accept() or { panic(err) }
	for !s.con.buffer.bytestr().ends_with('\r\n') {
		s.con.receive_some() or { panic(err) }
	}
	assert s.con.buffer.bytestr() == '\0AUTH EXTERNAL ${os.geteuid().str().bytes().hex()}\r\n'
	s.con.buffer = []
	s.con.send('OK 0123456789abcdef\r\n'.bytes()) or { panic(err) }
	begin := 'BEGIN\r\n'
	for s.con.buffer.len < begin.len {
		s.con.receive_some() or { panic(err) }
	}
	assert s.con.buffer.bytestr().starts_with(begin)
	s.con.buffer = s.con.buffer[begin.len..].clone()
	for {
		message := s.con.receive() or { break }
		s.con.serial++
		s.answer(message) or { panic(err) }
	}
	s.con.close()
}

fn (mut s FakeSecretService) reply(signature string, body ...Value) ! {
	s.con.send(serialize_message(2, s.con.serial, {
		field_reply_serial: ['u', s.con.serial.str()]
	}, signature, body))!
}

fn (mut s FakeSecretService) reply_error(name string) ! {
	s.con.send(serialize_message(error_reply, s.con.serial, {
		field_error_name:   ['s', name]
		field_reply_serial: ['u', s.con.serial.str()]
	}, 's', [v('message of the error')]))!
}

fn (mut s FakeSecretService) answer(message DBusMessage) ! {
	path := message.fields[field_path]!.str()
	member := message.fields[field_member]!.str()
	s.log << match member {
		'Get' { '${path} ${message.body[1]}' }
		'OpenSession' { '${path} ${member} ${message.body[0]}' }
		else { '${path} ${member} ${message.body.map(it.repr()).join(' ')}'.trim_right(' ') }
	}
	match member {
		'Hello' {
			s.reply('s', v(':1.1'))!
		}
		'AddMatch' {
			s.reply('')!
		}
		'Get' {
			match message.body[1].str() {
				'Label' {
					if path != default_collection {
						s.reply('v', variant('s', v(s.labels[path.all_after_last('/').int()])))!
					} else if s.no_collection {
						s.reply_error('org.freedesktop.Secret.Error.NoSuchObject')!
					} else {
						s.reply('v', variant('s', v('Login')))!
					}
				}
				'Items' {
					items := value.new_list()
					for i in 0 .. s.labels.len {
						items.push('/item/${i}')
					}
					s.reply('v', variant('ao', items))!
				}
				'Locked' {
					s.reply('v', variant('b', v(s.locked)))!
				}
				else {
					s.reply_error('org.freedesktop.DBus.Error.UnknownProperty')!
				}
			}
		}
		'OpenSession' {
			if message.body[0].str() == algorithm_plain {
				s.reply('vo', variant('s', v('')), v('/session/plain'))!
			} else if s.encrypted {
				private := big.integer_from_int(12345)
				client := big.integer_from_bytes(message.body[1].arr()[1].to_bytes())
				s.aes_key = session_key(mod_pow(client, private))
				public := mod_pow(big.integer_from_int(2), private)
				s.reply('vo', variant('ay', value.bytes(public)), v('/session/dh'))!
			} else {
				s.reply_error('org.freedesktop.DBus.Error.NotSupported')!
			}
		}
		'CreateCollection' {
			s.reply('oo', v('/'), v('/prompt/1'))!
		}
		'Prompt' {
			// The signal may come before the reply.
			s.con.send(serialize_message(signal, 1000, {
				field_path:      ['o', path]
				field_interface: ['s', 'org.freedesktop.Secret.Prompt']
				field_member:    ['s', 'Completed']
			}, 'bv', [v(s.dismissed), variant('o', v('/collection/new'))]))!
			s.reply('')!
		}
		'GetSecret' {
			secret := 'päss word'.bytes()
			iv := sha256.sum('iv'.bytes())[..16].clone()
			session := message.body[0]
			if s.aes_key.len > 0 {
				padding := 16 - secret.len % 16
				mut padded := secret.clone()
				padded << []u8{len: padding, init: u8(padding)}
				s.reply('(oayays)', value.list([session, value.bytes(iv),
					value.bytes(aes.aes_cbc_encrypt(padded, s.aes_key, iv)!), v('text/plain')]))!
			} else {
				s.reply('(oayays)', value.list([session, value.bytes([]), value.bytes(secret),
					v('text/plain')]))!
			}
		}
		else {
			s.reply_error('org.freedesktop.DBus.Error.UnknownMethod')!
		}
	}
}

// ask_secret_service returns the password of Chrome, or the error, and what the service was asked.
fn ask_secret_service(service FakeSecretService) !(string, string) {
	set_platform(state.platform)
	taken_log()
	socket := '${tmp}/bus'
	os.mkdir_all(tmp)!
	mut listener := unix.listen_stream(socket)!
	mut s := &FakeSecretService{
		...service
	}
	thread_ := spawn s.serve(mut listener)
	os.setenv('DBUS_SESSION_BUS_ADDRESS', 'unix:path=${socket},guid=1f', true)
	defer {
		os.unsetenv('DBUS_SESSION_BUS_ADDRESS')
	}
	mut result := ''
	if password := get_linux_keyring_password('Chrome', 'gnomekeyring') {
		result = password.to_bytes().bytestr()
	} else {
		result = '${value.error_name(err)}: ${err.msg()}'
	}
	thread_.wait()
	listener.close()!
	os.rm(socket) or {}
	return taken_log() + result, s.log.join('\n')
}

const hello_log = '/org/freedesktop/DBus Hello
/org/freedesktop/DBus AddMatch "sender=\'org.freedesktop.secrets\',interface=\'org.freedesktop.Secret.Prompt\'"
/org/freedesktop/secrets/aliases/default Label
'

fn test_secret_service() {
	mut result, mut log := ask_secret_service(
		encrypted: true
		labels:    ['Chromium Safe Storage', 'Chrome Safe Storage', 'other']
	)!
	assert result == '[debug] Chosen keyring: gnomekeyring\npäss word'
	assert log == hello_log + "/org/freedesktop/secrets/aliases/default Items
/item/0 Label
/item/1 Label
/item/1 Locked
/org/freedesktop/secrets OpenSession dh-ietf1024-sha256-aes128-cbc-pkcs7
/item/1 GetSecret '/session/dh'"

	result, log = ask_secret_service(labels: ['Chrome Safe Storage'])!
	assert result == '[debug] Chosen keyring: gnomekeyring\npäss word'
	assert log.ends_with("/org/freedesktop/secrets OpenSession dh-ietf1024-sha256-aes128-cbc-pkcs7
/org/freedesktop/secrets OpenSession plain
/item/0 GetSecret '/session/plain'")

	result, _ = ask_secret_service(locked: true, labels: ['Chrome Safe Storage'])!
	assert result == '[debug] Chosen keyring: gnomekeyring\nLockedException: Item is locked!'

	result, _ = ask_secret_service(labels: ['Chromium Safe Storage'])!
	assert result == '[debug] Chosen keyring: gnomekeyring\n[error] Failed to read from GNOME keyring\n'
}

fn test_secret_service_without_collection() {
	mut result, mut log := ask_secret_service(no_collection: true, encrypted: true)!
	assert result == '[debug] Chosen keyring: gnomekeyring\n[error] Failed to read from GNOME keyring\n'
	assert log == hello_log + "/org/freedesktop/secrets OpenSession dh-ietf1024-sha256-aes128-cbc-pkcs7
/org/freedesktop/secrets CreateCollection [['org.freedesktop.Secret.Collection.Label', ['s', 'Default']]] 'default'
/prompt/1 Prompt ''
/collection/new Items"

	result, _ = ask_secret_service(no_collection: true, dismissed: true)!
	assert result == '[debug] Chosen keyring: gnomekeyring\nPromptDismissedException: Prompt dismissed.'
}

fn test_secret_service_not_available() {
	defer {
		os.unsetenv('DBUS_SESSION_BUS_ADDRESS')
	}
	for address, expected in {
		'unix:path=/no/such/socket': 'FileNotFoundError: [Errno 2] No such file or directory'
		'':                          'SecretServiceNotAvailableException: not enough values to unpack (expected 2, got 1)'
	} {
		os.setenv('DBUS_SESSION_BUS_ADDRESS', address, true)
		get_gnome_keyring_password('Chrome') or {
			assert '${value.error_name(err)}: ${err.msg()}' == expected
			continue
		}
		assert false
	}
}
