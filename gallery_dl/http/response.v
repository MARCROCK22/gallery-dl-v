// The Response of requests.
module http

import gallery_dl.value

const content_chunk_size = 10 * 1024
const redirect_status = [301, 302, 303, 307, 308]

// Response is what a server answered. Its body stays unread with the `stream` option: close() it when
// it is not read to its end.
@[heap]
pub struct Response {
pub mut:
	status  int
	reason  string
	url     string
	headers Headers
	// history has the responses with the redirects that led to this one, the first request first.
	history []&Response
	// cookies are those that this response has set.
	cookies &CookieJar = new_cookie_jar()
	request &Prepared
	// encoding is that of text(). Python's None is an empty string: it is guessed then.
	encoding string
	// chunked is `raw.chunked` in Python.
	chunked bool
mut:
	set_cookie       []string
	pool_name        string
	raw              ByteReader = &MemoryReader{}
	connection       &Body      = unsafe { nil }    // `raw`, if it comes from a connection
	body             ByteReader = &MemoryReader{} // `raw` without its Content-Encoding
	content_encoding string
	buffer           []u8 // the content, when `loaded`
	loaded           bool
	consumed         bool
	null             bool    // made by null_response()
	failure          ?IError // of the body, after the bytes that came before it
}

// MemoryReader is a body that did not come from a connection.
struct MemoryReader {
	data []u8
mut:
	pos int
}

fn (mut r MemoryReader) read(mut buf []u8) !int {
	n := copy(mut buf, r.data[r.pos..])
	r.pos += n
	return n
}

fn (mut r MemoryReader) close() {
	r.pos = r.data.len
}

// new_response makes a response for a Transport. `headers` may have a name more than once.
pub fn new_response(req &Prepared, status int, reason string, headers []Header, body []u8) &Response {
	mut r := response_from_head(req, Head{
		status:  status
		reason:  reason
		headers: headers
	})
	r.set_body(&MemoryReader{
		data: body
	})
	return r
}

// null_response stands for the response to a request that failed, like gallery-dl's NullResponse. It is
// empty, and its JSON is an empty dict.
pub fn null_response(url string, reason string) &Response {
	return &Response{
		status:   900
		reason:   reason
		url:      url
		request:  &Prepared{
			url: url
		}
		encoding: 'utf-8'
		null:     true
	}
}

fn response_from_head(req &Prepared, head Head) &Response {
	mut r := &Response{
		status:  head.status
		reason:  head.reason
		url:     req.url
		request: req
	}
	for h in head.headers {
		if val := r.headers.get(h.name) {
			r.headers.set(r.headers.entries[r.headers.index(h.name)].name, '${val}, ${h.val}')
		} else {
			r.headers.set(h.name, h.val)
		}
		if same_name(h.name, 'Set-Cookie') {
			r.set_cookie << h.val
		}
	}
	r.encoding = encoding_from_headers(r.headers)
	r.cookies.extract_cookies(req.cookie_request(), r.set_cookie)
	return r
}

fn (mut r Response) set_body(raw ByteReader) {
	r.raw = raw
	r.body = raw
	encoding := r.headers.get_or('Content-Encoding', '').to_lower()
	if has_content_decoder(encoding) {
		r.content_encoding = encoding
		r.body = new_decoder(encoding, raw) or { BrokenReader{err} }
	}
}

// BrokenReader is a body whose decoder could not be made.
struct BrokenReader {
	failure IError
}

fn (r BrokenReader) read(mut _ []u8) !int {
	return r.failure
}

fn (r BrokenReader) close() {}

fn encoding_from_headers(headers Headers) string {
	parts := headers.get_or('Content-Type', '').split(';')
	mut charset := ''
	for part in parts[1..] {
		name, val := part.trim_space().split_once('=') or { continue }
		if name.trim('"\' ').to_lower() == 'charset' {
			charset = val.trim('"\' ')
		}
	}
	if charset != '' {
		return charset
	}
	content_type := parts[0].trim_space()
	return if content_type.contains('text') {
		'ISO-8859-1'
	} else if content_type.contains('application/json') {
		// Assume UTF-8 based on RFC 4627: https://www.ietf.org/rfc/rfc4627.txt since the charset was unset
		'utf-8'
	} else {
		''
	}
}

// read_error makes the exception of requests from an error while the body is read.
fn (r &Response) read_error(err IError) IError {
	if err !is NetError {
		return err
	}
	e := err as NetError
	match e.kind {
		.timed_out {
			return new_error(.connection, '${r.pool_name}: Read timed out.')
		}
		.ssl {
			return new_error(.ssl, e.message)
		}
		.protocol {
			return new_error(.chunked_encoding, e.message)
		}
		.decode {
			return new_error(.content_decoding, if e.repr == '' {
				e.message
			} else {
				"('Received response with content-encoding: ${r.content_encoding}, but failed to decode it.', ${e.repr})"
			})
		}
		else {
			return new_error(.chunked_encoding, broken(e.repr).msg())
		}
	}
}

// read reads from the body, without its Content-Encoding. It returns 0 at the end, which is also where
// it is once content() has the body.
pub fn (r &Response) read(mut buf []u8) !int {
	mut self := unsafe { r }
	n := self.body.read(mut buf) or {
		self.raw.close()
		return r.read_error(err)
	}
	if n == 0 && buf.len > 0 {
		self.finish()!
	}
	return n
}

// finish reads what a decoder has left, so that the connection can be used again.
fn (mut r Response) finish() ! {
	if r.content_encoding != '' {
		mut rest := []u8{len: 4096}
		for {
			n := r.raw.read(mut rest) or { return r.read_error(err) }
			if n == 0 {
				break
			}
		}
	}
}

// iter_content calls `f` with pieces of the body. They have `chunk_size` bytes but for the last one,
// or fewer when the server sends smaller chunks.
pub fn (r &Response) iter_content(chunk_size int, f fn (chunk []u8) !) ! {
	if r.consumed {
		if !r.loaded {
			return new_error(.stream_consumed, '')
		}
		for i := 0; i < r.buffer.len; i += chunk_size {
			end := if r.buffer.len - i > chunk_size { i + chunk_size } else { r.buffer.len }
			f(r.buffer[i..end])!
		}
		return
	}
	mut self := unsafe { r }
	for {
		chunk := self.next_chunk(chunk_size)!
		if chunk.len == 0 {
			break
		}
		f(chunk)!
	}
	self.consumed = true
}

// first_content is next(r.iter_content(chunk_size), b''): the first bytes of the body. If it was not
// read yet, iter_content() goes on after them.
pub fn (r &Response) first_content(chunk_size int) ![]u8 {
	if r.consumed {
		if !r.loaded {
			return new_error(.stream_consumed, '')
		}
		return if r.buffer.len > chunk_size { r.buffer[..chunk_size] } else { r.buffer }
	}
	mut self := unsafe { r }
	return self.next_chunk(chunk_size)!
}

// next_chunk reads the next piece of the body, which is empty at its end. An error after some bytes
// is for the next call.
fn (mut r Response) next_chunk(chunk_size int) ![]u8 {
	if err := r.failure {
		return err
	}
	mut chunk := []u8{len: chunk_size}
	mut size := 0
	for size < chunk_size {
		mut rest := unsafe { chunk[size..] }
		n := r.read(mut rest) or {
			if size == 0 {
				return err
			}
			r.failure = err
			break
		}
		size += n
		if n == 0 || r.chunked {
			break
		}
	}
	return chunk[..size]
}

// content returns the complete body.
pub fn (r &Response) content() ![]u8 {
	if !r.loaded {
		if r.consumed {
			return py_error('RuntimeError', 'The content for this response was already consumed')
		}
		mut size := 0
		if length := py_int(r.headers.get_or('Content-Length', '')) {
			if length > 0 && length <= 64 * 1024 * 1024 {
				size = int(length)
			}
		}
		mut data := []u8{cap: size}
		mut buf := []u8{len: content_chunk_size}
		for {
			n := r.read(mut buf)!
			if n == 0 {
				break
			}
			data << buf[..n]
		}
		mut self := unsafe { r }
		self.buffer = data
		self.loaded = true
		self.consumed = true
	}
	return r.buffer
}

// text returns the body as text, in `encoding` or else in the one it seems to have. It is empty if the
// body cannot be read, which can only be with `stream`: content() returns the error.
pub fn (r &Response) text() string {
	data := r.content() or { return '' }
	name := if r.encoding != '' { r.encoding } else { guess_encoding(data) }
	text, _ := decode_text(data, name) or { return decode_utf8(data) }
	return text
}

pub fn (r &Response) json() !value.Value {
	if r.null {
		return value.new_dict()
	}
	data := r.content()!
	if r.encoding == '' && data.len > 3 {
		// No encoding set. JSON RFC 4627 section 3 states we should expect UTF-8, -16 or -32. Detect
		// which one to use; If the detection or decoding fails, fall back to `text`.
		if name := guess_json_utf(data) {
			if text, valid := decode_text(data, name) {
				if valid {
					return parse_json(text)
				}
			}
		}
	}
	return parse_json(r.text())
}

// parse_json parses JSON. Its error is requests' JSONDecodeError, which is also a RequestException.
fn parse_json(text string) !value.Value {
	return value.json_loads(text) or {
		return &HttpError{
			name:    'JSONDecodeError'
			message: err.msg()
		}
	}
}

fn guess_json_utf(data []u8) ?string {
	// JSON always starts with two ASCII characters, so detection is as easy as counting the nulls and
	// from their location and count determine the encoding. Also detect a BOM, if present.
	if has_prefix(data, [u8(0xff), 0xfe, 0, 0]) || has_prefix(data, [u8(0), 0, 0xfe, 0xff]) {
		return 'utf-32'
	}
	if has_prefix(data, [u8(0xef), 0xbb, 0xbf]) {
		return 'utf-8-sig'
	}
	if has_prefix(data, [u8(0xff), 0xfe]) || has_prefix(data, [u8(0xfe), 0xff]) {
		return 'utf-16'
	}
	return match data[..4].map(if it == 0 { u8(`0`) } else { u8(`x`) }).bytestr() {
		'xxxx' { 'utf-8' }
		'0x0x' { 'utf-16-be' }
		'x0x0' { 'utf-16-le' }
		'000x' { 'utf-32-be' }
		'x000' { 'utf-32-le' }
		else { none }
	}
}

// close lets go of the connection. What was not read of the body is lost.
pub fn (r &Response) close() {
	mut self := unsafe { r }
	self.raw.close()
}

// abandon is for a response that is not needed anymore, but not closed in upstream. Python closes
// its connection then, but does not give it back to the pool.
pub fn (r &Response) abandon() {
	if !isnil(r.connection) {
		mut connection := unsafe { r.connection }
		connection.abandon()
	}
}

// str and attr make a value.Object of a response, for the functions in metadata that get one, such as
// `_http_validate`.
pub fn (r &Response) str() string {
	return '<Response [${r.status}]>'
}

pub fn (r &Response) attr(name string) ?value.Value {
	return match name {
		'status_code' { value.v(r.status) }
		'reason' { value.v(r.reason) }
		'url' { value.v(r.url) }
		'headers' { value.object(r.headers) }
		'content' { value.bytes(r.content() or { return none }) }
		'history' { value.list(r.history.map(value.object(it))) }
		'text' { value.v(r.text()) }
		else { none }
	}
}

// ok tells if the status is no error of the client or the server.
pub fn (r &Response) ok() bool {
	return !r.null && (r.status < 400 || r.status >= 600)
}

pub fn (r &Response) is_redirect() bool {
	return r.headers.has('Location') && r.status in redirect_status
}

// links returns the Link header. The keys are the `rel` of the links, or their URL.
pub fn (r &Response) links() map[string]map[string]string {
	mut links := map[string]map[string]string{}
	for link in parse_header_links(r.headers.get_or('Link', '')) {
		rel := link['rel']
		links[if rel == '' { link['url'] } else { rel }] = link.clone()
	}
	return links
}

fn parse_header_links(header string) []map[string]string {
	mut links := []map[string]string{}
	mut rest := header.trim(' \'"')
	for rest != '' {
		// up to the next `, <`
		mut end := rest.len
		mut next := rest.len
		for i := 0; i < rest.len; i++ {
			if rest[i] == `,` {
				tail := rest[i + 1..].trim_left(' ')
				if tail.starts_with('<') {
					end = i
					next = rest.len - tail.len + 1
					break
				}
			}
		}
		part := rest[..end]
		rest = rest[next..]
		url, params := part.split_once(';') or { part, '' }
		mut link := {
			'url': url.trim('<> \'"')
		}
		for param in params.split(';') {
			pair := param.split('=')
			if pair.len != 2 {
				break
			}
			link[pair[0].trim(' \'"')] = pair[1].trim(' \'"')
		}
		links << link
	}
	return links
}
