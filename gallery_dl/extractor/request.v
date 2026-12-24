module extractor

import os
import gallery_dl.dt
import gallery_dl.cache
import gallery_dl.exception
import gallery_dl.http
import gallery_dl.re
import gallery_dl.util
import gallery_dl.value { Value, new_dict, v }
import gallery_dl.xml

// Fatal tells which statuses are an error.
pub enum Fatal {
	yes   // True: 400 and above
	no    // False: none, but a 429 or 500 and above gives a response with the status 900
	none_ // None: none, but 500 and above gives a response with the status 900
	never // `...`: none, and the response is always the one of the site, if there is one
}

// RequestArgs are the keyword arguments of Extractor.request(), those of requests included.
@[params]
pub struct RequestArgs {
pub mut:
	method      string // '' is GET
	session     &http.Session = unsafe { nil } // instead of the extractor's
	fatal       Fatal
	retries     ?i64
	retry_codes ?[]int
	expected    []int  // statuses that are no error
	interval    ?bool  // whether to wait between requests; true if not given
	encoding    string // of the response's text
	// notfound is what a 404 error says could not be found. Upstream's `notfound=True` is
	// `notfound: x.cls.subcategory`.
	notfound        string
	params          Value
	data            Value
	json            ?Value
	headers         http.HeaderMap = http.Headers{}
	cookies         http.CookieMap = map[string]string{}
	files           []http.File
	auth            ?http.Auth
	timeout         ?Value
	allow_redirects ?bool
	stream          bool
	verify          ?Value
	proxies         ?map[string]string
	xmlns           bool = true // of request_xml(): false renames xmlns attributes to `ns`
}

struct Transports {
mut:
	transport ?http.Transport
	adapter   &http.Adapter = unsafe { nil }
}

const transports = &Transports{}

// set_transport makes all sessions use something else than the network, for tests.
pub fn set_transport(t http.Transport) {
	mut s := unsafe { transports }
	s.transport = t
}

fn transport_hook() ?http.Transport {
	return transports.transport
}

fn shared_adapter() &http.Adapter {
	mut s := unsafe { transports }
	if isnil(s.adapter) {
		s.adapter = http.new_adapter()
	}
	return s.adapter
}

// request sends a request, and tries again after errors that can be temporary.
pub fn (mut x Extractor) request(url string, a RequestArgs) !&http.Response {
	x.check()!
	if replacement := x.on_request {
		return replacement(url, a)!
	}
	return x.base_request(url, a)!
}

// base_request is Extractor.request(), for the on_request of a site.
pub fn (mut x Extractor) base_request(url string, a RequestArgs) !&http.Response {
	mut shared := shared_state()
	mut session := if isnil(a.session) { x.session } else { a.session }
	retries := a.retries or { x.retries }
	retry_codes := a.retry_codes or { x.retry_codes }
	interval := a.interval or { true }
	method := if a.method == '' { 'GET' } else { a.method }

	mut options := http.Options{
		params:          a.params
		data:            a.data
		headers:         a.headers
		cookies:         a.cookies
		files:           a.files
		auth:            a.auth
		timeout:         a.timeout or { x.timeout }
		allow_redirects: a.allow_redirects
		stream:          a.stream
		verify:          a.verify or { x.verify }
		proxies:         a.proxies or { x.proxies }
	}
	if json := a.json {
		if !json.is_none() {
			options.data = v(util.json_dumps(json))
			mut headers := a.headers.headers()
			headers.set('Content-Type', 'application/json')
			options.headers = headers
			if a.headers is Value && a.headers.truthy() {
				// upstream changes the dict itself
				a.headers.set('Content-Type', 'application/json')
			}
		}
	}

	mut response := &http.Response(unsafe { nil })
	mut challenge := ''
	mut msg := ''
	mut name := '' // the class of the exception that upstream has in `msg`
	mut tries := i64(1)

	if x.interval_request.set && interval {
		seconds := x.interval_request.get() - (dt.time() - shared.request_timestamp)
		if seconds > 0.0 {
			x.sleep(seconds, 'request')
		}
	}

	for {
		x.check()!
		mut code := 0
		mut final := false
		mut failure := IError(none)
		if res := session.request(method, url, options) {
			response = res
		} else {
			failure = err
			response = unsafe { nil }
		}
		x.check()!
		if interval {
			shared.request_timestamp = dt.time()
		}

		name = ''
		if isnil(response) {
			if mut failure is http.HttpError {
				msg = failure.msg()
				name = failure.name
				if failure.is_connection_error() {
					if failure.cause != '' {
						reason := failure.reason.all_after(':')
						name = ''
						msg = ' ${failure.cause}: ' +
							(if reason != '' { reason } else { failure.reason.all_before(':') }).trim_left(' ')
					}
				} else if !failure.is_timeout() && failure.kind !in [
					.chunked_encoding,
					.content_decoding,
				] {
					final = true
				}
			} else {
				return failure
			}
		} else {
			code = response.status
			if x.write_pages.truthy() {
				x.dump_response(mut response, true)
			}
			if code < 400 || code in a.expected
				|| (code < 500 && ((a.fatal == .no && code != 429) || a.fatal == .none_))
				|| a.fatal == .never {
				if a.encoding != '' {
					response.encoding = a.encoding
				}
				return response
			}
			if a.notfound != '' && code == 404 {
				x.status |= exception.Kind.not_found.code()
				return exception.not_found(a.notfound)
			}

			msg = "'${code} ${response.reason}' for '${response.url}'"

			challenge = util.detect_challenge(mut response)!
			if challenge != '' {
				x.log.warning(challenge)
				x.check()!
			}

			if code == 429 {
				if handler := x.handle_429 {
					if handler(mut response)! {
						continue
					}
				}
			}
			if !(code == 429 && x.interval_429.set) && code !in retry_codes && code < 500 {
				final = true
			}
		}
		if final {
			break
		}

		x.log.debug('${msg} (${tries}/${if retries == max_i64 { 'inf' } else { (retries + 1).str() }})')
		if tries > retries {
			break
		}

		mut seconds := if x.interval_retry.set {
			x.interval_retry.get(int(tries))
		} else {
			f64(tries)
		}
		if x.interval_request.set {
			s := x.interval_request.get()
			if seconds < s {
				seconds = s
			}
		}
		if code == 429 && x.interval_429.set {
			s := x.interval_429.get(int(tries))
			if seconds < s {
				seconds = s
			}
			x.wait(seconds: seconds, reason: '429 Too Many Requests')!
		} else {
			x.sleep(seconds, 'retry')
		}
		tries++
	}

	x.check()!
	if a.fatal != .yes {
		x.log.warning(msg)
		x.check()!
		return http.null_response(url, msg)
	}

	exc := if challenge == '' {
		exception.http_error(if name == '' { msg } else { '${name}: ${msg}' }, response)
	} else {
		exception.challenge(challenge, response)
	}
	x.status |= exc.code()
	return exc
}

// request_location is the URL that a request is redirected to, or ''.
pub fn (mut x Extractor) request_location(url string, a RequestArgs) !string {
	response := x.request(url, RequestArgs{
		...a
		method:          if a.method == '' { 'HEAD' } else { a.method }
		allow_redirects: a.allow_redirects or { false }
		interval:        a.interval or { false }
	})!
	return response.headers.get_or('location', '')
}

// request_json is the JSON data of a response. With `fatal: .no`, it is an empty dict after an error.
// The request has the headers of one that a script sends, unless `headers` is an empty map. They are added
// to `headers` as well if it is a dict in a Value.
pub fn (mut x Extractor) request_json(url string, a RequestArgs) !Value {
	mut headers := a.headers.headers()
	if headers.len() > 0 || a.headers is http.Headers || a.headers == http.HeaderMap(value.none_) {
		for header in [['Referer', x.root + '/'], ['Origin', x.root], ['Sec-Fetch-Dest', 'empty'],
			['Sec-Fetch-Mode', 'cors'], ['Sec-Fetch-Site', 'same-site']] {
			headers.setdefault(header[0], header[1])
			if a.headers is Value && a.headers.is_dict() {
				// upstream changes the dict itself, and some extractors use it again
				a.headers.setdefault(header[0], header[1])
			}
		}
	}
	mut passed := http.HeaderMap(headers)
	if a.headers is Value && a.headers.is_dict() {
		passed = a.headers
	}
	mut response := x.request(url, RequestArgs{ ...a, headers: passed })!
	return util.json_loads(response.text()) or {
		x.invalid_data(mut response, a, err)!
		return new_dict()
	}
}

// request_xml is the root element of the XML document of a response. With `fatal: .no`, it is an
// element without anything in it after an error.
pub fn (mut x Extractor) request_xml(url string, a RequestArgs) !&xml.Element {
	mut response := x.request(url, a)!
	mut document := response.text()
	if !a.xmlns {
		document = document.replace(' xmlns=', ' ns=')
	}
	return xml.fromstring(document) or {
		x.invalid_data(mut response, a, err)!
		return &xml.Element{}
	}
}

fn (mut x Extractor) invalid_data(mut response http.Response, a RequestArgs, err IError) ! {
	if a.fatal == .yes {
		return err
	}
	challenge := util.detect_challenge(mut response)!
	x.log.warning(if challenge != '' {
		challenge
	} else {
		'${exception.name(err)}: ${err.msg()}'
	})
	x.check()!
}

const unsafe_chars = re.re(r'[\\|/<>:"?*&=#]+')

// dump_response writes a response to a .txt file in the current directory, whose name is derived
// from its URL.
fn (mut x Extractor) dump_response(mut response http.Response, history bool) {
	if history {
		for resp in response.history {
			mut r := unsafe { resp }
			x.dump_response(mut r, false)
		}
	}
	mut shared := shared_state()
	shared.dump_index++
	name := '${shared.dump_index:02}_${unsafe_chars.sub('_', response.url)}'
	path := if util.windows {
		value.slice(os.abs_path(name), 0, 255)
	} else {
		value.slice(name, 0, 251)
	}

	option := x.write_pages.str()
	util.write_response(path + '.txt', mut response,
		headers:   option in ['all', 'ALL']
		hide_auth: option != 'ALL'
	) or {
		x.log.warning('Failed to dump HTTP request (${exception.name(err)}: ${err.msg()})')
		return
	}
	x.log.info("Writing '${response.url}' response to '${path}.txt'")
}

// --------------------------------------------------------------------
// cache

// cache is the result of an earlier call with the same key, or that of `func`. The key is the name
// that upstream's function has, with its module, and the argument that tells its calls apart:
// `x.cache('danbooru._login_impl-\${username}', fn [mut x] () !Value { ... }, exp: 3600, mem: false)`.
pub fn (mut x Extractor) cache(key string, func fn () !Value, a cache.MemoArgs) !Value {
	return cache.memo('gallery_dl.extractor.' + key, func, a)!
}

// cache_update replaces a cached value, or deletes it with None.
pub fn (mut x Extractor) cache_update(key string, val Value, a cache.UpdateArgs) {
	cache.update('gallery_dl.extractor.' + key, val, a)
}
