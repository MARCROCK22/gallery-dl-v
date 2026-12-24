// Functions of Python's `os` that work with files and directories, and the exceptions they raise. V's have
// other errors, and do more: os.rm() also removes empty directories, and files that are read-only.
module fs

import os
import gallery_dl.value

// makedirs is os.makedirs(path): there must be nothing at `path`.
pub fn makedirs(path string) ! {
	make_directories(path, false)!
}

// makedirs_exist_ok is os.makedirs(path, exist_ok=True).
pub fn makedirs_exist_ok(path string) ! {
	make_directories(path, true)!
}

fn make_directories(path string, exist_ok bool) ! {
	mut head, mut tail := split(path)
	if tail == '' {
		head, tail = split(head)
	}
	if head != '' && tail != '' && !os.exists(head) {
		make_directories(head, exist_ok) or {
			if value.error_name(err) != 'FileExistsError' {
				return err
			}
		}
		if tail == '.' {
			return
		}
	}
	mkdir(path, 0o777) or {
		// anything else than EEXIST can come first, for a root for example
		if !exist_ok || !os.is_dir(path) {
			return err
		}
	}
}

// split is os.path.split(path).
fn split(path string) (string, string) {
	drive := drive_length(path)
	mut i := path.len
	for i > drive && !is_separator(path[i - 1]) {
		i--
	}
	mut end := i
	for end > drive && is_separator(path[end - 1]) {
		end--
	}
	// a root keeps its separators
	return path[..if end > drive { end } else { i }], path[i..]
}

// listdir is os.listdir(path).
pub fn listdir(path string) ![]string {
	return os.ls(path) or { return listdir_error(if path == '' { 2 } else { err.code() }, path) }
}

// stat is os.stat(path).
pub fn stat(path string) !os.Stat {
	return os.stat(path) or { return stat_error(err.code(), path) }
}
