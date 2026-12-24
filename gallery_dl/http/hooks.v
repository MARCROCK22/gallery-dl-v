module http

// Hooks connects this module with the logging and the options of the program.
@[heap]
pub struct Hooks {
pub mut:
	// 1 prints the traffic, like the debuglevel of http.client.
	debuglevel int
	// log takes the debug messages of urllib3's logger, `urllib3.connectionpool`.
	log fn (message string) = no_message
	// warn takes the warnings of urllib3, with the name of their class.
	warn fn (name string, message string) = no_warning
}

fn no_message(_ string) {}

fn no_warning(_ string, _ string) {}

const the_hooks = &Hooks{}

pub fn hooks() &Hooks {
	return unsafe { the_hooks }
}
