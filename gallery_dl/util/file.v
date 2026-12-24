module util

import os
import gallery_dl.value

// file_error is the exception that Python has for the failure of a function of `os`.
fn file_error(err IError, path string) IError {
	mut errno := err.code()
	$if windows {
		// a few functions have the codes of Win32
		errno = match errno {
			3 { 2 }
			5 { 13 }
			80, 183 { 17 }
			else { errno }
		}
	}
	return value.os_error(errno, path)
}

// is_file_not_found tells whether an error is Python's FileNotFoundError.
pub fn is_file_not_found(err IError) bool {
	return value.error_name(err) == 'FileNotFoundError'
}

// open_file is Python's open(path, mode).
pub fn open_file(path string, mode string) !os.File {
	if path.len == 0 {
		return value.os_error(2, path)
	}
	$if !windows {
		// open() of a directory is only an error when it is for writing
		if os.is_dir(path) {
			return value.os_error(21, path)
		}
	}
	// Python's 'x' is for writing on its own
	return os.open_file(path, if mode.contains('x') { mode + 'w' } else { mode }) or {
		return file_error(err, path)
	}
}

// read_file is `with open(path, encoding="utf-8") as fp: fp.read()`.
pub fn read_file(path string) !string {
	if os.is_dir(path) {
		return value.os_error(21, path)
	}
	return os.read_file(path) or { return file_error(err, path) }
}

// write_file is `with open(path, "w", encoding="utf-8") as fp: fp.write(data)`.
pub fn write_file(path string, data string) ! {
	mut fp := open_file(path, 'wb')!
	defer {
		fp.close()
	}
	if data != '' {
		fp.write_string(data) or { return file_error(err, path) }
	}
}

// lexists tells whether there is something at a path: os.lstat() does not fail.
pub fn lexists(path string) bool {
	os.lstat(path) or { return false }
	return true
}

// makedirs is Python's os.makedirs(path): it is a FileExistsError if there is something at `path`.
pub fn makedirs(path string) ! {
	if path == '' {
		return value.os_error(2, path)
	}
	short := path.trim_right('/${os.path_separator}')
	if short == '' || lexists(short) {
		return value.os_error(17, path)
	}
	os.mkdir_all(path) or { return file_error(err, path) }
}

// makedirs_exist_ok is Python's os.makedirs(path, exist_ok=True).
pub fn makedirs_exist_ok(path string) ! {
	if os.is_dir(path) {
		return
	}
	makedirs(path)!
}

// replace is Python's os.replace(src, dst).
pub fn replace(src string, dst string) ! {
	os.rename(src, dst) or { return file_error(err, src) }
}

// copyfile is Python's shutil.copyfile(src, dst).
pub fn copyfile(src string, dst string) ! {
	mut fsrc := open_file(src, 'rb')!
	defer {
		fsrc.close()
	}
	mut fdst := open_file(dst, 'wb')!
	defer {
		fdst.close()
	}
	mut buf := []u8{len: 65536}
	for {
		n := fsrc.read(mut buf) or { break }
		if n <= 0 {
			break
		}
		fdst.write(buf[..n]) or { return file_error(err, dst) }
	}
}

// unlink is Python's os.unlink(path).
pub fn unlink(path string) ! {
	os.rm(path) or { return file_error(err, path) }
}

// basename is Python's os.path.basename(path).
pub fn basename(path string) string {
	return path[last_separator(path) + 1..]
}

// dirname is Python's os.path.dirname(path).
pub fn dirname(path string) string {
	head := path[..last_separator(path) + 1]
	short := head.trim_right('/${os.path_separator}')
	return if short == '' { head } else { short }
}

fn last_separator(path string) int {
	mut i := path.len - 1
	for i >= 0 && path[i] !in [`/`, os.path_separator[0]] {
		i--
	}
	return i
}

// join_path is Python's os.path.join(a, b).
pub fn join_path(a string, b string) string {
	if a == '' || os.is_abs_path(b) {
		return b
	}
	return if a[a.len - 1] in [`/`, os.path_separator[0]] {
		a + b
	} else {
		a + os.path_separator + b
	}
}
