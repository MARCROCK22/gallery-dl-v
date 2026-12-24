// The parts of Python's str and unicodedata that depend on the Unicode character database.
module unicodedata

import strings

// run_value looks a character up in a table of runs: the value of the last run that starts at it
// or before it.
fn run_value(runs &u32, len int, bits u32, r rune) u32 {
	mut lo := 0
	mut hi := len
	for lo < hi {
		mid := (lo + hi) / 2
		if unsafe { runs[mid] } >> bits <= u32(r) {
			lo = mid + 1
		} else {
			hi = mid
		}
	}
	if lo == 0 {
		return 0
	}
	return unsafe { runs[lo - 1] } & ((u32(1) << bits) - 1)
}

// category is the general category of a character: 'Lu', 'Nd', ...
pub fn category(r rune) string {
	return category_names[int(run_value(&category_runs[0], category_runs.len, 5, r))]
}

// combining is the canonical combining class of a character.
pub fn combining(r rune) int {
	if r < 0x300 {
		return 0
	}
	return int(run_value(&combining_runs[0], combining_runs.len, 8, r))
}

const width_names = ['N', 'A', 'F', 'H', 'Na', 'W']!

// east_asian_width is the East Asian width of a character: 'W', 'F', 'Na', ...
pub fn east_asian_width(r rune) string {
	return width_names[int(run_value(&wide_runs[0], wide_runs.len, 3, r))]
}

fn case_of(r rune) int {
	return int(run_value(&case_runs[0], case_runs.len, 2, r))
}

// is_alpha is Python's str.isalpha() of one character.
pub fn is_alpha(r rune) bool {
	if r < 0x80 {
		return (r >= `a` && r <= `z`) || (r >= `A` && r <= `Z`)
	}
	return category(r)[0] == `L`
}

// is_decimal is Python's str.isdecimal() of one character.
pub fn is_decimal(r rune) bool {
	if r < 0x80 {
		return r >= `0` && r <= `9`
	}
	return category(r) == 'Nd'
}

// decimal_value is the value of a decimal digit of any script, and -1 for any other character.
pub fn decimal_value(r rune) int {
	if r < 0x80 {
		return if r >= `0` && r <= `9` { int(r - `0`) } else { -1 }
	}
	if !is_decimal(r) {
		return -1
	}
	// the digits of a script are together, from 0 to 9
	mut lo := 0
	mut hi := category_runs.len
	for lo < hi {
		mid := (lo + hi) / 2
		if category_runs[mid] >> 5 <= u32(r) {
			lo = mid + 1
		} else {
			hi = mid
		}
	}
	return int((u32(r) - (category_runs[lo - 1] >> 5)) % 10)
}

// is_digit is Python's str.isdigit() of one character.
pub fn is_digit(r rune) bool {
	if r < 0x80 {
		return r >= `0` && r <= `9`
	}
	return run_value(&numeric_runs[0], numeric_runs.len, 2, r) & 2 != 0
}

// is_numeric is Python's str.isnumeric() of one character.
pub fn is_numeric(r rune) bool {
	if r < 0x80 {
		return r >= `0` && r <= `9`
	}
	return run_value(&numeric_runs[0], numeric_runs.len, 2, r) & 1 != 0
}

// is_alnum is Python's str.isalnum() of one character.
pub fn is_alnum(r rune) bool {
	return is_alpha(r) || is_numeric(r)
}

// is_space is Python's str.isspace() of one character.
pub fn is_space(r rune) bool {
	return match u32(r) {
		0x09...0x0d, 0x1c...0x20, 0x85, 0xa0, 0x1680, 0x2000...0x200a, 0x2028, 0x2029, 0x202f,
		0x205f, 0x3000 {
			true
		}
		else {
			false
		}
	}
}

// is_printable is Python's str.isprintable() of one character.
pub fn is_printable(r rune) bool {
	if r < 0x7f {
		return r >= 0x20
	}
	return category(r)[0] !in [`C`, `Z`]
}

// is_lower is Python's str.islower() of one character.
pub fn is_lower(r rune) bool {
	return case_of(r) == 1
}

// is_upper is Python's str.isupper() of one character.
pub fn is_upper(r rune) bool {
	return case_of(r) == 2
}

// is_title tells whether the character is a titlecase letter, such as 'ǅ'.
pub fn is_title(r rune) bool {
	return case_of(r) == 3
}

// is_cased tells whether the character has a case.
pub fn is_cased(r rune) bool {
	return case_of(r) != 0
}

// is_identifier_start tells whether an identifier can start with the character.
pub fn is_identifier_start(r rune) bool {
	if r < 0x80 {
		return (r >= `a` && r <= `z`) || (r >= `A` && r <= `Z`) || r == `_`
	}
	return run_value(&identifier_runs[0], identifier_runs.len, 2, r) & 1 != 0
}

// is_identifier_part tells whether an identifier can have the character after the first one.
pub fn is_identifier_part(r rune) bool {
	if r < 0x80 {
		return (r >= `a` && r <= `z`) || (r >= `A` && r <= `Z`) || r == `_`
			|| (r >= `0` && r <= `9`)
	}
	return run_value(&identifier_runs[0], identifier_runs.len, 2, r) & 2 != 0
}

// --------------------------------------------------------------------
// case

// to_upper is Python's str.upper().
pub fn to_upper(s string) string {
	if is_ascii(s) {
		return s.to_upper()
	}
	mut sb := strings.new_builder(s.len + 8)
	for r in code_points(s) {
		write_upper(mut sb, r)
	}
	return sb.str()
}

// known is the other case of a character, unless V knows it from a later version of Unicode.
fn known(r rune, other rune) u32 {
	return if other == r || category(r) == 'Cn' || category(other) == 'Cn' {
		u32(r)
	} else {
		u32(other)
	}
}

fn write_upper(mut sb strings.Builder, r rune) {
	if r >= 0x80 {
		if t := special_upper[int(r)] {
			sb.write_string(t)
			return
		}
	}
	write_code_point(mut sb, known(r, r.to_upper()))
}

fn write_title(mut sb strings.Builder, r rune) {
	if r >= 0x80 {
		if t := special_title[int(r)] {
			sb.write_string(t)
			return
		}
	}
	write_code_point(mut sb, known(r, r.to_title()))
}

// write_lower writes the lowercase of the character at runes[i].
fn write_lower(mut sb strings.Builder, runes []rune, i int) {
	r := runes[i]
	if r == 0x130 {
		sb.write_string('i\u0307')
	} else if r == 0x3a3 {
		write_code_point(mut sb, if is_final_sigma(runes, i) { u32(0x3c2) } else { u32(0x3c3) })
	} else {
		write_code_point(mut sb, known(r, r.to_lower()))
	}
}

// is_final_sigma tells whether the sigma at runes[i] ends a word.
fn is_final_sigma(runes []rune, i int) bool {
	mut j := i - 1
	for j >= 0 && is_case_ignorable(runes[j]) {
		j--
	}
	if j < 0 || !is_cased(runes[j]) {
		return false
	}
	j = i + 1
	for j < runes.len && is_case_ignorable(runes[j]) {
		j++
	}
	return j == runes.len || !is_cased(runes[j])
}

fn is_case_ignorable(r rune) bool {
	return r in [`'`, `.`, `:`, `·`, `’`, `‘`, `․`, `‧`] || category(r) in [
		'Mn',
		'Me',
		'Cf',
		'Lm',
		'Sk',
	]
}

// to_lower is Python's str.lower().
pub fn to_lower(s string) string {
	if is_ascii(s) {
		return s.to_lower()
	}
	mut sb := strings.new_builder(s.len + 8)
	runes := code_points(s)
	for i in 0 .. runes.len {
		write_lower(mut sb, runes, i)
	}
	return sb.str()
}

// capitalize is Python's str.capitalize().
pub fn capitalize(s string) string {
	mut sb := strings.new_builder(s.len + 8)
	runes := code_points(s)
	for i in 0 .. runes.len {
		if i == 0 {
			write_title(mut sb, runes[0])
		} else {
			write_lower(mut sb, runes, i)
		}
	}
	return sb.str()
}

// to_title is Python's str.title().
pub fn to_title(s string) string {
	mut sb := strings.new_builder(s.len + 8)
	runes := code_points(s)
	mut cased := false
	for i, r in runes {
		if cased {
			write_lower(mut sb, runes, i)
		} else {
			write_title(mut sb, r)
		}
		cased = is_cased(r)
	}
	return sb.str()
}

// swapcase is Python's str.swapcase().
pub fn swapcase(s string) string {
	mut sb := strings.new_builder(s.len + 8)
	runes := code_points(s)
	for i, r in runes {
		if is_upper(r) {
			write_lower(mut sb, runes, i)
		} else if is_lower(r) {
			write_upper(mut sb, r)
		} else {
			write_code_point(mut sb, u32(r))
		}
	}
	return sb.str()
}

// casefold is Python's str.casefold().
pub fn casefold(s string) string {
	if is_ascii(s) {
		return s.to_lower()
	}
	mut sb := strings.new_builder(s.len + 8)
	for r in code_points(s) {
		if t := special_fold[int(r)] {
			sb.write_string(t)
		} else {
			write_code_point(mut sb, known(r, r.to_lower()))
		}
	}
	return sb.str()
}

// --------------------------------------------------------------------
// normalization

const hangul_s = u32(0xac00)
const hangul_l = u32(0x1100)
const hangul_v = u32(0x1161)
const hangul_t = u32(0x11a7)

// decomposition are the characters that a character decomposes to, and whether it is one of
// compatibility; nothing when it does not.
fn decomposition(r rune) ([]rune, bool) {
	mut lo := 0
	mut hi := decomposition_index.len
	for lo < hi {
		mid := (lo + hi) / 2
		e := decomposition_index[mid]
		c := u32(e >> 40)
		if c == u32(r) {
			pos := int(u32(e) >> 8)
			mut out := []rune{cap: int(e & 0xff)}
			for i in pos .. pos + int(e & 0xff) {
				out << rune(decomposition_data[i])
			}
			return out, (e >> 32) & 1 != 0
		}
		if c < u32(r) {
			lo = mid + 1
		} else {
			hi = mid
		}
	}
	return []rune{}, false
}

fn decompose(mut out []rune, r rune, compat bool) {
	if r < 0xa0 {
		out << r
		return
	}
	c := u32(r)
	if c >= hangul_s && c < hangul_s + 11172 {
		i := c - hangul_s
		out << rune(hangul_l + i / 588)
		out << rune(hangul_v + i % 588 / 28)
		if i % 28 != 0 {
			out << rune(hangul_t + i % 28)
		}
		return
	}
	parts, is_compat := decomposition(r)
	if parts.len == 0 || (is_compat && !compat) {
		out << r
		return
	}
	for p in parts {
		decompose(mut out, p, compat)
	}
}

fn compose_pair(a rune, b rune) ?rune {
	x := u32(a)
	y := u32(b)
	if x >= hangul_l && x < hangul_l + 19 && y >= hangul_v && y < hangul_v + 21 {
		return rune(hangul_s + ((x - hangul_l) * 21 + (y - hangul_v)) * 28)
	}
	if x >= hangul_s && x < hangul_s + 11172 && (x - hangul_s) % 28 == 0 && y > hangul_t
		&& y < hangul_t + 28 {
		return rune(x + (y - hangul_t))
	}
	key := (u64(x) << 24) | u64(y)
	mut lo := 0
	mut hi := composition_pairs.len
	for lo < hi {
		mid := (lo + hi) / 2
		e := composition_pairs[mid]
		if e == key {
			return rune(composition_results[mid])
		}
		if e < key {
			lo = mid + 1
		} else {
			hi = mid
		}
	}
	return none
}

// normalize is Python's unicodedata.normalize(form, s); none when there is no such form.
pub fn normalize(form string, s string) ?string {
	if form !in ['NFC', 'NFD', 'NFKC', 'NFKD'] {
		return none
	}
	if is_ascii(s) {
		return s
	}
	mut runes := []rune{cap: s.len}
	for r in code_points(s) {
		decompose(mut runes, r, form.len == 4)
	}
	// canonical order: combining characters by their class, those of the same class as they were
	for i in 1 .. runes.len {
		r := runes[i]
		class := combining(r)
		if class == 0 {
			continue
		}
		mut j := i
		for j > 0 && combining(runes[j - 1]) > class {
			runes[j] = runes[j - 1]
			j--
		}
		runes[j] = r
	}
	if form.ends_with('D') || runes.len == 0 {
		return from_code_points(runes)
	}
	mut out := []rune{cap: runes.len}
	mut starter := -1
	mut last := 0 // the class of the last character that was kept after the starter
	for r in runes {
		class := combining(r)
		if starter >= 0 && (last < class || (last == 0 && starter == out.len - 1)) {
			if c := compose_pair(out[starter], r) {
				out[starter] = c
				continue
			}
		}
		if class == 0 {
			starter = out.len
		}
		last = class
		out << r
	}
	return from_code_points(out)
}
