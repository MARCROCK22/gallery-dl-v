module python

#include <io.h>
#include <windows.h>

fn C._get_osfhandle(fd int) voidptr
fn C.SetHandleInformation(handle voidptr, mask u32, flags u32) bool

// keep_from_children keeps the programs that this one starts from getting a file descriptor.
fn keep_from_children(fd int) {
	C.SetHandleInformation(C._get_osfhandle(fd), C.HANDLE_FLAG_INHERIT, 0)
}

// for_child is what a program gets as an argument, to use a file descriptor of this one.
fn for_child(fd int) string {
	return u64(C._get_osfhandle(fd)).str()
}
