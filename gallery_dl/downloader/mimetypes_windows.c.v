module downloader

#flag -ladvapi32
#include <windows.h>

fn C.RegEnumKeyExW(key voidptr, index u32, name &u16, name_len &u32, reserved &u32, class &u16, class_len &u32, last_write voidptr) i32

// registry_types are the extensions of the MIME types that the registry of Windows has.
fn registry_types() map[string]string {
	mut types := map[string]string{}
	mut root := unsafe { nil }
	if C.RegOpenKeyExW(voidptr(C.HKEY_CLASSES_ROOT), unsafe { nil }, 0, C.KEY_ENUMERATE_SUB_KEYS, &root) != 0 {
		return types
	}
	defer {
		C.RegCloseKey(root)
	}
	name := []u16{len: 256}
	for i := u32(0); true; i++ {
		mut name_len := u32(name.len)
		status := C.RegEnumKeyExW(root, i, name.data, &name_len, unsafe { nil }, unsafe { nil },
			unsafe { nil }, unsafe { nil })
		if status == C.ERROR_MORE_DATA {
			continue
		}
		if status != 0 {
			break
		}
		// Only check file extensions
		ext := unsafe { string_from_wide2(name.data, int(name_len)) }
		if !ext.starts_with('.') {
			continue
		}
		mtype := content_type(root, name.data) or { continue }
		if mtype !in types {
			types[mtype] = ext[1..]
		}
	}
	return types
}

fn content_type(root voidptr, ext &u16) ?string {
	mut key := unsafe { nil }
	if C.RegOpenKeyExW(root, ext, 0, C.KEY_QUERY_VALUE, &key) != 0 {
		return none
	}
	defer {
		C.RegCloseKey(key)
	}
	data := []u16{len: 256}
	mut size := u32((data.len - 1) * 2)
	mut kind := u32(0)
	if C.RegQueryValueExW(key, 'Content Type'.to_wide(), unsafe { nil }, &kind, data.data, &size) != 0
		|| kind != C.REG_SZ {
		return none
	}
	return unsafe { string_from_wide(data.data) }
}
