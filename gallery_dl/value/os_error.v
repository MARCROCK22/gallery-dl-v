module value

import os

// os_error is the exception that Python has for a failed system call, with the paths that it got; `errno` is
// C's.
pub fn os_error(errno int, paths ...string) IError {
	name := match errno {
		1, 13 { 'PermissionError' }
		2 { 'FileNotFoundError' }
		4 { 'InterruptedError' }
		17 { 'FileExistsError' }
		20 { 'NotADirectoryError' }
		21 { 'IsADirectoryError' }
		32 { 'BrokenPipeError' }
		else { 'OSError' }
	}
	mut message := '[Errno ${errno}] ${os.posix_get_error_msg(errno)}'
	if paths.len > 0 {
		message += ': ' + paths.map(str_repr(it)).join(' -> ')
	}
	return new_error(name, message)
}
