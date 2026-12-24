module fs

import os
import gallery_dl.value

fn C.DeleteFileW(&u16) bool

// devnull is os.devnull.
pub const devnull = 'nul'

const movefile_replace_existing = u32(1)

// system_error is the exception for an error code of Windows, with the paths that the function got. Those of
// C have an errno, see value.os_error().
pub fn system_error(code int, paths ...string) IError {
	// the errno that belongs to the code decides the class
	name := match code {
		2, 3, 15, 18, 53, 67, 161, 206 { 'FileNotFoundError' }
		5, 16, 19...36, 65, 82, 83, 108, 132, 158, 167 { 'PermissionError' }
		80, 183 { 'FileExistsError' }
		109, 232 { 'BrokenPipeError' }
		267 { 'NotADirectoryError' }
		else { 'OSError' }
	}
	mut message := '[WinError ${code}] ${os.get_error_msg(code).trim_right(' .\r\n')}'
	if paths.len > 0 {
		message += ': ' + paths.map(value.str_repr(it)).join(' -> ')
	}
	return value.new_error(name, message)
}

// mkdir is os.mkdir(path, mode).
pub fn mkdir(path string, _ u32) ! {
	if !C.CreateDirectory(path.to_wide(), unsafe { nil }) {
		// first of all: the memory for the arguments of a call changes the code
		code := int(C.GetLastError())
		return system_error(code, path)
	}
}

// replace is os.replace(src, dst).
pub fn replace(src string, dst string) ! {
	move(src, dst, movefile_replace_existing)!
}

// rename is os.rename(src, dst). It does not replace a file.
pub fn rename(src string, dst string) ! {
	move(src, dst, 0)!
}

fn move(src string, dst string, flags u32) ! {
	if C.v_os_move_file_ex_w(src.to_wide(), dst.to_wide(), flags) == 0 {
		code := int(C.GetLastError())
		return system_error(code, src, dst)
	}
}

// unlink is os.unlink(path). It removes links to directories, too.
pub fn unlink(path string) ! {
	name := path.to_wide()
	attributes := C.GetFileAttributesW(name)
	link := u32(C.FILE_ATTRIBUTE_DIRECTORY | C.FILE_ATTRIBUTE_REPARSE_POINT)
	ok := if attributes != u32(C.INVALID_FILE_ATTRIBUTES) && attributes & link == link {
		C.RemoveDirectoryW(name)
	} else {
		C.DeleteFileW(name)
	}
	if !ok {
		code := int(C.GetLastError())
		return system_error(code, path)
	}
}

// rmdir is os.rmdir(path).
pub fn rmdir(path string) ! {
	if !C.RemoveDirectoryW(path.to_wide()) {
		code := int(C.GetLastError())
		return system_error(code, path)
	}
}

fn listdir_error(errno int, path string) IError {
	return system_error(match errno {
		2 { 3 }
		13 { 5 }
		20 { 267 }
		else { errno }
	}, path)
}

// stat_error turns the errno of V's functions into the error code that Python gets.
fn stat_error(errno int, path string) IError {
	return system_error(match errno {
		2 {
			head, _ := split(path)
			if head == '' || os.is_dir(head) { 2 } else { 3 }
		}
		13 { 5 }
		else { errno }
	}, path)
}

fn is_separator(c u8) bool {
	return c == `\\` || c == `/`
}

// drive_length is len(os.path.splitdrive(path)[0]).
fn drive_length(path string) int {
	if path.len > 1 && path[1] == `:` {
		return 2
	}
	if path.len < 3 || !is_separator(path[0]) || !is_separator(path[1]) || is_separator(path[2]) {
		return 0
	}
	// \\host\share, and \\?\C:
	mut i := 2
	for i < path.len && !is_separator(path[i]) {
		i++
	}
	if i == path.len || (i + 1 < path.len && is_separator(path[i + 1])) {
		return 0
	}
	i++
	for i < path.len && !is_separator(path[i]) {
		i++
	}
	return i
}
