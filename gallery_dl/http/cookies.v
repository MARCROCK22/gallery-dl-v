// What gallery-dl uses of Python's http.cookiejar, with the default policy, and of requests.cookies.
module http

import time
import gallery_dl.dt

// Cookie is an http.cookiejar.Cookie.
pub struct Cookie {
pub mut:
	version int
	name    string
	value   string
	// The value is Python's None: a cookie without '='.
	no_value           bool
	port               ?string
	port_specified     bool
	domain             string
	domain_specified   bool
	domain_initial_dot bool
	path               string = '/'
	path_specified     bool
	secure             bool
	expires            ?i64
	discard            bool
}

// CookieOptions are the keyword arguments of requests' create_cookie().
@[params]
pub struct CookieOptions {
pub:
	domain  string
	path    string = '/'
	secure  bool
	expires ?i64
	port    ?string
}

// new_cookie is requests' create_cookie().
pub fn new_cookie(name string, val string, o CookieOptions) Cookie {
	return Cookie{
		name:               name
		value:              val
		port:               o.port
		port_specified:     o.port or { '' } != ''
		domain:             o.domain.to_lower()
		domain_specified:   o.domain != ''
		domain_initial_dot: o.domain.starts_with('.')
		path:               o.path
		path_specified:     o.path != ''
		secure:             o.secure
		expires:            o.expires
		discard:            true
	}
}

pub fn (c &Cookie) is_expired(now i64) bool {
	expires := c.expires or { return false }
	return expires <= now
}

// CookieJar is a RequestsCookieJar.
@[heap]
pub struct CookieJar {
mut:
	cookies map[string]map[string]map[string]Cookie // domain, path, name
}

pub fn new_cookie_jar() &CookieJar {
	return &CookieJar{}
}

// CookieMap is what the `cookies` option takes.
pub type CookieMap = &CookieJar | map[string]string

fn (m CookieMap) jar() &CookieJar {
	match m {
		&CookieJar {
			return m
		}
		map[string]string {
			mut jar := new_cookie_jar()
			for name, val in m {
				jar.set_cookie(new_cookie(name, val))
			}
			return jar
		}
	}
}

// set adds a cookie for all paths of a domain. Without a domain it is sent to every host.
pub fn (mut j CookieJar) set(name string, val string, domain ...string) {
	j.set_cookie(new_cookie(name, val, domain: domain[0] or { '' }))
}

pub fn (mut j CookieJar) set_cookie(cookie Cookie) {
	mut c := cookie
	if c.value.starts_with('"') && c.value.ends_with('"') {
		c.value = c.value.replace('\\"', '')
	}
	j.cookies[c.domain][c.path][c.name] = c
}

// all returns the cookies in the order of an iteration over Python's jar: sorted by domain, path and
// name.
pub fn (j &CookieJar) all() []Cookie {
	mut result := []Cookie{}
	mut domains := j.cookies.keys()
	domains.sort()
	for domain in domains {
		by_path := j.cookies[domain].clone()
		mut paths := by_path.keys()
		paths.sort()
		for path in paths {
			by_name := by_path[path].clone()
			mut names := by_name.keys()
			names.sort()
			for name in names {
				result << by_name[name]
			}
		}
	}
	return result
}

pub fn (j &CookieJar) len() int {
	mut n := 0
	for _, by_path in j.cookies {
		for _, by_name in by_path {
			n += by_name.len
		}
	}
	return n
}

// get returns the value of a cookie, or none when there is no such cookie or its value is empty.
pub fn (j &CookieJar) get(name string, domain ...string) ?string {
	for c in j.all() {
		if c.name == name && !c.no_value && (domain.len == 0 || c.domain == domain[0]) {
			return if c.value == '' { none } else { c.value }
		}
	}
	return none
}

pub fn (j &CookieJar) get_or(name string, def string, domain ...string) string {
	return j.get(name, ...domain) or { def }
}

// has is `name in jar`.
pub fn (j &CookieJar) has(name string) bool {
	same := j.all().filter(it.name == name && !it.no_value)
	return same.len > 1 || (same.len == 1 && same[0].value != '')
}

// delete removes the cookies with this name, of all domains if none is given.
pub fn (mut j CookieJar) delete(name string, domain ...string) {
	for c in j.all() {
		if c.name == name && (domain.len == 0 || c.domain == domain[0]) {
			j.remove(c.domain, c.path, c.name)
		}
	}
}

// remove is Python's `jar.clear(domain, path, name)`. Instead of a KeyError, it returns false if there is
// no such cookie.
pub fn (mut j CookieJar) remove(domain string, path string, name string) bool {
	if domain !in j.cookies || path !in j.cookies[domain] || name !in j.cookies[domain][path] {
		return false
	}
	j.cookies[domain][path].delete(name)
	return true
}

pub fn (mut j CookieJar) clear() {
	j.cookies = map[string]map[string]map[string]Cookie{}
}

// update adds the cookies of another jar.
pub fn (mut j CookieJar) update(other &CookieJar) {
	for c in other.all() {
		j.set_cookie(c)
	}
}

pub fn (j &CookieJar) copy() &CookieJar {
	mut jar := new_cookie_jar()
	jar.update(j)
	return jar
}

fn (mut j CookieJar) clear_expired_cookies(now i64) {
	for c in j.all() {
		if c.is_expired(now) {
			j.remove(c.domain, c.path, c.name)
		}
	}
}

// --------------------------------------------------------------------
// requests and responses

// CookieRequest is what the policy looks at of a request.
struct CookieRequest {
	scheme string
	host   string // without its port
	erhn   string // effective request-host name
	port   string
	path   string
}

fn new_cookie_request(url string, host_header string) CookieRequest {
	p := urlsplit(url, '') or { ParsedUrl{} }
	// also when the Host header replaces the netloc, the port is the one of the URL
	mut port := '80'
	if i := p.netloc.index(':') {
		if _ := py_int(p.netloc[i + 1..]) {
			port = p.netloc[i + 1..]
		}
	}
	netloc := if host_header != '' { host_header } else { p.netloc }
	mut host := netloc.to_lower()
	if i := host.last_index(':') {
		if i + 1 < host.len && host[i + 1..].bytes().all(it.is_digit()) {
			host = host[..i]
		}
	}
	mut path := escape_path(p.path)
	if !path.starts_with('/') {
		path = '/' + path
	}
	return CookieRequest{
		scheme: p.scheme
		host:   host
		erhn:   if !host.contains_u8(`.`) { host + '.local' } else { host }
		port:   port
		path:   path
	}
}

fn escape_path(path string) string {
	mut out := quote(path, "%/;:@&=+$,!~*'()").bytes()
	for i in 0 .. out.len {
		if out[i] == `%` && i + 2 < out.len && hex_value(out[i + 1]) >= 0
			&& hex_value(out[i + 2]) >= 0 {
			for k in i + 1 .. i + 3 {
				out[k] = if out[k] >= `a` { out[k] & 0xdf } else { out[k] }
			}
		}
	}
	return out.bytestr()
}

// header_for returns the Cookie header for a request to `url`, and an empty string if there is no
// cookie for it.
pub fn (mut j CookieJar) header_for(url string) string {
	return j.header(new_cookie_request(url, '')) or { '' }
}

fn (mut j CookieJar) header(r CookieRequest) ?string {
	now := i64(dt.time())
	mut cookies := []Cookie{}
	for domain, by_path in j.cookies {
		if !domain_return_ok(domain, r) {
			continue
		}
		for path, by_name in by_path {
			if !path_return_ok(path, r) {
				continue
			}
			for _, c in by_name {
				if return_ok(c, r, now) {
					cookies << c
				}
			}
		}
	}
	j.clear_expired_cookies(now)
	if cookies.len == 0 {
		return none
	}

	// add cookies in order of most specific (i.e. longest) path first
	mut lengths := []int{}
	for c in cookies {
		n := c.path.len_utf8()
		if n !in lengths {
			lengths << n
		}
	}
	lengths.sort(b < a)
	mut attrs := []string{}
	for n in lengths {
		for c in cookies {
			if c.path.len_utf8() == n {
				attrs << if c.no_value { c.name } else { '${c.name}=${c.value}' }
			}
		}
	}
	return attrs.join('; ')
}

fn return_ok(c Cookie, r CookieRequest, now i64) bool {
	if c.version > 0 || (c.secure && r.scheme !in ['https', 'wss']) || c.is_expired(now) {
		return false
	}
	port := c.port or { '' }
	if port != '' && r.port !in port.split(',') {
		return false
	}
	return ('.' + r.erhn).ends_with(dotted(c.domain))
}

fn dotted(domain string) string {
	return if domain != '' && !domain.starts_with('.') { '.' + domain } else { domain }
}

fn domain_return_ok(domain string, r CookieRequest) bool {
	return dotted(r.host).ends_with(dotted(domain)) || dotted(r.erhn).ends_with(dotted(domain))
}

fn path_return_ok(path string, r CookieRequest) bool {
	return r.path == path || (r.path.starts_with(path)
		&& (path.ends_with('/') || r.path[path.len] == `/`))
}

// extract adds the cookies that the Set-Cookie headers of a response to a request to `url` set.
pub fn (mut j CookieJar) extract(url string, set_cookie []string) {
	j.extract_cookies(new_cookie_request(url, ''), set_cookie)
}

fn (mut j CookieJar) extract_cookies(r CookieRequest, set_cookie []string) {
	now := i64(dt.time())
	mut cookies := []Cookie{}
	for header in set_cookie {
		cookies << j.make_cookie(header, r, now) or { continue }
	}
	for c in cookies {
		if set_ok(c, r) {
			j.set_cookie(c)
		}
	}
}

// make_cookie is parse_ns_headers(), _normalized_cookie_tuples() and _cookie_from_cookie_tuple() of
// one header. A cookie that has expired is removed from the jar.
fn (mut j CookieJar) make_cookie(header string, r CookieRequest, now i64) ?Cookie {
	mut c := Cookie{
		discard: true
	}
	mut path := ''
	mut domain := ''
	mut seen := []string{}
	mut max_age_set := false
	mut discard := false
	for i, param in header.split(';') {
		key_, val_ := param.split_once('=') or { param, '' }
		has_value := param.contains_u8(`=`)
		key := strip(key_)
		mut val := strip(val_)
		if key == '' {
			if i == 0 {
				return none
			}
			continue
		}
		if i == 0 {
			c.name = key
			c.value = val
			c.no_value = !has_value
			continue
		}
		mut attr := key.to_lower()
		if attr in seen {
			continue
		}
		match attr {
			'secure' {
				// the value does not matter, but an empty one is false
				c.secure = !has_value || val != ''
			}
			'domain' {
				if !has_value {
					return none
				}
				domain = val.to_lower()
				c.domain_specified = true
			}
			'expires' {
				// Prefer max-age to expires (like Mozilla). An invalid date is ignored: this is a
				// session cookie then.
				if max_age_set {
					continue
				}
				c.expires = http2time(strip_quotes(val)) or { continue }
			}
			'max-age' {
				max_age_set = true
				c.expires = now + (py_int(val) or { return none })
				attr = 'expires'
				if attr in seen {
					continue
				}
			}
			'version' {
				if !has_value {
					return none
				}
				c.version = int(py_int(strip_quotes(val)) or { return none })
			}
			'path' {
				if !has_value {
					return none
				}
				path = val
			}
			'port' {
				if has_value {
					c.port = val.bytes().filter(!is_space(it)).bytestr()
					c.port_specified = true
				} else {
					c.port = r.port
				}
			}
			'discard' {
				discard = !has_value || val != ''
			}
			else {
				continue
			}
		}
		seen << attr
	}

	if path != '' {
		c.path_specified = true
		c.path = escape_path(path)
	} else {
		// Netscape spec parts company from reality here
		slash := r.path.last_index_u8(`/`)
		c.path = r.path[..if c.version == 0 { slash } else { slash + 1 }]
		if c.path == '' {
			c.path = '/'
		}
	}
	if c.version == 1 {
		// RFC 2109 cookies count as Netscape cookies
		c.version = 0
	}
	c.domain_initial_dot = domain.starts_with('.')
	c.domain = if !c.domain_specified {
		r.erhn
	} else if c.domain_initial_dot {
		domain
	} else {
		'.' + domain
	}
	if expires := c.expires {
		c.discard = discard
		if expires <= now {
			// Expiry date in the past, so delete the cookie from the jar.
			j.remove(c.domain, c.path, c.name)
			return none
		}
	}
	return c
}

fn set_ok(c Cookie, r CookieRequest) bool {
	if c.version > 0 {
		return false
	}
	if c.domain_specified {
		if !c.domain[1..].contains_u8(`.`) && c.domain != '.local' {
			return false
		}
		if !r.erhn.ends_with(c.domain) && !r.erhn.starts_with('.')
			&& !('.' + r.erhn).ends_with(c.domain) {
			return false
		}
	}
	if c.port_specified {
		for p in c.port or { '' }.split(',') {
			py_int(p) or { return false }
			if p == r.port {
				return true
			}
		}
		return false
	}
	return true
}

// strip removes what Python takes for white space in latin-1 text.
fn strip(s string) string {
	mut t := s.trim(' \t\n\r\v\f\x1c\x1d\x1e\x1f')
	for {
		u := t.trim_string_left('\u0085').trim_string_left('\u00a0').trim_string_right('\u0085').trim_string_right('\u00a0').trim(' \t\n\r\v\f\x1c\x1d\x1e\x1f')
		if u.len == t.len {
			return u
		}
		t = u
	}
	return t
}

fn strip_quotes(s string) string {
	mut t := s
	if t.starts_with('"') {
		t = t[1..]
	}
	return if t.ends_with('"') { t[..t.len - 1] } else { t }
}

// py_int is int(s) for decimal numbers.
fn py_int(s string) ?i64 {
	t := s.trim_space()
	digits := if t != '' && t[0] in [`+`, `-`] { t[1..] } else { t }
	if digits == '' || digits[0] == `_` || digits.ends_with('_') || digits.contains('__')
		|| !digits.bytes().all(it.is_digit() || it == `_`) {
		return none
	}
	plain := digits.replace('_', '').trim_left('0')
	// a date this far away never comes
	n := if plain.len > 15 { i64(999_999_999_999_999) } else { plain.i64() }
	return if t[0] == `-` { -n } else { n }
}

// --------------------------------------------------------------------
// dates

const months_lower = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov',
	'dec']
const weekdays_lower = ['sun', 'mon', 'tue', 'wed', 'thu', 'fri', 'sat']

struct Scanner {
	s string
mut:
	i int
}

fn (mut p Scanner) spaces() int {
	start := p.i
	for p.i < p.s.len && is_space(p.s[p.i]) {
		p.i++
	}
	return p.i - start
}

fn (mut p Scanner) digits(min int, max int) ?string {
	start := p.i
	for p.i < p.s.len && p.i - start < max && p.s[p.i].is_digit() {
		p.i++
	}
	if p.i - start < min {
		p.i = start
		return none
	}
	return p.s[start..p.i]
}

fn (mut p Scanner) word() string {
	start := p.i
	for p.i < p.s.len && is_word(p.s[p.i]) {
		p.i++
	}
	return p.s[start..p.i]
}

fn is_space(c u8) bool {
	return c == ` ` || (c >= `\t` && c <= `\r`)
}

fn is_word(c u8) bool {
	return c.is_letter() || c.is_digit() || c == `_`
}

fn (mut p Scanner) char(chars string) bool {
	if p.i < p.s.len && chars.contains_u8(p.s[p.i]) {
		p.i++
		return true
	}
	return false
}

// http2time parses the date formats of http.cookiejar into seconds since the epoch.
fn http2time(text string) ?i64 {
	mut p := Scanner{
		s: text.trim_space_left()
	}
	if p.s.len == 29 && p.s[0] in [`S`, `M`, `T`, `W`, `F`] && p.s[3..5] == ', '
		&& p.s.ends_with(' GMT') {
		// the standard format, where the weekday can be any word
		p.i = 5
	} else if p.s.len >= 3 && p.s[..3].to_lower_ascii() in weekdays_lower {
		p.i = 3
		for p.i < p.s.len && p.s[p.i].is_letter() {
			p.i++
		}
		p.char(',')
		p.spaces()
	}
	day := p.digits(1, 2)?
	if p.spaces() == 0 && !p.char('-/') {
		return none
	}
	// \w+ gives characters back if what follows does not match
	month := p.word()
	if month == '' || (p.spaces() == 0 && !p.char('-/')) {
		return none
	}
	year := p.digits(1, 1000)?
	mut hour := '0'
	mut min := '0'
	mut sec := '0'
	after_year := p.i
	if p.spaces() > 0 || p.char(':') {
		if h, m := p.clock() {
			hour, min = h, m
			at := p.i
			if p.char(':') {
				sec = p.digits(2, 2) or {
					p.i = at
					'0'
				}
			}
		} else {
			p.i = after_year
		}
	}
	p.spaces()
	mut zone := 'UTC'
	at := p.i
	if p.i < p.s.len && p.s[p.i].is_letter() {
		for p.i < p.s.len && p.s[p.i].is_letter() {
			p.i++
		}
		zone = p.s[at..p.i].to_upper_ascii()
		if zone in ['AM', 'PM'] {
			return none
		}
	} else if p.i < p.s.len {
		p.char('+-')
		if _ := p.digits(2, 4) {
			zone = p.s[at..p.i]
		} else {
			p.i = at
		}
	}
	p.spaces()
	if p.char('(') {
		if p.word() == '' || !p.char(')') {
			return none
		}
		p.spaces()
	}
	if p.i != p.s.len {
		return none
	}
	return str2time(day.int(), month, year, hour.int(), min.int(), sec.int(), zone)
}

fn (mut p Scanner) clock() ?(string, string) {
	hour := p.digits(1, 2)?
	if !p.char(':') {
		return none
	}
	return hour, p.digits(2, 2)?
}

fn str2time(day int, month string, year string, hour int, min int, sec int, zone string) ?i64 {
	digits := year.trim_left('0')
	if digits.len > 4 {
		return none
	}
	mut yr := digits.int()
	mut mon := months_lower.index(month.to_lower_ascii()) + 1
	if mon == 0 {
		mon = int(py_int(month)?)
		if mon < 1 || mon > 12 {
			return none
		}
	}
	if yr < 1000 {
		// try to figure out what the year is
		cur_yr := time.now().year
		mut m := cur_yr % 100
		tmp := yr
		yr = yr + cur_yr - m
		m -= tmp
		if m > 50 {
			yr += 100
		} else if m < -50 {
			yr -= 100
		}
	}
	if yr < 1970 || day < 1 || day > 31 || hour > 24 || min > 59 || sec > 61 {
		return none
	}
	days := i64(time.days_from_unix_epoch(yr, mon, 1)) + day - 1
	return ((days * 24 + hour) * 60 + min) * 60 + sec - tz_offset(zone)?
}

fn tz_offset(zone string) ?i64 {
	if zone in ['GMT', 'UTC', 'UT', 'Z'] {
		return 0
	}
	negative := zone.starts_with('-')
	digits := zone.trim_left('+-')
	if digits == '' || !digits.bytes().all(it.is_digit()) {
		return none
	}
	// (\d\d?):?(\d\d)?
	hours := if digits.len <= 2 { digits } else { digits[..digits.len - 2] }
	mins := if digits.len <= 2 { '0' } else { digits[digits.len - 2..] }
	offset := 3600 * i64(hours.int()) + 60 * i64(mins.int())
	return if negative { -offset } else { offset }
}
