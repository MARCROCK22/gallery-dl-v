module python

import os
import gallery_dl.exception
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
	for {
		if i := parts.last().index('\n') {
			last := parts.pop()
			s.unread = last[i + 1..]
			return parts.join('') + last[..i]
		}
		chunk, n := os.fd_read(s.output, 65536)
		if n <= 0 {
			break
		}
		parts << chunk
	}
	os.fd_close(s.input)
	os.fd_close(s.output)
	s.process.wait()
	s.broken = 'python3 has ended with status ${s.process.code}'
	return new_error('RuntimeError', s.broken)
}

// request calls one of the server's functions.
fn (mut s Server) request(name string, args []Value) !Value {
	if s.broken != '' {
		return new_error('RuntimeError', s.broken)
	}
	if isnil(s.process) {
		s.start()!
	}

	mut codec := Codec{}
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
		result := codec.decode(reply.get('r'))!
		codec.apply(reply.get('c').arr())!
		if reply.has('e') {
			return raised(reply.get('e'))
		}
		return result
	}
	return error('')
}

// raised is the error for an exception of Python's.
fn raised(e Value) IError {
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
	return new_error(name, e.get('message').s)
}
