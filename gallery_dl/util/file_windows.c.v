module util

import os

fn C.CreateFileW(name &u16, access u32, share u32, security voidptr, disposition u32, flags u32, template voidptr) voidptr
fn C.DeviceIoControl(handle voidptr, code u32, in_buffer voidptr, in_size u32, out_buffer voidptr, out_size u32, returned voidptr, overlapped voidptr) bool
fn C.CloseHandle(handle voidptr) bool

const open_existing = u32(3)
const file_flag_backup_semantics = u32(0x02000000)
const file_flag_open_reparse_point = u32(0x00200000)
const fsctl_get_reparse_point = u32(0x000900a8)
const io_reparse_tag_symlink = u32(0xa000000c)

// SymlinkData is the start of a REPARSE_DATA_BUFFER. The names come after it.
struct SymlinkData {
	tag               u32
	length            u16
	reserved          u16
	substitute_offset u16
	substitute_length u16
	print_offset      u16
	print_length      u16
	flags             u32
}

// readlink is the path in a symbolic link. V has no os.readlink() for Windows: https://github.com/vlang/v/issues/36063
fn readlink(path string) !string {
	handle := C.CreateFileW(path.to_wide(), 0, 0, unsafe { nil }, open_existing,
		file_flag_backup_semantics | file_flag_open_reparse_point, unsafe { nil })
	if handle == voidptr(-1) {
		return os.last_error()
	}
	defer {
		C.CloseHandle(handle)
	}
	buf := []u8{len: 16384} // MAXIMUM_REPARSE_DATA_BUFFER_SIZE
	mut size := u32(0)
	if !C.DeviceIoControl(handle, fsctl_get_reparse_point, unsafe { nil }, 0, buf.data, u32(buf.len), &size, unsafe { nil }) {
		return os.last_error()
	}
	data := unsafe { &SymlinkData(buf.data) }
	if data.tag != io_reparse_tag_symlink {
		return error('not a symbolic link')
	}
	name := unsafe {
		string_from_wide2(&u16(&u8(buf.data) + sizeof(SymlinkData) + data.substitute_offset), data.substitute_length / 2)
	}
	// the name that the kernel has for an absolute path
	if name.starts_with('\\??\\UNC\\') {
		return '\\\\' + name[8..]
	}
	return name.trim_string_left('\\??\\')
}
