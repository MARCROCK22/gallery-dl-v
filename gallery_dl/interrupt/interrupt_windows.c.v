module interrupt

import os

fn end_calls() {}

// ignore makes a signal do nothing.
pub fn ignore(signal os.Signal) {
	os.signal_opt(signal, nothing_again) or {}
}

// nothing_again stays the handler: Windows removes it at every signal.
fn nothing_again(signal os.Signal) {
	os.signal_opt(signal, nothing_again) or {}
}

pub fn ignore_pipe() {}
