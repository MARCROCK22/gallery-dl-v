module text

const html5 = html5_table()

fn html5_table() map[string]string {
	mut table := map[string]string{}
	for line in html5_entities.split('\n') {
		name, _, points := partition(line, ' ')
		if points != '' {
			table[name] = points.split(',').map(rune(hex_value(it) or { 0 })).string()
		}
	}
	return table
}

// The characters that the numbers 0x80 to 0x9f stand for: those of windows-1252.
const charrefs_1252 = [rune(0x20ac), 0x81, 0x201a, 0x192, 0x201e, 0x2026, 0x2020, 0x2021, 0x2c6,
	0x2030, 0x160, 0x2039, 0x152, 0x8d, 0x17d, 0x8f, 0x90, 0x2018, 0x2019, 0x201c, 0x201d, 0x2022,
	0x2013, 0x2014, 0x2dc, 0x2122, 0x161, 0x203a, 0x153, 0x9d, 0x17e, 0x178]

// numeric_charref is the text for the number of a character reference.
fn numeric_charref(n u64) string {
	if n == 0 || (n >= 0xd800 && n <= 0xdfff) || n > 0x10ffff {
		return '\ufffd'
	}
	if n >= 0x80 && n <= 0x9f {
		return charrefs_1252[int(n) - 0x80].str()
	}
	// not characters
	if n < 9 || n == 0xb || (n >= 0xe && n <= 0x1f) || n == 0x7f || (n >= 0xfdd0 && n <= 0xfdef)
		|| n & 0xfffe == 0xfffe {
		return ''
	}
	return rune(n).str()
}

// numeric_end is the end of the digits from `pos` on, and their number, which stops growing when it
// is too large for a character.
fn numeric_end(s string, pos int, base u64) (int, u64) {
	mut n := u64(0)
	mut i := pos
	for i < s.len {
		c := s[i]
		d := if c >= `0` && c <= `9` {
			u64(c - `0`)
		} else if base == 16 && c >= `a` && c <= `f` {
			u64(c - `a`) + 10
		} else if base == 16 && c >= `A` && c <= `F` {
			u64(c - `A`) + 10
		} else {
			break
		}
		if n <= 0x10ffff {
			n = n * base + d
		}
		i++
	}
	return i, n
}

// unescape converts the character references of HTML, `&gt;`, `&#62;` and `&#x3e;`, to the
// characters they stand for: Python's html.unescape().
pub fn unescape(s string) string {
	if !s.contains('&') {
		return s
	}
	mut out := []u8{cap: s.len}
	mut pos := 0
	for {
		amp := index(s, '&', pos) or { break }
		out << s[pos..amp].bytes()
		start := amp + 1
		pos = start
		if start < s.len && s[start] == `#` {
			hex := start + 1 < s.len && s[start + 1] in [`x`, `X`]
			digits := if hex { start + 2 } else { start + 1 }
			end, n := numeric_end(s, digits, if hex { 16 } else { 10 })
			if end > digits {
				out << numeric_charref(n).bytes()
				pos = if end < s.len && s[end] == `;` { end + 1 } else { end }
				continue
			}
			out << `&`
			continue
		}
		// up to 32 characters that a name can have
		mut end := start
		mut count := 0
		for end < s.len && count < 32 && s[end] !in [`\t`, `\n`, 0x0c, ` `, `<`, `&`, `#`, `;`] {
			end += utf8_len(s[end])
			count++
		}
		if end > s.len {
			end = s.len
		}
		if end == start {
			out << `&`
			continue
		}
		if end < s.len && s[end] == `;` {
			end++
		}
		name := s[start..end]
		pos = end
		if chars := html5[name] {
			out << chars.bytes()
			continue
		}
		// the longest name that it starts with
		mut found := false
		for x := name.len - 1; x > 1; x-- {
			if chars := html5[name[..x]] {
				out << chars.bytes()
				out << name[x..].bytes()
				found = true
				break
			}
		}
		if !found {
			out << `&`
			out << name.bytes()
		}
	}
	out << s[pos..].bytes()
	return out.bytestr()
}

// escape is Python's html.escape(s).
pub fn escape(s string) string {
	return s.replace_each(['&', '&amp;', '<', '&lt;', '>', '&gt;', '"', '&quot;', "'", '&#x27;'])
}
