module interrupt

import os

#include <signal.h>

fn C.siginterrupt(sig int, flag int) int

// end_calls makes a Ctrl+C end what the program waits for, such as input on the terminal.
fn end_calls() {
	C.siginterrupt(int(os.Signal.int), 1)
}

// ignore_pipe makes a write to a pipe that nobody reads an error, as in Python. It is not so in the
// programs that this one starts.
pub fn ignore_pipe() {
	os.signal_opt(.pipe, nothing) or {}
}

fn nothing(_ os.Signal) {}
