module re

// Characters, and sets of them. Strings are UTF-8. A byte that is not part of valid UTF-8 is a
// character of its own, U+DC80 to U+DCFF, as with Python's "surrogateescape".

// Rest is what a set does with the characters above U+007F.
enum Rest as u8 {
	nothing    // has none of them
	everything // has all of them
	some       // has() tells
}

// Set is a set of characters. `bytes` has a bit for each first byte that a member can have.
struct Set {
mut:
	bytes      [4]u64
	rest       Rest
	negated    bool
	fold       bool // compare the lowercase of a character
	categories int  // bits: \d, \s, \w, \D, \S, \W
	ranges     []i32
}

const digit_mask = u64(0x03ff000000000000) // of the characters 0 to 63
const space_mask = u64(0x0000000100003e00)
const separator_mask = u64(0x00000000f0000000) // U+001C to U+001F are space without re.ASCII
const word_mask = u64(0x07fffffe87fffffe) // of the characters 64 to 127
const upper_mask = u64(0x0000000007fffffe)
const lower_mask = u64(0x07fffffe00000000)

// mask has the bits a to b.
fn mask(a i32, b i32) u64 {
	return (~u64(0) >> u32(63 - (b - a))) << u32(a)
}

// letter_bit is the bit of an ASCII letter among the characters 64 to 127.
fn letter_bit(c u8) u64 {
	return u64(1) << (c - 64)
}

fn new_set(items []SetItem, negated bool, flags int) Set {
	ascii := flags & flag_ascii != 0
	mut lo := u64(0) // the characters 0 to 63
	mut hi := u64(0) // the characters 64 to 127
	mut categories := 0
	mut ranges := []i32{}
	for item in items {
		if item.is_category {
			mut a := u64(0)
			mut b := u64(0)
			match item.category {
				.digit {
					a = digit_mask
				}
				.space {
					a = if ascii { space_mask } else { space_mask | separator_mask }
				}
				.word {
					a = digit_mask
					b = word_mask
				}
			}

			lo |= if item.negated { ~a } else { a }
			hi |= if item.negated { ~b } else { b }
			categories |= 1 << (u32(item.category) + if item.negated { u32(3) } else { u32(0) })
			continue
		}
		if item.lo < 64 {
			lo |= mask(item.lo, if item.hi < 63 { item.hi } else { i32(63) })
		}
		if item.lo < 128 && item.hi >= 64 {
			hi |= mask(if item.lo > 64 { item.lo - 64 } else { i32(0) }, if item.hi < 127 {
				item.hi - 64
			} else {
				i32(63)
			})
		}
		if item.hi >= 128 {
			ranges << if item.lo > 128 { item.lo } else { i32(128) }
			ranges << item.hi
		}
	}
	mut set := Set{
		negated: negated
	}
	if flags & flag_ignorecase != 0 {
		if !ascii {
			if ranges.len > 0 {
				set.fold = true
				for ch in folded(ranges) {
					if ch >= 128 {
						ranges << ch
						ranges << ch
					} else {
						hi |= u64(1) << u32(ch - 64)
					}
				}
			}
			hi |= (hi & upper_mask) << 32
			// the letters that have the case of an ASCII letter
			if hi & letter_bit(`i`) != 0 {
				ranges << [i32(0x130), 0x131]
			}
			if hi & letter_bit(`k`) != 0 {
				ranges << [i32(0x212a), 0x212a]
			}
			if hi & letter_bit(`s`) != 0 {
				ranges << [i32(0x17f), 0x17f]
			}
		}
		hi |= (hi & upper_mask) << 32
		hi |= (hi & lower_mask) >> 32
	}
	if ascii {
		set.rest = if categories >> 3 != 0 {
			.everything
		} else if ranges.len > 0 {
			.some
		} else {
			.nothing
		}
	} else {
		set.rest = if categories & (categories >> 3) != 0 {
			.everything
		} else if ranges.len > 0 || categories != 0 {
			.some
		} else {
			.nothing
		}
		set.categories = categories
	}
	if negated {
		lo = ~lo
		hi = ~hi
		set.rest = match set.rest {
			.nothing { .everything }
			.everything { .nothing }
			.some { .some }
		}
	}
	rest := if set.rest == .nothing { u64(0) } else { ~u64(0) }
	set.bytes = [lo, hi, rest, rest]!
	set.ranges = ranges
	return set
}

// folded has the lowercase of the characters in the ranges, and the lowercase characters with the
// same uppercase as one of those.
fn folded(ranges []i32) []i32 {
	mut out := []i32{}
	for i := 0; i < ranges.len; i += 2 {
		lo, hi := ranges[i], ranges[i + 1]
		for j := 0; j < lower_ranges.len; j += 4 {
			mut ch := lower_ranges[j]
			for ch <= lower_ranges[j + 1] {
				if ch >= lo && ch <= hi {
					l := ch + lower_ranges[j + 3]
					if l < lo || l > hi {
						out << l
					}
				}
				ch += lower_ranges[j + 2]
			}
		}
	}
	mut start := 0
	for i, ch in same_upper {
		if ch != 0 {
			continue
		}
		group := same_upper[start..i]
		if group.any(it in out || in_pairs(ranges, it)) {
			out << group
		}
		start = i + 1
	}
	return out
}

fn in_pairs(ranges []i32, ch i32) bool {
	for i := 0; i < ranges.len; i += 2 {
		if ch >= ranges[i] && ch <= ranges[i + 1] {
			return true
		}
	}
	return false
}

// has tells whether the set has a character above U+007F, when `rest` does not.
@[direct_array_access]
fn (s &Set) has(code i32) bool {
	mut ch := code
	if s.fold {
		ch = to_lower(ch)
		if ch < 0x80 {
			return (s.bytes[ch >> 6] >> u32(ch & 63)) & 1 != 0
		}
	}
	mut found := false
	for i := 0; i < s.ranges.len; i += 2 {
		if ch >= s.ranges[i] && ch <= s.ranges[i + 1] {
			found = true
			break
		}
	}
	if !found && s.categories != 0 {
		c := s.categories
		found = (c & 0b001001 != 0 && is_digit(ch) == (c & 0b000001 != 0))
			|| (c & 0b010010 != 0 && is_space(ch) == (c & 0b000010 != 0))
			|| (c & 0b100100 != 0 && is_word(ch) == (c & 0b000100 != 0))
	}
	return found != s.negated
}

// is_digit, is_space and is_word are for characters above U+007F.
fn is_digit(ch i32) bool {
	return in_ranges(&digit_ranges[0], digit_ranges.len / 2, ch)
}

fn is_space(ch i32) bool {
	return in_ranges(&space_ranges[0], space_ranges.len / 2, ch)
}

fn is_word(ch i32) bool {
	return in_ranges(&word_ranges[0], word_ranges.len / 2, ch)
}

fn in_ranges(ranges &i32, count int, ch i32) bool {
	mut a := 0
	mut b := count
	for a < b {
		mid := (a + b) / 2
		if ch < unsafe { ranges[2 * mid] } {
			b = mid
		} else if ch > unsafe { ranges[2 * mid + 1] } {
			a = mid + 1
		} else {
			return true
		}
	}
	return false
}

@[direct_array_access]
fn to_lower(ch i32) i32 {
	if ch < 0x80 {
		return if ch >= `A` && ch <= `Z` { ch + 32 } else { ch }
	}
	mut a := 0
	mut b := lower_ranges.len / 4
	for a < b {
		mid := (a + b) / 2
		if ch < lower_ranges[4 * mid] {
			b = mid
		} else if ch > lower_ranges[4 * mid + 1] {
			a = mid + 1
		} else {
			if (ch - lower_ranges[4 * mid]) % lower_ranges[4 * mid + 2] != 0 {
				return ch
			}
			return ch + lower_ranges[4 * mid + 3]
		}
	}
	return ch
}

// char_len is the length of the character at p, which has to be before `end`.
@[inline]
fn char_len(s &u8, p int, end int) int {
	c := unsafe { s[p] }
	if c < 0xc2 {
		return 1
	}
	return long_char_len(s, p, end, c)
}

fn long_char_len(s &u8, p int, end int, c u8) int {
	n := if c < 0xe0 {
		2
	} else if c < 0xf0 {
		3
	} else if c < 0xf5 {
		4
	} else {
		1
	}
	if p + n > end {
		return 1
	}
	for i in 1 .. n {
		if unsafe { s[p + i] } & 0xc0 != 0x80 {
			return 1
		}
	}
	return n
}

// char_at is the character of n bytes at p.
@[inline]
fn char_at(s &u8, p int, n int) i32 {
	unsafe {
		c := i32(s[p])
		return match n {
			1 {
				if c < 0x80 { c } else { 0xdc00 + c }
			}
			2 { (c & 0x1f) << 6 | i32(s[p + 1] & 0x3f) }
			3 { (c & 0x0f) << 12 | i32(s[p + 1] & 0x3f) << 6 | i32(s[p + 2] & 0x3f) }
			else {
				(c & 0x07) << 18 | i32(s[p + 1] & 0x3f) << 12 | i32(s[p + 2] & 0x3f) << 6 | i32(s[p + 3] & 0x3f)
			}
		}
	}
}

// char_before is where the character that ends at p begins. p is not 0.
fn char_before(s &u8, p int, end int) int {
	if unsafe { s[p - 1] } & 0xc0 != 0x80 {
		return p - 1
	}
	for n in 2 .. 5 {
		if n > p {
			break
		}
		if unsafe { s[p - n] } & 0xc0 != 0x80 {
			return if char_len(s, p - n, end) == n { p - n } else { p - 1 }
		}
	}
	return p - 1
}

fn decode(s string) []rune {
	mut out := []rune{cap: s.len}
	mut p := 0
	for p < s.len {
		n := char_len(s.str, p, s.len)
		out << rune(char_at(s.str, p, n))
		p += n
	}
	return out
}

fn encode(mut out []u8, ch i32) {
	if ch < 0x80 {
		out << u8(ch)
	} else if ch < 0x800 {
		out << u8(0xc0 | ch >> 6)
		out << u8(0x80 | ch & 0x3f)
	} else if ch >= 0xdc80 && ch <= 0xdcff {
		out << u8(ch - 0xdc00)
	} else if ch < 0x10000 {
		out << u8(0xe0 | ch >> 12)
		out << u8(0x80 | ch >> 6 & 0x3f)
		out << u8(0x80 | ch & 0x3f)
	} else {
		out << u8(0xf0 | ch >> 18)
		out << u8(0x80 | ch >> 12 & 0x3f)
		out << u8(0x80 | ch >> 6 & 0x3f)
		out << u8(0x80 | ch & 0x3f)
	}
}

fn char_str(ch rune) string {
	mut out := []u8{cap: 4}
	encode(mut out, i32(ch))
	return out.bytestr()
}
