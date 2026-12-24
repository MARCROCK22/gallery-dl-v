module http

import compress.gzip
import encoding.base64
import net
import net.mbedtls
import os
import sync
import time
import gallery_dl.value

// --------------------------------------------------------------------
// the server

interface Wire {
mut:
	read(mut buf []u8) !int
	write(data []u8) !int
	close() !
}

struct Seen {
	connection int
	line       string // the request line
	headers    []string
	body       string
}

fn (s Seen) header(name string) string {
	for line in s.headers {
		if line.to_lower().starts_with(name.to_lower() + ':') {
			return line.all_after(':').trim_space()
		}
	}
	return ''
}

@[heap]
struct Server {
	port int
mut:
	mutex       &sync.Mutex = sync.new_mutex()
	connections int
	seen        []Seen
}

fn (mut s Server) url(path string) string {
	return 'http://127.0.0.1:${s.port}${path}'
}

// take returns the requests since the last call.
fn (mut s Server) take() []Seen {
	s.mutex.lock()
	defer {
		s.mutex.unlock()
	}
	seen := s.seen.clone()
	s.seen = []
	return seen
}

fn (mut s Server) next_connection() int {
	s.mutex.lock()
	defer {
		s.mutex.unlock()
	}
	s.connections++
	return s.connections
}

fn listen() !(&net.TcpListener, int) {
	mut listener := net.listen_tcp(.ip, '127.0.0.1:0')!
	return listener, int(listener.addr()!.port()!)
}

fn start_server() !&Server {
	mut listener, port := listen()!
	mut s := &Server{
		port: port
	}
	spawn fn (mut s Server, mut listener net.TcpListener) {
		for {
			mut conn := listener.accept() or { return }
			spawn s.serve(mut conn, s.next_connection())
		}
	}(mut s, mut listener)
	return s
}

// start_tls_server uses a certificate for 127.0.0.1 and localhost.
fn start_tls_server(certificate string, key string) !&Server {
	mut free, port := listen()!
	free.close()!
	mut listener := mbedtls.new_ssl_listener('127.0.0.1:${port}', cert: certificate, cert_key: key)!
	mut s := &Server{
		port: port
	}
	spawn fn (mut s Server, mut listener mbedtls.SSLListener) {
		for {
			mut conn := listener.accept() or { continue }
			spawn s.serve(mut conn, s.next_connection())
		}
	}(mut s, mut listener)
	return s
}

fn read_until(mut w Wire, mut data []u8, end string) !string {
	mut buf := []u8{len: 4096}
	for {
		if i := data.bytestr().index(end) {
			head := data[..i].bytestr()
			data = data[i + end.len..].clone()
			return head
		}
		n := w.read(mut buf)!
		if n == 0 {
			return error('closed')
		}
		data << buf[..n]
		if data[0] == 0x16 {
			// the start of a TLS handshake
			w.write('HTTP/1.1 400 Bad Request\r\n\r\n'.bytes())!
			return error('no HTTP')
		}
	}
	return error('unreachable')
}

fn (mut s Server) serve(mut w Wire, connection int) {
	mut data := []u8{}
	for {
		head := read_until(mut w, mut data, '\r\n\r\n') or { break }
		lines := head.split('\r\n')
		mut seen := Seen{
			connection: connection
			line:       lines[0]
			headers:    lines[1..]
		}
		length := seen.header('Content-Length').int()
		mut buf := []u8{len: 4096}
		for data.len < length {
			n := w.read(mut buf) or { 0 }
			if n == 0 {
				break
			}
			data << buf[..n]
		}
		seen = Seen{
			...seen
			body: data[..length].bytestr()
		}
		data = data[length..].clone()
		s.mutex.lock()
		s.seen << seen
		s.mutex.unlock()

		if seen.line.starts_with('CONNECT ') {
			if seen.header('Proxy-Authorization') == 'Basic ' + base64.encode('bad:pass'.bytes()) {
				w.write('HTTP/1.1 407 Proxy Authentication Required\r\n\r\n'.bytes()) or {}
				break
			}
			mut target := net.dial_tcp(seen.line.split(' ')[1]) or { break }
			w.write('HTTP/1.1 200 Connection established\r\nX-Proxy: y\r\n\r\n'.bytes()) or { break }
			pipe(mut w, mut target)
			return
		}
		if !respond(mut w, seen, connection) {
			break
		}
	}
	w.close() or {}
}

fn pipe(mut a Wire, mut b Wire) {
	t := spawn forward(mut a, mut b)
	forward(mut b, mut a)
	t.wait()
	a.close() or {}
	b.close() or {}
}

fn forward(mut from Wire, mut to Wire) {
	mut buf := []u8{len: 4096}
	for {
		n := from.read(mut buf) or { 0 }
		if n == 0 {
			break
		}
		to.write(buf[..n]) or { break }
	}
	// Only pipe() closes it, when both directions are done: closed twice, the number of the socket can
	// be that of a connection of another thread by then.
	if mut to is net.TcpConn {
		net.shutdown(to.sock.handle)
	}
}

fn reply(status string, headers []string, body []u8) []u8 {
	mut lines := ['HTTP/1.1 ${status}']
	lines << headers
	lines << 'Content-Length: ${body.len}'
	mut out := (lines.join('\r\n') + '\r\n\r\n').bytes()
	out << body
	return out
}

const slow = 1500 * time.millisecond

// respond returns false to close the connection.
fn respond(mut w Wire, r Seen, connection int) bool {
	method := r.line.split(' ')[0]
	target := r.line.split(' ')[1]
	path := target.all_after('http://example.test').all_before('?')
	// up to the first space the raw response, then what comes after a pause
	mut raw := []u8{}
	mut keep := true
	match path {
		'/redirect' {
			// ?STATUS&LOCATION
			status, location := target.all_after('?').split_once('&') or { '302', '' }
			raw = reply('${status} Moved', ['Location: ${unquote(location)}',
				'Set-Cookie: hop=${status}; Path=/'],
				'moved'.bytes())
		}
		'/loop' {
			raw = reply('302 Found', ['Location: /loop'], [])
		}
		'/latin' {
			raw = reply('200 OK', ['Content-Type: text/html'], [u8(0xe9)])
		}
		'/sjis' {
			raw = reply('200 OK', ['Content-Type: text/html; charset="Shift_JIS"'], [
				u8(0x93),
				0xfa,
			])
		}
		'/bytes' {
			raw = reply('200 OK', ['Content-Type: application/octet-stream'], 'ü'.bytes())
		}
		'/json' {
			raw = reply('200 OK', ['Content-Type: application/json'], '{"a": ["ü", 1]}'.bytes())
		}
		'/headers' {
			raw = 'HTTP/1.1 200 All Good\r\nx-one: 1\r\nX-One:2\r\nX-Folded: a\r\n b\r\nSet-Cookie: a=1; Path=/\r\nSet-Cookie: b=2; Expires=Fri, 01 Jan 2100 00:00:00 GMT\r\nLink: </2>; rel="next"\r\nContent-Length: 0\r\n\r\n'.bytes()
		}
		'/100' {
			raw = 'HTTP/1.1 100 Continue\r\n\r\n'.bytes()
			raw << reply('200 OK', [], 'after'.bytes())
		}
		'/chunked' {
			raw = 'HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n5;x=y\r\nhello\r\n1\r\n \r\nA\r\n0123456789\r\n0\r\nTrailer: x\r\n\r\n'.bytes()
		}
		'/chunked-gzip' {
			data := gzip.compress('chunked and compressed'.bytes()) or { []u8{} }
			raw = 'HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\nContent-Encoding: gzip\r\n\r\n'.bytes()
			for b in data {
				raw << [u8(`1`), `\r`, `\n`, b, `\r`, `\n`]
			}
			raw << '0\r\n\r\n'.bytes()
		}
		'/chunked-bad' {
			raw = 'HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n2\r\nab\r\nzz\r\n'.bytes()
		}
		'/chunked-short' {
			raw = 'HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\nA\r\n0123'.bytes()
			keep = false
		}
		'/chunked-end' {
			raw = 'HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n4\r\n0123\r\n'.bytes()
			keep = false
		}
		'/short' {
			raw = 'HTTP/1.1 200 OK\r\nContent-Length: 100\r\n\r\n0123456789'.bytes()
			keep = false
		}
		'/until-close' {
			raw = 'HTTP/1.1 200 OK\r\n\r\nto the end'.bytes()
			keep = false
		}
		'/http10' {
			raw = 'HTTP/1.0 200 OK\r\nContent-Length: 3\r\n\r\nold'.bytes()
			keep = false
		}
		'/gzip' {
			raw = reply('200 OK', ['Content-Encoding: gzip', 'Content-Type: text/plain; charset=utf-8'],
				gzip.compress('compressed'.bytes()) or { []u8{} })
		}
		'/br' {
			raw = reply('200 OK', ['Content-Encoding: br'], base64.decode('G24AIIxUtb9+4TF7Ez5OOXApzEIqacc7D+m5KlHsWmWqJZDh7yALVoPj9PhvVCE2'))
		}
		'/zstd' {
			raw = reply('200 OK', ['Content-Encoding: zstd'], base64.decode('KLUv/QRozQMA4oUVG2BPcx/TeHiwxjBmLwIIwoM2kVImsQNPgiDgAerp6Ht9Hu9cJbSaxzuoElrN451KaDWPZwCiGWy5DBheTGJmTZojj0ajcKUd7KA0huBFIdFAvJjAgRMnpBFQd//v4DWrASUIIQRJj1RWJZRUgeiWHAAC64Mpq8G7fU4='))
		}
		'/gzip-bad' {
			raw = reply('200 OK', ['Content-Encoding: GZIP'], 'not compressed'.bytes())
		}
		'/large' {
			raw = reply('200 OK', [], []u8{len: 1000000, init: u8(index % 251)})
		}
		'/range' {
			first := r.header('Range').all_after('bytes=').int()
			raw = reply('206 Partial Content', ['Content-Range: bytes ${first}-9/10'], '0123456789'[first..].bytes())
		}
		'/slow' {
			time.sleep(slow)
			raw = reply('200 OK', [], 'late'.bytes())
		}
		'/slow-body' {
			w.write('HTTP/1.1 200 OK\r\nContent-Length: 20\r\n\r\n0123456789'.bytes()) or {}
			time.sleep(slow)
			raw = '0123456789'.bytes()
		}
		'/drop' {
			// closes the connection without telling
			raw = reply('200 OK', [], 'bye'.bytes())
			keep = false
		}
		'/drop-second' {
			if connection % 2 == 0 {
				return false
			}
			raw = reply('200 OK', [], 'first'.bytes())
		}
		'/close' {
			raw = reply('200 OK', ['Connection: close'], 'bye'.bytes())
			keep = false
		}
		'/nothing' {
			return false
		}
		'/garbage' {
			raw = 'garbage\r\n'.bytes()
			keep = false
		}
		'/204' {
			raw = 'HTTP/1.1 204 No Content\r\n\r\n'.bytes()
		}
		'/404' {
			raw = reply('404 Not Found', ['Content-Type: text/plain'], 'missing'.bytes())
		}
		else {
			mut body := (r.line + '\n' + r.headers.join('\n')).bytes()
			if r.body != '' {
				body << '\n\n${r.body}'.bytes()
			}
			raw = reply('200 OK', ['Content-Type: text/plain'], body)
		}
	}
	if method == 'HEAD' {
		raw = raw.bytestr().all_before('\r\n\r\n').bytes()
		raw << '\r\n\r\n'.bytes()
	}
	w.write(raw) or { return false }
	return keep
}

// start_socks_server is a SOCKS proxy. It returns what a client asked for through the channel.
fn start_socks_server() !(int, chan string) {
	mut listener, port := listen()!
	asked := chan string{cap: 10}
	spawn fn (mut listener net.TcpListener, asked chan string) {
		for {
			mut conn := listener.accept() or { return }
			spawn serve_socks(mut conn, asked)
		}
	}(mut listener, asked)
	return port, asked
}

fn take_bytes(mut conn net.TcpConn, n int) []u8 {
	mut data := []u8{}
	for data.len < n {
		mut buf := []u8{len: n - data.len}
		count := conn.read(mut buf) or { 0 }
		if count == 0 {
			return []u8{len: n}
		}
		data << buf[..count]
	}
	return data
}

fn serve_socks(mut conn net.TcpConn, asked chan string) {
	mut log := ''
	mut host := ''
	mut port := 0
	version := take_bytes(mut conn, 1)[0]
	if version == 5 {
		methods := take_bytes(mut conn, int(take_bytes(mut conn, 1)[0]))
		if 2 in methods {
			conn.write([u8(5), 2]) or {}
			take_bytes(mut conn, 1)
			user := take_bytes(mut conn, int(take_bytes(mut conn, 1)[0])).bytestr()
			password := take_bytes(mut conn, int(take_bytes(mut conn, 1)[0])).bytestr()
			log += '${user}:${password}@'
			conn.write([u8(1), if password == 'wrong' { u8(1) } else { u8(0) }]) or {}
		} else {
			conn.write([u8(5), 0]) or {}
		}
		kind := take_bytes(mut conn, 4)[3]
		if kind == 3 {
			host = take_bytes(mut conn, int(take_bytes(mut conn, 1)[0])).bytestr()
			log += 'name '
		} else {
			host = take_bytes(mut conn, 4).map(it.str()).join('.')
			log += 'address '
		}
		number := take_bytes(mut conn, 2)
		port = int(number[0]) << 8 | int(number[1])
	} else {
		request := take_bytes(mut conn, 7)
		port = int(request[1]) << 8 | int(request[2])
		host = request[3..].map(it.str()).join('.')
		log += 'v4 '
		for take_bytes(mut conn, 1)[0] != 0 {
		}
	}
	asked <- log + host
	mut target := net.dial_tcp('${if host == 'server.test' { '127.0.0.1' } else { host }}:${port}') or {
		conn.write(if version == 5 {
			[u8(5), 5, 0, 1, 0, 0, 0, 0, 0, 0]
		} else {
			[u8(0), 0x5b, 0, 0, 0, 0, 0, 0]
		}) or {}
		conn.close() or {}
		return
	}
	conn.write(if version == 5 {
		[u8(5), 0, 0, 1, 0, 0, 0, 0, 0, 0]
	} else {
		[u8(0), 0x5a, 0, 0, 0, 0, 0, 0]
	}) or {}
	pipe(mut conn, mut target)
}

// --------------------------------------------------------------------

fn testsuite_begin() {
	for name in os.environ().keys() {
		if name.to_lower().ends_with('_proxy') || name.ends_with('_CA_BUNDLE') {
			os.unsetenv(name)
		}
	}
}

// failed returns the class and the message of a failed request.
fn failed(mut s Session, url string, o Options) string {
	s.request('GET', url, o) or {
		return if err is HttpError { '${err.name}: ${err.msg()}' } else { 'error: ${err.msg()}' }
	}
	return ''
}

fn get(mut s Session, url string) !&Response {
	return s.request('GET', url)!
}

fn test_request() ! {
	mut server := start_server()!
	mut s := new_session()
	s.headers = new_headers({
		'User-Agent':      'test'
		'accept-ENCODING': 'gzip'
		'X-Session':       'yes'
	})
	mut r := s.request('get', server.url('/a b?x=1'),
		params:  value.json_loads('{"y": [2, 3]}')!
		headers: value.json_loads('{"x-session": null, "X-Own": "ä", "user-agent": "other"}')!
		cookies: {
			'c': 'd'
		}
	)!
	assert r.status == 200
	assert r.reason == 'OK'
	assert r.ok()
	assert r.url == server.url('/a%20b?x=1&y=2&y=3')
	assert r.request.method == 'GET'
	assert r.history.len == 0
	assert r.encoding == 'ISO-8859-1'
	// the order and the spelling of the names stay as they are
	assert r.text() == 'GET /a%20b?x=1&y=2&y=3 HTTP/1.1\nHost: 127.0.0.1:${server.port}\nuser-agent: other\naccept-ENCODING: gzip\nX-Own: ä\nCookie: c=d'

	r = s.request('POST', server.url('/p'), data: value.json_loads('{"k": "v w"}')!)!
	assert r.text().contains('\nContent-Length: 5\nContent-Type: application/x-www-form-urlencoded\n\nk=v+w')
	r = s.request('PUT', server.url('/p'), json: value.json_loads('[1, "ü"]')!)!
	assert r.text().starts_with('PUT /p HTTP/1.1\n')
	assert r.text().ends_with('\nContent-Length: 13\nContent-Type: application/json\n\n[1, "\\u00fc"]')
	for method in ['DELETE', 'PATCH', 'OPTIONS'] {
		r = s.request(method, server.url('/p'))!
		assert r.text().ends_with('\nContent-Length: 0')
	}

	r = s.request('GET', server.url('/p'), auth: new_basic_auth('user', 'pass'))!
	assert r.text().ends_with('\nAuthorization: Basic dXNlcjpwYXNz')
	s.auth = new_basic_auth('a', 'b')
	assert get(mut s, server.url('/p'))!.text().ends_with('\nAuthorization: Basic YTpi')
	s.auth = none
	r = get(mut s, 'http://u:p@127.0.0.1:${server.port}/')!
	assert r.text().ends_with('\nAuthorization: Basic dTpw')
	r = s.request('GET', server.url('/range'),
		headers: {
			'Range': 'bytes=4-'
		}
	)!
	assert r.status == 206
	assert r.text() == '456789'
	assert r.headers.get_or('content-range', '') == 'bytes 4-9/10'
	r = get(mut s, server.url('/404'))!
	assert !r.ok()
	assert r.reason == 'Not Found'
	// all on one connection
	assert server.connections == 1
}

fn test_response() ! {
	mut server := start_server()!
	mut s := new_session()
	mut r := get(mut s, server.url('/headers'))!
	assert r.reason == 'All Good'
	assert r.headers.keys() == ['x-one', 'X-Folded', 'Set-Cookie', 'Link', 'Content-Length']
	assert r.headers.get_or('X-ONE', '') == '1, 2'
	assert r.headers.get_or('Set-Cookie', '') == 'a=1; Path=/, b=2; Expires=Fri, 01 Jan 2100 00:00:00 GMT'
	assert r.cookies.all().map(it.name) == ['a', 'b']
	assert s.cookies.len() == 2
	assert r.links()['next']['url'] == '/2'
	assert get(mut s, server.url('/'))!.text().ends_with('\nCookie: a=1; b=2')

	assert get(mut s, server.url('/latin'))!.text() == 'é'
	assert get(mut s, server.url('/sjis'))!.text() == '日'
	r = get(mut s, server.url('/bytes'))!
	assert r.encoding == ''
	assert r.text() == 'ü'
	r.encoding = 'latin-1'
	assert r.text() == 'Ã¼'
	r = get(mut s, server.url('/json'))!
	assert r.json()!.repr() == "{'a': ['ü', 1]}"
	r = get(mut s, server.url('/404'))!
	r.json() or {
		assert (err as HttpError).name == 'JSONDecodeError'
		assert get(mut s, server.url('/100'))!.text() == 'after'
		return
	}
	assert false
}

fn test_bodies() ! {
	mut server := start_server()!
	mut s := new_session()
	assert get(mut s, server.url('/chunked'))!.text() == 'hello 0123456789'
	assert get(mut s, server.url('/chunked-gzip'))!.text() == 'chunked and compressed'
	assert get(mut s, server.url('/gzip'))!.text() == 'compressed'
	assert get(mut s, server.url('/br'))!.text().contains('The government of the United States')
	assert get(mut s, server.url('/zstd'))!.text().starts_with('0: The quick brown fox')
	assert get(mut s, server.url('/large'))!.content()!.len == 1000000
	assert get(mut s, server.url('/204'))!.text() == ''
	r := s.request('HEAD', server.url('/large'))!
	assert r.headers.get_or('Content-Length', '') == '1000000'
	assert r.text() == ''
	assert server.connections == 1
	assert get(mut s, server.url('/until-close'))!.text() == 'to the end'
	assert get(mut s, server.url('/http10'))!.text() == 'old'
	assert get(mut s, server.url('/close'))!.text() == 'bye'
	assert get(mut s, server.url('/'))!.status == 200
	assert server.connections == 4
}

fn test_broken_bodies() ! {
	mut server := start_server()!
	mut s := new_session()
	assert failed(mut s, server.url('/short'), Options{}) == "ChunkedEncodingError: ('Connection broken: IncompleteRead(10 bytes read, 90 more expected)', IncompleteRead(10 bytes read, 90 more expected))"
	assert failed(mut s, server.url('/chunked-short'), Options{}) == "ChunkedEncodingError: ('Connection broken: IncompleteRead(4 bytes read, 6 more expected)', IncompleteRead(4 bytes read, 6 more expected))"
	assert failed(mut s, server.url('/chunked-end'), Options{}) == 'ChunkedEncodingError: Response ended prematurely'
	assert failed(mut s, server.url('/chunked-bad'), Options{}) == 'ChunkedEncodingError: ("Connection broken: InvalidChunkLength(got length b\'zz\\\\r\\\\n\', 0 bytes read)", InvalidChunkLength(got length b\'zz\\r\\n\', 0 bytes read))'
	assert failed(mut s, server.url('/gzip-bad'), Options{}) == "ContentDecodingError: ('Received response with content-encoding: gzip, but failed to decode it.', error('Error -3 while decompressing data: incorrect header check'))"
	assert failed(mut s, server.url('/nothing'), Options{}) == "ConnectionError: ('Connection aborted.', RemoteDisconnected('Remote end closed connection without response'))"
	assert failed(mut s, server.url('/garbage'), Options{}) == "ConnectionError: ('Connection aborted.', BadStatusLine('garbage\\r\\n'))"
}

fn test_stream() ! {
	mut server := start_server()!
	mut s := new_session()
	mut r := s.request('GET', server.url('/large'), stream: true)!
	mut buf := []u8{len: 16}
	assert r.read(mut buf)! > 0
	assert buf[..3] == [u8(0), 1, 2]
	mut sizes := []int{}
	mut sizes_ref := &sizes
	r.iter_content(400000, fn [mut sizes_ref] (chunk []u8) ! {
		sizes_ref << chunk.len
	})!
	assert sizes.len == 3
	assert sizes[0] == 400000
	assert r.read(mut buf)! == 0
	r.content() or { assert err.msg() == 'The content for this response was already consumed' }

	// one piece for every chunk of the server
	r = s.request('GET', server.url('/chunked'), stream: true)!
	assert r.chunked
	mut pieces := []string{}
	mut pieces_ref := &pieces
	collect := fn [mut pieces_ref] (chunk []u8) ! {
		pieces_ref << chunk.bytestr()
	}
	r.iter_content(8, collect)!
	assert pieces == ['hello', ' ', '01234567', '89']
	assert server.connections == 1

	// what came before an error is not lost
	pieces.clear()
	r = s.request('GET', server.url('/short'), stream: true)!
	if _ := r.iter_content(4, collect) {
		assert false
	} else {
		assert (err as HttpError).kind == .chunked_encoding
	}
	assert pieces == ['0123', '4567', '89']

	// a second time from memory
	pieces.clear()
	r = get(mut s, server.url('/chunked'))!
	r.iter_content(10, collect)!
	assert pieces == ['hello 0123', '456789']

	// a response that is closed early does not disturb the next one
	r = s.request('GET', server.url('/large'), stream: true)!
	r.read(mut buf)!
	r.close()
	assert r.read(mut buf)! == 0
	assert get(mut s, server.url('/x'))!.text().starts_with('GET /x ')
}

fn test_keep_alive() ! {
	mut server := start_server()!
	mut s := new_session()
	get(mut s, server.url('/drop'))!
	time.sleep(100 * time.millisecond)
	// the connection of the pool is dead now
	get(mut s, server.url('/'))!
	assert server.connections == 2
	server.take()
	// here it dies when the request is sent, which is not sent again
	if _ := get(mut s, server.url('/drop-second')) {
		assert false
	} else {
		assert err.msg() == "('Connection aborted.', RemoteDisconnected('Remote end closed connection without response'))"
	}
	assert get(mut s, server.url('/drop-second'))!.text() == 'first'
	assert server.take().map(it.connection) == [2, 3]
	// sessions can share their connections
	mut other := new_session()
	other.adapter = s.adapter
	get(mut other, server.url('/'))!
	assert server.connections == 3
}

fn test_redirects() ! {
	mut server := start_server()!
	mut s := new_session()
	s.headers = Headers{}
	mut r := get(mut s, server.url('/redirect?302&/redirect%3F301%26/end%252523x#frag'))!
	assert r.url == server.url('/end%23x#frag')
	assert r.status == 200
	assert r.history.map(it.status) == [302, 301]
	assert r.history[0].text() == 'moved'
	assert r.history[0].history.len == 0
	assert r.history[1].cookies.get('hop') or { '' } == '301'
	assert s.cookies.get('hop') or { '' } == '301'
	assert server.take().map(it.header('Cookie')) == ['', 'hop=302', 'hop=301']
	assert server.connections == 1

	// the fragment of the Location wins
	r = get(mut s, server.url('/redirect?302&../b/./c%3Fd%23e#frag'))!
	assert r.url == server.url('/b/c?d#e')
	r = get(mut s, server.url('/redirect?302&//127.0.0.1:${server.port}/other'))!
	assert r.url == server.url('/other')
	// UTF-8 and spaces
	r = get(mut s, server.url('/redirect?302&/%C3%BC%20x'))!
	assert r.url == server.url('/%C3%BC%20x')

	r = s.request('GET', server.url('/redirect?302&/end'), allow_redirects: false)!
	assert r.status == 302
	assert r.is_redirect()
	assert r.history.len == 0
	r = get(mut s, server.url('/redirect?300&/end'))!
	assert r.status == 300
	assert !r.is_redirect()

	server.take()
	for status, method in {
		'301': 'GET'
		'302': 'GET'
		'303': 'GET'
		'307': 'POST'
		'308': 'POST'
	} {
		s.request('POST', server.url('/redirect?${status}&/end'), data: value.v('body'))!
		seen := server.take()
		assert seen[1].line == '${method} /end HTTP/1.1', status
		assert seen[1].body == if method == 'POST' { 'body' } else { '' }
		assert seen[1].header('Content-Length') == if method == 'POST' { '4' } else { '' }
	}
	s.request('PUT', server.url('/redirect?301&/end'), data: value.v('body'))!
	assert server.take()[1].line == 'PUT /end HTTP/1.1'
	s.request('HEAD', server.url('/redirect?303&/end'))!
	assert server.take()[1].line == 'HEAD /end HTTP/1.1'

	// the authentication stays with its host
	auth := new_basic_auth('a', 'b')
	s.request('GET', server.url('/redirect?302&/end'), auth: auth)!
	assert server.take()[1].header('Authorization') == 'Basic YTpi'
	s.request('GET', server.url('/redirect?302&http://localhost:${server.port}/end'), auth: auth)!
	assert server.take()[1].header('Authorization') == ''
	s.rebuild_auth = fn (mut req Prepared, response &Response) ! {
		req.headers.set('Authorization', 'again ${response.status}')
	}
	s.request('GET', server.url('/redirect?302&http://localhost:${server.port}/end'), auth: auth)!
	assert server.take()[1].header('Authorization') == 'again 302'
	s.rebuild_auth = none

	assert failed(mut s, server.url('/loop'), Options{}) == 'TooManyRedirects: Exceeded 30 redirects.'
	assert server.take().len == 31
	assert failed(mut s, server.url('/redirect?302&ftp://x/y'), Options{}) == "InvalidSchema: No connection adapters were found for 'ftp://x/y'"
}

fn test_timeouts() ! {
	mut server := start_server()!
	mut s := new_session()
	assert failed(mut s, server.url('/slow'), timeout: value.v(0.2)) == "ReadTimeout: HTTPConnectionPool(host='127.0.0.1', port=${server.port}): Read timed out. (read timeout=0.2)"
	assert failed(mut s, server.url('/slow-body'), timeout: value.json_loads('[null, 0.2]')!) == "ConnectionError: HTTPConnectionPool(host='127.0.0.1', port=${server.port}): Read timed out."
	assert get(mut s, server.url('/slow'))!.text() == 'late'
	assert failed(mut s, server.url('/'), timeout: value.v(0)) == 'error: Attempted to set connect timeout to 0, but the timeout cannot be set to a value less than or equal to 0.'

	// a server that does not accept: its queue is full after the first connections
	mut listener, port := listen_full()!
	defer {
		listener.close() or {}
	}
	message := failed(mut s, 'http://127.0.0.1:${port}/x', timeout: value.json_loads('[0.3, 5]')!)
	assert message == "ConnectTimeout: HTTPConnectionPool(host='127.0.0.1', port=${port}): Max retries exceeded with url: /x (Caused by ConnectTimeoutError(HTTPConnection(host='127.0.0.1', port=${port}), 'Connection to 127.0.0.1 timed out. (connect timeout=0.3)'))"
}

fn listen_full() !(&net.TcpListener, int) {
	mut listener := net.listen_tcp(.ip, '127.0.0.1:0', backlog: 1)!
	port := int(listener.addr()!.port()!)
	addresses := resolve('127.0.0.1', port)!
	for _ in 0 .. 8 {
		connect_socket(addresses, 100, '', 0) or { break }
	}
	return listener, port
}

fn test_connection_errors() ! {
	mut free, port := listen()!
	free.close()!
	mut s := new_session()
	s.request('GET', 'http://127.0.0.1:${port}/a?b') or {
		e := err as HttpError
		assert e.name == 'ConnectionError'
		assert e.kind == .connection
		assert e.is_connection_error()
		assert e.cause == 'NewConnectionError'
		assert e.reason == "HTTPConnection(host='127.0.0.1', port=${port}): Failed to establish a new connection: [Errno 111] Connection refused"
		assert e.msg() == 'HTTPConnectionPool(host=\'127.0.0.1\', port=${port}): Max retries exceeded with url: /a?b (Caused by NewConnectionError("HTTPConnection(host=\'127.0.0.1\', port=${port}): Failed to establish a new connection: [Errno 111] Connection refused"))'
	}
	s.request('GET', 'https://host.invalid/') or {
		e := err as HttpError
		assert e.name == 'ConnectionError'
		assert e.cause == 'NameResolutionError'
		assert e.reason.starts_with("HTTPSConnection(host='host.invalid', port=443): Failed to resolve 'host.invalid' ([Errno -")
	}
	assert failed(mut s, 'nothing', Options{}) == "MissingSchema: Invalid URL 'nothing': No scheme supplied. Perhaps you meant https://nothing?"
	assert failed(mut s, 'mailto:a@b', Options{}) == "InvalidSchema: No connection adapters were found for 'mailto:a@b'"
	assert failed(mut s, 'http://127.0.0.1:${port}/',
		headers: {
			'X': 'a\nb'
		}
	) == "InvalidHeader: Invalid leading whitespace, reserved character(s), or return character(s) in header value: 'a\\\\nb'".replace('\\\\',
		'\\')
}

fn test_source_address() ! {
	mut server := start_server()!
	mut s := new_session()
	s.source_address = '127.0.0.2'
	assert get(mut s, server.url('/'))!.status == 200
	s.source_address = '192.0.2.1'
	assert failed(mut s, server.url('/'), Options{}).contains('Failed to establish a new connection: [Errno 99] Cannot assign requested address')
}

fn test_http_proxy() ! {
	mut server := start_server()!
	proxy := 'http://user:p%40ss@127.0.0.1:${server.port}'
	mut s := new_session()
	s.headers = Headers{}
	mut r := s.request('GET', 'http://example.test/x?y#z',
		proxies: {
			'http': proxy
		}
	)!
	assert r.url == 'http://example.test/x?y#z'
	assert r.text() == 'GET http://example.test/x?y HTTP/1.1\nHost: example.test\nAccept-Encoding: identity\nUser-Agent: python-urllib3/2.5.0\nProxy-Authorization: Basic ${base64.encode('user:p@ss'.bytes())}'
	s.proxies = {
		'all': proxy
	}
	r = get(mut s, 'http://example.test/redirect?302&/end')!
	assert r.url == 'http://example.test/end'

	// from the environment
	s.proxies = map[string]string{}
	os.setenv('http_proxy', '127.0.0.1:${server.port}', true)
	os.setenv('no_proxy', 'localhost', true)
	assert get(mut s, 'http://example.test/')!.text().starts_with('GET http://example.test/ ')
	assert get(mut s, 'http://localhost:${server.port}/')!.text().starts_with('GET / ')
	s.trust_env = false
	assert failed(mut s, 'http://example.invalid/', Options{}).contains('NameResolutionError')
	os.unsetenv('http_proxy')
	os.unsetenv('no_proxy')

	mut free, port := listen()!
	free.close()!
	s.request('GET', 'http://example.test/',
		proxies: {
			'http': 'http://127.0.0.1:${port}'
		}
	) or {
		e := err as HttpError
		assert e.name == 'ProxyError'
		assert e.is_connection_error()
		assert e.msg().starts_with("HTTPConnectionPool(host='127.0.0.1', port=${port}): Max retries exceeded with url: http://example.test/ (Caused by ProxyError('Unable to connect to proxy', NewConnectionError(")
		return
	}
	assert false
}

fn test_socks_proxy() ! {
	mut server := start_server()!
	port, asked := start_socks_server()!
	mut s := new_session()
	for proxy, expected in {
		'socks5h://127.0.0.1:${port}':     'name server.test'
		'socks5h://u:p@127.0.0.1:${port}': 'u:p@name server.test'
	} {
		r := s.request('GET', 'http://server.test:${server.port}/x',
			proxies: {
				'http': proxy
			}
		)!
		assert r.status == 200
		request := <-asked
		assert request == expected
	}
	for proxy, expected in {
		'socks5://127.0.0.1:${port}': 'address 127.0.0.1'
		'socks4://127.0.0.1:${port}': 'v4 127.0.0.1'
	} {
		mut r := s.request('GET', server.url('/x'),
			proxies: {
				'http': proxy
			}
		)!
		assert r.text().starts_with('GET /x ')
		request := <-asked
		assert request == expected
	}
	message := failed(mut s, server.url('/x'),
		proxies: {
			'http': 'socks5h://u:wrong@127.0.0.1:${port}'
		}
	)
	assert message.contains('Failed to establish a new connection: SOCKS5 authentication failed'), message
	refused := failed(mut s, 'http://127.0.0.1:1/',
		proxies: {
			'http': 'socks5h://127.0.0.1:${port}'
		}
	)
	assert refused.contains('Failed to establish a new connection: 0x05: Connection refused'), refused
}

fn test_tls() ! {
	dir := os.join_path(os.temp_dir(), 'http_tls_${os.getpid()}')
	os.mkdir_all(dir)!
	defer {
		os.rmdir_all(dir) or {}
	}
	result := os.exec(['openssl', 'req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '2',
		'-subj', '/CN=localhost', '-addext', 'subjectAltName=DNS:localhost,IP:127.0.0.1', '-keyout',
		dir + '/key.pem', '-out', dir + '/cert.pem'])
	if result.exit_code != 0 {
		eprintln('no openssl to make a certificate')
		return
	}
	certificate := dir + '/cert.pem'
	mut server := start_tls_server(certificate, dir + '/key.pem')!
	address := 'https://127.0.0.1:${server.port}'
	name := 'https://localhost:${server.port}'
	mut s := new_session()
	for url in [address, name] {
		mut r := s.request('GET', url + '/x', verify: value.v(certificate))!
		assert r.text().starts_with('GET /x ')
		r = s.request('GET', url + '/large', verify: value.v(certificate))!
		assert r.content()!.len == 1000000
		assert s.request('GET', url + '/x', verify: value.v(false))!.status == 200
		assert failed(mut s, url + '/x', Options{}).contains("(Caused by SSLError(SSLCertVerificationError(1, '[SSL: CERTIFICATE_VERIFY_FAILED] certificate verify failed: self-signed certificate')))")
	}
	// one connection for each host and `verify`
	assert server.connections == 4

	// threads with a session each and a common adapter
	mut threads := []thread int{}
	for _ in 0 .. 4 {
		threads << spawn fn (url string, certificate string, adapter &Adapter) int {
			mut own := new_session()
			own.adapter = adapter
			mut size := 0
			for _ in 0 .. 4 {
				r := own.request('GET', url, verify: value.v(certificate)) or { return -1 }
				size += (r.content() or { return -1 }).len
			}
			return size
		}(name + '/large', certificate, s.adapter)
	}
	sizes := threads.wait()
	assert sizes == [4000000, 4000000, 4000000, 4000000]

	os.setenv('REQUESTS_CA_BUNDLE', certificate, true)
	assert get(mut s, name + '/x')!.status == 200
	os.unsetenv('REQUESTS_CA_BUNDLE')
	assert failed(mut s, name, verify: value.v(dir + '/no.pem')) == 'error: Could not find a suitable TLS CA certificate bundle, invalid path: ${dir}/no.pem'

	// the name of the certificate has to be the one of the URL
	proxy_port, _ := start_socks_server()!
	message := failed(mut s, 'https://server.test:${server.port}/',
		verify:  value.v(certificate)
		proxies: {
			'https': 'socks5h://127.0.0.1:${proxy_port}'
		}
	)
	assert message.contains("Hostname mismatch, certificate is not valid for 'server.test'."), message

	mut proxy := start_server()!
	mut r := s.request('GET', name + '/x',
		verify:  value.v(certificate)
		proxies: {
			'https': 'http://u:p@127.0.0.1:${proxy.port}'
		}
	)!
	assert r.text().starts_with('GET /x ')
	assert !r.text().contains('Proxy-Authorization')
	seen := proxy.take()[0]
	assert seen.line == 'CONNECT localhost:${server.port} HTTP/1.1'
	assert seen.header('Proxy-Authorization') == 'Basic dTpw'
	denied := failed(mut s, name + '/x',
		proxies: {
			'https': 'http://bad:pass@127.0.0.1:${proxy.port}'
		}
	)
	assert denied == "ProxyError: HTTPSConnectionPool(host='localhost', port=${server.port}): Max retries exceeded with url: /x (Caused by ProxyError('Unable to connect to proxy', OSError('Tunnel connection failed: 407 Proxy Authentication Required')))"

	// a server without TLS
	plain := failed(mut s, 'https://127.0.0.1:${proxy.port}/', Options{})
	assert plain == "SSLError: HTTPSConnectionPool(host='127.0.0.1', port=${proxy.port}): Max retries exceeded with url: / (Caused by SSLError(SSLError(1, '[SSL: WRONG_VERSION_NUMBER] wrong version number')))"
}

struct Canned {
mut:
	requests []&Prepared
}

fn (mut c Canned) send(req &Prepared) !&Response {
	c.requests << req
	if req.url.ends_with('/start') {
		return new_response(req, 302, 'Found', [
			Header{ name: 'Location', val: '/next' },
			Header{ name: 'Set-Cookie', val: 'a=1' },
		], [])
	}
	return new_response(req, 200, 'OK', [
		Header{ name: 'Content-Type', val: 'application/json' },
	], '{"cookie": "${req.headers.get_or('Cookie', '')}"}'.bytes())
}

fn test_transport() ! {
	mut canned := &Canned{}
	mut s := new_session()
	s.transport = canned
	mut r := get(mut s, 'https://example.org/start')!
	assert r.url == 'https://example.org/next'
	assert r.json()!.repr() == "{'cookie': 'a=1'}"
	assert r.history.len == 1
	assert canned.requests.map(it.url) == ['https://example.org/start', 'https://example.org/next']
}

// test_null_response of gallery-dl's test_util.py
fn test_null_response() ! {
	mut r := null_response('https://example.org', '')
	assert r.url == 'https://example.org'
	assert r.status == 900
	assert r.reason == ''
	assert r.text() == ''
	assert r.content()! == []
	assert r.json()! == value.new_dict()
	assert !r.ok()
	assert !r.is_redirect()
	assert r.history.len == 0
	assert r.encoding == 'utf-8'
	assert r.cookies.get('foo') == none
	assert r.headers.get('foo') == none
	assert 'next' !in r.links()
	r.close()
}

fn test_threads() ! {
	mut server := start_server()!
	mut threads := []thread int{}
	for i in 0 .. 4 {
		threads << spawn fn (url string) int {
			mut s := new_session()
			mut size := 0
			for _ in 0 .. 5 {
				mut r := s.request('GET', url) or { return -1 }
				size += (r.content() or { return -1 }).len
			}
			return size
		}(server.url('/large?${i}'))
	}
	sizes := threads.wait()
	assert sizes == [5000000, 5000000, 5000000, 5000000]
	assert server.connections == 4
}

// This one needs the internet. It says nothing when that is not there.
fn test_internet() {
	mut s := new_session()
	timeout := value.v(5)
	mut r := s.request('GET', 'https://example.com/', timeout: timeout) or {
		eprintln('example.com: ${err}')
		return
	}
	if r.status == 200 {
		assert r.text().contains('Example Domain')
	}
	for host, reason in {
		'expired':     'certificate has expired'
		'wrong.host':  'Hostname mismatch, certificate is not valid for'
		'self-signed': 'self-signed certificate'
	} {
		url := 'https://${host}.badssl.com/'
		if _ := s.request('GET', url, timeout: timeout) {
			assert false, url
		} else {
			// the server may also give up before it shows its certificate
			if err.msg().contains('certificate verify failed') {
				assert err.msg().contains('certificate verify failed: ${reason}'), '${url}: ${err}'
			} else {
				eprintln('${url}: ${err}')
			}
		}
	}
}

fn test_response_content_attr() {
	r := new_response(&Prepared{}, 200, 'OK', [], 'not found'.bytes())
	assert r.attr('content')? == value.bytes('not found'.bytes())
	assert r.attr('text')? == value.v('not found')
	assert r.attr('something') == none
}

fn test_first_content() ! {
	mut server := start_server()!
	mut s := new_session()
	mut pieces := []string{}
	mut pieces_ref := &pieces
	collect := fn [mut pieces_ref] (chunk []u8) ! {
		pieces_ref << chunk.bytestr()
	}

	mut r := s.request('GET', server.url('/chunked'), stream: true)!
	assert r.first_content(3)!.bytestr() == 'hel'
	r.iter_content(100, collect)!
	assert pieces.join('') == 'lo 0123456789'
	if _ := r.first_content(3) {
		assert false
	} else {
		assert (err as HttpError).kind == .stream_consumed
		assert err.msg() == ''
	}

	// an error comes after the bytes that were before it
	r = s.request('GET', server.url('/short'), stream: true)!
	assert r.first_content(100)!.bytestr() == '0123456789'
	for _ in 0 .. 2 {
		if _ := r.first_content(100) {
			assert false
		} else {
			assert (err as HttpError).kind == .chunked_encoding
		}
	}

	// from memory
	r = get(mut s, server.url('/chunked'))!
	assert r.first_content(3)!.bytestr() == 'hel'
	assert r.first_content(100)!.bytestr() == 'hello 0123456789'
	assert new_response(&Prepared{}, 200, 'OK', [], []).first_content(3)!.len == 0
}
