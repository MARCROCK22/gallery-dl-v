// Ctrl+C: what is Python's KeyboardInterrupt.
//
// Python raises it wherever the program is. Here the signal is only remembered, and what waits or
// loops for long calls check(), which makes an error of it. It stays until take(), so that the
// error comes again if someone ignores it. A second Ctrl+C ends the program at once.
module interrupt

import os
import gallery_dl.value

@[heap]
struct State {
mut:
	pending bool
}

const state = &State{}

fn on_signal(signum os.Signal) {
	mut s := unsafe { state }
	if s.pending {
		exit(1)
	}
	s.pending = true
}

// install makes Ctrl+C an error.
pub fn install() {
	os.signal_opt(.int, on_signal) or {}
	end_calls()
}

// set is what the signal does.
pub fn set() {
	mut s := unsafe { state }
	s.pending = true
}

// is_set tells whether the user has pressed Ctrl+C.
pub fn is_set() bool {
	return state.pending
}

// check is an error when the user has pressed Ctrl+C.
pub fn check() ! {
	if state.pending {
		return value.new_error('KeyboardInterrupt', '')
	}
}

// take forgets a Ctrl+C, and tells whether there was one.
pub fn take() bool {
	mut s := unsafe { state }
	pending := s.pending
	s.pending = false
	return pending
}
