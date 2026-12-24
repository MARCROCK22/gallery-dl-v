module http

import net
import os
import gallery_dl.value

// Stream is a connection to a server or a proxy.
interface Stream {
	// idle tells that the peer has sent nothing and not closed the connection
	idle() bool
mut:
	// read returns 0 when the peer has closed the connection
	read(mut buf []u8) !int
	write(data []u8) !
	// set_timeout limits every read and write, in milliseconds. -1 waits forever.
	set_timeout(ms i64)
	close()
}

// Socket is a TCP connection.
struct Socket {
	handle int
mut:
	timeout i64 = -1
	closed  bool
}

// os_error is the OSError for an error code of the system.
fn os_error(code int) IError {
	name, message := describe_error(code)
	return net_error(.os, '[${errno_prefix} ${code}] ${message}', '${name}(${code}, ${value.str_repr(message)})')
}

const errno_prefix = $if windows { 'WinError' } $else { 'Errno' }

// socket_error is Python's own exception for an error code of the system.
pub fn socket_error(code int) IError {
	name, message := describe_error(code)
	return value.new_error(name, '[${errno_prefix} ${code}] ${message}')
}

fn describe_error(code int) (string, string) {
	// Python removes the end of the messages of Windows, too
	message := $if windows { os.get_error_msg(code).trim_right(' .\r\n') } $else { os.get_error_msg(code) }
	name := $if windows {
		match code {
			10061 { 'ConnectionRefusedError' }
			10054 { 'ConnectionResetError' }
			10053 { 'ConnectionAbortedError' }
			10060 { 'TimeoutError' }
			else { 'OSError' }
		}
	} $else {
		match code {
			C.ECONNREFUSED { 'ConnectionRefusedError' }
			C.ECONNRESET { 'ConnectionResetError' }
			C.ECONNABORTED { 'ConnectionAbortedError' }
			C.EPIPE { 'BrokenPipeError' }
			C.ETIMEDOUT { 'TimeoutError' }
			C.EACCES, C.EPERM { 'PermissionError' }
			else { 'OSError' }
		}
	}
	return name, message
}

// send_to connects to a host and sends it some data. The timeout is in milliseconds.
pub fn send_to(host string, port int, data []u8, timeout i64) ! {
	send_all(host, port, data, timeout) or {
		if err is NetError {
			name := err.repr.all_before('(')
			return value.new_error(if name == 'timeout' { 'TimeoutError' } else { name }, err.msg())
		}
		return err
	}
}

fn send_all(host string, port int, data []u8, timeout i64) ! {
	addresses := resolve(host, port) or {
		return value.new_error('gaierror', '[Errno ${err.code()}] ${err.msg().all_after_last(': ')}')
	}
	mut s := connect_socket(addresses, timeout, '', 0)!
	defer {
		s.close()
	}
	s.write(data)!
}

fn timed_out() IError {
	return net_error(.timed_out, 'timed out', "timeout('timed out')")
}

fn would_block(code int) bool {
	return code in [net.error_ewouldblock, net.error_eagain, net.error_einprogress]
}

// resolve returns the addresses of a host. An error has the code of getaddrinfo().
fn resolve(host string, port int) ![]net.Addr {
	name := if host.contains_u8(`:`) { '[${host}]:${port}' } else { '${host}:${port}' }
	return net.resolve_ipaddrs(name, .unspec, .tcp)
}

// connect_socket tries the addresses of a host one after the other. The error of the last one is the
// one that counts.
fn connect_socket(addresses []net.Addr, timeout i64, source_address string, source_port int) !&Socket {
	mut failure := net_error(.os, 'getaddrinfo returns an empty list', "OSError('getaddrinfo returns an empty list')")
	for address in addresses {
		return connect_address(address, timeout, source_address, source_port) or {
			failure = err
			continue
		}
	}
	return failure
}

fn connect_address(address net.Addr, timeout i64, source_address string, source_port int) !&Socket {
	mut tcp := net.new_tcp_socket(address.family()) or { return os_error(err.code()) }
	mut s := &Socket{
		handle:  tcp.handle
		timeout: timeout
	}
	net.set_blocking(s.handle, false) or {
		s.close()
		return os_error(err.code())
	}
	if source_address != '' || source_port != 0 {
		s.bind(address.family(), source_address, source_port) or {
			s.close()
			return err
		}
	}
	s.connect(address) or {
		s.close()
		return err
	}
	return s
}

fn (s &Socket) bind(family net.AddrFamily, address string, port int) ! {
	locals := resolve(if address == '' { '0.0.0.0' } else { address }, port) or {
		return net_error(.os, '[Errno ${err.code()}] ${err.msg().all_after_last(': ')}', '')
	}
	for local in locals {
		if local.family() == family {
			if C.bind(s.handle, voidptr(&local), local.len()) != 0 {
				return os_error(net.error_code())
			}
			return
		}
	}
	return net_error(.os, '[Errno -9] Address family for hostname not supported', '')
}

fn (s &Socket) connect(address net.Addr) ! {
	if C.connect(s.handle, voidptr(&address), address.len()) == 0 {
		return
	}
	code := net.error_code()
	if !would_block(code) {
		return os_error(code)
	}
	if !wait_socket(s.handle, true, s.timeout)! {
		return timed_out()
	}
	mut failure := i32(0)
	mut size := u32(sizeof(i32))
	if C.getsockopt(s.handle, C.SOL_SOCKET, C.SO_ERROR, voidptr(&failure), &size) != 0 {
		return os_error(net.error_code())
	}
	if failure != 0 {
		return os_error(int(failure))
	}
}

fn (mut s Socket) set_timeout(ms i64) {
	s.timeout = ms
}

fn (s &Socket) idle() bool {
	return !s.closed && !(wait_socket(s.handle, false, 0) or { true })
}

fn (mut s Socket) read(mut buf []u8) !int {
	for {
		n := int(C.recv(s.handle, buf.data, uint(buf.len), 0))
		if n >= 0 {
			return n
		}
		code := net.error_code()
		if would_block(code) {
			if !wait_socket(s.handle, false, s.timeout)! {
				return timed_out()
			}
		} else if code != net.error_eintr {
			return os_error(code)
		}
	}
	return 0
}

fn (mut s Socket) write(data []u8) ! {
	mut sent := 0
	for sent < data.len {
		n := int(C.send(s.handle, unsafe { &u8(data.data) + sent }, uint(data.len - sent), net.msg_nosignal))
		if n >= 0 {
			sent += n
			continue
		}
		code := net.error_code()
		if would_block(code) {
			if !wait_socket(s.handle, true, s.timeout)! {
				return timed_out()
			}
		} else if code != net.error_eintr {
			return os_error(code)
		}
	}
}

fn (mut s Socket) close() {
	if !s.closed {
		s.closed = true
		net.close(s.handle) or {}
	}
}
