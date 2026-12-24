module http

import encoding.iconv as _

// iconv_decode decodes bytes. The second value tells if all of them were valid.
fn iconv_decode(data []u8, encoding string) ?(string, bool) {
	cd := C.iconv_open(c'UTF-8', charptr(encoding.str))
	if cd == voidptr(-1) {
		return none
	}
	defer {
		C.iconv_close(cd)
	}
	mut valid := true
	mut out := []u8{cap: data.len * 2}
	mut buf := []u8{len: 4096}
	mut src := charptr(data.data)
	mut left := uint(data.len)
	for left > 0 {
		mut dst := charptr(buf.data)
		mut space := uint(buf.len)
		result := C.iconv(cd, &src, &left, &dst, &space)
		out << buf[..buf.len - int(space)]
		if result != uint(-1) || C.errno == C.E2BIG {
			continue
		}
		valid = false
		out << replacement.bytes()
		if C.errno == C.EINVAL {
			// the last character is cut off
			break
		}
		unsafe {
			src++
		}
		left--
	}
	text := out.bytestr()
	if encoding == 'SHIFT_JIS' {
		// Python keeps these two characters of ASCII
		return text.replace_each(['\u00a5', '\\', '\u203e', '~']), valid
	}
	return text, valid
}
