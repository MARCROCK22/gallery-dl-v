module interrupt

import os

// signal_by_name is the signal with a name that Python's module `signal` has: 'SIGTERM'.
pub fn signal_by_name(name string) ?os.Signal {
	signal := match name {
		'SIGABRT', 'SIGIOT' { os.Signal.abrt }
		'SIGFPE' { os.Signal.fpe }
		'SIGILL' { os.Signal.ill }
		'SIGINT' { os.Signal.int }
		'SIGSEGV' { os.Signal.segv }
		'SIGTERM' { os.Signal.term }
		else { return posix_signal(name) }
	}
	return signal
}

fn posix_signal(name string) ?os.Signal {
	$if windows {
		return none
	}
	signal := match name {
		'SIGALRM' { os.Signal.alrm }
		'SIGBUS' { os.Signal.bus }
		'SIGCHLD', 'SIGCLD' { os.Signal.chld }
		'SIGCONT' { os.Signal.cont }
		'SIGHUP' { os.Signal.hup }
		'SIGIO', 'SIGPOLL' { os.Signal.poll }
		'SIGKILL' { os.Signal.kill }
		'SIGPIPE' { os.Signal.pipe }
		'SIGPROF' { os.Signal.prof }
		'SIGPWR' { os.Signal.pwr }
		'SIGQUIT' { os.Signal.quit }
		'SIGSTKFLT' { os.Signal.stkflt }
		'SIGSTOP' { os.Signal.stop }
		'SIGSYS' { os.Signal.sys }
		'SIGTRAP' { os.Signal.trap }
		'SIGTSTP' { os.Signal.tstp }
		'SIGTTIN' { os.Signal.ttin }
		'SIGTTOU' { os.Signal.ttou }
		'SIGURG' { os.Signal.urg }
		'SIGUSR1' { os.Signal.usr1 }
		'SIGUSR2' { os.Signal.usr2 }
		'SIGVTALRM' { os.Signal.vtalrm }
		'SIGWINCH' { os.Signal.winch }
		'SIGXCPU' { os.Signal.xcpu }
		'SIGXFSZ' { os.Signal.xfsz }
		else { return none }
	}
	return if int(signal) > 0 { signal } else { none }
}
