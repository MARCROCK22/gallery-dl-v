module downloader

import os
import gallery_dl.path
import gallery_dl.value

#include <errno.h>

// open opens the file of a download. It returns false when a '.part' file no longer exists.
//
// The file has no buffer: V does not tell when a buffer could not be written.
pub fn open(pathfmt &path.PathFormat, mode string) !(os.File, bool) {
	mut fp, opened := pathfmt.open(mode)!
	if opened {
		fp.set_unbuffered()
	}
	return fp, opened
}

// write writes all of the data, or fails with an OSError.
pub fn write(mut fp os.File, data []u8) ! {
	if data.len > 0 && unsafe { fp.write_ptr(data.data, data.len) } < data.len {
		return value.os_error(C.errno)
	}
}
