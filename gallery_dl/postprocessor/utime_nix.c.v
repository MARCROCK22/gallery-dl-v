module postprocessor

import time

#include <fcntl.h>
#include <sys/stat.h>

fn C.utimensat(dirfd i32, path &char, times voidptr, flags i32) i32

// utime_ns is os.utime(path, ns=(ns, ns)).
fn utime_ns(path string, ns i64) ! {
	mut times := [2]C.timespec{}
	for i in 0 .. 2 {
		times[i].tv_sec = ns / time.second
		times[i].tv_nsec = ns % time.second
	}
	if C.utimensat(C.AT_FDCWD, &char(path.str), &times[0], 0) != 0 {
		return utime_error(C.errno)
	}
}
