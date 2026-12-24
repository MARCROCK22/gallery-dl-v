module python

// keep_from_children keeps the programs that this one starts from getting a file descriptor.
fn keep_from_children(fd int) {
	C.fcntl(fd, C.F_SETFD, C.FD_CLOEXEC)
}

// for_child is what a program gets as an argument, to use a file descriptor of this one.
fn for_child(fd int) string {
	return fd.str()
}
