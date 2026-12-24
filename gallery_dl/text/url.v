module text

import gallery_dl.value { Value }

// Python's urllib.parse.

const hex_upper = '0123456789ABCDEF'

fn is_unreserved(c u8) bool {
	return (c >= `a` && c <= `z`) || (c >= `A` && c <= `Z`) || (c >= `0` && c <= `9`)
		|| c in [`_`, `.`, `-`, `~`]
}

// quote is urllib.parse.quote(s, safe='/').
pub fn quote(s string, safe ...string) string {
	keep := safe[0] or { '/' }
	mut out := []u8{cap: s.len}
	for c in s {
		if is_unreserved(c) || (c < 0x80 && keep.contains_u8(c)) {
			out << c
		} else {
			out << `%`
			out << hex_upper[c >> 4]
			out << hex_upper[c & 15]
		}
	}
	return out.bytestr()
}

// quote_plus is urllib.parse.quote_plus(s, safe='').
pub fn quote_plus(s string, safe ...string) string {
	return quote(s, (safe[0] or { '' }) + ' ').replace(' ', '+')
}

// unquote_bytes is urllib.parse.unquote_to_bytes(s).
pub fn unquote_bytes(s string) []u8 {
	mut out := []u8{cap: s.len}
	mut i := 0
	for i < s.len {
		if s[i] == `%` && i + 2 < s.len {
			if n := hex_value(s[i + 1..i + 3]) {
				out << u8(n)
				i += 3
				continue
			}
		}
		out << s[i]
		i++
	}
	return out
}

// unquote is urllib.parse.unquote(s).
pub fn unquote(s string) string {
	if !s.contains('%') {
		return s
	}
	return valid_utf8(unquote_bytes(s).bytestr())
}

// unquote_plus is urllib.parse.unquote_plus(s).
pub fn unquote_plus(s string) string {
	return unquote(s.replace('+', ' '))
}

// unquote_charset is unquote(s, charset); none for a charset that is not known.
fn unquote_charset(s string, charset string) ?string {
	match charset.to_lower().replace('_', '-').trim_left('"') {
		'utf-8', 'utf8', '' {
			return unquote(s)
		}
		'iso-8859-1', 'latin-1', 'latin1' {
			return unquote_bytes(s).map(rune(it)).string()
		}
		'windows-1252', 'cp1252' {
			return unquote_bytes(s).map(if it >= 0x80 && it <= 0x9f {
				charrefs_1252[it - 0x80]
			} else {
				rune(it)
			}).string()
		}
		'us-ascii', 'ascii' {
			return unquote_bytes(s).map(if it < 0x80 { rune(it) } else { rune(0xfffd) }).string()
		}
		else {
			return none
		}
	}
}

// valid_utf8 replaces what is not UTF-8 with U+FFFD, as bytes.decode(errors='replace').
pub fn valid_utf8(s string) string {
	mut out := []u8{}
	mut done := 0
	mut i := 0
	for i < s.len {
		n := sequence_len(s, i)
		if n > 0 {
			i += n
			continue
		}
		out << s[done..i].bytes()
		out << '\ufffd'.bytes()
		i -= n
		done = i
	}
	if done == 0 {
		return s
	}
	out << s[done..].bytes()
	return out.bytestr()
}

// decode_utf8 is bytes.decode(): a UnicodeDecodeError for what is not UTF-8.
pub fn decode_utf8(data []u8) !string {
	s := data.bytestr()
	mut i := 0
	for i < s.len {
		n := sequence_len(s, i)
		if n < 0 {
			reason := if s[i] < 0xc2 || s[i] > 0xf4 {
				'invalid start byte'
			} else if i - n >= s.len {
				'unexpected end of data'
			} else {
				'invalid continuation byte'
			}
			what := if n == -1 {
				'byte 0x${s[i]:02x} in position ${i}'
			} else {
				'bytes in position ${i}-${i - n - 1}'
			}
			return value.new_error('UnicodeDecodeError', "'utf-8' codec can't decode ${what}: ${reason}")
		}
		i += n
	}
	return s
}

// sequence_len is the length of the character at s[i]; when it is not valid, the negated number of
// bytes that one U+FFFD replaces.
fn sequence_len(s string, i int) int {
	c := s[i]
	if c < 0x80 {
		return 1
	}
	need := if c >= 0xc2 && c <= 0xdf {
		1
	} else if c >= 0xe0 && c <= 0xef {
		2
	} else if c >= 0xf0 && c <= 0xf4 {
		3
	} else {
		return -1
	}
	for k in 1 .. need + 1 {
		if i + k >= s.len {
			return -k
		}
		b := s[i + k]
		low := if k == 1 && c == 0xe0 {
			u8(0xa0)
		} else if k == 1 && c == 0xf0 {
			u8(0x90)
		} else {
			u8(0x80)
		}
		high := if k == 1 && c == 0xed {
			u8(0x9f)
		} else if k == 1 && c == 0xf4 {
			u8(0x8f)
		} else {
			u8(0xbf)
		}
		if b < low || b > high {
			return -k
		}
	}
	return need + 1
}

// urlencode is urllib.parse.urlencode(params, doseq=True). None values are kept, as 'None'.
pub fn urlencode(params Value) string {
	mut parts := []string{}
	pairs := if params.kind == .list {
		params.arr().map([it.idx(0) or { value.none_ }, it.idx(1) or { value.none_ }])
	} else {
		mut p := [][]Value{}
		for key, val in params.items() {
			p << [value.v(key), val]
		}
		p
	}
	for pair in pairs {
		key := quote_plus(pair[0].str())
		if pair[1].kind == .list {
			for e in pair[1].arr() {
				parts << key + '=' + quote_plus(e.str())
			}
		} else {
			parts << key + '=' + quote_plus(pair[1].str())
		}
	}
	return parts.join('&')
}

// Url are the parts of a URL.
pub struct Url {
pub mut:
	scheme   string
	netloc   string
	path     string
	query    string
	fragment string
}

// urlsplit is urllib.parse.urlsplit(url).
pub fn urlsplit(url string) Url {
	mut rest := url.trim_left('\0\x01\x02\x03\x04\x05\x06\x07\x08\t\n\x0b\x0c\r\x0e\x0f\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f ')
	rest = rest.replace_each(['\t', '', '\r', '', '\n', ''])
	mut u := Url{}
	if i := rest.index(':') {
		if i > 0 && rest[0].is_letter()
			&& rest[..i].bytes().all(it.is_alnum() || it in [`+`, `-`, `.`]) {
			u.scheme = rest[..i].to_lower()
			rest = rest[i + 1..]
		}
	}
	if rest.starts_with('//') {
		end := index_any(rest, '/?#', 2)
		u.netloc = rest[2..end]
		rest = rest[end..]
	}
	if i := rest.index('#') {
		u.fragment = rest[i + 1..]
		rest = rest[..i]
	}
	if i := rest.index('?') {
		u.query = rest[i + 1..]
		rest = rest[..i]
	}
	u.path = rest
	return u
}

// index_any is the position of the first of some characters, from `pos` on, or the end.
fn index_any(s string, chars string, pos int) int {
	for i in pos .. s.len {
		if chars.contains_u8(s[i]) {
			return i
		}
	}
	return s.len
}

// hostname is the host of the URL, in lower case and without user and port.
pub fn (u Url) hostname() string {
	host := u.netloc.all_after_last('@')
	if host.starts_with('[') {
		return host[1..].all_before(']').to_lower()
	}
	return host.all_before(':').to_lower()
}

// str is urllib.parse.urlunsplit().
pub fn (u Url) str() string {
	mut url := u.path
	if u.netloc != '' {
		if url != '' && !url.starts_with('/') {
			url = '/' + url
		}
		url = '//' + u.netloc + url
	} else if url.starts_with('//')
		|| (u.scheme in schemes_with_netloc && (url == '' || url.starts_with('/'))) {
		url = '//' + url
	}
	if u.scheme != '' {
		url = u.scheme + ':' + url
	}
	if u.query != '' {
		url += '?' + u.query
	}
	if u.fragment != '' {
		url += '#' + u.fragment
	}
	return url
}

const schemes_with_netloc = ['http', 'https', 'ftp', 'file', 'sftp', 'ws', 'wss']

// urljoin is urllib.parse.urljoin(base, url).
pub fn urljoin(base string, url string) string {
	if base == '' {
		return url
	}
	if url == '' {
		return base
	}
	b := urlsplit(base)
	mut u := urlsplit(url)
	if u.scheme == '' {
		u.scheme = b.scheme
	}
	if u.scheme != b.scheme || u.scheme !in ['', 'http', 'https', 'ftp', 'file', 'sftp', 'ws',
		'wss'] {
		return url
	}
	if u.netloc != '' {
		return u.str()
	}
	u.netloc = b.netloc
	if u.path == '' {
		u.path = b.path
		if u.query == '' {
			u.query = b.query
		}
		return u.str()
	}
	mut base_parts := b.path.split('/')
	if base_parts.last() != '' {
		// the last part is a file
		base_parts.pop()
	}
	mut segments := []string{}
	if u.path.starts_with('/') {
		segments = u.path.split('/')
	} else {
		segments << base_parts
		segments << u.path.split('/')
		// no empty parts but the first and the last one
		mut kept := []string{}
		for i, s in segments {
			if i == 0 || i == segments.len - 1 || s != '' {
				kept << s
			}
		}
		segments = kept.clone()
	}
	mut resolved := []string{}
	for s in segments {
		if s == '..' {
			if resolved.len > 0 {
				resolved.pop()
			}
		} else if s != '.' {
			resolved << s
		}
	}
	if segments.last() in ['.', '..'] {
		resolved << ''
	}
	path := resolved.join('/')
	u.path = if path == '' { '/' } else { path }
	return u.str()
}
