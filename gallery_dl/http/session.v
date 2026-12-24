// The Session of requests.
module http

import os
import gallery_dl.value

// Options are the keyword arguments of requests' Session.request().
@[params]
pub struct Options {
pub mut:
	// params is a dict, a list of pairs or a text, for the query string.
	params value.Value
	// data is a dict or a list of pairs for a form, or else the body itself as text or bytes.
	data value.Value
	// json is sent when there is no `data`. None is the same as nothing, as in requests; to send a
	// `null` pass it as `data`.
	json    value.Value
	headers HeaderMap = Headers{}
	cookies CookieMap = map[string]string{}
	files   []File
	auth    ?Auth
	// timeout is a number of seconds, a list with one to connect and one to read, or None.
	timeout value.Value
	// true if not given
	allow_redirects ?bool
	proxies         map[string]string
	// stream leaves the body unread.
	stream bool
	// verify is a bool or the path of a file or directory with CA certificates. None takes the setting
	// of the session.
	verify value.Value
}

// Session keeps what the requests to a site have in common.
@[heap]
pub struct Session {
pub mut:
	headers Headers
	cookies &CookieJar
	auth    ?Auth
	// rebuild_auth replaces what happens to the authentication of a redirected request.
	rebuild_auth ?fn (mut req Prepared, response &Response) !
	// proxies has URLs of proxies for 'http', 'https' or 'all', or such a scheme with a host.
	proxies map[string]string
	// trust_env uses the proxies and the CA certificates that environment variables name.
	trust_env      bool = true
	verify         value.Value
	max_redirects  int = 30
	source_address string
	source_port    int
	// tls12 allows TLS 1.2 besides 1.3.
	tls12 bool = true
	// ciphers are names of OpenSSL with colons between them.
	ciphers string
	// adapter has the connections. Sessions can share one.
	adapter &Adapter
	// transport replaces the adapter.
	transport ?Transport
}

pub fn new_session() &Session {
	return &Session{
		headers: new_headers({
			'User-Agent':      'python-requests/2.32.5'
			'Accept-Encoding': 'gzip, deflate' + if has_brotli() { ', br' } else { '' } +
				if has_zstd() { ', zstd' } else { '' }
			'Accept':          '*/*'
			'Connection':      'keep-alive'
		})
		cookies: new_cookie_jar()
		verify:  value.v(true)
		adapter: new_adapter()
	}
}

// request sends a request and follows its redirects.
pub fn (mut s Session) request(method string, url string, o Options) !&Response {
	mut req := &Prepared{
		method: method.to_upper()
	}
	req.prepare_url(url, o.params)!
	req.prepare_headers(s.headers.merged(o.headers.headers()))!
	req.cookies = s.cookies.copy()
	req.cookies.update(o.cookies.jar())
	req.prepare_cookies()
	req.prepare_body(o.data, o.json, o.files)!
	req.prepare_auth(o.auth or { s.auth })!
	req.settings = s.settings(req.url, o)!

	mut r := s.send(req)!
	if o.allow_redirects or { true } {
		r = s.follow(r)!
	}
	if !o.stream {
		r.content()!
	}
	return r
}

// settings is requests' merge_environment_settings().
fn (s &Session) settings(url string, o Options) !Settings {
	mut proxies := s.proxies.clone()
	mut verify := o.verify
	if s.trust_env {
		for name, val in environ_proxies(url, no_proxy_of(o.proxies)) {
			proxies[name] = val
		}
		// Look for requests environment configuration and be compatible with cURL.
		if verify.is_none() || (verify.is_bool() && verify.truthy()) {
			for name in ['CURL_CA_BUNDLE', 'REQUESTS_CA_BUNDLE'] {
				path := os.getenv(name)
				if path != '' {
					verify = value.v(path)
				}
			}
		}
	}
	for name, val in o.proxies {
		proxies[name] = val
	}
	if verify.is_none() {
		verify = s.verify
	}
	return Settings{
		stream:         o.stream
		timeout:        new_timeout(o.timeout)!
		verify:         verify.truthy()
		ca_bundle:      if verify.is_str() { verify.str() } else { '' }
		proxies:        proxies
		source_address: s.source_address
		source_port:    s.source_port
		tls12:          s.tls12
		ciphers:        s.ciphers
	}
}

fn no_proxy_of(proxies map[string]string) ?string {
	return proxies['no_proxy'] or { return none }
}

// send sends one request and keeps the cookies of the response.
fn (mut s Session) send(req &Prepared) !&Response {
	url := req.url.to_lower_ascii()
	if !url.starts_with('https://') && !url.starts_with('http://') {
		return new_error(.invalid_schema, 'No connection adapters were found for ${value.str_repr(req.url)}')
	}
	mut r := if mut transport := s.transport {
		transport.send(req)!
	} else {
		s.adapter.send(req)!
	}
	s.cookies.extract_cookies(req.cookie_request(), r.set_cookie)
	return r
}

// follow is requests' resolve_redirects().
fn (mut s Session) follow(first &Response) !&Response {
	mut r := unsafe { first }
	mut hist := []&Response{}
	mut previous_fragment := urlparse(r.request.url, '')!.fragment
	for r.is_redirect() {
		// It is more likely to get UTF8 header rather than latin1.
		mut url := decode_utf8(encode_latin1(r.headers.get_or('Location', ''))!)
		if url == '' {
			break
		}
		// resp.history must ignore the original request in this loop
		hist << r
		r.history = hist[1..].clone()
		// Consume socket so it can be released
		r.content() or {
			if err !is HttpError || (err as HttpError).kind !in [.chunked_encoding, .content_decoding] {
				return err
			}
			[]u8{}
		}
		if r.history.len >= s.max_redirects {
			return new_error(.too_many_redirects, 'Exceeded ${s.max_redirects} redirects.')
		}

		// Handle redirection without scheme (see: RFC 1808 Section 4)
		if url.starts_with('//') {
			url = urlparse(r.url, '')!.scheme + ':' + url
		}
		// Normalize url case and attach previous fragment if needed (RFC 7231 7.1.2)
		mut parsed := urlparse(url, '')!
		if parsed.fragment == '' {
			parsed = ParsedUrl{
				...parsed
				fragment: previous_fragment
			}
		} else {
			previous_fragment = parsed.fragment
		}
		// Facilitate relative 'location' headers, as allowed by RFC 7231.
		// (e.g. '/path/to/resource' instead of 'http://domain.tld/path/to/resource')
		// Compliant with RFC3986, we percent encode the url.
		url = requote_uri(parsed.str())
		if parsed.netloc == '' {
			url = urljoin(r.url, url)!
		}

		mut req := r.request.copy()
		req.url = url
		req.rebuild_method(r.status)
		// https://github.com/psf/requests/issues/1084
		if r.status !in [307, 308] {
			// https://github.com/psf/requests/issues/3490
			for name in ['Content-Length', 'Content-Type', 'Transfer-Encoding'] {
				req.headers.delete(name)
			}
			req.body = none
		}
		req.headers.delete('Cookie')
		// Extract any cookies sent on the response to the cookiejar in the new request.
		req.cookies.extract_cookies(r.request.cookie_request(), r.set_cookie)
		req.cookies.update(s.cookies)
		req.prepare_cookies()

		req.rebuild_proxies(s.trust_env)!
		if rebuild := s.rebuild_auth {
			rebuild(mut req, r)!
		} else if should_strip_auth(r.request.url, url)! {
			// If we get redirected to a new host, we should strip out any authentication headers.
			req.headers.delete('Authorization')
		}
		r = s.send(req)!
	}
	if hist.len > 0 {
		r.history = hist
	}
	return r
}

// rebuild_method changes the method of a redirected request to match the behavior of browsers.
fn (mut r Prepared) rebuild_method(status int) {
	if (status in [302, 303] && r.method != 'HEAD') || (status == 301 && r.method == 'POST') {
		r.method = 'GET'
	}
}

// rebuild_proxies looks again for the proxies of the environment, for the URL of a redirect.
fn (mut r Prepared) rebuild_proxies(trust_env bool) ! {
	scheme := urlparse(r.url, '')!.scheme
	no_proxy := no_proxy_of(r.settings.proxies)
	mut proxies := r.settings.proxies.clone()
	if trust_env && scheme !in proxies {
		environment := environ_proxies(r.url, no_proxy)
		proxy := environment[scheme] or { environment['all'] }
		if proxy != '' {
			proxies[scheme] = proxy
		}
	}
	r.settings.proxies = proxies.move()

	r.headers.delete('Proxy-Authorization')
	username, password := auth_from_url(r.settings.proxies[scheme])
	// urllib3 handles proxy authorization for us in the standard adapter.
	// Avoid appending this to TLS tunneled requests where it may be leaked.
	if !scheme.starts_with('https') && username != '' && password != '' {
		r.headers.set('Proxy-Authorization', basic_auth(username, password)!)
	}
}

// should_strip_auth decides whether Authorization header should be removed when redirecting.
fn should_strip_auth(old_url string, new_url string) !bool {
	old := urlparse(old_url, '')!
	new := urlparse(new_url, '')!
	if old.hostname() != new.hostname() {
		return true
	}
	old_port, new_port := old.port()!, new.port()!
	// Special case: allow http -> https redirect when using the standard ports. This isn't specified by
	// RFC 7235, but is kept to avoid breaking backwards compatibility with older versions of requests
	// that allowed any redirects on the same host.
	if old.scheme == 'http' && old_port in [0, 80] && new.scheme == 'https' && new_port in [
		0,
		443,
	] {
		return false
	}
	// Handle default port usage corresponding to scheme.
	default_port := match old.scheme {
		'http' { 80 }
		'https' { 443 }
		else { 0 }
	}
	if old.scheme == new.scheme && old_port in [0, default_port] && new_port in [0, default_port] {
		return false
	}
	// Standard case: root URI must match
	return old_port != new_port || old.scheme != new.scheme
}
