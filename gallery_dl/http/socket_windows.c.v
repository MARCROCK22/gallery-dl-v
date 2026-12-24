module http

import net
import time
import gallery_dl.interrupt

// wait_socket waits until a socket can be read or written. It returns false if that takes more than
// `timeout` milliseconds, where -1 is forever.
fn wait_socket(handle int, write bool, timeout i64) !bool {
	end := time.sys_mono_now() + u64(if timeout > 0 { timeout } else { i64(0) }) * 1_000_000
	for {
		interrupt.check()!
		mut set := C.fd_set{}
		mut failed := C.fd_set{}
		C.FD_ZERO(&set)
		C.FD_SET(handle, &set)
		// a connection that is refused is only reported here
		C.FD_ZERO(&failed)
		C.FD_SET(handle, &failed)
		// not longer than half a second, since a Ctrl+C does not end the call
		mut left := i64(500)
		if timeout >= 0 {
			now := time.sys_mono_now()
			rest := if now < end { i64((end - now) / 1_000_000) } else { i64(0) }
			if rest < left {
				left = rest
			}
		}
		limit := C.timeval{
			tv_sec:  u64(0)
			tv_usec: u64(left) * 1000
		}
		n := if write {
			C.select(0, unsafe { nil }, &set, &failed, &limit)
		} else {
			C.select(0, &set, unsafe { nil }, &failed, &limit)
		}
		if n < 0 {
			return os_error(net.error_code())
		}
		if n > 0 {
			return true
		}
		if timeout >= 0 && time.sys_mono_now() >= end {
			return false
		}
	}
	return false
}
