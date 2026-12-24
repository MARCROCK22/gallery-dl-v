// The parts of urllib.parse, urllib3.util.url and requests.utils that prepare URLs.
module http

import encoding.punycode

// ParsedUrl is the result of Python's urlparse().
struct ParsedUrl {
	scheme   string
	netloc   string
	path     string
	params   string
	query    string
	fragment string
}

const uses_relative = ['', 'ftp', 'http', 'gopher', 'nntp', 'imap', 'wais', 'file', 'https', 'shttp',
	'mms', 'prospero', 'rtsp', 'rtspu', 'sftp', 'svn', 'svn+ssh', 'ws', 'wss']
const uses_netloc = ['', 'ftp', 'http', 'gopher', 'nntp', 'telnet', 'imap', 'wais', 'file', 'mms',
	'https', 'shttp', 'snews', 'prospero', 'rtsp', 'rtspu', 'rsync', 'svn', 'svn+ssh', 'sftp',
	'nfs', 'git', 'git+ssh', 'ws', 'wss']
const uses_params = ['', 'ftp', 'hdl', 'prospero', 'http', 'imap', 'https', 'shttp', 'rtsp', 'rtspu',
	'sip', 'sips', 'mms', 'sftp', 'tel']

fn urlsplit(source string, default_scheme string) !ParsedUrl {
	mut start := 0
	for start < source.len && source[start] <= ` ` {
		start++
	}
	mut url := source[start..]
	if url.contains_any('\t\r\n') {
		url = url.replace_each(['\t', '', '\r', '', '\n', ''])
	}
	mut scheme := default_scheme
	mut netloc := ''
	mut query := ''
	mut fragment := ''
	colon := url.index_u8(`:`)
	if colon > 0 && is_scheme(url[..colon]) {
		scheme = url[..colon].to_lower_ascii()
		url = url[colon + 1..]
	}
	if url.starts_with('//') {
		mut end := url.len
		for i in 2 .. url.len {
			if url[i] in [`/`, `?`, `#`] {
				end = i
				break
			}
		}
		netloc = url[2..end]
		url = url[end..]
		if netloc.contains_u8(`[`) != netloc.contains_u8(`]`) {
			return value_error('Invalid IPv6 URL')
		}
	}
	hash := url.index_u8(`#`)
	if hash >= 0 {
		fragment = url[hash + 1..]
		url = url[..hash]
	}
	mark := url.index_u8(`?`)
	if mark >= 0 {
		query = url[mark + 1..]
		url = url[..mark]
	}
	return ParsedUrl{
		scheme:   scheme
		netloc:   netloc
		path:     url
		query:    query
		fragment: fragment
	}
}

fn is_scheme(s string) bool {
	for c in s {
		if !(c.is_letter() || c.is_digit() || c in [`+`, `-`, `.`]) {
			return false
		}
	}
	return true
}

fn urlparse(url string, default_scheme string) !ParsedUrl {
	p := urlsplit(url, default_scheme)!
	if p.scheme !in uses_params || !p.path.contains_u8(`;`) {
		return p
	}
	slash := p.path.last_index_u8(`/`)
	i := p.path.index_after_(';', if slash > 0 { slash } else { 0 })
	if i < 0 {
		return p
	}
	return ParsedUrl{
		...p
		path:   p.path[..i]
		params: p.path[i + 1..]
	}
}

// str is urlunparse(p), and `p.geturl()`.
fn (p ParsedUrl) str() string {
	mut url := if p.params == '' { p.path } else { '${p.path};${p.params}' }
	if p.netloc != '' || (p.scheme != '' && p.scheme in uses_netloc && !url.starts_with('//')) {
		if url != '' && url[0] != `/` {
			url = '/' + url
		}
		url = '//' + p.netloc + url
	}
	if p.scheme != '' {
		url = p.scheme + ':' + url
	}
	if p.query != '' {
		url += '?' + p.query
	}
	if p.fragment != '' {
		url += '#' + p.fragment
	}
	return url
}

fn (p ParsedUrl) hostinfo() (string, string) {
	info := p.netloc.all_after_last('@')
	open := info.index_u8(`[`)
	if open >= 0 {
		bracketed := info[open + 1..]
		return bracketed.all_before(']'), after_first(after_first(bracketed, ']'), ':')
	}
	return info.all_before(':'), after_first(info, ':')
}

// hostname is lowercase, without brackets, and empty when there is none.
fn (p ParsedUrl) hostname() string {
	host, _ := p.hostinfo()
	i := host.index_u8(`%`)
	if i < 0 {
		return host.to_lower()
	}
	return host[..i].to_lower() + host[i..]
}

// port is 0 when the URL has none.
fn (p ParsedUrl) port() !int {
	_, port := p.hostinfo()
	if port == '' {
		return 0
	}
	for c in port {
		if !c.is_digit() {
			return value_error("Port could not be cast to integer value as '${port}'")
		}
	}
	n := if port.len > 9 { 65536 } else { port.int() }
	if n > 65535 {
		return value_error('Port out of range 0-65535')
	}
	return n
}

// after_first is the last part of Python's s.partition(sep).
fn after_first(s string, sep string) string {
	i := s.index_(sep)
	return if i < 0 { '' } else { s[i + sep.len..] }
}

fn urljoin(base string, url string) !string {
	if base == '' {
		return url
	}
	if url == '' {
		return base
	}
	b := urlparse(base, '')!
	u := urlparse(url, b.scheme)!
	if u.scheme != b.scheme || u.scheme !in uses_relative {
		return url
	}
	mut netloc := u.netloc
	if u.scheme in uses_netloc {
		if netloc != '' {
			return u.str()
		}
		netloc = b.netloc
	}
	if u.path == '' && u.params == '' {
		return ParsedUrl{
			...u
			netloc: netloc
			path:   b.path
			params: b.params
			query:  if u.query == '' { b.query } else { u.query }
		}.str()
	}

	mut segments := u.path.split('/')
	if u.path == '' || u.path[0] != `/` {
		mut base_parts := b.path.split('/')
		if base_parts.last() != '' {
			// the last item is not a directory, so will not be taken into account
			// in resolving the relative path
			base_parts.delete_last()
		}
		base_parts << segments
		// filter out elements that would cause redundant slashes on re-joining the resolved_path
		segments = []
		for i, part in base_parts {
			if part != '' || i == 0 || i == base_parts.len - 1 {
				segments << part
			}
		}
	}

	mut resolved := []string{}
	for segment in segments {
		if segment == '..' {
			if resolved.len > 0 {
				resolved.delete_last()
			}
		} else if segment != '.' {
			resolved << segment
		}
	}
	if segments.last() in ['.', '..'] {
		resolved << ''
	}
	path := resolved.join('/')
	return ParsedUrl{
		...u
		netloc: netloc
		path:   if path == '' { '/' } else { path }
	}.str()
}

// urldefragauth removes the fragment and the user information.
fn urldefragauth(url string) !string {
	p := urlparse(url, '')!
	netloc, path := if p.netloc == '' { p.path, p.netloc } else { p.netloc, p.path }
	return ParsedUrl{
		...p
		netloc:   netloc.all_after_last('@')
		path:     path
		fragment: ''
	}.str()
}

// auth_from_url returns the user name and the password of a URL. Both are empty if one is missing.
fn auth_from_url(url string) (string, string) {
	p := urlparse(url, '') or { return '', '' }
	at := p.netloc.last_index_u8(`@`)
	if at < 0 {
		return '', ''
	}
	username, password := p.netloc[..at].split_once(':') or { return '', '' }
	return unquote(username), unquote(password)
}

// --------------------------------------------------------------------
// quoting

const hex_digits = '0123456789ABCDEF'

fn is_unreserved(c u8) bool {
	return c.is_letter() || c.is_digit() || c in [`_`, `.`, `-`, `~`]
}

fn write_escaped(mut out []u8, c u8) {
	out << `%`
	out << hex_digits[c >> 4]
	out << hex_digits[c & 15]
}

// quote is urllib.parse.quote(s, safe).
fn quote(s string, safe string) string {
	mut out := []u8{cap: s.len + 16}
	for c in s {
		if is_unreserved(c) || safe.contains_u8(c) {
			out << c
		} else {
			write_escaped(mut out, c)
		}
	}
	return out.bytestr()
}

fn quote_plus(s string) string {
	return if s.contains_u8(` `) { quote(s, ' ').replace(' ', '+') } else { quote(s, '') }
}

fn hex_value(c u8) int {
	return match c {
		`0`...`9` { int(c - `0`) }
		`a`...`f` { int(c - `a`) + 10 }
		`A`...`F` { int(c - `A`) + 10 }
		else { -1 }
	}
}

fn unquote(s string) string {
	if !s.contains_u8(`%`) {
		return s
	}
	mut out := []u8{cap: s.len}
	mut i := 0
	for i < s.len {
		if s[i] == `%` && i + 2 < s.len && hex_value(s[i + 1]) >= 0 && hex_value(s[i + 2]) >= 0 {
			out << u8(hex_value(s[i + 1]) << 4 | hex_value(s[i + 2]))
			i += 3
		} else {
			out << s[i]
			i++
		}
	}
	return decode_utf8(out)
}

// unquote_unreserved unescapes the characters that never have to be escaped. It returns none if there
// is an invalid escape sequence.
fn unquote_unreserved(uri string) ?string {
	mut out := []u8{cap: uri.len}
	mut i := 0
	for i < uri.len {
		c := uri[i]
		i++
		if c != `%` {
			out << c
			continue
		}
		rest := uri[i..if i + 2 < uri.len { i + 2 } else { uri.len }]
		if rest.len == 2 && is_alnum(rest[0]) && is_alnum(rest[1]) {
			high, low := hex_value(rest[0]), hex_value(rest[1])
			if high < 0 || low < 0 {
				return none
			}
			code := u8(high << 4 | low)
			if is_unreserved(code) {
				out << code
				i += 2
				continue
			}
		}
		out << c
	}
	return out.bytestr()
}

// is_alnum takes every character outside ASCII for a letter.
fn is_alnum(c u8) bool {
	return c.is_letter() || c.is_digit() || c >= 0x80
}

// requote_uri escapes what is illegal in a URL and unescapes what does not need it.
fn requote_uri(uri string) string {
	if unquoted := unquote_unreserved(uri) {
		return quote(unquoted, "!#$%&'()*+,/:;=?@[]~")
	}
	return quote(uri, "!#$&'()*+,/:;=?@[]~")
}

const sub_delims = "!$&'()*+,;="
const userinfo_chars = sub_delims + ':'
const path_chars = userinfo_chars + '@/'
const query_chars = path_chars + '?'

// encode_invalid_chars escapes all but the allowed characters. A '%' is only kept if every one of them
// starts an escape sequence.
fn encode_invalid_chars(component string, allowed string) string {
	mut percents := 0
	mut escapes := 0
	for i, c in component {
		if c == `%` {
			percents++
			if i + 2 < component.len && hex_value(component[i + 1]) >= 0
				&& hex_value(component[i + 2]) >= 0 {
				escapes++
			}
		}
	}
	mut out := []u8{cap: component.len + 16}
	mut upper := 0
	for i, c in component {
		if c == `%` && i + 2 < component.len && hex_value(component[i + 1]) >= 0
			&& hex_value(component[i + 2]) >= 0 {
			upper = 3
		}
		ch := if upper > 0 && c >= `a` && c <= `f` { c & 0xdf } else { c }
		if upper > 0 {
			upper--
		}
		if (ch == `%` && percents == escapes) || is_unreserved(ch) || allowed.contains_u8(ch) {
			out << ch
		} else {
			write_escaped(mut out, ch)
		}
	}
	return out.bytestr()
}

// --------------------------------------------------------------------
// urllib3's parse_url()

struct Url {
	scheme       string
	auth         string
	host         string
	port         string
	path         string
	query        string
	fragment     string
	has_query    bool
	has_fragment bool
}

fn (u Url) str() string {
	mut url := ''
	if u.scheme != '' {
		url += u.scheme + '://'
	}
	if u.auth != '' {
		url += u.auth + '@'
	}
	url += u.host
	if u.port != '' {
		url += ':' + u.port
	}
	url += u.path
	if u.has_query {
		url += '?' + u.query
	}
	if u.has_fragment {
		url += '#' + u.fragment
	}
	return url
}

fn location_parse_error(location string) IError {
	return new_error(.invalid_url, 'Failed to parse: ${location}')
}

fn parse_url(source string) !Url {
	if source == '' {
		return Url{}
	}
	mut rest := source
	mut scheme := ''
	colon := source.index_u8(`:`)
	if colon > 0 && source[0].is_letter() && is_scheme(source[..colon])
		&& !source[..colon].contains_u8(`.`) {
		scheme = source[..colon].to_lower_ascii()
		rest = source[colon + 1..]
	} else if source[0] != `/` {
		rest = '//' + source
	}
	mut fragment := ''
	mut query := ''
	hash := rest.index_u8(`#`)
	if hash >= 0 {
		fragment = rest[hash + 1..]
		rest = rest[..hash]
	}
	mark := rest.index_u8(`?`)
	if mark >= 0 {
		query = rest[mark + 1..]
		rest = rest[..mark]
	}
	mut authority := ''
	mut path := rest
	if rest.starts_with('//') {
		mut end := rest.len
		for i in 2 .. rest.len {
			if rest[i] in [`/`, `\\`] {
				end = i
				break
			}
		}
		authority = rest[2..end]
		path = rest[end..]
	}

	normalize := scheme in ['', 'http', 'https']
	mut auth := ''
	mut host := ''
	mut port := ''
	if authority != '' {
		at := authority.last_index_u8(`@`)
		if at >= 0 {
			auth = authority[..at]
			if normalize {
				auth = encode_invalid_chars(auth, userinfo_chars)
			}
		}
		host, port = split_host_port(authority[at + 1..]) or { return location_parse_error(source) }
	}
	if normalize {
		host = normalize_host(host)!
		if path != '' {
			path = encode_invalid_chars(remove_path_dot_segments(path), path_chars)
		}
		query = encode_invalid_chars(query, query_chars)
		fragment = encode_invalid_chars(fragment, query_chars)
	}
	if path != '' && path[0] != `/` {
		path = '/' + path
	}
	return Url{
		scheme:       scheme
		auth:         auth
		host:         host
		port:         port
		path:         path
		query:        query
		fragment:     fragment
		has_query:    mark >= 0
		has_fragment: hash >= 0
	}
}

fn split_host_port(s string) ?(string, string) {
	mut end := s.len
	if s != '' && s[0] == `[` {
		end = s.index_u8(`]`) + 1
		if !is_ipv6_literal(s[..end]) {
			return none
		}
	} else {
		for i := 0; i < s.len; i++ {
			c := s[i]
			if c == `:` {
				end = i
				break
			}
			if c == `%` && i + 2 < s.len && hex_value(s[i + 1]) >= 0 && hex_value(s[i + 2]) >= 0 {
				i += 2
			} else if c in [`[`, `]`, `%`, `/`, `?`, `#`] {
				return none
			}
		}
	}
	if end == s.len {
		return s, ''
	}
	port := s[end + 1..]
	if s[end] != `:` || !port.bytes().all(it.is_digit()) {
		return none
	}
	digits := port.trim_left('0')
	if digits.len > 5 || digits.int() > 65535 {
		return none
	}
	return s[..end], if digits == '' && port != '' { '0' } else { digits }
}

fn is_ipv4(s string) bool {
	parts := s.split('.')
	return parts.len == 4 && parts.all(it.len > 0 && it.len <= 3 && it.bytes().all(it.is_digit()))
}

fn is_ipv6(s string) bool {
	left, right := s.split_once('::') or { s, '' }
	short := s.contains('::')
	mut groups := 0
	parts := [left, right]
	for n, part in parts {
		if part == '' {
			continue
		}
		fields := part.split(':')
		for i, field in fields {
			if field.contains_u8(`.`) {
				is_last := i == fields.len - 1 && (n == 1 || !short)
				if !is_last || !is_ipv4(field) {
					return false
				}
				groups += 2
				continue
			}
			if field.len == 0 || field.len > 4 || field.bytes().any(hex_value(it) < 0) {
				return false
			}
			groups++
		}
	}
	return if short { groups <= 7 } else { groups == 8 }
}

// is_ipv6_literal checks an address in brackets, with an optional zone.
fn is_ipv6_literal(s string) bool {
	if s.len < 4 || s[0] != `[` || s[s.len - 1] != `]` {
		return false
	}
	addr, zone := s[1..s.len - 1].split_once('%') or { return is_ipv6(s[1..s.len - 1]) }
	if !is_ipv6(addr) || zone == '' {
		return false
	}
	for i := 0; i < zone.len; i++ {
		if zone[i] == `%` && i + 2 < zone.len && hex_value(zone[i + 1]) >= 0
			&& hex_value(zone[i + 2]) >= 0 {
			i += 2
		} else if !is_unreserved(zone[i]) && zone[i] != `!` {
			return false
		}
	}
	return true
}

fn normalize_host(host string) !string {
	if host == '' {
		return ''
	}
	if is_ipv6_literal(host) {
		start := host.index_u8(`%`)
		if start < 0 {
			return host.to_lower_ascii()
		}
		mut zone := host[start + 1..host.len - 1]
		if zone.starts_with('25') && zone != '25' {
			zone = zone[2..]
		}
		return host[..start].to_lower_ascii() + '%' + encode_invalid_chars(zone, '') + ']'
	}
	if is_ipv4(host) {
		return host
	}
	mut labels := []string{}
	for label in host.split('.') {
		labels << idna_encode(label)!
	}
	return labels.join('.')
}

fn idna_encode(name string) !string {
	if name.is_ascii() {
		return name.to_lower_ascii()
	}
	label := name.to_lower()
	encoded := punycode.encode(label) or { return invalid_label(name) }
	for c in label {
		if c < 0x80 && !(c.is_letter() || c.is_digit() || c == `-`) {
			return invalid_label(name)
		}
	}
	if label.starts_with('-') || label.ends_with('-') || encoded.len > 59 {
		return invalid_label(name)
	}
	return 'xn--' + encoded
}

fn invalid_label(name string) IError {
	return location_parse_error("Name '${name}' is not a valid IDNA label")
}

fn remove_path_dot_segments(path string) string {
	mut output := []string{}
	for segment in path.split('/') {
		if segment == '.' {
			continue
		} else if segment != '..' {
			output << segment
		} else if output.len > 0 {
			output.delete_last()
		}
	}
	if path.starts_with('/') && (output.len == 0 || output[0] != '') {
		output.insert(0, '')
	}
	if path.ends_with('/.') || path.ends_with('/..') {
		output << ''
	}
	return output.join('/')
}

// encode_target escapes what is invalid in the target of a request line.
fn encode_target(target string) string {
	path, query := target.split_once('?') or { return encode_invalid_chars(target, path_chars) }
	return encode_invalid_chars(path, path_chars) + '?' + encode_invalid_chars(query, query_chars)
}
