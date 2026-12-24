// A client of the D-Bus session bus: what the Python module secretstorage uses of jeepney.
// https://dbus.freedesktop.org/doc/dbus-specification.html
module cookies

import encoding.binary
import math
import net
import net.unix
import os
import time
import gallery_dl.value { Value, v }

const method_call = u8(1)
const error_reply = u8(3)
const signal = u8(4)

// the fields of the header of a message
const field_path = 1
const field_interface = 2
const field_member = 3
const field_error_name = 4
const field_reply_serial = 5
const field_destination = 6
const field_signature = 8

struct DBusMessage {
	typ    u8
	fields map[int]Value
	body   []Value
}

// DBusErrorResponse is an error message of the bus or of a service.
struct DBusErrorResponse {
	Error
	name string
	data []Value
}

fn (e &DBusErrorResponse) msg() string {
	data := e.data.map(it.repr()).join(', ')
	return '[${e.name}] (${data}${if e.data.len == 1 { ',' } else { '' }})'
}

struct DBusConnection {
mut:
	conn    &unix.StreamConn = unsafe { nil }
	buffer  []u8
	serial  u32
	signals []DBusMessage // those that came while waiting for a reply
}

// open_dbus_connection connects to the session bus.
fn open_dbus_connection() !DBusConnection {
	address := os.getenv_opt('DBUS_SESSION_BUS_ADDRESS') or {
		return value.new_error('KeyError', "'DBUS_SESSION_BUS_ADDRESS'")
	}
	mut con := DBusConnection{
		conn: connect_unix(get_connectable_address(address)!)!
	}
	con.authenticate() or {
		con.close()
		return err
	}
	con.call('org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus', 'Hello', '') or {
		con.close()
		return err
	}
	return con
}

fn (mut con DBusConnection) close() {
	con.conn.close() or {}
}

// get_connectable_address returns the path of a socket; that of an abstract one starts with \0.
fn get_connectable_address(addresses string) !string {
	mut unsupported_transports := []string{}
	for address in addresses.split(';') {
		transport, info := split_pair(address, ':')!
		mut kv := map[string]string{}
		for x in info.split(',') {
			key, val := split_pair(x, '=')!
			kv[key] = unescape(val)
		}
		if transport != 'unix' {
			if transport !in unsupported_transports {
				unsupported_transports << transport
			}
		} else if path := kv['abstract'] {
			return '\0' + path
		} else if path := kv['path'] {
			return path
		}
	}
	transports := if unsupported_transports.len > 0 {
		'{${unsupported_transports.map(value.str_repr(it)).join(', ')}}'
	} else {
		'set()'
	}
	return value.new_error('RuntimeError', "DBus transports (${transports}) not supported. Supported: ('unix',)")
}

fn split_pair(s string, sep string) !(string, string) {
	i := s.index(sep) or {
		return value.new_error('ValueError', 'not enough values to unpack (expected 2, got 1)')
	}
	return s[..i], s[i + 1..]
}

// unescape replaces the %XX of an address.
fn unescape(s string) string {
	mut result := []u8{cap: s.len}
	mut i := 0
	for i < s.len {
		if s[i] == `%` && i + 2 < s.len && s[i + 1].is_hex_digit() && s[i + 2].is_hex_digit() {
			result << u8(s[i + 1..i + 3].parse_uint(16, 8) or { 0 })
			i += 3
		} else {
			result << s[i]
			i++
		}
	}
	return result.bytestr()
}

fn C.connect(i32, voidptr, u32) i32

fn connect_unix(path string) !&unix.StreamConn {
	if !path.starts_with('\0') {
		return unix.connect_stream(path) or { return socket_error(err) }
	}
	// unix.connect_stream does not know the names of abstract sockets
	handle := net.new_socket_handle(.unix, .tcp, 0) or { return socket_error(err) }
	mut address := []u8{len: 2}
	unsafe {
		*&u16(address.data) = u16(C.AF_UNIX)
	}
	address << path.bytes()
	if C.connect(handle, address.data, u32(address.len)) != 0 {
		err := os.last_error()
		net.close(handle) or {}
		return socket_error(err)
	}
	return &unix.StreamConn{
		sock: *unix.stream_socket_from_handle(handle)!
	}
}

fn socket_error(err IError) IError {
	code := err.code()
	name := match code {
		2 { 'FileNotFoundError' }
		13 { 'PermissionError' }
		32 { 'BrokenPipeError' }
		104 { 'ConnectionResetError' }
		111 { 'ConnectionRefusedError' }
		else { 'OSError' }
	}
	return value.new_error(name, '[Errno ${code}] ${os.posix_get_error_msg(code)}')
}

fn (mut con DBusConnection) send(data []u8) ! {
	con.conn.write(data) or { return socket_error(err) }
}

// receive_some adds what the socket has to the buffer.
fn (mut con DBusConnection) receive_some() ! {
	mut buffer := []u8{len: 4096}
	n := con.conn.read(mut buffer) or {
		if err.code() == net.err_timed_out_code {
			return value.new_error('TimeoutError', 'Did not authenticate in 1.0 seconds')
		}
		// the end of the stream has no code
		return socket_error(if err.code() == 0 { error_with_code('', 104) } else { err })
	}
	con.buffer << buffer[..n]
}

fn (mut con DBusConnection) authenticate() ! {
	con.conn.set_read_timeout(time.second)
	con.send('\0AUTH EXTERNAL ${os.geteuid().str().bytes().hex()}\r\n'.bytes())!
	for !con.buffer.bytestr().contains('\r\n') {
		con.receive_some()!
	}
	line := con.buffer.bytestr().all_before('\r\n')
	con.buffer = []
	if !line.starts_with('OK ') {
		return value.new_error('AuthenticationError', 'Authentication failed. Bus sent: ${value.bytes(line.bytes()).repr()}')
	}
	con.send('BEGIN\r\n'.bytes())!
	// from now on it waits as long as it takes: a prompt waits for the user
	con.conn.set_read_timeout(time.infinite)
}

// call calls a method, waits for its reply, and returns the values of it.
fn (mut con DBusConnection) call(destination string, path string, iface string, member string, signature string, body ...Value) ![]Value {
	con.serial++
	con.send(serialize_call(con.serial, destination, path, iface, member, signature, body))!
	for {
		message := con.receive()!
		if serial := message.fields[field_reply_serial] {
			if serial.int() == con.serial {
				if message.typ == error_reply {
					return &DBusErrorResponse{
						name: message.fields[field_error_name] or { value.none_ }.str()
						data: message.body
					}
				}
				return message.body
			}
		}
		if message.typ == signal {
			con.signals << message
		}
	}
	return []
}

// wait_for_signal returns the values of the next signal with this name from an object.
fn (mut con DBusConnection) wait_for_signal(path string, iface string, member string) ![]Value {
	for {
		for con.signals.len > 0 {
			message := con.signals[0]
			con.signals.delete(0)
			if message.fields[field_path] or { value.none_ } == v(path)
				&& message.fields[field_interface] or { value.none_ } == v(iface)
				&& message.fields[field_member] or { value.none_ } == v(member) {
				return message.body
			}
		}
		message := con.receive()!
		if message.typ == signal {
			con.signals << message
		}
	}
	return []
}

fn (mut con DBusConnection) receive() !DBusMessage {
	for {
		if size := message_size(con.buffer) {
			if con.buffer.len >= size {
				message := parse_message(con.buffer[..size])!
				con.buffer = con.buffer[size..].clone()
				return message
			}
		}
		con.receive_some()!
	}
	return DBusMessage{}
}

// message_size is the size of the message that data starts with, when enough of it is there.
fn message_size(data []u8) ?int {
	if data.len < 16 {
		return none
	}
	mut r := DBusReader{
		data:       data
		big_endian: data[0] == `B`
		pos:        4
	}
	body := int(r.read_uint(4) or { return none })
	r.pos = 12
	fields := int(r.read_uint(4) or { return none })
	return (16 + fields + 7) / 8 * 8 + body
}

fn parse_message(data []u8) !DBusMessage {
	mut r := DBusReader{
		data:       data
		big_endian: data[0] == `B`
		pos:        12
	}
	mut fields := map[int]Value{}
	for field in r.read('a(yv)')!.arr() {
		f := field.arr()
		fields[int(f[0].int())] = f[1].arr()[1]
	}
	r.align(8)
	mut body := []Value{}
	if signature := fields[field_signature] {
		for typ in split_signature(signature.str()) {
			body << r.read(typ)!
		}
	}
	return DBusMessage{
		typ:    data[1]
		fields: fields
		body:   body
	}
}

fn serialize_call(serial u32, destination string, path string, iface string, member string, signature string, body []Value) []u8 {
	return serialize_message(method_call, serial, {
		field_path:        ['o', path]
		field_interface:   ['s', iface]
		field_member:      ['s', member]
		field_destination: ['s', destination]
	}, signature, body)
}

// serialize_message makes a message; a field of its header is its signature and its value.
fn serialize_message(typ u8, serial u32, fields map[int][]string, signature string, body []Value) []u8 {
	mut b := DBusWriter{}
	for i, t in split_signature(signature) {
		b.write(t, body[i])
	}
	mut header := []Value{}
	for field, val in fields {
		header << value.list([v(field),
			variant(val[0], if val[0] == 'u' { v(val[1].int()) } else { v(val[1]) })])
	}
	if signature != '' {
		header << value.list([v(field_signature), variant('g', v(signature))])
	}
	mut w := DBusWriter{
		data: [u8(`l`), typ, 0, 1]
	}
	w.write('u', v(b.data.len))
	w.write('u', v(serial))
	w.write('a(yv)', value.list(header))
	w.align(8)
	w.data << b.data
	return w.data
}

// --------------------------------------------------------------------
// Values: an array, a struct and a dict entry are lists, a variant is a list of its signature and
// its value, and an array of bytes is bytes.

fn variant(signature string, x Value) Value {
	return value.list([v(signature), x])
}

// split_signature splits a signature into its complete types.
fn split_signature(signature string) []string {
	mut types := []string{}
	mut start := 0
	for start < signature.len {
		end := type_end(signature, start)
		types << signature[start..end]
		start = end
	}
	return types
}

fn type_end(signature string, start int) int {
	if start >= signature.len {
		return signature.len
	}
	if signature[start] == `a` {
		return type_end(signature, start + 1)
	}
	if signature[start] in [`(`, `{`] {
		mut i := start + 1
		for i < signature.len && signature[i] !in [`)`, `}`] {
			i = type_end(signature, i)
		}
		return int_min(i + 1, signature.len)
	}
	return start + 1
}

fn alignment(typ string) int {
	return match typ[0] {
		`n`, `q` { 2 }
		`b`, `i`, `u`, `s`, `o`, `a` { 4 }
		`x`, `t`, `d`, `(`, `{` { 8 }
		else { 1 }
	}
}

struct DBusWriter {
mut:
	data []u8
}

fn (mut w DBusWriter) align(n int) {
	for w.data.len % n != 0 {
		w.data << 0
	}
}

fn (mut w DBusWriter) write_uint(x u64, size int) {
	w.align(size)
	for i in 0 .. size {
		w.data << u8(x >> (8 * i))
	}
}

fn (mut w DBusWriter) write(typ string, x Value) {
	match typ[0] {
		`y` {
			w.write_uint(u64(x.int()), 1)
		}
		`n`, `q` {
			w.write_uint(u64(x.int()), 2)
		}
		`b`, `i`, `u` {
			w.write_uint(u64(x.int()), 4)
		}
		`x`, `t` {
			w.write_uint(u64(x.int()), 8)
		}
		`d` {
			w.write_uint(math.f64_bits(x.f64()), 8)
		}
		`s`, `o`, `g` {
			s := x.str()
			w.write_uint(u64(s.len), if typ == 'g' { 1 } else { 4 })
			w.data << s.bytes()
			w.data << 0
		}
		`v` {
			signature := x.arr()[0].str()
			w.write('g', v(signature))
			w.write(signature, x.arr()[1])
		}
		`a` {
			w.write_uint(0, 4)
			size_pos := w.data.len - 4
			w.align(alignment(typ[1..]))
			start := w.data.len
			if typ == 'ay' {
				w.data << x.to_bytes()
			} else {
				for e in x.arr() {
					w.write(typ[1..], e)
				}
			}
			binary.little_endian_put_u32_at(mut w.data, u32(w.data.len - start), size_pos)
		}
		else { // ( and {
			w.align(8)
			for i, t in split_signature(typ[1..typ.len - 1]) {
				w.write(t, x.arr()[i])
			}
		}
	}
}

struct DBusReader {
	data       []u8
	big_endian bool
mut:
	pos int
}

fn (mut r DBusReader) align(n int) {
	r.pos = (r.pos + n - 1) / n * n
}

fn (mut r DBusReader) read_bytes(size u64) ![]u8 {
	if size > u64(r.data.len) || r.pos + int(size) > r.data.len {
		return value.new_error('ValueError', 'D-Bus message ends too early')
	}
	data := r.data[r.pos..r.pos + int(size)].clone()
	r.pos += int(size)
	return data
}

fn (mut r DBusReader) read_uint(size int) !u64 {
	r.align(size)
	mut x := u64(0)
	for i, b in r.read_bytes(u64(size))! {
		x |= u64(b) << (8 * if r.big_endian { size - 1 - i } else { i })
	}
	return x
}

fn (mut r DBusReader) read(typ string) !Value {
	match typ[0] {
		`y` {
			return v(int(r.read_uint(1)!))
		}
		`n` {
			return v(int(i16(r.read_uint(2)!)))
		}
		`q` {
			return v(int(r.read_uint(2)!))
		}
		`b` {
			return v(r.read_uint(4)! != 0)
		}
		`i` {
			return v(int(i32(r.read_uint(4)!)))
		}
		`u`, `h` {
			return v(i64(r.read_uint(4)!))
		}
		`x`, `t` {
			return v(i64(r.read_uint(8)!))
		}
		`d` {
			return v(math.f64_from_bits(r.read_uint(8)!))
		}
		`s`, `o`, `g` {
			size := r.read_uint(if typ == 'g' { 1 } else { 4 })!
			s := decode(r.read_bytes(size)!)!
			r.read_bytes(1)! // \0
			return v(s)
		}
		`v` {
			signature := r.read('g')!.str()
			if signature == '' {
				return value.new_error('ValueError', 'D-Bus variant without a type')
			}
			return variant(signature, r.read(signature)!)
		}
		`a` {
			size := r.read_uint(4)!
			r.align(alignment(typ[1..]))
			if typ == 'ay' {
				return value.bytes(r.read_bytes(size)!)
			}
			end := u64(r.pos) + size
			list := value.new_list()
			for u64(r.pos) < end {
				list.push(r.read(typ[1..])!)
			}
			return list
		}
		else { // ( and {
			r.align(8)
			list := value.new_list()
			for t in split_signature(typ[1..typ.len - 1]) {
				list.push(r.read(t)!)
			}
			return list
		}
	}
}
