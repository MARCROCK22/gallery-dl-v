module value

import os

// os_error is the exception that Python has for a failed system call with a path; `errno` is C's.
pub fn os_error(errno int, path string) IError {
	return new_error(os_error_name(errno), '[Errno ${errno}] ${os.posix_get_error_msg(errno)}: ${str_repr(path)}')
}

// errno_error is the exception that Python has for a failed system call without a path.
pub fn errno_error(errno int) IError {
	return new_error(os_error_name(errno), '[Errno ${errno}] ${os.posix_get_error_msg(errno)}')
}

fn os_error_name(errno int) string {
	return match errno {
		1, 13 { 'PermissionError' }
		2 { 'FileNotFoundError' }
		4 { 'InterruptedError' }
		17 { 'FileExistsError' }
		20 { 'NotADirectoryError' }
		21 { 'IsADirectoryError' }
		32 { 'BrokenPipeError' }
		else { 'OSError' }
	}
}
