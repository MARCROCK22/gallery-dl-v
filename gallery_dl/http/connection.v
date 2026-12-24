// HTTP/1.1 over a Stream, like Python's http.client.
module http

import gallery_dl.value

const max_line = 65536
const max_headers = 100

// Connection reads and writes the messages of one connection.
@[heap]
struct Connection {
	name string // for error messages: HTTPSConnection(host='...', port=443)
mut:
	stream Stream
	buf    []u8 = []u8{len: 16384}
	pos    int
	end    int
	count  i64 // bytes received since the last request
	reused bool
}

fn (mut c Connection) fill() !bool {
	c.pos = 0
	c.end = 0
	c.end = c.stream.read(mut c.buf)!
	c.count += c.end
	return c.end > 0
}

// read returns what is buffered or else what arrives next, and 0 when the connection was closed.
fn (mut c Connection) read(mut buf []u8) !int {
	if c.pos == c.end {
		if buf.len >= c.buf.len {
			n := c.stream.read(mut buf)!
			c.count += n
			return n
		}
		if !c.fill()! {
			return 0
		}
	}
	n := if c.end - c.pos < buf.len { c.end - c.pos } else { buf.len }
	copy(mut buf, c.buf[c.pos..c.pos + n])
	c.pos += n
	return n
}

// read_line returns the next line with its end. It is empty when the connection was closed.
fn (mut c Connection) read_line(what string) ![]u8 {
	mut line := []u8{}
	for {
		if c.pos == c.end && !c.fill()! {
			return line
		}
		rest := unsafe { c.buf[c.pos..c.end] }
		i := rest.index(`\n`)
		if i >= 0 {
			line << rest[..i + 1]
			c.pos += i + 1
		} else {
			line << rest
			c.pos = c.end
		}
		if line.len > max_line {
			return http_exception('LineTooLong', 'got more than ${max_line} bytes when reading ${what}')
		}
		if i >= 0 {
			return line
		}
	}
	return line
}

fn (mut c Connection) send(data []u8) ! {
	if the_hooks.debuglevel > 0 {
		println('send: ${value.bytes(data).repr()}')
	}
	c.count = 0
	c.stream.write(data)!
}

// read_status returns the HTTP version, the status and the reason.
fn (mut c Connection) read_status() !(string, int, string) {
	line := decode_latin1(c.read_line('status line')!)
	if the_hooks.debuglevel > 0 {
		println('reply: ${value.str_repr(line)}')
	}
	if line == '' {
		return http_exception('RemoteDisconnected', 'Remote end closed connection without response')
	}
	version, rest := next_word(line)
	number, reason := next_word(rest)
	status := int(py_int(number) or { return http_exception('BadStatusLine', line) })
	if !version.starts_with('HTTP/') || status < 100 || status > 999 {
		return http_exception('BadStatusLine', line)
	}
	return version, status, reason.trim_space()
}

// next_word splits like Python's s.split(None, 1).
fn next_word(s string) (string, string) {
	t := s.trim_left(' \t\n\r\v\f')
	mut end := 0
	for end < t.len && !is_space(t[end]) {
		end++
	}
	return t[..end], t[end..]
}

// read_headers returns all headers, those with the same name separately.
fn (mut c Connection) read_headers() ![]Header {
	mut lines := []string{}
	for {
		line := decode_latin1(c.read_line('header line')!)
		if lines.len >= max_headers {
			return http_exception('HTTPException', 'got more than ${max_headers} headers')
		}
		if line in ['', '\n', '\r\n'] {
			break
		}
		lines << line
	}
	return parse_headers(lines)
}

// parse_headers stops at the first line that is none, like the parser of Python's email package.
fn parse_headers(lines []string) []Header {
	mut headers := []Header{}
	for i, line in lines {
		if i > 0 && line[0] in [` `, `\t`] {
			// the last header goes on
			last := headers.pop()
			headers << Header{
				...last
				val: last.val + line
			}
			continue
		}
		colon := line.index_u8(`:`)
		if colon < 0 || line[..colon].bytes().any(it <= ` ` || it > `~`) {
			break
		}
		if colon > 0 {
			headers << Header{
				name: line[..colon]
				val:  line[colon + 1..].trim_left(' \t')
			}
		}
	}
	return headers.map(Header{
		...it
		val: it.val.trim_right('\r\n')
	})
}

// Head is a response without its body.
struct Head {
	version string
	status  int
	reason  string
	headers []Header
}

fn (mut c Connection) read_head() !Head {
	for {
		version, status, reason := c.read_status()!
		headers := c.read_headers()!
		// skip the header from the 100 response
		if status == 100 {
			continue
		}
		if !version.starts_with('HTTP/1.') && version != 'HTTP/0.9' {
			return http_exception('UnknownProtocol', version)
		}
		if the_hooks.debuglevel > 0 {
			for h in headers {
				println('header: ${h.name}: ${h.val}')
			}
		}
		return Head{
			version: version
			status:  status
			reason:  reason
			headers: headers
		}
	}
	return error('unreachable')
}

// will_close tells if the server closes the connection after this response.
fn (h &Head) will_close(headers Headers) bool {
	connection := headers.get_or('Connection', '').to_lower()
	if h.version != 'HTTP/1.0' && h.version != 'HTTP/0.9' {
		return connection.contains('close')
	}
	return headers.get_or('Keep-Alive', '') == '' && !connection.contains('keep-alive')
		&& !headers.get_or('Proxy-Connection', '').to_lower().contains('keep-alive')
}

// --------------------------------------------------------------------

// Body reads the body of a response from its connection, before it is decoded. At the end the
// connection goes back to its pool.
@[heap]
struct Body {
mut:
	conn       &Connection
	pool       &Pool
	chunked    bool
	left       i64 // bytes of the body or of the chunk, -1 if it ends with the connection
	count      i64 // bytes read, if the body is not chunked
	will_close bool
	in_chunk   bool
	done       bool
	failure    ?IError // to return after the bytes that came before it
}

fn new_body(conn &Connection, pool &Pool, head &Head, headers Headers, method string) &Body {
	mut b := &Body{
		conn:       conn
		pool:       pool
		chunked:    headers.get_or('Transfer-Encoding', '').to_lower().split(',').any(it.trim_space() == 'chunked')
		left:       -1
		will_close: head.will_close(headers)
	}
	if !b.chunked {
		lengths := headers.get_or('Content-Length', '').split(',')
		if length := py_int(lengths[0]) {
			if length >= 0 && lengths.all(py_int(it) or { -1 } == length) {
				b.left = length
			}
		}
	}
	if head.status in [204, 304] || (head.status >= 100 && head.status < 200) || method == 'HEAD' {
		b.chunked = false
		b.left = 0
	}
	if !b.chunked && b.left < 0 {
		b.will_close = true
	}
	return b
}

fn (mut b Body) finish() {
	if !b.done {
		b.done = true
		if b.will_close {
			b.conn.stream.close()
		}
		// a closed one, too: it is connected again
		b.pool.put(b.conn)
	}
}

// close drops the connection, unless the body was read to its end.
fn (mut b Body) close() {
	b.will_close = true
	b.finish()
}

// abandon is close() without the pool: what happens to a response that Python forgets.
fn (mut b Body) abandon() {
	if !b.done {
		b.done = true
		b.conn.stream.close()
	}
}

// broken is urllib3's ProtocolError for a body that ends too early.
fn broken(repr string) IError {
	return net_error(.protocol, '(${value.str_repr('Connection broken: ' + repr)}, ${repr})', '')
}

fn (mut b Body) read(mut buf []u8) !int {
	if err := b.failure {
		return err
	}
	if b.done || buf.len == 0 {
		return 0
	}
	if b.left == 0 && !b.chunked {
		b.finish()
		return 0
	}
	n, failure := b.read_some(mut buf)
	if err := failure {
		b.close()
		if n == 0 {
			return err
		}
		b.failure = err
	}
	return n
}

// read_some returns what there is, or all of a chunk that `buf` has room for.
fn (mut b Body) read_some(mut buf []u8) (int, ?IError) {
	if b.chunked && !b.in_chunk {
		b.next_chunk() or { return 0, err }
		if b.done {
			return 0, none
		}
	}
	size := if b.left >= 0 && b.left < buf.len { int(b.left) } else { buf.len }
	mut got := 0
	for got < size {
		mut part := unsafe { buf[got..size] }
		n := b.conn.read(mut part) or { return got, err }
		if n == 0 {
			if b.chunked {
				return got, broken('IncompleteRead(${got} bytes read, ${size - got} more expected)')
			}
			if b.left > 0 {
				return 0, broken('IncompleteRead(${b.count} bytes read, ${b.left} more expected)')
			}
			b.finish()
			return 0, none
		}
		got += n
		if !b.chunked {
			b.count += n
			break
		}
	}
	if b.left > 0 {
		b.left -= got
		if b.left == 0 {
			if b.chunked {
				// Toss the CRLF at the end of the chunk.
				b.in_chunk = false
				b.conn.read_line('chunk') or { return got, err }
			} else {
				b.finish()
			}
		}
	}
	return got, none
}

fn (mut b Body) next_chunk() ! {
	line := b.conn.read_line('chunk size')!
	end := line.index(`;`)
	size := if end < 0 { line } else { line[..end] }
	b.left = chunk_size(size.bytestr()) or {
		if size.len == 0 {
			// Truncated at start of next chunk
			return net_error(.protocol, 'Response ended prematurely', '')
		}
		return broken('InvalidChunkLength(got length ${value.bytes(size).repr()}, 0 bytes read)')
	}
	b.in_chunk = true
	if b.left == 0 {
		// Chunk content ends with \r\n: discard it.
		for {
			trailer := b.conn.read_line('trailer line')!
			if trailer.len == 0 {
				b.will_close = true
				break
			}
			if trailer.bytestr() == '\r\n' {
				break
			}
		}
		b.finish()
	}
}

// chunk_size is Python's int(s, 16).
fn chunk_size(s string) ?i64 {
	digits := s.trim_space().to_lower_ascii().trim_string_left('0x')
	if digits.len == 0 || digits.len > 15 || digits.bytes().any(hex_value(it) < 0) {
		return none
	}
	mut n := i64(0)
	for c in digits {
		n = n * 16 + hex_value(c)
	}
	return n
}
