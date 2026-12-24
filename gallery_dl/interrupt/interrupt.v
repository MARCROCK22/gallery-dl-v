// Errors that come from somewhere else than the code that is running: a Ctrl+C, which is Python's
// KeyboardInterrupt, the handlers of signals, and the actions of log messages.
//
// Python raises them wherever the program is. Here they are only remembered, and what waits or loops
// for long, or does something that Python would no longer have done, calls check(), which returns them.
module interrupt

import os
import gallery_dl.value

// Handler is what is done about a signal.
pub type Handler = fn () !

const max_signals = 65

@[heap]
struct State {
mut:
	pending  bool // Ctrl+C
	raised   bool
	fault    IError = none
	arrived  bool // one of the signals
	signals  [max_signals]bool
	handlers map[int]Handler
	active   bool
}

const state = &State{}

fn on_interrupt(signum os.Signal) {
	mut s := unsafe { state }
	if s.pending {
		exit(1)
	}
	s.pending = true
}

// on_signal is only async-signal-safe because it does nothing but to set flags.
fn on_signal(signum os.Signal) {
	mut s := unsafe { state }
	s.signals[int(signum)] = true
	s.arrived = true
}

// install makes Ctrl+C an error. A second Ctrl+C ends the program at once.
pub fn install() {
	mut s := unsafe { state }
	s.active = true
	os.signal_opt(.int, on_interrupt) or {}
	end_calls()
}

// set is what a Ctrl+C does.
pub fn set() {
	mut s := unsafe { state }
	s.pending = true
}

// take forgets a Ctrl+C, and tells whether there was one.
pub fn take() bool {
	mut s := unsafe { state }
	pending := s.pending
	s.pending = false
	return pending
}

// raise makes the next check() return an error. If there is one already, nothing after it would have
// happened in Python, and it stays.
pub fn raise(err IError) {
	mut s := unsafe { state }
	if !s.raised {
		s.raised = true
		s.fault = err
	}
}

// is_raised tells whether raise() was called, and check() was not since then.
pub fn is_raised() bool {
	return state.raised
}

// is_set tells whether check() would return an error.
pub fn is_set() bool {
	run_handlers()
	return state.raised || state.pending
}

// is_active tells whether there is any handler for a signal, so that what waits for something has to
// look at is_set() from time to time.
pub fn is_active() bool {
	return state.active
}

// check runs the handlers of the signals that have arrived. It returns the error of raise() once, and
// after a Ctrl+C a KeyboardInterrupt until take(), so that this comes again if someone ignores it.
pub fn check() ! {
	run_handlers()
	mut s := unsafe { state }
	if s.raised {
		err := s.fault
		s.raised = false
		s.fault = none
		return err
	}
	if s.pending {
		return value.new_error('KeyboardInterrupt', '')
	}
}

fn run_handlers() {
	mut s := unsafe { state }
	// as in Python, handlers run in the main thread
	if !s.arrived || !os.is_main_thread() {
		return
	}
	s.arrived = false
	for number in 1 .. max_signals {
		if !s.signals[number] {
			continue
		}
		s.signals[number] = false
		handler := s.handlers[number] or { continue }
		handler() or {
			raise(err)
			// the others run at the next opportunity
			s.arrived = true
			return
		}
	}
}

// --------------------------------------------------------------------
// signal.signal()

// signal_number is the number of a signal: getattr(signal, name).
pub fn signal_number(name string) ?int {
	number := match name {
		'SIGINT' { int(os.Signal.int) }
		'SIGILL' { int(os.Signal.ill) }
		'SIGFPE' { int(os.Signal.fpe) }
		'SIGSEGV' { int(os.Signal.segv) }
		'SIGTERM' { int(os.Signal.term) }
		'SIGABRT' {
			$if windows {
				22
			} $else {
				int(os.Signal.abrt)
			}
		}
		else { platform_signal(name) }
	}
	// those that the platform does not have are negative
	return if number > 0 && number < max_signals { number } else { none }
}

fn platform_signal(name string) int {
	$if windows {
		return if name == 'SIGBREAK' { 21 } else { 0 }
	} $else {
		$if linux {
			match name {
				'SIGRTMIN' { return 34 }
				'SIGRTMAX' { return 64 }
				'SIGSTKFLT' { return int(os.Signal.stkflt) }
				'SIGPWR' { return int(os.Signal.pwr) }
				'SIGPOLL' { return int(os.Signal.poll) }
				'SIGCLD' { return int(os.Signal.chld) }
				else {}
			}
		} $else {
			match name {
				'SIGEMT' { return 7 }
				'SIGINFO' { return 29 }
				'SIGIO' { return 23 }
				else {}
			}
		}
		return int(match name {
			'SIGHUP' { os.Signal.hup }
			'SIGQUIT' { os.Signal.quit }
			'SIGTRAP' { os.Signal.trap }
			'SIGIOT' { os.Signal.abrt }
			'SIGBUS' { os.Signal.bus }
			'SIGKILL' { os.Signal.kill }
			'SIGUSR1' { os.Signal.usr1 }
			'SIGUSR2' { os.Signal.usr2 }
			'SIGPIPE' { os.Signal.pipe }
			'SIGALRM' { os.Signal.alrm }
			'SIGCHLD' { os.Signal.chld }
			'SIGCONT' { os.Signal.cont }
			'SIGSTOP' { os.Signal.stop }
			'SIGTSTP' { os.Signal.tstp }
			'SIGTTIN' { os.Signal.ttin }
			'SIGTTOU' { os.Signal.ttou }
			'SIGURG' { os.Signal.urg }
			'SIGXCPU' { os.Signal.xcpu }
			'SIGXFSZ' { os.Signal.xfsz }
			'SIGVTALRM' { os.Signal.vtalrm }
			'SIGPROF' { os.Signal.prof }
			'SIGWINCH' { os.Signal.winch }
			'SIGIO' { os.Signal.poll }
			'SIGSYS' { os.Signal.sys }
			else { return 0 }
		})
	}
}

// handle sets what is done about a signal: signal.signal(number, handler).
pub fn handle(number int, handler Handler) ! {
	mut s := unsafe { state }
	s.active = true
	s.handlers[number] = handler
	os.signal_opt(unsafe { os.Signal(number) }, on_signal) or { return signal_error(err) }
}

// ignore makes a signal have no effect: signal.signal(number, signal.SIG_IGN).
pub fn ignore(number int) ! {
	os.signal_opt(unsafe { os.Signal(number) }, unsafe { os.SignalHandler(voidptr(C.SIG_IGN)) }) or {
		return signal_error(err)
	}
}

fn signal_error(err IError) IError {
	return value.new_error('OSError', '[Errno ${err.code()}] ${os.posix_get_error_msg(err.code())}')
}
