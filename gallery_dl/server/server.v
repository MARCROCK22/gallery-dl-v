// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Background IPC Server: a gallery-dl process that waits for the URLs which others send to it.
module server

import encoding.binary
import net
import sync
import time
import gallery_dl.config
import gallery_dl.exception
import gallery_dl.expr
import gallery_dl.http
import gallery_dl.interrupt
import gallery_dl.logging
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, v }

const log = logging.get_logger('server')

struct Options {
	host    string
	port    int
	key     string
	timeout ?f64 // seconds; none waits forever
}

fn options() !Options {
	timeout := config.get(['server'], 'timeout')
	return Options{
		host:    config.get(['server'], 'host', v('127.0.0.1')).to_str()!
		port:    int(config.get(['server'], 'port', v(64696)).to_int()!.int())
		key:     config.get(['server'], 'key', v('gallery_dl')).to_str()!
		timeout: if timeout.is_none() || timeout.to_f64()! < 0 { none } else { timeout.to_f64()! }
	}
}

fn (o &Options) address() string {
	return if o.host.contains(':') { '[${o.host}]:${o.port}' } else { '${o.host}:${o.port}' }
}

// InputManager has the URLs that were received: upstream's queue.
@[heap]
pub struct InputManager {
	options Options
mut:
	mutex   &sync.Mutex = sync.new_mutex()
	urls    []string
	closed  bool
	index   int
	pformat string
}

fn (mut m InputManager) put(url string) {
	m.mutex.lock()
	defer {
		m.mutex.unlock()
	}
	m.urls << url
}

fn (mut m InputManager) close() {
	m.mutex.lock()
	defer {
		m.mutex.unlock()
	}
	m.closed = true
}

// take gives the next URL and how many come after it. `done` tells that there will be none.
fn (mut m InputManager) take() (string, int, bool) {
	m.mutex.lock()
	defer {
		m.mutex.unlock()
	}
	if m.urls.len == 0 {
		return '', 0, m.closed
	}
	url := m.urls[0]
	m.urls.delete(0)
	return url, m.urls.len, false
}

// progress sets the message for each URL ("output.progress"): `pformat` is True or a format string.
pub fn (mut m InputManager) progress(pformat Value) {
	m.pformat = if pformat == v(true) && pformat.is_bool() {
		'[{current}/{total}] {url}'
	} else {
		pformat.str()
	}
}

// next goes on to the next URL.
pub fn (mut m InputManager) next() {
	m.index++
}

// current waits for a URL. There is none after the server has ended, or when none has come for the time
// of the option 'timeout'.
pub fn (mut m InputManager) current() !(string, bool) {
	start := time.sys_mono_now()
	for {
		interrupt.check()!
		url, left, done := m.take()
		if url != '' {
			if m.pformat != '' {
				log.info(expr.str_format_map(m.pformat, value.dict({
					'total':   v(m.index + left + 1)
					'current': v(m.index + 1)
					'url':     v(url)
				}))!)
			}
			return url, true
		}
		if done {
			return '', false
		}
		if timeout := m.options.timeout {
			if f64(time.sys_mono_now() - start) / 1e9 >= timeout {
				return '', false
			}
		}
		time.sleep(50 * time.millisecond)
	}
	return '', false
}

// start starts the server in the background.
pub fn start() !&InputManager {
	log.info('Starting IPC Server')

	mut m := &InputManager{
		options: options()!
	}
	spawn listen(mut m)
	return m
}

// listen accepts data from subsequent gallery-dl processes.
fn listen(mut m InputManager) {
	address := m.options.address()
	mut listener := open(address) or {
		log.error('${exception.name(err)}: ${err.msg()}')
		m.close()
		return
	}
	log.info('Listening on ${m.options.host}:${m.options.port}')

	for {
		mut con := listener.accept() or { continue }
		receive(mut con, mut m) or {
			// upstream's thread ends here, and the program waits for nothing
			log.debug('${exception.name(err)}: ${err.msg()}')
		}
		con.close() or {}
	}
}

fn open(address string) !&net.TcpListener {
	net.resolve_ipaddrs(address, .ip, .tcp) or {
		return value.new_error('gaierror', '[Errno ${err.code()}] ${err.msg().all_after_last(': ')}')
	}
	return net.listen_tcp(.ip, address) or { return http.socket_error(err.code()) }
}

fn receive(mut con net.TcpConn, mut m InputManager) ! {
	key := m.options.key.bytes()
	header := read(mut con, key.len + 4)!
	if header.len < key.len || header[..key.len] != key {
		return
	}
	if header.len < key.len + 4 {
		return value.new_error('error', 'unpack requires a buffer of 4 bytes')
	}
	size := int(binary.big_endian_u32(header[key.len..]))
	data := util.json_loads(text.decode_utf8(read(mut con, size)!)!)!
	if !data.truthy() {
		return
	}

	if data.is_list() && data.len() != 1 {
		urls := data.strings()
		log.info('Received ${urls.len} URLs:\n  ${urls.join('\n  ')}')
		for url in urls {
			m.put(url)
		}
		return
	}
	url := (if data.is_list() { data.idx(0)! } else { data }).to_str()!
	log.info('Received URL: ${url}')
	m.put(url)
}

// read gets `size` bytes, or what there is until the end of the connection.
fn read(mut con net.TcpConn, size int) ![]u8 {
	mut data := []u8{}
	mut buf := []u8{len: 4096}
	for data.len < size {
		left := size - data.len
		n := con.read(mut buf[..if left < buf.len { left } else { buf.len }]) or { break }
		if n <= 0 {
			break
		}
		data << buf[..n]
	}
	return data
}

// send sends URLs to the server, and tells whether that worked.
pub fn send(urls []string) !bool {
	if urls.len == 1 {
		log.info('Sending URL to Server')
	} else {
		log.info('Sending ${urls.len} URLs to Server')
	}

	o := options()!
	payload := util.json_dumps(v(urls)).bytes()
	mut data := o.key.bytes()
	data << binary.big_endian_get_u32(u32(payload.len))
	data << payload
	http.send_to(o.host, o.port, data, 500) or {
		log.error('${exception.name(err)}: ${err.msg()}')
		return false
	}
	return true
}
