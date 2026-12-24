module interrupt

import os
import time
import gallery_dl.value

fn message(err IError) string {
	return '${value.error_name(err)}: ${err.msg()}'
}

fn result() string {
	check() or { return message(err) }
	return ''
}

fn send(name string) {
	number := signal_number(name) or { panic(name) }
	C.kill(i32(os.getpid()), i32(number))
	time.sleep(20 * time.millisecond)
}

fn test_raise() {
	assert result() == ''
	assert !is_set()
	raise(value.new_error('ValueError', 'one'))
	raise(value.new_error('ValueError', 'two'))
	assert is_raised()
	assert is_set()
	assert result() == 'ValueError: one'
	assert !is_raised()
	assert !is_set()
	assert result() == ''
}

fn test_keyboard_interrupt() {
	set()
	assert is_set()
	assert result() == 'KeyboardInterrupt: '
	assert result() == 'KeyboardInterrupt: '
	// what was raised comes first
	raise(value.new_error('ValueError', 'one'))
	assert result() == 'ValueError: one'
	assert result() == 'KeyboardInterrupt: '
	assert take()
	assert !take()
	assert result() == ''
}

fn test_signal_number() {
	assert signal_number('SIGINT') or { 0 } == 2
	assert signal_number('SIGTERM') or { 0 } == 15
	assert signal_number('sigterm') == none
	assert signal_number('TERM') == none
	assert signal_number('SIGFOO') == none
	assert signal_number('') == none
	$if linux {
		assert signal_number('SIGUSR1') or { 0 } == 10
		assert signal_number('SIGCHLD') or { 0 } == 17
		assert signal_number('SIGIO') or { 0 } == 29
		assert signal_number('SIGPWR') or { 0 } == 30
		assert signal_number('SIGRTMAX') or { 0 } == 64
		assert signal_number('SIGINFO') == none
	}
}

fn test_signals() {
	$if windows {
		return
	}
	install()
	assert is_active()
	send('SIGINT')
	assert result() == 'KeyboardInterrupt: '
	assert take()

	seen := value.new_list()
	usr1 := signal_number('SIGUSR1') or { panic('') }
	usr2 := signal_number('SIGUSR2') or { panic('') }
	handle(usr1, fn [seen] () ! {
		seen.push('usr1')
	})!
	handle(usr2, fn [seen] () ! {
		seen.push('usr2')
		return value.new_error('RuntimeError', 'usr2')
	})!
	send('SIGUSR1')
	assert seen.len() == 0
	assert !is_set()
	assert seen.repr() == "['usr1']"
	assert result() == ''

	send('SIGUSR2')
	send('SIGUSR1')
	assert result() == 'RuntimeError: usr2'
	assert result() == ''
	assert seen.repr() == "['usr1', 'usr1', 'usr2']"

	ignore(usr1)!
	send('SIGUSR1')
	assert result() == ''
	assert seen.len() == 3

	handle(9, fn () ! {}) or {
		assert message(err) == 'OSError: [Errno 22] Invalid argument'
		return
	}
	assert false
}
