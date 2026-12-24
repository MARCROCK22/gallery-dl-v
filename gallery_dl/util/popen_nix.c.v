module util

import os
import gallery_dl.value

#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <sys/wait.h>
#include <unistd.h>

// start_program starts a program. Between fork() and execve() the new process can only make system calls, so
// everything that it needs is there before. What execve() says about the program comes back through a
// pipe.
fn start_program(a PopenArgs) !&Popen {
	mut args := a.args.clone()
	if a.shell {
		args = ['/bin/sh', '-c', args[0]]
	}
	name := args[0]

	mut paths := []string{}
	if name.contains('/') {
		paths << name
	} else {
		for dir in (os.getenv_opt('PATH') or { '/bin:/usr/bin' }).split(':') {
			paths << join_path(dir, name)
		}
	}
	candidates := c_strings(paths)
	argv := c_strings(args)
	mut environment := []string{}
	for key, val in os.environ() {
		environment << '${key}=${val}'
	}
	envp := c_strings(environment)

	mut fds := [2]i32{}
	if C.pipe(&fds[0]) != 0 {
		return value.os_error(C.errno, name)
	}
	C.fcntl(fds[1], C.F_SETFD, voidptr(C.FD_CLOEXEC))
	// close_fds=True
	mut others := []int{}
	for entry in os.ls('/dev/fd') or { [] } {
		fd := entry.int()
		if fd > 2 && fd != fds[1] {
			others << fd
		}
	}

	pid := C.fork()
	if pid == 0 {
		unsafe {
			exec_child(&&char(candidates.data), paths.len, &&char(argv.data), &&char(envp.data), &int(others.data), others.len,
				fds[1], a.devnull, a.start_new_session)
		}
	}
	errno := C.errno
	C.close(fds[1])
	mut failure := i32(errno)
	mut failed := pid < 0
	if !failed {
		mut n := C.read(fds[0], &failure, 4)
		for n < 0 && C.errno == C.EINTR {
			n = C.read(fds[0], &failure, 4)
		}
		failed = n == 4
	}
	C.close(fds[0])
	if failed {
		if pid > 0 {
			status := 0
			C.waitpid(pid, &status, 0)
		}
		return value.os_error(int(failure), name)
	}
	return &Popen{
		pid: int(pid)
	}
}

fn c_strings(strings []string) []&char {
	mut res := []&char{cap: strings.len + 1}
	for s in strings {
		res << &char(s.str)
	}
	res << &char(unsafe { nil })
	return res
}

@[noreturn; unsafe]
fn exec_child(paths &&char, count int, argv &&char, envp &&char, others &int, others_len int, errpipe i32, devnull bool, new_session bool) {
	if devnull {
		fd := C.open(c'/dev/null', C.O_RDWR)
		if fd >= 0 {
			C.dup2(fd, 1)
			C.dup2(fd, 2)
			if fd > 2 {
				C.close(fd)
			}
		}
	}
	for i in 0 .. others_len {
		C.close(unsafe { others[i] })
	}
	// restore_signals=True
	C.signal(C.SIGPIPE, C.SIG_DFL)
	C.signal(C.SIGXFSZ, C.SIG_DFL)
	if new_session {
		C.setsid()
	}
	mut failure := i32(0)
	for i in 0 .. count {
		C.execve(unsafe { paths[i] }, argv, envp)
		if C.errno != C.ENOENT && C.errno != C.ENOTDIR && failure == 0 {
			failure = i32(C.errno)
		}
	}
	if failure == 0 {
		failure = i32(C.errno)
	}
	C.write(errpipe, &failure, 4)
	C._exit(255)
	for {}
}

// poll tells whether the program has ended, and can wait until then.
fn (mut p Popen) poll(block bool) bool {
	if _ := p.returncode {
		return true
	}
	mut status := 0
	mut pid := C.waitpid(p.pid, &status, if block { 0 } else { C.WNOHANG })
	for pid < 0 && C.errno == C.EINTR {
		pid = C.waitpid(p.pid, &status, if block { 0 } else { C.WNOHANG })
	}
	if pid == 0 {
		return false
	}
	// This happens if SIGCLD is set to be ignored or waiting for child processes has otherwise been
	// disabled for our process. This child is dead, we can't get the status.
	p.returncode = if pid < 0 {
		0
	} else if status & 0x7f != 0 {
		-(status & 0x7f)
	} else {
		(status >> 8) & 0xff
	}
	return true
}
