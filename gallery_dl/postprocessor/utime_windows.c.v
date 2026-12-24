module postprocessor

const file_write_attributes = u32(0x100)
const file_flag_backup_semantics = u32(0x02000000)
const open_existing = u32(3)

fn C.SetFileTime(voidptr, voidptr, voidptr, voidptr) i32

// utime_ns is os.utime(path, ns=(ns, ns)).
fn utime_ns(path string, ns i64) ! {
	handle := C.CreateFileW(path.to_wide(), file_write_attributes, 0, unsafe { nil }, open_existing, file_flag_backup_semantics, unsafe { nil })
	if handle == voidptr(-1) {
		return utime_error(if C.GetLastError() in [u32(2), 3] { 2 } else { 13 })
	}
	// 100 nanoseconds, since 1601
	stamp := u64(ns / 100 + 116444736000000000)
	ok := C.SetFileTime(handle, unsafe { nil }, &stamp, &stamp)
	C.CloseHandle(handle)
	if ok == 0 {
		return utime_error(13)
	}
}
