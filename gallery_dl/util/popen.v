module util

import time
import gallery_dl.interrupt
import gallery_dl.value

// subprocess.CREATE_NEW_PROCESS_GROUP
pub const create_new_process_group = u32(0x200)

// PopenArgs are the arguments of subprocess.Popen(), as far as gallery-dl uses them.
@[params]
pub struct PopenArgs {
pub:
	args              []string // the program and its arguments, or a command for the shell
	shell             bool
	devnull           bool // stdout=DEVNULL, stderr=DEVNULL
	creationflags     u32  // on Windows
	start_new_session bool // on everything else
}

// Popen is a program that was started.
@[heap]
pub struct Popen {
pub:
	pid int
mut:
	process    voidptr // the handle on Windows
	returncode ?int
	waiting    ?fn () !int
}

// Launcher starts the programs.
@[heap]
struct Launcher {
mut:
	func ?fn (a PopenArgs) !&Popen
	// running are the programs that were not waited for, whose exit status has to be collected
	running []&Popen
}

const launcher = &Launcher{}

// set_popen makes popen() call another function, for tests. `none` is to start programs again.
pub fn set_popen(func ?fn (a PopenArgs) !&Popen) {
	mut l := unsafe { launcher }
	l.func = func
}

// mock_popen is a program that was never started, for tests; `wait` is its wait().
pub fn mock_popen(wait fn () !int) &Popen {
	return &Popen{
		waiting: wait
	}
}

// popen is util.Popen(args, ...).
pub fn popen(a PopenArgs) !&Popen {
	mut l := unsafe { launcher }
	if func := l.func {
		return func(a)!
	}
	if a.args.len == 0 {
		return value.new_error('IndexError', 'list index out of range')
	}
	for arg in a.args {
		if arg.contains('\0') {
			return value.new_error('ValueError', 'embedded null byte')
		}
	}
	mut running := []&Popen{}
	for p in l.running {
		mut other := unsafe { p }
		if !other.poll(false) {
			running << other
		}
	}
	p := start_program(a)!
	running << p
	l.running = running
	return p
}

// wait returns the exit status of the program, once it has ended. It is negative for a signal.
pub fn (mut p Popen) wait() !int {
	if waiting := p.waiting {
		return waiting()!
	}
	// at most as long as Popen.wait() with a timeout
	mut delay := i64(500_000)
	mut end := u64(0)
	for !p.poll(!interrupt.is_active()) {
		if end == 0 && interrupt.is_set() {
			// a Ctrl+C goes to the program, too: this is how long it has to end
			end = time.sys_mono_now() + 250_000_000
		}
		if end != 0 && time.sys_mono_now() >= end {
			break
		}
		time.sleep(time.Duration(delay))
		delay = if delay >= 25_000_000 { i64(50_000_000) } else { delay * 2 }
	}
	interrupt.check()!
	return p.returncode or { 0 }
}

// shell_quote is Python's shlex.quote(s).
pub fn shell_quote(s string) string {
	if s == '' {
		return "''"
	}
	for c in s {
		if !c.is_alnum() && c !in [`_`, `@`, `%`, `+`, `=`, `:`, `,`, `.`, `/`, `-`] {
			// use single quotes, and put single quotes into double quotes
			// the string $'b is then quoted as '$'"'"'b'
			return "'" + s.replace("'", '\'"\'"\'') + "'"
		}
	}
	return s
}

// list2cmdline is Python's subprocess.list2cmdline(args): a command line that programs of Windows
// split into the same arguments.
pub fn list2cmdline(args []string) string {
	mut res := []u8{}
	for i, arg in args {
		if i > 0 {
			res << ` `
		}
		needquote := arg == '' || arg.contains_any(' \t')
		if needquote {
			res << `"`
		}
		mut backslashes := 0
		for c in arg {
			if c == `\\` {
				// Don't know if we need to double yet.
				backslashes++
				continue
			}
			if c == `"` {
				// Double backslashes.
				backslashes = backslashes * 2 + 1
			}
			res << `\\`.repeat(backslashes).bytes()
			backslashes = 0
			res << c
		}
		// Add remaining backslashes, if any.
		res << `\\`.repeat(if needquote { backslashes * 2 } else { backslashes }).bytes()
		if needquote {
			res << `"`
		}
	}
	return res.bytestr()
}
