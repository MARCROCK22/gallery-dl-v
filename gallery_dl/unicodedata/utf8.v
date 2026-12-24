module unicodedata

import strings

// Characters of strings that can have halves of surrogate pairs, which V's runes cannot keep.

// is_ascii tells whether all characters are ASCII; V's s.is_ascii() leaves control characters out.
pub fn is_ascii(s string) bool {
	for c in s {
		if c >= 0x80 {
			return false
		}
	}
	return true
}

// code_points is what s.runes() is, but it keeps the halves of surrogate pairs.
pub fn code_points(s string) []rune {
	mut out := []rune{cap: s.len}
	mut i := 0
	for i < s.len {
		r, n := decode_utf8(s, i)
		out << rune(r)
		i += n
	}
	return out
}

// from_code_points is the string of these characters: what r.string() is, but it keeps the
// halves of surrogate pairs.
pub fn from_code_points(r []rune) string {
	mut sb := strings.new_builder(r.len)
	for c in r {
		write_code_point(mut sb, u32(c))
	}
	return sb.str()
}

// write_code_point writes a code point as UTF-8; half of a surrogate pair too, as its three bytes.
pub fn write_code_point(mut sb strings.Builder, r u32) {
	if r < 0x80 {
		sb.write_u8(u8(r))
	} else if r < 0x800 {
		sb.write_u8(u8(0xc0 | (r >> 6)))
		sb.write_u8(u8(0x80 | (r & 0x3f)))
	} else if r < 0x10000 {
		sb.write_u8(u8(0xe0 | (r >> 12)))
		sb.write_u8(u8(0x80 | ((r >> 6) & 0x3f)))
		sb.write_u8(u8(0x80 | (r & 0x3f)))
	} else {
		sb.write_u8(u8(0xf0 | (r >> 18)))
		sb.write_u8(u8(0x80 | ((r >> 12) & 0x3f)))
		sb.write_u8(u8(0x80 | ((r >> 6) & 0x3f)))
		sb.write_u8(u8(0x80 | (r & 0x3f)))
	}
}

// decode_utf8 is the code point at s[i] and the number of its bytes; U+FFFD for an invalid byte.
pub fn decode_utf8(s string, i int) (u32, int) {
	c := u32(s[i])
	n := if c < 0x80 {
		1
	} else if c >= 0xf0 && c < 0xf8 {
		4
	} else if c >= 0xe0 {
		3
	} else if c >= 0xc0 {
		2
	} else {
		0
	}
	if n == 1 {
		return c, 1
	}
	if n == 0 || c >= 0xf8 || i + n > s.len {
		return 0xfffd, 1
	}
	mut r := c & (u32(0x7f) >> n)
	for j in 1 .. n {
		b := u32(s[i + j])
		if b & 0xc0 != 0x80 {
			return 0xfffd, 1
		}
		r = (r << 6) | (b & 0x3f)
	}
	return r, n
}
