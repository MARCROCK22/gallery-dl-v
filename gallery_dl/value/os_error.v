module value

import os

// os_error is the exception that Python has for a failed system call with a path; `errno` is C's.
pub fn os_error(errno int, path string) IError {
	name := match errno {
		1, 13 { 'PermissionError' }
		2 { 'FileNotFoundError' }
		17 { 'FileExistsError' }
		20 { 'NotADirectoryError' }
		21 { 'IsADirectoryError' }
		else { 'OSError' }
	}
	return new_error(name, '[Errno ${errno}] ${os.posix_get_error_msg(errno)}: ${str_repr(path)}')
}
