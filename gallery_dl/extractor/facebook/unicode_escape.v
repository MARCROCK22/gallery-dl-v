module facebook

import gallery_dl.unicodedata
import gallery_dl.value

// decode_unicode_escape is Python's
//     txt.encode().decode('unicode_escape').encode('utf_16', 'surrogatepass').decode('utf_16')
//
// It replaces the escapes of Python's string literals, joins surrogates, and makes a character of
// every byte that is not ASCII, as Python does. '\N{NAME}' is an error for every name.
fn decode_unicode_escape(txt string) !string {
	mut units := []u32{cap: txt.len}
	mut pos := 0
	for pos < txt.len {
		start := pos
		mut c := u32(txt[pos])
		pos++
		if c != `\\` {
			units << c
			continue
		}
		if pos == txt.len {
			return value.new_error('UnicodeDecodeError', "'unicodeescape' codec can't decode byte 0x5c in position ${start}: \\ at end of string")
		}
		c = txt[pos]
		pos++
		match c {
			`\n` {}
			`\\`, `'`, `"` {
				units << c
			}
			`a` {
				units << 7
			}
			`b` {
				units << 8
			}
			`t` {
				units << 9
			}
			`n` {
				units << 10
			}
			`v` {
				units << 11
			}
			`f` {
				units << 12
			}
			`r` {
				units << 13
			}
			`0`, `1`, `2`, `3`, `4`, `5`, `6`, `7` {
				mut n := c - `0`
				for pos < txt.len && pos < start + 4 && txt[pos] >= `0` && txt[pos] <= `7` {
					n = n * 8 + txt[pos] - `0`
					pos++
				}
				units << n
			}
			`x`, `u`, `U` {
				size := match c {
					`x` { 2 }
					`u` { 4 }
					else { 8 }
				}
				mut n := u32(0)
				for pos < txt.len && pos < start + 2 + size && txt[pos].is_hex_digit() {
					n = n * 16 + u32(hex_value(txt[pos]))
					pos++
				}
				if pos < start + 2 + size {
					return escape_error(start, pos, 'truncated \\${rune(c)}${'X'.repeat(size)} escape')
				}
				if n > 0x10ffff {
					return escape_error(start, pos, 'illegal Unicode character')
				}
				units << n
			}
			`N` {
				if pos < txt.len && txt[pos] == `{` {
					pos++
					end := txt.index_after('}', pos) or { -1 }
					if end > pos {
						return escape_error(start, end + 1, 'unknown Unicode character name')
					}
				}
				return escape_error(start, pos, 'malformed \\N character escape')
			}
			else {
				units << `\\`
				units << c
			}
		}
	}
	return join_surrogates(units)!
}

fn hex_value(c u8) u8 {
	return if c <= `9` { c - `0` } else { (c | 0x20) - `a` + 10 }
}

fn escape_error(start int, end int, reason string) IError {
	return value.new_error('UnicodeDecodeError', "'unicodeescape' codec can't decode bytes in position ${start}-${end - 1}: ${reason}")
}

fn join_surrogates(units []u32) !string {
	mut res := []rune{cap: units.len}
	mut offset := 2 // in bytes of UTF-16, after its byte order mark
	for i := 0; i < units.len; i++ {
		c := units[i]
		if c < 0xd800 || c > 0xdfff {
			res << rune(c)
			offset += if c > 0xffff { 4 } else { 2 }
			continue
		}
		reason := if c > 0xdbff {
			'illegal encoding'
		} else if i + 1 == units.len {
			'unexpected end of data'
		} else if units[i + 1] < 0xdc00 || units[i + 1] > 0xdfff {
			'illegal UTF-16 surrogate'
		} else {
			''
		}
		if reason != '' {
			return value.new_error('UnicodeDecodeError', "'utf-16-le' codec can't decode bytes in position ${offset}-${offset + 1}: ${reason}")
		}
		i++
		res << rune(0x10000 + ((c - 0xd800) << 10) + (units[i] - 0xdc00))
		offset += 4
	}
	return unicodedata.from_code_points(res)
}
