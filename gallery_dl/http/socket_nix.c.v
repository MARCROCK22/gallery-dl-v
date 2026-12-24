module http

import net
import time
import gallery_dl.interrupt

#include <poll.h>

struct C.pollfd {
	fd      i32
	events  i16
	revents i16
}

$if macos || ios || freebsd || openbsd || dragonfly || android || termux {
	fn C.poll(fds &C.pollfd, nfds u32, timeout i32) i32
} $else {
	fn C.poll(fds &C.pollfd, nfds uint, timeout i32) i32
}

// wait_socket waits until a socket can be read or written. It returns false if that takes more than
// `timeout` milliseconds, where -1 is forever.
fn wait_socket(handle int, write bool, timeout i64) !bool {
	end := time.sys_mono_now() + u64(if timeout > 0 { timeout } else { i64(0) }) * 1_000_000
	mut left := timeout
	for {
		interrupt.check()!
		mut descriptor := C.pollfd{
			fd:     i32(handle)
			events: i16(if write { C.POLLOUT } else { C.POLLIN })
		}
		n := C.poll(&descriptor, 1, i32(if left > 0x7fffffff { i64(0x7fffffff) } else { left }))
		if n > 0 {
			return true
		}
		if n < 0 && net.error_code() != net.error_eintr {
			return os_error(net.error_code())
		}
		if timeout >= 0 {
			now := time.sys_mono_now()
			if now >= end {
				return false
			}
			left = i64((end - now) / 1_000_000) + 1
		}
	}
	return false
}
