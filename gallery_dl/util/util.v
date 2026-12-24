// Copyright 2017-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Utility functions
module util

import crypto.md5 as crypto_md5
import math
import gallery_dl.random
import crypto.sha1 as crypto_sha1
import encoding.base64
import encoding.hex
import os
import os.user
import time
import gallery_dl.aes
import gallery_dl.dt
import gallery_dl.expr
import gallery_dl.fs
import gallery_dl.text
import gallery_dl.value { Value, new_dict, v }
import gallery_dl.version

const alphabet_36 = '0123456789abcdefghijklmnopqrstuvwxyz'

// bencode encodes an integer into a base-N encoded string.
pub fn bencode(num u64, alphabet ...string) string {
	digits := alphabet[0] or { '0123456789' }
	mut data := []u8{}
	mut n := num
	for n > 0 {
		data << digits[int(n % u64(digits.len))]
		n /= u64(digits.len)
	}
	return data.reverse().bytestr()
}

// bdecode decodes a base-N encoded string (N = alphabet.len).
pub fn bdecode(data string, alphabet ...string) u64 {
	digits := alphabet[0] or { '0123456789' }
	mut num := u64(0)
	for c in data {
		num = num * u64(digits.len) + u64(digits.index_u8(c))
	}
	return num
}

pub fn b36encode(num u64) string {
	return bencode(num, alphabet_36)
}

// b36decode is Python's int(data, 36), and 0 for an empty string.
pub fn b36decode(data string) !Value {
	if data == '' {
		return v(0)
	}
	return value.parse_int(data, 36) or {
		return value.new_error('ValueError', 'invalid literal for int() with base 36: ${value.str_repr(data)}')
	}
}

// b64encode is base64 without padding.
pub fn b64encode(s []u8) string {
	return base64.encode(s).trim_right('=')
}

// b64rencode is base64 with padding.
pub fn b64rencode(s []u8) string {
	return base64.encode(s)
}

// b64decode is the text that base64, with or without padding, stands for.
pub fn b64decode(data string) !string {
	return text.decode_utf8(b64rdecode(data + '==')!)!
}

// b64rdecode are the bytes that base64 with padding stands for.
pub fn b64rdecode(data string) ![]u8 {
	return aes.a2b_base64(data) or { return value.new_error('Error', err.msg()) }
}

@[params]
pub struct DecryptXorArgs {
pub:
	base64  bool = true
	fromhex bool
}

pub fn decrypt_xor(encrypted string, key []u8, a DecryptXorArgs) !string {
	mut data := if a.base64 {
		aes.a2b_base64(encrypted) or { return value.new_error('Error', err.msg()) }
	} else {
		encrypted.bytes()
	}
	if a.fromhex {
		data = unhex(data.bytestr())!
	}
	for i in 0 .. data.len {
		data[i] ^= key[i % key.len]
	}
	return text.decode_utf8(data)!
}

// unhex is Python's bytes.fromhex().
fn unhex(s string) ![]u8 {
	digits := text.split_ws(s).join('')
	for i, c in digits {
		if !c.is_hex_digit() || digits.len % 2 == 1 && i == digits.len - 1 {
			return value.new_error('ValueError', 'non-hexadecimal number found in fromhex() arg at position ${i}')
		}
	}
	return hex.decode(digits)!
}

// unique are the unique elements, in their order.
pub fn unique(elements []string) []string {
	mut seen := map[string]bool{}
	mut res := []string{cap: elements.len}
	for e in elements {
		if e !in seen {
			seen[e] = true
			res << e
		}
	}
	return res
}

// unique_sequence are the elements without those that equal the one before them.
pub fn unique_sequence(elements []string) []string {
	mut res := []string{cap: elements.len}
	for i, e in elements {
		if i == 0 || e != elements[i - 1] {
			res << e
		}
	}
	return res
}

// contains tells whether at least one of 'elements' is in 'values'. A string of values is split at
// the separator; with an empty one, its substrings are the values.
pub fn contains(values Value, elements Value, separator ...string) bool {
	mut vals := values
	if values.kind == .text {
		sep := separator[0] or { ' ' }
		if sep != '' {
			vals = v(values.s.split(sep))
		}
	}
	if elements.kind !in [.list, .tuple] {
		return vals.contains(elements)
	}
	for e in elements.arr() {
		if vals.contains(e) {
			return true
		}
	}
	return false
}

// md5 is the MD5 hexdigest of a string.
pub fn md5(s string) string {
	return crypto_md5.hexhash(s)
}

// sha1 is the SHA1 hexdigest of a string.
pub fn sha1(s string) string {
	return crypto_sha1.hexhash(s)
}

// generate_token generates a random token with hexadecimal digits.
pub fn generate_token(size ...int) string {
	return hex.encode(random.randbytes(size[0] or { 16 }))
}

// generate_uuid generates a UUIDv4 in hex representation.
pub fn generate_uuid() string {
	mut b := random.randbytes(16)
	b[6] = (b[6] & 0x0f) | 0x40
	b[8] = (b[8] & 0x3f) | 0x80
	s := hex.encode(b)
	return '${s[..8]}-${s[8..12]}-${s[12..16]}-${s[16..20]}-${s[20..]}'
}

const suffixes = 'KMGTPEZY'

// format_bytes_decimal is a number with a suffix for its size: 12345 is '12.34K'.
pub fn format_bytes_decimal(num i64) string {
	s := num.str()
	index := s.len - 4
	if index >= 0 {
		offset := (s.len - 1) % 3 + 1
		return '${s[..offset]}.${s[offset..offset + 2]}${suffixes[index / 3..index / 3 + 1]}'
	}
	return s
}

// format_bytes_binary is a number with a suffix for its size in steps of 1024: 12345 is '12.06Ki'.
pub fn format_bytes_binary(num i64) string {
	if num <= 0 {
		return '0'
	}
	index := int(math.log2(f64(num)) / 10)
	if index < 1 {
		return num.str()
	}
	number := expr.format_value(v(f64(num) / math.pow(1024, index)), '.2f') or { return '0' }
	return '${number}${suffixes[index - 1..index]}i'
}

// combine_dict recursively combines the contents of 'b' into 'a'.
pub fn combine_dict(a Value, b Value) Value {
	for key, val in b.items() {
		if val.kind == .dict && a.get(key).kind == .dict {
			combine_dict(a.get(key), val)
		} else {
			a.set(key, val)
		}
	}
	return a
}

// transform_dict recursively applies 'func' to all values in 'a'.
pub fn transform_dict(a Value, func fn (Value) !Value) ! {
	for key, val in a.items() {
		if val.kind == .dict {
			transform_dict(val, func)!
		} else {
			a.set(key, func(val)!)
		}
	}
}

// filter_dict is a copy of 'a' without "private" entries.
pub fn filter_dict(a Value) Value {
	res := new_dict()
	for key, val in a.items() {
		if !key.starts_with('_') {
			res.set(key, val)
		}
	}
	return res
}

// delete_items removes all 'keys' from 'obj'.
pub fn delete_items(obj Value, keys []string) {
	for key in keys {
		obj.delete(key)
	}
}

// number_to_string converts numbers to strings, and gives everything else as it is.
pub fn number_to_string(x Value) Value {
	return if x.kind in [.integer, .float] { v(x.str()) } else { x }
}

// to_string is str() with "better" defaults: '' for what is not true, and lists joined with ', '.
pub fn to_string(x Value) string {
	if !x.truthy() {
		return ''
	}
	if x.kind == .list {
		return x.arr().map(it.str()).join(', ')
	}
	return x.str()
}

// json_loads parses JSON.
pub fn json_loads(s string) !Value {
	return value.json_loads(s)
}

// json_dumps writes a value as JSON, without spaces.
pub fn json_dumps(x Value) string {
	return value.json_dumps(x)
}

@[params]
pub struct DumpJsonArgs {
pub:
	ensure_ascii bool = true
	indent       int  = 4
}

// dump_json serializes 'obj' as JSON, with its keys sorted, to write it to a file.
pub fn dump_json(obj Value, a DumpJsonArgs) string {
	return value.json_dumps(obj,
		ensure_ascii: a.ensure_ascii
		indent:       a.indent
		sort_keys:    true
		item_sep:     if a.indent < 0 { ', ' } else { ',' }
		key_sep:      if a.indent < 0 { ': ' } else { ':' }
	) + '\n'
}

// expand_path expands environment variables and tildes (~).
pub fn expand_path(path string) string {
	return expand_vars(expand_user(path))
}

// expand_user is Python's os.path.expanduser.
pub fn expand_user(path string) string {
	if !path.starts_with('~') {
		return path
	}
	end := path.index_any('/${os.path_separator}')
	name := if end < 0 { path[1..] } else { path[1..end] }
	rest := if end < 0 { '' } else { path[end..] }
	home := if name != '' {
		(user.lookup(name) or { return path }).home_dir
	} else if os.home_dir() != '' {
		os.home_dir()
	} else {
		(user.current() or { return path }).home_dir
	}
	full := home.trim_right('/') + rest
	return if full == '' { '/' } else { full }
}

fn is_name_char(c u8) bool {
	return c.is_alnum() || c == `_`
}

// expand_vars replaces $NAME and \${NAME}, and on Windows %NAME%, with environment variables. Those
// that are not set stay as they are.
fn expand_vars(path string) string {
	mut out := []u8{cap: path.len}
	mut i := 0
	for i < path.len {
		if path[i] == `$` && i + 1 < path.len {
			mut name := ''
			mut end := i
			if path[i + 1] == `{` {
				close := path.index_after('}', i + 2) or { -1 }
				if close > 0 {
					name = path[i + 2..close]
					end = close + 1
				}
			} else {
				end = i + 1
				for end < path.len && is_name_char(path[end]) {
					end++
				}
				name = path[i + 1..end]
			}
			if val := os.getenv_opt(name) {
				if name != '' {
					out << val.bytes()
					i = end
					continue
				}
			}
			if end > i {
				out << path[i..end].bytes()
				i = end
				continue
			}
		}
		$if windows {
			if path[i] == `%` {
				close := path.index_after('%', i + 1) or { -1 }
				if close > i + 1 {
					name := path[i + 1..close]
					if val := os.getenv_opt(name) {
						out << val.bytes()
					} else {
						out << path[i..close + 1].bytes()
					}
					i = close + 1
					continue
				}
			}
		}
		out << path[i]
		i++
	}
	return out.bytestr()
}

pub fn remove_file(path string) {
	fs.unlink(path) or {}
}

pub fn remove_directory(path string) {
	fs.rmdir(path) or {}
}

// set_mtime sets the modification time of a file: a timestamp, or a date like
// 'Thu, 24 Dec 2026 05:30:37 GMT'.
pub fn set_mtime(path string, mtime Value) {
	stamp := if mtime.kind == .text {
		dt.to_ts(dt.parsedate(mtime.s) or { return })
	} else {
		mtime.to_f64() or { return }
	}
	os.utime(path, int(dt.time()), int(stamp)) or {}
}

// code_to_language maps an ISO 639-1 language code to its actual name.
pub fn code_to_language(code string, default ...string) string {
	return codes[code.to_lower()] or { default[0] or { '' } }
}

// language_to_code maps a language name to its ISO 639-1 code.
pub fn language_to_code(lang string, default ...string) string {
	name := text.capitalize(lang)
	for code, language in codes {
		if language == name {
			return code
		}
	}
	return default[0] or { '' }
}

pub const codes = {
	'ar': 'Arabic'
	'bg': 'Bulgarian'
	'bn': 'Bengali'
	'ca': 'Catalan'
	'cs': 'Czech'
	'da': 'Danish'
	'de': 'German'
	'el': 'Greek'
	'en': 'English'
	'es': 'Spanish'
	'fa': 'Persian'
	'fi': 'Finnish'
	'fr': 'French'
	'he': 'Hebrew'
	'hi': 'Hindi'
	'hu': 'Hungarian'
	'id': 'Indonesian'
	'it': 'Italian'
	'ja': 'Japanese'
	'ko': 'Korean'
	'ms': 'Malay'
	'nl': 'Dutch'
	'no': 'Norwegian'
	'pl': 'Polish'
	'pt': 'Portuguese'
	'ro': 'Romanian'
	'ru': 'Russian'
	'sk': 'Slovak'
	'sl': 'Slovenian'
	'sr': 'Serbian'
	'sv': 'Swedish'
	'th': 'Thai'
	'tr': 'Turkish'
	'uk': 'Ukrainian'
	'vi': 'Vietnamese'
	'zh': 'Chinese'
}

// basic_auth is the value of an Authorization header: upstream's HTTPBasicAuth.
pub fn basic_auth(username string, password string, typ ...string) string {
	return '${typ[0] or { 'Basic' }} ${base64.encode_str('${username}:${password}')}'
}

// The browsers release a version every 28 days.
const ord_today = value.days_from_civil(time.utc().year, time.utc().month, time.utc().day) + 719163
const ff_ver = (ord_today - 735_534) / 28 // 153 on 2026-07-21
const ch_ver = (ord_today - 735_597) / 28 // 150 on 2026-06-30

pub const windows = os.user_os() == 'windows'

// executable is upstream's sys.frozen: the program is one file, without Python.
pub const executable = true

pub const special_extractors = ['oauth', 'recursive', 'generic']

pub const exts_image = ['jpg', 'jpeg', 'jpe', 'jfif', 'jif', 'jfi', 'png', 'gif', 'bmp', 'webp',
	'avif', 'heic', 'heif', 'svg', 'psd', 'ico']
pub const exts_video = ['mp4', 'm4v', 'mov', 'webm', 'mkv', 'ogv', 'flv', 'avi', 'wmv']
pub const exts_archive = ['zip', 'rar', '7z', 'tar', 'gz', 'bz2', 'lzma', 'xz']

pub const useragent_gallerydl = 'gallery-dl/' + version.version
pub const useragent_firefox = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:${ff_ver}.0) Gecko/20100101 Firefox/${ff_ver}.0'
pub const useragent_chrome = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/${ch_ver}.0.0.0 Safari/537.36'
