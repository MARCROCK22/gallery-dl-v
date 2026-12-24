module http

import net

// wait_socket waits until a socket can be read or written. It returns false if that takes more than
// `timeout` milliseconds, where -1 is forever.
fn wait_socket(handle int, write bool, timeout i64) !bool {
	mut set := C.fd_set{}
	mut failed := C.fd_set{}
	C.FD_ZERO(&set)
	C.FD_SET(handle, &set)
	// a connection that is refused is only reported here
	C.FD_ZERO(&failed)
	C.FD_SET(handle, &failed)
	limit := C.timeval{
		tv_sec:  if timeout > 0 { u64(timeout / 1000) } else { u64(0) }
		tv_usec: if timeout > 0 { u64(timeout % 1000) * 1000 } else { u64(0) }
	}
	wait := if timeout < 0 { &C.timeval(unsafe { nil }) } else { &limit }
	n := if write {
		C.select(0, unsafe { nil }, &set, &failed, wait)
	} else {
		C.select(0, &set, unsafe { nil }, &failed, wait)
	}
	if n < 0 {
		return os_error(net.error_code())
	}
	return n > 0
}
