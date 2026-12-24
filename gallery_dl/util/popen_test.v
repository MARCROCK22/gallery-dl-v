module util

import os
import time
import gallery_dl.dt
import gallery_dl.interrupt
import gallery_dl.value

fn popen_error(a PopenArgs) string {
	popen(a) or { return '${value.error_name(err)}: ${err.msg()}' }
	return ''
}

fn run(a PopenArgs) !int {
	mut p := popen(a)!
	return p.wait()!
}

fn test_shell_quote() {
	for s, quoted in {
		'':                      "''"
		'abc':                   'abc'
		'a b':                   "'a b'"
		"it's":                  '\'it\'"\'"\'s\''
		'a/b.c-d_e@f%g+h=i:j,k': 'a/b.c-d_e@f%g+h=i:j,k'
		'é':                     "'é'"
		'a\nb':                  "'a\nb'"
		r'$x':                   r"'$x'"
		'~/a':                   "'~/a'"
		'a"b':                   '\'a"b\''
		'foo;bar':               "'foo;bar'"
		"''":                    '\'\'"\'"\'\'"\'"\'\''
		r'a\b':                  r"'a\b'"
	} {
		assert shell_quote(s) == quoted
	}
}

fn test_list2cmdline() {
	assert list2cmdline(['a', 'b c']) == 'a "b c"'
	assert list2cmdline([r'a\', r'b\ c\']) == r'a\ "b\ c\\"'
	assert list2cmdline(['a"b', r'c\"d']) == r'a\"b c\\\"d'
	assert list2cmdline(['', '']) == '"" ""'
	assert list2cmdline(['a\tb']) == '"a\tb"'
	assert list2cmdline([r'a\\b']) == r'a\\b'
	assert list2cmdline([r'a\\"b']) == r'a\\\\\"b'
	assert list2cmdline(['x', 'é f']) == 'x "é f"'
}

fn test_set_popen() {
	seen := value.new_list()
	set_popen(fn [seen] (a PopenArgs) !&Popen {
		seen.extend(value.v(a.args))
		return mock_popen(fn () !int {
			return 7
		})
	})
	assert run(args: ['a', 'b'])! == 7
	assert seen.repr() == "['a', 'b']"
	set_popen(none)
}

fn test_exit_status() {
	$if windows {
		return
	}
	assert run(args: ['true'])! == 0
	assert run(args: ['/bin/sh', '-c', 'exit 3'])! == 3
	assert run(args: ['sh', '-c', r'kill -9 $$'])! == -9
	assert run(args: ['exit 4'], shell: true)! == 4
	assert run(args: [''], shell: true)! == 0
	mut p := popen(args: ['exit 5'], shell: true)!
	assert p.pid > 0
	mut status := p.wait()!
	assert status == 5
	status = p.wait()!
	assert status == 5
}

fn test_errors() {
	assert popen_error(args: []) == 'IndexError: list index out of range'
	assert popen_error(args: ['a\0b']) == 'ValueError: embedded null byte'
	$if windows {
		return
	}
	assert popen_error(args: ['/nonexistent/x']) == "FileNotFoundError: [Errno 2] No such file or directory: '/nonexistent/x'"
	assert popen_error(args: ['nonexistent-xyz']) == "FileNotFoundError: [Errno 2] No such file or directory: 'nonexistent-xyz'"
	assert popen_error(args: ['/etc']) == "PermissionError: [Errno 13] Permission denied: '/etc'"
	assert popen_error(args: ['']) == "PermissionError: [Errno 13] Permission denied: ''"
}

fn test_arguments() {
	$if windows {
		return
	}
	dir := os.join_path(os.temp_dir(), 'gdl_popen_${os.getpid()}')
	os.mkdir_all(dir)!
	defer {
		os.rmdir_all(dir) or {}
	}
	out := os.join_path(dir, 'out')
	os.setenv('GDL_POPEN', 'été', true)
	assert run(
		args: ['sh', '-c', r'printf "%s|" "$@" "$GDL_POPEN" > "$0"', out, 'a b', '', "'", 'é']
	)! == 0
	assert os.read_file(out)! == "a b||'|é|été|"

	// the output of the program goes to /dev/null
	assert run(
		args:    ['sh', '-c',
			r'readlink /proc/self/fd/1 /proc/self/fd/2 > "$0"; [ -c /proc/self/fd/1 ] || exit 1; readlink "/proc/$$/fd/2" >> "$0"',
			out]
		devnull: true
	)! == 0
	assert os.read_file(out)!.ends_with('/dev/null\n')

	// it has no other files than the standard ones
	mut fp := os.create(os.join_path(dir, 'inherited'))!
	C.fcntl(fp.fd, C.F_SETFD, voidptr(0))
	assert run(args: ['ls -l /proc/$$/fd > "${out}"'.replace('$$', '\$\$')], shell: true)! == 0
	assert !os.read_file(out)!.contains('inherited')
	fp.close()

	session := r'[ "$(ps -o sid= -p $$ | tr -d " ")" = $$ ]'
	assert run(args: [session], shell: true, start_new_session: true)! == 0
	assert run(args: [session], shell: true)! == 1
}

fn test_async() {
	$if windows {
		return
	}
	start := time.sys_mono_now()
	p := popen(args: ['sleep', '0.3'])!
	assert time.sys_mono_now() - start < 300_000_000
	time.sleep(600 * time.millisecond)
	// it is a zombie until the next one is started
	assert os.exists('/proc/${p.pid}')
	assert run(args: ['true'])! == 0
	assert !os.exists('/proc/${p.pid}')
}

fn test_interrupt() {
	$if windows {
		return
	}
	number := interrupt.signal_number('SIGUSR1') or { panic('') }
	interrupt.handle(number, fn () ! {
		return value.new_error('RuntimeError', 'usr1')
	})!
	assert run(args: ['true'])! == 0
	assert run(args: ['sleep 0.1; exit 6'], shell: true)! == 6
	start := time.sys_mono_now()
	run(args: [r'kill -USR1 $PPID; exec sleep 5'], shell: true) or {
		assert err.msg() == 'usr1'
		assert time.sys_mono_now() - start < 2_000_000_000
		interrupt.set()
		dt.sleep(5)
		assert time.sys_mono_now() - start < 3_000_000_000
		assert interrupt.take()
		return
	}
	assert false
}
