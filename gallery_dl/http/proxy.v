// Which proxy a request takes, from requests.utils and urllib.request, and how to talk to it.
module http

import net
import os

// Proxy is the URL of a proxy.
struct Proxy {
	url      string
	scheme   string
	host     string
	port     int
	username string
	password string
}

fn (p &Proxy) is_socks() bool {
	return p.scheme.starts_with('socks')
}

fn new_proxy(source string) !&Proxy {
	parsed := parse_url(source)!
	url := Url{
		...parsed
		scheme: if parsed.scheme == '' { 'http' } else { parsed.scheme }
		// urlparse is a finicky beast, and sometimes decides that there isn't a netloc present
		host:   if parsed.host == '' { parsed.path.trim_left('/') } else { parsed.host }
		path:   ''
	}
	if url.host == '' {
		return new_error(.invalid_proxy_url, 'Please check proxy URL. It is malformed and could be missing the host.')
	}
	username, password := auth_from_url(url.str())
	default_port := match url.scheme {
		'http' {
			80
		}
		'https' {
			443
		}
		'socks4', 'socks4a', 'socks5', 'socks5h' {
			1080
		}
		'localhost' {
			// 'localhost' is here because our URL parser parses
			// localhost:8080 -> scheme=localhost
			return new_error(.invalid_url, 'Proxy URL had no scheme, should start with http:// or https://')
		}
		else {
			if url.scheme.starts_with('socks') {
				return value_error('Unable to determine SOCKS version from ${source}')
			}
			return new_error(.invalid_url, 'Proxy URL had unsupported scheme ${url.scheme}, should use http:// or https://')
		}
	}
	return &Proxy{
		url:      url.str()
		scheme:   url.scheme
		host:     url.host.trim('[]')
		port:     if url.port in ['', '0'] { default_port } else { url.port.int() }
		username: username
		password: password
	}
}

// select_proxy returns the proxy for a URL, or an empty string.
fn select_proxy(url string, proxies map[string]string) string {
	p := urlparse(url, '') or { return '' }
	host := p.hostname()
	keys := if host == '' {
		[p.scheme, 'all']
	} else {
		[p.scheme + '://' + host, p.scheme, 'all://' + host, 'all']
	}
	for key in keys {
		if key in proxies {
			return proxies[key]
		}
	}
	return ''
}

// environment_proxies is Python's getproxies_environment().
fn environment_proxies() map[string]string {
	environment := os.environ()
	mut proxies := map[string]string{}
	for name, val in environment {
		if name.len > 5 && name[..name.len - 5].ends_with('_')
			&& name[name.len - 5..].to_lower() == 'proxy' && val != '' {
			proxies[name[..name.len - 6].to_lower()] = val
		}
	}
	// CVE-2016-1000110 - If we are running as CGI script, forget HTTP_PROXY
	// (non-all-lowercase) as it may be set from the web server by a "Proxy:"
	// header from the client
	if 'REQUEST_METHOD' in environment {
		proxies.delete('http')
	}
	// lowercase variables win
	for name, val in environment {
		if name.len > 5 && name.ends_with('_proxy') {
			key := name[..name.len - 6].to_lower()
			if val != '' {
				proxies[key] = val
			} else {
				proxies.delete(key)
			}
		}
	}
	return proxies
}

// environ_proxies are the proxies of the environment for a URL.
fn environ_proxies(url string, no_proxy ?string) map[string]string {
	return if should_bypass_proxies(url, no_proxy) {
		map[string]string{}
	} else {
		environment_proxies()
	}
}

fn should_bypass_proxies(url string, no_proxy ?string) bool {
	p := urlparse(url, '') or { return true }
	host := p.hostname()
	if host == '' {
		// URLs don't always have hostnames, e.g. file:/// urls.
		return true
	}
	mut list := no_proxy or {
		names := os.getenv('no_proxy')
		if names == '' { os.getenv('NO_PROXY') } else { names }
	}
	if list != '' {
		names := list.replace(' ', '').split(',').filter(it != '')
		if address := inet_aton(host) {
			for name in names {
				if network, mask := parse_cidr(name) {
					if address & mask == network & mask {
						return true
					}
				} else if name == host {
					return true
				}
			}
		} else {
			port := p.port() or { 0 }
			for name in names {
				if host.ends_with(name) || (port != 0 && '${host}:${port}'.ends_with(name)) {
					return true
				}
			}
		}
	}

	// proxy_bypass_environment()
	list = no_proxy or { environment_proxies()['no'] or { return false } }
	if list == '*' {
		return true
	}
	for item in list.split(',') {
		name := item.trim_space().trim_left('.').to_lower()
		if name != '' && (host == name || host.ends_with('.' + name)) {
			return true
		}
	}
	return false
}

// inet_aton takes the forms of an IPv4 address with fewer than 4 parts too.
fn inet_aton(s string) ?u32 {
	parts := s.split('.')
	if parts.len > 4 {
		return none
	}
	mut address := u64(0)
	for i, part in parts {
		if part == '' {
			return none
		}
		number := if part.len > 1 && part[0] == `0` && part[1] != `x` && part[1] != `X` {
			'0o' + part[1..]
		} else {
			part
		}
		n := number.parse_uint(0, 64) or { return none }
		if i == parts.len - 1 {
			bits := 8 * (4 - i)
			if n >= u64(1) << bits {
				return none
			}
			address = address << bits | n
		} else {
			if n > 255 {
				return none
			}
			address = address << 8 | n
		}
	}
	return u32(address)
}

fn parse_cidr(s string) ?(u32, u32) {
	address, bits := s.split_once('/')?
	n := int(py_int(bits)?)
	if n < 1 || n > 32 {
		return none
	}
	return inet_aton(address)?, u32(0xffffffff) << (32 - n)
}

// --------------------------------------------------------------------

// authorization returns the header for a proxy with a user name.
fn (p &Proxy) authorization() !string {
	return if p.username == '' { '' } else { basic_auth(p.username, p.password)! }
}

// tunnel asks a proxy to connect to a host.
fn (p &Proxy) tunnel(mut c Connection, host string, port int) ! {
	address := if host.contains_u8(`:`) { '[${host}]:${port}' } else { '${host}:${port}' }
	mut head := 'CONNECT ${address} HTTP/1.1\r\nHost: ${address}\r\n'
	authorization := p.authorization()!
	if authorization != '' {
		head += 'Proxy-Authorization: ${authorization}\r\n'
	}
	c.send((head + '\r\n').bytes())!
	_, status, reason := c.read_status()!
	if status != 200 {
		message := 'Tunnel connection failed: ${status} ${reason}'
		return net_error(.os, message, "OSError('${message}')")
	}
	c.read_headers()!
}

const socks4_errors = {
	0x5b: 'Request rejected or failed'
	0x5c: 'Request rejected because SOCKS server cannot connect to identd on the client'
	0x5d: 'Request rejected because the client program and identd report different user-ids'
}

const socks5_errors = {
	1: 'General SOCKS server failure'
	2: 'Connection not allowed by ruleset'
	3: 'Network unreachable'
	4: 'Host unreachable'
	5: 'Connection refused'
	6: 'TTL expired'
	7: 'Command not supported, or protocol error'
	8: 'Address type not supported'
}

fn socks_error(message string) IError {
	return net_error(.os, message, '')
}

fn read_exactly(mut s Stream, n int) ![]u8 {
	mut data := []u8{cap: n}
	mut buf := []u8{len: n}
	for data.len < n {
		mut rest := unsafe { buf[data.len..] }
		count := s.read(mut rest)!
		if count == 0 {
			return socks_error('Connection closed unexpectedly')
		}
		data << rest[..count]
	}
	return data
}

// socks_connect asks a SOCKS proxy to connect to a host, like PySocks.
fn (p &Proxy) socks_connect(mut s Stream, host string, port int) ! {
	// `h` and `a` leave the name to the proxy
	remote := p.scheme in ['socks5h', 'socks4a']
	mut address := ?net.Addr(none)
	if !remote || is_ipv4(host) || is_ipv6(host) {
		addresses := resolve(host, port) or {
			return net_error(.os, '[Errno ${err.code()}] ${err.msg().all_after_last(': ')}', '')
		}
		address = addresses[0]
	}
	if p.scheme.starts_with('socks4') {
		p.socks4(mut s, host, port, address)!
	} else {
		p.socks5(mut s, host, port, address)!
	}
}

fn (p &Proxy) socks4(mut s Stream, host string, port int, address ?net.Addr) ! {
	mut request := [u8(4), 1, u8(port >> 8), u8(port)]
	mut name := ''
	if a := address {
		if a.family() != .ip {
			return socks_error('SOCKS4 does not support IPv6')
		}
		request << address_bytes(a)
	} else {
		request << [u8(0), 0, 0, 1]
		name = host
	}
	request << p.username.bytes()
	request << 0
	if name != '' {
		request << name.bytes()
		request << 0
	}
	s.write(request)!
	answer := read_exactly(mut s, 8)!
	if answer[0] != 0 {
		return socks_error('SOCKS4 proxy server sent invalid data')
	}
	if answer[1] != 0x5a {
		text := socks4_errors[int(answer[1])] or { 'Unknown error' }
		return socks_error('0x${answer[1]:02x}: ${text}')
	}
}

fn (p &Proxy) socks5(mut s Stream, host string, port int, address ?net.Addr) ! {
	with_password := p.username != '' && p.password != ''
	s.write(if with_password { [u8(5), 2, 0, 2] } else { [u8(5), 1, 0] })!
	choice := read_exactly(mut s, 2)!
	if choice[0] != 5 {
		return socks_error('SOCKS5 proxy server sent invalid data')
	}
	match choice[1] {
		0 {}
		2 {
			if !with_password {
				return socks_error('No username/password supplied. Server requested username/password authentication')
			}
			mut login := [u8(1), u8(p.username.len)]
			login << p.username.bytes()
			login << u8(p.password.len)
			login << p.password.bytes()
			s.write(login)!
			status := read_exactly(mut s, 2)!
			if status[0] != 1 {
				return socks_error('SOCKS5 proxy server sent invalid data')
			}
			if status[1] != 0 {
				return socks_error('SOCKS5 authentication failed')
			}
		}
		0xff {
			return socks_error('All offered SOCKS5 authentication methods were rejected')
		}
		else {
			return socks_error('SOCKS5 proxy server sent invalid data')
		}
	}

	mut request := [u8(5), 1, 0]
	if a := address {
		request << if a.family() == .ip { u8(1) } else { u8(4) }
		request << address_bytes(a)
	} else {
		request << 3
		request << u8(host.len)
		request << host.bytes()
	}
	request << u8(port >> 8)
	request << u8(port)
	s.write(request)!
	answer := read_exactly(mut s, 4)!
	if answer[0] != 5 {
		return socks_error('SOCKS5 proxy server sent invalid data')
	}
	if answer[1] != 0 {
		text := socks5_errors[int(answer[1])] or { 'Unknown error' }
		return socks_error('0x${answer[1]:02x}: ${text}')
	}
	length := match answer[3] {
		1 { 4 }
		3 { int(read_exactly(mut s, 1)![0]) }
		4 { 16 }
		else { return socks_error('SOCKS5 proxy server sent invalid data') }
	}
	read_exactly(mut s, length + 2)!
}

// address_bytes are the bytes of the address in a sockaddr_in or sockaddr_in6.
fn address_bytes(a net.Addr) []u8 {
	raw := unsafe { (&u8(voidptr(&a))).vbytes(int(sizeof(net.Addr))) }
	return if a.family() == .ip { raw[4..8].clone() } else { raw[8..24].clone() }
}
