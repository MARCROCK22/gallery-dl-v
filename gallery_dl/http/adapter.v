// The connections and their errors, like requests' HTTPAdapter and urllib3's connection pools.
module http

import sync
import gallery_dl.value

const max_pools = 10
const max_idle = 10

// Transport sends a request and returns the response to it, a redirect included. The session takes
// care of cookies and redirects.
pub interface Transport {
mut:
	send(req &Prepared) !&Response
}

// Pool has the idle connections to one server.
@[heap]
struct Pool {
mut:
	mutex   &sync.Mutex = sync.new_mutex()
	idle    []&Connection
	created int
	closed  bool
}

// get returns the connection that was used last.
fn (mut p Pool) get() ?&Connection {
	p.mutex.lock()
	defer {
		p.mutex.unlock()
	}
	return if p.idle.len > 0 { p.idle.pop() } else { none }
}

fn (mut p Pool) put(conn &Connection) {
	p.mutex.lock()
	keep := !p.closed && p.idle.len < max_idle
	if keep {
		p.idle << conn
	}
	p.mutex.unlock()
	if !keep {
		mut c := unsafe { conn }
		c.stream.close()
	}
}

fn (mut p Pool) close() {
	p.mutex.lock()
	p.closed = true
	mut idle := p.idle.clone()
	p.idle = []
	p.mutex.unlock()
	for mut conn in idle {
		conn.stream.close()
	}
}

// Adapter is the Transport that uses the network. Sessions can share one, to use the connections of
// each other.
@[heap]
pub struct Adapter {
mut:
	mutex   &sync.Mutex = sync.new_mutex()
	pools   map[string]&Pool // the one that was used last is at the end
	configs map[string]&TlsConfig
}

pub fn new_adapter() &Adapter {
	return &Adapter{}
}

fn (mut a Adapter) pool(key string) &Pool {
	a.mutex.lock()
	defer {
		a.mutex.unlock()
	}
	mut pool := a.pools[key] or { &Pool{} }
	a.pools.delete(key)
	a.pools[key] = pool
	if a.pools.len > max_pools {
		oldest := a.pools.keys()[0]
		mut old := a.pools[oldest] or { return pool }
		a.pools.delete(oldest)
		old.close()
	}
	return pool
}

fn (mut a Adapter) tls_config(s &Settings) !&TlsConfig {
	a.mutex.lock()
	defer {
		a.mutex.unlock()
	}
	key := '${s.verify}|${s.ca_bundle}|${s.tls12}|${s.ciphers}'
	if key !in a.configs {
		a.configs[key] = new_tls_config(s.verify, s.ca_bundle, s.tls12, s.ciphers)!
	}
	return a.configs[key] or { return error('unreachable') }
}

// Target is where a request goes to, and how.
struct Target {
	scheme string
	host   string
	port   int
	proxy  ?&Proxy
	url    string // of the request line
	// what error messages call the pool and the connection
	pool_name string
	conn_name string
	settings  Settings
}

fn new_target(req &Prepared) !&Target {
	p := urlparse(req.url, '')!
	scheme := p.scheme
	host := p.hostname()
	if host == '' {
		return new_error(.invalid_url, 'No host specified.')
	}
	given_port := p.port()!
	port := if given_port != 0 {
		given_port
	} else if scheme == 'https' {
		443
	} else {
		80
	}
	path := encode_target(path_without_slashes(req.path_url()!))
	name := if scheme == 'https' { 'HTTPS' } else { 'HTTP' }
	proxy_url := select_proxy(req.url, req.settings.proxies)
	if proxy_url == '' {
		at := "(host='${host}', port=${port})"
		return &Target{
			scheme:    scheme
			host:      host
			port:      port
			url:       path
			pool_name: '${name}ConnectionPool${at}'
			conn_name: '${name}Connection${at}'
			settings:  req.settings
		}
	}
	proxy := new_proxy(proxy_url)!
	if proxy.is_socks() || scheme == 'https' {
		at := "(host='${host}', port=${port})"
		prefix := if proxy.is_socks() { 'SOCKS' + name } else { name }
		return &Target{
			scheme:    scheme
			host:      host
			port:      port
			proxy:     proxy
			url:       path
			pool_name: '${prefix}ConnectionPool${at}'
			conn_name: if proxy.is_socks() {
				'${prefix}Connection${at}'
			} else {
				"${name}Connection(host='${proxy.host}', port=${proxy.port})"
			}
			settings:  req.settings
		}
	}
	at := "(host='${proxy.host}', port=${proxy.port})"
	proxy_name := if proxy.scheme == 'https' { 'HTTPS' } else { 'HTTP' }
	return &Target{
		scheme:    scheme
		host:      host
		port:      port
		proxy:     proxy
		url:       parse_url(urldefragauth(req.url)!)!.str()
		pool_name: '${proxy_name}ConnectionPool${at}'
		conn_name: '${proxy_name}Connection${at}'
		settings:  req.settings
	}
}

// Don't confuse urllib3
fn path_without_slashes(path string) string {
	return if path.starts_with('//') { '/' + path.trim_left('/') } else { path }
}

// is_forwarded tells if a proxy gets the request itself, and not a tunnel or a SOCKS connection.
fn (t &Target) is_forwarded() bool {
	proxy := t.proxy or { return false }
	return t.scheme != 'https' && !proxy.is_socks()
}

fn (t &Target) key() string {
	s := t.settings
	proxy := if p := t.proxy {
		'${p.scheme} ${p.username} ${p.password} ${p.host} ${p.port}'
	} else {
		''
	}
	place := if t.is_forwarded() { '' } else { '${t.scheme} ${t.host} ${t.port}' }
	return '${place}|${proxy}|${s.verify}|${s.ca_bundle}|${s.source_address}|${s.source_port}|${s.tls12}|${s.ciphers}'
}

// connect opens a connection. Its errors are those of urllib3's connections.
fn (mut a Adapter) connect(t &Target) !&Connection {
	proxy := t.proxy or {
		mut stream := t.open_socket(t.host, t.port)!
		if t.scheme == 'https' {
			stream = a.start_tls(stream, t.host, t)!
		}
		return &Connection{
			name:   t.conn_name
			stream: stream
		}
	}

	if proxy.is_socks() {
		mut stream := t.open_socket(proxy.host, proxy.port)!
		proxy.socks_connect(mut stream, t.host, t.port) or {
			stream.close()
			if err is NetError && err.kind == .timed_out {
				return t.connect_timeout(t.host)
			}
			return t.new_connection_error(err)
		}
		if t.scheme == 'https' {
			stream = a.start_tls(stream, t.host, t)!
		}
		return &Connection{
			name:   t.conn_name
			stream: stream
		}
	}

	mut stream := t.open_socket(proxy.host, proxy.port) or { return proxy_error(err, proxy) }
	if proxy.scheme == 'https' {
		stream = a.start_tls(stream, proxy.host, t) or { return proxy_error(err, proxy) }
	}
	mut conn := &Connection{
		name:   t.conn_name
		stream: stream
	}
	if t.scheme == 'https' {
		proxy.tunnel(mut conn, t.host, t.port) or {
			conn.stream.close()
			return proxy_error(err, proxy)
		}
		conn.stream = a.start_tls(conn.stream, t.host, t)!
	}
	return conn
}

fn (t &Target) open_socket(host string, port int) !Stream {
	addresses := resolve(host, port) or {
		if t.conn_name.starts_with('SOCKS') {
			return t.new_connection_error(net_error(.os, address_error(err), ''))
		}
		message := "${t.conn_name}: Failed to resolve '${host}' (${address_error(err)})"
		return net_error(.name_resolution, message, 'NameResolutionError(${value.str_repr(message)})')
	}
	s := t.settings
	return connect_socket(addresses, s.timeout.connect, s.source_address, s.source_port) or {
		if err is NetError && err.kind == .timed_out {
			return t.connect_timeout(host)
		}
		return t.new_connection_error(err)
	}
}

// address_error is the text of a socket.gaierror.
fn address_error(err IError) string {
	message := $if windows { 'getaddrinfo failed' } $else { err.msg().all_after_last(': ') }
	return '[Errno ${err.code()}] ${message}'
}

fn (t &Target) connect_timeout(host string) IError {
	message := 'Connection to ${host} timed out. (connect timeout=${t.settings.timeout.connect_text})'
	return net_error(.connect_timeout, message, 'ConnectTimeoutError(${t.conn_name}, ${value.str_repr(message)})')
}

fn (t &Target) new_connection_error(err IError) IError {
	message := '${t.conn_name}: Failed to establish a new connection: ${err.msg()}'
	return net_error(.new_connection, message, 'NewConnectionError(${value.str_repr(message)})')
}

fn (mut a Adapter) start_tls(lower Stream, host string, t &Target) !Stream {
	if !t.settings.verify {
		the_hooks.warn('InsecureRequestWarning', "Unverified HTTPS request is being made to host '${host}'. Adding certificate verification is strongly advised. See: https://urllib3.readthedocs.io/en/latest/advanced-usage.html#tls-warnings")
	}
	mut stream := lower
	config := a.tls_config(&t.settings) or {
		stream.close()
		return err
	}
	return new_tls(stream, host, config)!
}

// proxy_error is urllib3's ProxyError, for the error it got from a proxy.
fn proxy_error(err IError, proxy &Proxy) IError {
	if err !is NetError {
		return err
	}
	e := err as NetError
	if e.kind == .timed_out {
		return err
	}
	mut message := 'Unable to connect to proxy'
	if proxy.scheme == 'https' && e.message.contains('wrong version number') {
		message += '. Your proxy appears to only use HTTP and not HTTPS, try changing your proxy URL to be HTTP. See: https://urllib3.readthedocs.io/en/latest/advanced-usage.html#https-proxy-error-http-proxy'
	}
	original := if e.kind == .connect_timeout {
		e.repr.trim_string_left('ConnectTimeoutError')
	} else {
		e.message
	}
	return net_error(.proxy, original, 'ProxyError(${value.str_repr(message)}, ${e.repr})')
}

// error makes the exception of requests from an error before there is a response.
fn (t &Target) error(err IError) IError {
	if err !is NetError {
		return err
	}
	e := err as NetError
	kind, name, cause := match e.kind {
		.timed_out {
			return new_error(.timeout, '${t.pool_name}: Read timed out. (read timeout=${t.settings.timeout.read_text})')
		}
		.name_resolution { ErrorKind.connection, 'ConnectionError', 'NameResolutionError' }
		.new_connection { ErrorKind.connection, 'ConnectionError', 'NewConnectionError' }
		.connect_timeout { ErrorKind.timeout, 'ConnectTimeout', 'ConnectTimeoutError' }
		.ssl { ErrorKind.ssl, 'SSLError', 'SSLError' }
		.proxy { ErrorKind.proxy, 'ProxyError', 'ProxyError' }
		else {
			return new_error(.connection, "('Connection aborted.', ${e.repr})")
		}
	}
	return &HttpError{
		kind:    kind
		name:    name
		message: '${t.pool_name}: Max retries exceeded with url: ${t.url} (Caused by ${e.repr})'
		cause:   cause
		reason:  e.message
	}
}

// request_head is the request line and the headers.
fn (t &Target) request_head(req &Prepared) ![]u8 {
	mut headers := req.headers.copy()
	if t.is_forwarded() {
		if proxy := t.proxy {
			authorization := proxy.authorization()!
			if authorization != '' {
				headers.set('Proxy-Authorization', authorization)
			}
		}
	}
	mut lines := ['${req.method} ${t.url} HTTP/1.1']
	if !headers.has('Host') {
		host := if t.is_forwarded() {
			urlsplit(t.url, '')!.netloc
		} else {
			name := if t.host.contains_u8(`:`) { '[${t.host}]' } else { t.host }
			default_port := if t.scheme == 'https' { 443 } else { 80 }
			if t.port == default_port { name } else { '${name}:${t.port}' }
		}
		lines << 'Host: ${host}'
	}
	if !headers.has('Accept-Encoding') {
		lines << 'Accept-Encoding: identity'
	}
	if !headers.has('Content-Length') && !headers.has('Transfer-Encoding') {
		if body := req.body {
			lines << 'Content-Length: ${body.len}'
		}
	}
	if !headers.has('User-Agent') {
		lines << 'User-Agent: python-urllib3/2.5.0'
	}
	mut head := (lines.join('\r\n') + '\r\n').bytes()
	for h in headers.entries {
		head << '${h.name}: '.bytes()
		head << encode_latin1(h.val)!
		head << '\r\n'.bytes()
	}
	head << '\r\n'.bytes()
	return head
}

// exchange sends a request and reads the head of the response.
fn (mut c Connection) exchange(head []u8, body []u8) !Head {
	c.send_request(head, body) or {
		// The server may have sent a response before it closed the connection.
		if err !is NetError || !(err as NetError).repr.starts_with('BrokenPipeError')
			&& !(err as NetError).repr.starts_with('ConnectionResetError') {
			return err
		}
	}
	return c.read_head()!
}

fn (mut c Connection) send_request(head []u8, body []u8) ! {
	if body.len > 0 && head.len + body.len < 16384 && the_hooks.debuglevel == 0 {
		mut all := head.clone()
		all << body
		c.send(all)!
		return
	}
	c.send(head)!
	if body.len > 0 {
		c.send(body)!
	}
}

// send sends one request. A connection from the pool that turns out to be dead is replaced once.
pub fn (mut a Adapter) send(req &Prepared) !&Response {
	t := new_target(req)!
	request := t.request_head(req)!
	body := req.body or { []u8{} }
	mut pool := a.pool(t.key())
	place := if t.is_forwarded() {
		p := t.proxy or { return error('unreachable') }
		'${p.host}:${p.port}'
	} else {
		'${t.host}:${t.port}'
	}
	is_https := t.pool_name.contains('HTTPS')
	for {
		mut conn := pool.get() or {
			pool.created++
			the_hooks.log('Starting new ${if is_https { 'HTTPS' } else { 'HTTP' }} connection (${pool.created}): ${place}')
			a.connect(t) or { return t.error(err) }
		}
		if conn.reused && !conn.stream.idle() {
			the_hooks.log('Resetting dropped connection: ${place.all_before_last(':')}')
			conn.stream.close()
			conn = a.connect(t) or { return t.error(err) }
		}
		conn.stream.set_timeout(req.settings.timeout.read)
		head := conn.exchange(request, body) or {
			conn.stream.close()
			if conn.reused && conn.count == 0 && err is NetError && err.kind == .os {
				// the idle connections are as old as this one
				pool.drop_idle()
				continue
			}
			return t.error(err)
		}
		conn.reused = true
		mut response := response_from_head(req, head)
		mut raw := new_body(conn, pool, &head, response.headers, req.method)
		response.chunked = raw.chunked
		response.pool_name = t.pool_name
		response.set_body(raw)
		response.connection = raw
		the_hooks.log('${if is_https { 'https' } else { 'http' }}://${place} "${req.method} ${t.url} HTTP/1.1" ${head.status} ${if raw.left < 0 || raw.chunked {
			'None'
		} else {
			raw.left.str()
		}}')
		return response
	}
	return error('unreachable')
}

fn (mut p Pool) drop_idle() {
	for {
		mut conn := p.get() or { return }
		conn.stream.close()
	}
}
