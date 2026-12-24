module http

import encoding.base64
import gallery_dl.value

// Timeout is how long to wait for a connection and for every read, in milliseconds. -1 is forever.
pub struct Timeout {
pub:
	connect i64 = -1
	read    i64 = -1
	// the numbers as Python would print them
	connect_text string = 'None'
	read_text    string = 'None'
}

// new_timeout takes a number of seconds, a list of two of them, or None.
pub fn new_timeout(x value.Value) !Timeout {
	mut connect, mut read := x, x
	if x.is_list() {
		if x.len() != 2 {
			return value_error('Invalid timeout ${x}. Pass a (connect, read) timeout tuple, or a single float to set both timeouts to the same value')
		}
		connect, read = x.idx(0)!, x.idx(1)!
	}
	return Timeout{
		connect:      timeout_ms(connect, 'connect')!
		read:         timeout_ms(read, 'read')!
		connect_text: connect.str()
		read_text:    read.str()
	}
}

fn timeout_ms(x value.Value, name string) !i64 {
	if x.is_none() {
		return -1
	}
	if x.is_bool() {
		return value_error('Timeout cannot be a boolean value. It must be an int, float or None.')
	}
	seconds := x.to_f64() or {
		return value_error('Timeout value ${name} was ${x}, but it must be an int, float or None.')
	}
	if seconds <= 0 {
		return value_error('Attempted to set ${name} timeout to ${x}, but the timeout cannot be set to a value less than or equal to 0.')
	}
	ms := i64(seconds * 1000)
	return if ms == 0 { 1 } else { ms }
}

// Settings are the arguments of an adapter's send() in requests.
pub struct Settings {
pub mut:
	stream         bool
	timeout        Timeout
	verify         bool = true
	ca_bundle      string // a file or a directory instead of the certificates of the system
	proxies        map[string]string
	source_address string
	source_port    int
	tls12          bool = true
	ciphers        string
}

// Prepared is a request as it is sent, requests' PreparedRequest.
@[heap]
pub struct Prepared {
pub mut:
	method   string
	url      string
	headers  Headers
	body     ?[]u8
	settings Settings
mut:
	cookies &CookieJar = new_cookie_jar()
}

// Auth adds the authentication to a request.
pub type Auth = fn (mut req Prepared) !

// new_basic_auth is upstream's HTTPBasicAuth, for names and passwords in UTF-8.
pub fn new_basic_auth(username string, password string) Auth {
	return fn [username, password] (mut req Prepared) ! {
		req.headers.set('Authorization', 'Basic ' + base64.encode_str('${username}:${password}'))
	}
}

// basic_auth is what requests makes of a name and a password in a URL or in ~/.netrc.
fn basic_auth(username string, password string) !string {
	mut credentials := encode_latin1(username)!
	credentials << `:`
	credentials << encode_latin1(password)!
	return 'Basic ' + base64.encode(credentials)
}

// cookie_request is requests' MockRequest.
fn (r &Prepared) cookie_request() CookieRequest {
	return new_cookie_request(r.url, r.headers.get_or('Host', ''))
}

fn (r &Prepared) copy() &Prepared {
	return &Prepared{
		...*r
		headers: r.headers.copy()
		cookies: r.cookies.copy()
	}
}

fn (mut r Prepared) prepare_url(source string, params value.Value) ! {
	url := source.trim_left(' \t\n\r\v\f')
	// Don't do any URL preparation for non-HTTP schemes like `mailto`, `data` etc
	if url.contains_u8(`:`) && !url.to_lower_ascii().starts_with('http') {
		r.url = url
		return
	}
	u := parse_url(url)!
	if u.scheme == '' {
		return new_error(.missing_schema, 'Invalid URL ${value.str_repr(url)}: No scheme supplied. Perhaps you meant https://${url}?')
	}
	if u.host == '' {
		return new_error(.invalid_url, 'Invalid URL ${value.str_repr(url)}: No host supplied')
	}
	if u.host[0] in [`*`, `.`] {
		return new_error(.invalid_url, 'URL has an invalid label.')
	}
	mut netloc := if u.auth == '' { u.host } else { u.auth + '@' + u.host }
	if u.port != '' && u.port != '0' {
		netloc += ':' + u.port
	}
	mut query := u.query
	encoded := encode_params(params)!
	if encoded != '' {
		query = if query == '' { encoded } else { query + '&' + encoded }
	}
	r.url = requote_uri(ParsedUrl{
		scheme:   u.scheme
		netloc:   netloc
		path:     if u.path == '' { '/' } else { u.path }
		query:    query
		fragment: u.fragment
	}.str())
}

fn (mut r Prepared) prepare_headers(headers Headers) ! {
	r.headers = Headers{}
	for h in headers.entries {
		check_header_validity(h)!
		r.headers.set(h.name, h.val)
	}
}

fn (mut r Prepared) prepare_cookies() {
	if r.headers.has('Cookie') {
		return
	}
	if header := r.cookies.header(r.cookie_request()) {
		r.headers.set('Cookie', header)
	}
}

fn (mut r Prepared) prepare_body(data value.Value, json value.Value, files []File) ! {
	mut content_type := ''
	r.body = none
	if files.len > 0 {
		body, form_type := encode_files(files, data)!
		r.body = body
		content_type = form_type
	} else if data.truthy() {
		r.body = encode_params(data)!.bytes()
		if data.kind !in [.text, .bytes] {
			content_type = 'application/x-www-form-urlencoded'
		}
	} else if !json.is_none() {
		r.body = value.json_dumps(json, item_sep: ', ', key_sep: ': ').bytes()
		content_type = 'application/json'
	}
	r.prepare_content_length()
	if content_type != '' && !r.headers.has('Content-Type') {
		r.headers.set('Content-Type', content_type)
	}
}

fn (mut r Prepared) prepare_content_length() {
	if body := r.body {
		if body.len > 0 {
			r.headers.set('Content-Length', body.len.str())
		}
	} else if r.method !in ['GET', 'HEAD'] && !r.headers.has('Content-Length') {
		// Set Content-Length to 0 for methods that can have a body but don't provide one.
		r.headers.set('Content-Length', '0')
	}
}

fn (mut r Prepared) prepare_auth(auth ?Auth) ! {
	if call := auth {
		call(mut r)!
	} else {
		// If no Auth is explicitly provided, extract it from the URL first.
		username, password := auth_from_url(r.url)
		if username == '' && password == '' {
			return
		}
		r.headers.set('Authorization', basic_auth(username, password)!)
	}
	r.prepare_content_length()
}

// path_url is the path and the query string.
fn (r &Prepared) path_url() !string {
	p := urlsplit(r.url, '')!
	path := if p.path == '' { '/' } else { p.path }
	return if p.query == '' { path } else { path + '?' + p.query }
}
