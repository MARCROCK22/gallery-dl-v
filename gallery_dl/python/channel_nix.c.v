module python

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

// wait_channel waits a moment, or until a signal, for something to read. It returns false if there is
// nothing.
fn wait_channel(fd int) bool {
	mut descriptor := C.pollfd{
		fd:     i32(fd)
		events: i16(C.POLLIN)
	}
	n := C.poll(&descriptor, 1, 100)
	return n > 0 || (n < 0 && C.errno != C.EINTR)
}

// keep_from_children keeps the programs that this one starts from getting a file descriptor.
fn keep_from_children(fd int) {
	C.fcntl(fd, C.F_SETFD, C.FD_CLOEXEC)
}

// for_child is what a program gets as an argument, to use a file descriptor of this one.
fn for_child(fd int) string {
	return fd.str()
}
