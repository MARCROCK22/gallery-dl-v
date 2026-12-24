module text

import unicode

// Python's methods of str, where V's differ: whitespace and letter case are Unicode's.

// is_space tells whether Python's str.isspace() is true for a character.
pub fn is_space(r rune) bool {
	return match r {
		`\t`, `\n`, 0x0b, 0x0c, `\r`, 0x1c, 0x1d, 0x1e, 0x1f, ` ` { true }
		0x85, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000 { true }
		else { r >= 0x2000 && r <= 0x200a }
	}
}

// is_word tells whether `\w` of a regular expression matches a character.
pub fn is_word(r rune) bool {
	if r < 0x80 {
		return (r >= `a` && r <= `z`) || (r >= `A` && r <= `Z`) || (r >= `0` && r <= `9`)
			|| r == `_`
	}
	return unicode.is_letter(r) || unicode.is_number(r)
}

fn ascii_space(c u8) bool {
	return c == ` ` || (c >= 9 && c <= 13) || (c >= 0x1c && c <= 0x1f)
}

// lstrip is Python's s.lstrip().
pub fn lstrip(s string) string {
	mut i := 0
	for i < s.len {
		c := s[i]
		if c < 0x80 {
			if !ascii_space(c) {
				break
			}
			i++
		} else {
			n := utf8_len(c)
			if i + n > s.len || !is_space(s[i..i + n].runes()[0] or { 0 }) {
				break
			}
			i += n
		}
	}
	return s[i..]
}

// rstrip is Python's s.rstrip().
pub fn rstrip(s string) string {
	mut i := s.len
	for i > 0 {
		c := s[i - 1]
		if c < 0x80 {
			if !ascii_space(c) {
				break
			}
			i--
		} else {
			mut j := i - 1
			for j > 0 && s[j] & 0xc0 == 0x80 {
				j--
			}
			if !is_space(s[j..i].runes()[0] or { 0 }) {
				break
			}
			i = j
		}
	}
	return s[..i]
}

// strip is Python's s.strip().
pub fn strip(s string) string {
	return lstrip(rstrip(s))
}

// split_ws is Python's s.split(): the parts between whitespace.
pub fn split_ws(s string) []string {
	mut res := []string{}
	mut start := -1
	mut i := 0
	for i < s.len {
		c := s[i]
		n := if c < 0x80 { 1 } else { utf8_len(c) }
		space := if c < 0x80 {
			ascii_space(c)
		} else {
			i + n <= s.len && is_space(s[i..i + n].runes()[0] or { 0 })
		}
		if space {
			if start >= 0 {
				res << s[start..i]
				start = -1
			}
		} else if start < 0 {
			start = i
		}
		i += n
	}
	if start >= 0 {
		res << s[start..]
	}
	return res
}

// partition is Python's s.partition(sep).
pub fn partition(s string, sep string) (string, string, string) {
	i := s.index(sep) or { return s, '', '' }
	return s[..i], sep, s[i + sep.len..]
}

// rpartition is Python's s.rpartition(sep).
pub fn rpartition(s string, sep string) (string, string, string) {
	i := s.last_index(sep) or { return '', '', s }
	return s[..i], sep, s[i + sep.len..]
}

// rsplit is Python's s.rsplit(sep, n).
pub fn rsplit(s string, sep string, n int) []string {
	mut res := []string{}
	mut rest := s
	for res.len < n {
		i := rest.last_index(sep) or { break }
		res << rest[i + sep.len..]
		rest = rest[..i]
	}
	res << rest
	return res.reverse()
}

// splitlines is Python's s.splitlines().
pub fn splitlines(s string) []string {
	mut res := []string{}
	mut line := []rune{}
	runes := s.runes()
	mut i := 0
	mut open := false
	for i < runes.len {
		r := runes[i]
		i++
		if r in [`\n`, `\r`, 0x0b, 0x0c, 0x1c, 0x1d, 0x1e, 0x85, 0x2028, 0x2029] {
			if r == `\r` && i < runes.len && runes[i] == `\n` {
				i++
			}
			res << line.string()
			line.clear()
			open = false
		} else {
			line << r
			open = true
		}
	}
	if open {
		res << line.string()
	}
	return res
}

// upper is Python's s.upper().
pub fn upper(s string) string {
	if s.is_ascii() {
		return s.to_upper()
	}
	mut out := []rune{cap: s.len}
	for r in s.runes() {
		match r {
			0xdf { out << [`S`, `S`] }
			0x149 { out << [rune(0x2bc), `N`] }
			0x1f0 { out << [`J`, rune(0x30c)] }
			0xfb00 { out << [`F`, `F`] }
			0xfb01 { out << [`F`, `I`] }
			0xfb02 { out << [`F`, `L`] }
			0xfb03 { out << [`F`, `F`, `I`] }
			0xfb04 { out << [`F`, `F`, `L`] }
			0xfb05, 0xfb06 { out << [`S`, `T`] }
			else { out << unicode.to_upper(r) }
		}
	}
	return out.string()
}

// capwords is Python's string.capwords(s).
pub fn capwords(s string) string {
	return split_ws(s).map(capitalize(it)).join(' ')
}

// lower is Python's s.lower().
pub fn lower(s string) string {
	if s.is_ascii() {
		return s.to_lower()
	}
	return lower_from(s.runes(), 0)
}

// lower_from is the lower case of the characters from `start` on.
fn lower_from(runes []rune, start int) string {
	mut out := []rune{cap: runes.len}
	for i in start .. runes.len {
		write_lower(mut out, runes, i)
	}
	return out.string()
}

fn write_lower(mut out []rune, runes []rune, i int) {
	match runes[i] {
		0x130 {
			// İ
			out << [`i`, rune(0x307)]
		}
		0x3a3 {
			// a sigma at the end of a word
			before := i > 0 && unicode.is_letter(runes[i - 1])
			after := i + 1 < runes.len && unicode.is_letter(runes[i + 1])
			out << if before && !after { rune(0x3c2) } else { rune(0x3c3) }
		}
		else {
			out << unicode.to_lower(runes[i])
		}
	}
}

fn write_title(mut out []rune, r rune) {
	match r {
		0xdf { out << [`S`, `s`] }
		0x149 { out << [rune(0x2bc), `N`] }
		0x1f0 { out << [`J`, rune(0x30c)] }
		0xfb00 { out << [`F`, `f`] }
		0xfb01 { out << [`F`, `i`] }
		0xfb02 { out << [`F`, `l`] }
		0xfb03 { out << [`F`, `f`, `i`] }
		0xfb04 { out << [`F`, `f`, `l`] }
		0xfb05, 0xfb06 { out << [`S`, `t`] }
		else { out << unicode.to_title(r) }
	}
}

// capitalize is Python's s.capitalize().
pub fn capitalize(s string) string {
	runes := s.runes()
	if runes.len == 0 {
		return s
	}
	mut out := []rune{cap: runes.len}
	write_title(mut out, runes[0])
	return out.string() + lower_from(runes, 1)
}

// title is Python's s.title().
pub fn title(s string) string {
	runes := s.runes()
	mut out := []rune{cap: runes.len}
	mut cased := false
	for i, r in runes {
		if cased {
			write_lower(mut out, runes, i)
		} else {
			write_title(mut out, r)
		}
		cased = unicode.is_upper(r) || unicode.is_lower(r) || unicode.to_title(r) != r
	}
	return out.string()
}
