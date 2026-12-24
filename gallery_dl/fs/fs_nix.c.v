module fs

import gallery_dl.value

fn C.unlink(&char) i32

// devnull is os.devnull.
pub const devnull = '/dev/null'

// mkdir is os.mkdir(path, mode).
pub fn mkdir(path string, mode u32) ! {
	if unsafe { C.mkdir(&char(path.str), mode) } != 0 {
		return value.os_error(C.errno, path)
	}
}

// replace is os.replace(src, dst).
pub fn replace(src string, dst string) ! {
	if C.rename(&char(src.str), &char(dst.str)) != 0 {
		return value.os_error(C.errno, src, dst)
	}
}

// rename is os.rename(src, dst).
pub fn rename(src string, dst string) ! {
	replace(src, dst)!
}

// unlink is os.unlink(path).
pub fn unlink(path string) ! {
	if C.unlink(&char(path.str)) != 0 {
		return value.os_error(C.errno, path)
	}
}

// rmdir is os.rmdir(path).
pub fn rmdir(path string) ! {
	if C.rmdir(&char(path.str)) != 0 {
		return value.os_error(C.errno, path)
	}
}

fn listdir_error(errno int, path string) IError {
	return value.os_error(errno, path)
}

fn stat_error(errno int, path string) IError {
	return value.os_error(errno, path)
}

fn is_separator(c u8) bool {
	return c == `/`
}

fn drive_length(_ string) int {
	return 0
}
