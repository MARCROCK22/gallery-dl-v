module interrupt

import os

#include <signal.h>

fn C.siginterrupt(sig int, flag int) int
fn C.sigaction(signum int, action &C.sigaction, old &C.sigaction) int

@[typedef]
struct C.sigset_t {}

struct C.sigaction {
	sa_handler voidptr
	sa_mask    C.sigset_t
	sa_flags   int
}

// end_calls makes the signal end what the program waits for, such as input on the terminal.
fn end_calls() {
	C.siginterrupt(int(os.Signal.int), 1)
}

// ignore makes a signal do nothing, in the programs that this one starts, too: SIG_IGN.
pub fn ignore(signal os.Signal) {
	mut action := C.sigaction{}
	action.sa_handler = C.SIG_IGN
	C.sigaction(int(signal), &action, unsafe { nil })
}

// ignore_pipe makes a write to a pipe that nobody reads an error, as in Python. It is not so in the
// programs that this one starts.
pub fn ignore_pipe() {
	os.signal_opt(.pipe, nothing) or {}
}

fn nothing(_ os.Signal) {}
