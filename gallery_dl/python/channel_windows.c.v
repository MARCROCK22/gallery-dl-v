module python

import time

#include <io.h>
#include <windows.h>

fn C._get_osfhandle(fd int) voidptr
fn C.SetHandleInformation(handle voidptr, mask u32, flags u32) bool
fn C.PeekNamedPipe(pipe voidptr, buffer voidptr, size i32, read voidptr, available voidptr, left voidptr) bool

// wait_channel waits a moment for something to read. It returns false if there is nothing.
fn wait_channel(fd int) bool {
	handle := C._get_osfhandle(fd)
	mut available := u32(0)
	for i in 0 .. 20 {
		// it fails when the other end is closed
		if !C.PeekNamedPipe(handle, unsafe { nil }, 0, unsafe { nil }, &available, unsafe { nil })
			|| available > 0 {
			return true
		}
		time.sleep(if i < 10 { 100 * time.microsecond } else { 10 * time.millisecond })
	}
	return false
}

// keep_from_children keeps the programs that this one starts from getting a file descriptor.
fn keep_from_children(fd int) {
	C.SetHandleInformation(C._get_osfhandle(fd), C.HANDLE_FLAG_INHERIT, 0)
}

// for_child is what a program gets as an argument, to use a file descriptor of this one.
fn for_child(fd int) string {
	return u64(C._get_osfhandle(fd)).str()
}
