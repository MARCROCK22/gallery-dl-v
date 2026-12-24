module python

import os
import gallery_dl.exception
import gallery_dl.interrupt
import gallery_dl.logging
import gallery_dl.value { Value, dict, new_error, v }

const server_source = $embed_file('server.py').to_string()
const exception_source = $embed_file('exception.py').to_string()

// boot runs the server. The current directory is no place to import modules from, not even those of
// the server.
const boot = '
import sys
if sys.path[0] == "":
    del sys.path[0]
import os

def channel(number, mode):
    number = int(number)
    if os.name == "nt":
        import msvcrt
        number = msvcrt.open_osfhandle(number, os.O_RDWR)
    else:
        os.set_inheritable(number, False)
    return os.fdopen(number, mode)

requests = channel(sys.argv[1], "rb")
output = channel(sys.argv[2], "wb")
sys.argv = sys.argv[3:]
exec(compile(eval(requests.readline()), "gallery-dl", "exec"))
main(requests, output, eval(requests.readline()))
'

// Server is the python3 process. It ends with this one, when it can read no more requests.
@[heap]
struct Server {
mut:
	process &os.Process = unsafe { nil }
	input   int // where the requests go
	output  int
	unread  string
	broken  string // why there is no process anymore
	// Python knows by a number what only this side can do something with, such as functions. Those of
	// a request are gone after it, unless keep() has them.
	objects map[int]Value
	kept    map[int]Value
	numbers map[voidptr]int // of those in `kept`
	last    int
	errors  map[int]IError // of functions that Python has called
	// interrupted is set when Python knows that the user has pressed Ctrl+C.
	interrupted bool
}

const server = &Server{}

fn find_python() !string {
	for name in ['python3', 'python'] {
		$if !windows {
			if name == 'python' {
				break
			}
		}
		return os.find_abs_path_of_executable(name) or { continue }
	}
	return new_error('ImportError', 'python3 is needed to run Python code, and it is not installed')
}

fn (mut s Server) start() ! {
	path := find_python()!
	requests := os.pipe()!
	replies := os.pipe()!
	keep_from_children(requests.write_fd)
	keep_from_children(replies.read_fd)

	s.process = os.new_process(path)
	mut args := ['-c', boot, for_child(requests.read_fd), for_child(replies.write_fd)]
	args << os.args
	s.process.set_args(args)
	s.process.run()
	os.fd_close(requests.read_fd)
	os.fd_close(replies.write_fd)
	s.input = requests.write_fd
	s.output = replies.read_fd

	// as in Python, where writing to a process that has ended is an error and not the end
	$if !windows {
		os.signal_opt(.pipe, fn (_ os.Signal) {})!
	}
	for source in [server_source, exception_source] {
		os.fd_write(s.input, value.json_dumps(v(source)) + '\n')
	}
}

fn (mut s Server) read_line() !string {
	mut parts := [s.unread]
	mut buf := []u8{len: 65536}
	for {
		if i := parts.last().index('\n') {
			last := parts.pop()
			s.unread = last[i + 1..]
			return parts.join('') + last[..i]
		}
		if interrupt.is_set() && !s.interrupted {
			s.interrupted = true
			os.fd_write(s.input, '{"interrupt":true}\n')
		}
		// os.fd_read() goes on after a signal
		n := int(C.read(s.output, buf.data, buf.len))
		if n < 0 && C.errno == C.EINTR {
			continue
		}
		if n <= 0 {
			break
		}
		parts << buf[..n].bytestr()
	}
	os.fd_close(s.input)
	os.fd_close(s.output)
	s.process.wait()
	s.broken = 'python3 has ended with status ${s.process.code}'
	return new_error('RuntimeError', s.broken)
}

// number_of is a new number for an object, or the one that it keeps.
fn (mut s Server) number_of(x Value) int {
	if n := s.numbers[x.ref] {
		return n
	}
	s.last++
	s.objects[s.last] = x
	return s.last
}

fn (s &Server) object(number int) Value {
	return s.objects[number] or { s.kept[number] or { value.none_ } }
}

fn (mut s Server) keep(x Value) {
	s.last++
	s.kept[s.last] = x
	s.numbers[x.ref] = s.last
}

// forget removes the objects and errors with a number above `first`.
fn (mut s Server) forget(first int) {
	for number in s.objects.keys() {
		if number > first {
			s.objects.delete(number)
		}
	}
	for number in s.errors.keys() {
		if number > first {
			s.errors.delete(number)
		}
	}
}

// answer sends what the function with a number returns, or its error.
fn (mut s Server) answer(number int, args []Value) {
	reply := s.call(number, args) or {
		s.last++
		s.errors[s.last] = err
		new_dict_of('e', dict({
			'name':    v(if err is exception.Exit { 'SystemExit' } else { exception.name(err) })
			'message': v(err.msg())
			'number':  v(s.last)
		}))
	}
	os.fd_write(s.input, value.json_dumps(reply) + '\n')
}

fn (mut s Server) call(number int, args []Value) !Value {
	mut codec := Codec{
		server: s
	}
	func := s.object(number)
	result := func.call(...codec.decode_all(args)!)!
	mut encoder := Codec{
		server: s
	}
	return new_dict_of('r', encoder.encode(result))
}

fn new_dict_of(key string, val Value) Value {
	return dict({
		key: val
	})
}

// request calls one of the server's functions.
fn (mut s Server) request(name string, args []Value) !Value {
	if s.broken != '' {
		return new_error('RuntimeError', s.broken)
	}
	if isnil(s.process) {
		s.start()!
	}

	first := s.last
	s.interrupted = false
	defer {
		s.forget(first)
	}
	mut codec := Codec{
		server: s
	}
	os.fd_write(s.input, value.json_dumps(dict({
		'f': v(name)
		'a': value.list(args.map(codec.encode(it)))
	})) + '\n')
	for {
		reply := value.json_loads(s.read_line()!)!
		if reply.has('log') {
			log := reply.get('log').arr()
			logging.get_logger(log[0].s).log(int(log[1].int()), log[2].s, log[3].s)
			continue
		}
		if reply.has('call') {
			s.answer(int(reply.get('call').int()), reply.get('a').arr())
			continue
		}
		result := codec.decode(reply.get('r'))!
		codec.apply(reply.get('c').arr())!
		if reply.has('e') {
			return s.raised(reply.get('e'))
		}
		return result
	}
	return error('')
}

// raised is the error for an exception of Python's.
fn (s &Server) raised(e Value) IError {
	if e.has('number') {
		number := int(e.get('number').int())
		return s.errors[number] or { new_error('RuntimeError', 'an error of an earlier call') }
	}
	name := e.get('name').s
	if e.has('gallery_dl') {
		if kind := exception.kind_of(name) {
			return &exception.GalleryDLError{
				kind:    kind
				message: e.get('message').s
				target:  e.get('target').s
				depth:   int(e.get('depth').int())
				status:  int(e.get('status').int())
			}
		}
	}
	if e.has('exit') {
		return exception.exit(int(e.get('exit').int()))
	}
	package := e.get('module').s
	return &value.PyError{
		name:      name
		message:   e.get('message').s
		package:   if package == 'builtins' { '' } else { package }
		traceback: e.get('traceback').s
	}
}
