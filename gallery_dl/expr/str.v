module expr

import strings
import gallery_dl.unicodedata
import gallery_dl.value { Value, new_error, v }

// The methods of str and bytes.

const str_methods = ['capitalize', 'casefold', 'center', 'count', 'encode', 'endswith', 'expandtabs',
	'find', 'format', 'format_map', 'index', 'isalnum', 'isalpha', 'isascii', 'isdecimal', 'isdigit',
	'isidentifier', 'islower', 'isnumeric', 'isprintable', 'isspace', 'istitle', 'isupper', 'join',
	'ljust', 'lower', 'lstrip', 'maketrans', 'partition', 'removeprefix', 'removesuffix', 'replace',
	'rfind', 'rindex', 'rjust', 'rpartition', 'rsplit', 'rstrip', 'split', 'splitlines', 'startswith',
	'strip', 'swapcase', 'title', 'translate', 'upper', 'zfill']

const bytes_methods = ['capitalize', 'center', 'count', 'decode', 'endswith', 'expandtabs', 'find',
	'fromhex', 'hex', 'index', 'isalnum', 'isalpha', 'isascii', 'isdigit', 'islower', 'isspace',
	'istitle', 'isupper', 'join', 'ljust', 'lower', 'lstrip', 'partition', 'removeprefix',
	'removesuffix', 'replace', 'rfind', 'rindex', 'rjust', 'rpartition', 'rsplit', 'rstrip', 'split',
	'splitlines', 'startswith', 'strip', 'swapcase', 'title', 'translate', 'upper', 'zfill']

// Str are the characters of a str, or the bytes of a bytes object, that a method is called on.
struct Str {
	s        string
	is_bytes bool
}

fn (x Str) type_name() string {
	return if x.is_bytes { 'bytes' } else { 'str' }
}

fn (x Str) make(s string) Value {
	return if x.is_bytes { value.bytes(s.bytes()) } else { v(s) }
}

fn (x Str) make_list(parts []string) Value {
	return value.list(parts.map(x.make(it)))
}

// single tells whether every byte is a character.
fn (x Str) single() bool {
	return x.is_bytes || unicodedata.is_ascii(x.s)
}

fn (x Str) len() int {
	return if x.is_bytes { x.s.len } else { x.s.len_utf8() }
}

// offset is where a character starts.
fn (x Str) offset(index int) int {
	if x.single() {
		return index
	}
	mut n := 0
	for i, c in x.s {
		if c & 0xc0 != 0x80 {
			if n == index {
				return i
			}
			n++
		}
	}
	return x.s.len
}

// index is the number of the character that starts at an offset.
fn (x Str) index(offset int) int {
	return if x.single() { offset } else { x.s[..offset].len_utf8() }
}

// span are the offsets of the characters from `start` to `end`, the optional arguments of find(),
// startswith() and the like. The first is after the end of the string when there is no such place.
fn (x Str) span(start Value, end Value) !(int, int) {
	a := if given(start) { start } else { none_ }
	b := if given(end) { end } else { none_ }
	if a.is_none() && b.is_none() {
		return 0, x.s.len
	}
	len := x.len()
	from := slice_index(a, len, 0, 0, len + 1)!
	to := slice_index(b, len, len, 0, len)!
	if from > len || from > to {
		return x.s.len + 1, x.s.len
	}
	return x.offset(from), x.offset(to)
}

// arg is a str argument, or a bytes one for a method of bytes.
fn (x Str) arg(a Value, msg string) !string {
	if a.kind == (if x.is_bytes { value.Kind.bytes } else { value.Kind.text }) {
		return a.s
	}
	if x.is_bytes {
		return type_error("a bytes-like object is required, not '${a.full_type_name()}'")
	}
	return type_error('${msg}, not ${a.full_type_name()}')
}

fn (x Str) find(sub string, from int, to int, last bool) int {
	if from > to {
		return -1
	}
	s := x.s[from..to]
	i := if last { s.last_index(sub) or { -1 } } else { s.index(sub) or { -1 } }
	if sub == '' {
		return x.index(if last { to } else { from })
	}
	return if i < 0 { -1 } else { x.index(from + i) }
}

fn is_blank(x Str, r rune) bool {
	return if x.is_bytes { r < 0x80 && u8(r).is_space() } else { unicodedata.is_space(r) }
}

fn (x Str) runes() []rune {
	return if x.is_bytes { x.s.bytes().map(rune(it)) } else { unicodedata.code_points(x.s) }
}

// strip removes the characters of `chars`, or spaces when it is None, from the ends.
fn (x Str) strip(chars Value, left bool, right bool) !string {
	set := if given(chars) && !chars.is_none() {
		s := x.arg(chars, 'strip arg must be None or str')!
		Str{s, x.is_bytes}.runes()
	} else {
		[]rune{}
	}
	is_set := given(chars) && !chars.is_none()
	r := x.runes()
	mut from := 0
	mut to := r.len
	if left {
		for from < to && ((is_set && r[from] in set) || (!is_set && is_blank(x, r[from]))) {
			from++
		}
	}
	if right {
		for to > from && ((is_set && r[to - 1] in set) || (!is_set && is_blank(x, r[to - 1]))) {
			to--
		}
	}
	if from == 0 && to == r.len {
		return x.s
	}
	return if x.single() { x.s[from..to] } else { unicodedata.from_code_points(r[from..to]) }
}

// words splits at runs of spaces.
fn (x Str) words(max i64, from_right bool) []string {
	r := x.runes()
	text := fn [x] (part []rune) string {
		return if x.is_bytes {
			part.map(u8(it)).bytestr()
		} else {
			unicodedata.from_code_points(part)
		}
	}
	mut out := []string{}
	if !from_right {
		mut i := 0
		for {
			for i < r.len && is_blank(x, r[i]) {
				i++
			}
			if i >= r.len {
				break
			}
			if max >= 0 && out.len >= max {
				mut end := r.len
				for is_blank(x, r[end - 1]) {
					end--
				}
				// split() keeps the spaces at the end of the last part
				out << text(r[i..])
				break
			}
			start := i
			for i < r.len && !is_blank(x, r[i]) {
				i++
			}
			out << text(r[start..i])
		}
		return out
	}
	mut i := r.len
	for {
		for i > 0 && is_blank(x, r[i - 1]) {
			i--
		}
		if i == 0 {
			break
		}
		if max >= 0 && out.len >= max {
			out << text(r[..i])
			break
		}
		end := i
		for i > 0 && !is_blank(x, r[i - 1]) {
			i--
		}
		out << text(r[i..end])
	}
	return out.reverse()
}

fn (x Str) split(sep Value, max i64, from_right bool) ![]string {
	if !given(sep) || sep.is_none() {
		return x.words(max, from_right)
	}
	d := x.arg(sep, 'must be str or None')!
	if d == '' {
		return value_error('empty separator')
	}
	mut out := []string{}
	if from_right {
		mut to := x.s.len
		for max < 0 || out.len < max {
			i := x.s[..to].last_index(d) or { break }
			out << x.s[i + d.len..to]
			to = i
		}
		out << x.s[..to]
		return out.reverse()
	}
	mut from := 0
	for max < 0 || out.len < max {
		i := x.s.index_after(d, from) or { break }
		out << x.s[from..i]
		from = i + d.len
	}
	out << x.s[from..]
	return out
}

fn (x Str) splitlines(keepends bool) []string {
	r := x.runes()
	mut out := []string{}
	mut start := 0
	mut i := 0
	for i < r.len {
		c := u32(r[i])
		is_break := c == 0x0a || c == 0x0d || (!x.is_bytes
			&& (c in [u32(0x0b), 0x0c, 0x1c, 0x1d, 0x1e, 0x85, 0x2028, 0x2029]))
		if !is_break {
			i++
			continue
		}
		end := i
		i += if c == 0x0d && i + 1 < r.len && r[i + 1] == `\n` { 2 } else { 1 }
		out << x.part(r, start, if keepends { i } else { end })
		start = i
	}
	if start < r.len {
		out << x.part(r, start, r.len)
	}
	return out
}

fn (x Str) part(r []rune, from int, to int) string {
	return if x.single() { x.s[from..to] } else { unicodedata.from_code_points(r[from..to]) }
}

fn (x Str) replace(old string, new string, count i64) string {
	if count == 0 {
		return x.s
	}
	mut sb := strings.new_builder(x.s.len)
	mut n := i64(0)
	if old == '' {
		// between all characters
		for r in x.runes() {
			if count < 0 || n < count {
				sb.write_string(new)
				n++
			}
			if x.is_bytes {
				sb.write_u8(u8(r))
			} else {
				unicodedata.write_code_point(mut sb, u32(r))
			}
		}
		if count < 0 || n < count {
			sb.write_string(new)
		}
		return sb.str()
	}
	mut from := 0
	for count < 0 || n < count {
		i := x.s.index_after(old, from) or { break }
		sb.write_string(x.s[from..i])
		sb.write_string(new)
		from = i + old.len
		n++
	}
	sb.write_string(x.s[from..])
	return sb.str()
}

// affix tells whether the string starts, or ends, with a prefix or with one of a tuple.
fn (x Str) affix(name string, a Value, from int, to int) !bool {
	if a.is_tuple() {
		for e in a.arr() {
			if e.kind != (if x.is_bytes { value.Kind.bytes } else { value.Kind.text }) {
				return if x.is_bytes {
					type_error("a bytes-like object is required, not '${e.full_type_name()}'")
				} else {
					type_error('tuple for ${name} must only contain str, not ${e.full_type_name()}')
				}
			}
			if x.affix(name, e, from, to)! {
				return true
			}
		}
		return false
	}
	if a.kind != (if x.is_bytes { value.Kind.bytes } else { value.Kind.text }) {
		t := x.type_name()
		return type_error('${name} first arg must be ${t} or a tuple of ${t}, not ${a.full_type_name()}')
	}
	if from > to {
		return false
	}
	s := x.s[from..to]
	return if name == 'startswith' { s.starts_with(a.s) } else { s.ends_with(a.s) }
}

// all_runes is what the is...() methods are made of: false for an empty string.
fn (x Str) all_runes(test fn (rune) bool) bool {
	if x.s == '' {
		return false
	}
	for r in x.runes() {
		if (x.is_bytes && r >= 0x80) || !test(r) {
			return false
		}
	}
	return true
}

fn (x Str) has_case(upper bool) bool {
	mut cased := false
	for r in x.runes() {
		if x.is_bytes && r >= 0x80 {
			continue
		}
		other := if upper { unicodedata.is_lower(r) } else { unicodedata.is_upper(r) }
		if other || unicodedata.is_title(r) {
			return false
		}
		cased = cased || unicodedata.is_cased(r)
	}
	return cased
}

fn (x Str) is_title() bool {
	mut cased := false
	mut previous := false
	for r in x.runes() {
		if unicodedata.is_upper(r) || unicodedata.is_title(r) {
			if previous {
				return false
			}
			previous = true
			cased = true
		} else if unicodedata.is_lower(r) {
			if !previous {
				return false
			}
			cased = true
		} else {
			previous = false
		}
	}
	return cased
}

fn is_identifier(s string) bool {
	for i, r in unicodedata.code_points(s) {
		if (i == 0 && !unicodedata.is_identifier_start(r)) || !unicodedata.is_identifier_part(r) {
			return false
		}
	}
	return s != ''
}

// change_case applies a function of `unicode`; the letters of bytes are those of ASCII.
fn (x Str) change_case(name string) string {
	s := x.s
	if !x.is_bytes {
		return match name {
			'upper' { unicodedata.to_upper(s) }
			'lower' { unicodedata.to_lower(s) }
			'title' { unicodedata.to_title(s) }
			'swapcase' { unicodedata.swapcase(s) }
			'casefold' { unicodedata.casefold(s) }
			else { unicodedata.capitalize(s) }
		}
	}
	mut out := []u8{cap: s.len}
	mut previous := false
	for i, c in s.bytes() {
		upper := match name {
			'upper' { true }
			'lower' { false }
			'title' { !previous }
			'swapcase' { !c.is_capital() }
			else { i == 0 }
		}

		is_letter := c.is_letter()
		out << if !is_letter {
			c
		} else if upper {
			c & 0xdf
		} else {
			c | 0x20
		}
		previous = is_letter
	}
	return out.bytestr()
}

fn (x Str) justify(name string, a []Value) !string {
	width := int_arg(a[0])!
	mut fill := ' '
	if given(a[1]) {
		if x.is_bytes && (a[1].kind != .bytes || a[1].len() != 1) {
			return type_error('${name}() argument 2 must be a byte string of length 1, not ${a[1].full_type_name()}')
		}
		if !x.is_bytes && !a[1].is_str() {
			return type_error('The fill character must be a unicode character, not ${a[1].full_type_name()}')
		}
		if a[1].len() != 1 {
			return type_error('The fill character must be exactly one character long')
		}
		fill = a[1].s
	}
	if width <= x.len() {
		return x.s
	}
	check_width(int(width))!
	n := int(width) - x.len()
	left := match name {
		'ljust' { 0 }
		'rjust' { n }
		else { n / 2 + (n & int(width) & 1) }
	}
	return fill.repeat(left) + x.s + fill.repeat(n - left)
}

fn (x Str) expandtabs(size int) string {
	mut sb := strings.new_builder(x.s.len + 16)
	mut column := 0
	for r in x.runes() {
		if r == `\t` {
			if size > 0 {
				n := size - column % size
				column += n
				sb.write_string(' '.repeat(n))
			}
			continue
		}
		column = if r in [`\n`, `\r`] { 0 } else { column + 1 }
		if x.is_bytes {
			sb.write_u8(u8(r))
		} else {
			unicodedata.write_code_point(mut sb, u32(r))
		}
	}
	return sb.str()
}

// call are the methods that str and bytes share.
fn (x Str) call(name string, args []Value, kw Value) !Value {
	t := x.type_name()
	full := '${t}.${name}'
	match name {
		'upper', 'lower', 'title', 'swapcase', 'casefold', 'capitalize' {
			bind(full, [], args, kw)!
			return x.make(x.change_case(name))
		}
		'strip', 'lstrip', 'rstrip' {
			a := bind(name, ['/chars?'], args, kw)!
			if given(a[0]) && !a[0].is_none() && !x.is_bytes && !a[0].is_str() {
				return type_error('${name} arg must be None or str')
			}
			return x.make(x.strip(a[0], name != 'rstrip', name != 'lstrip')!)
		}
		'split', 'rsplit' {
			a := bind(name, ['sep?', 'maxsplit?'], args, kw)!
			max := if given(a[1]) { int_arg(a[1])! } else { i64(-1) }
			return x.make_list(x.split(a[0], max, name == 'rsplit')!)
		}
		'splitlines' {
			a := bind(name, ['keepends?'], args, kw)!
			return x.make_list(x.splitlines(given(a[0]) && c_int_arg(a[0])! != 0))
		}
		'partition', 'rpartition' {
			a := bind(full, ['/sep'], args, kw)!
			sep := x.arg(a[0], 'must be str')!
			if sep == '' {
				return value_error('empty separator')
			}
			i := if name == 'partition' {
				x.s.index(sep) or { -1 }
			} else {
				x.s.last_index(sep) or { -1 }
			}
			parts := if i >= 0 {
				[x.s[..i], sep, x.s[i + sep.len..]]
			} else if name == 'partition' {
				[x.s, '', '']
			} else {
				['', '', x.s]
			}
			return value.tuple(parts.map(x.make(it)))
		}
		'find', 'rfind', 'index', 'rindex' {
			a := bind(name, ['/sub', '/start?', '/end?'], args, kw)!
			mut sub := ''
			if x.is_bytes && a[0].is_int() {
				sub = byte_arg(a[0], 'byte')!
			} else {
				sub = x.arg(a[0], 'must be str')!
			}
			from, to := x.span(a[1], a[2])!
			i := x.find(sub, from, to, name[0] == `r`)
			if i < 0 && name.ends_with('index') {
				return value_error(if x.is_bytes {
					'subsection not found'
				} else {
					'substring not found'
				})
			}
			return v(i)
		}
		'count' {
			a := bind(name, ['/sub', '/start?', '/end?'], args, kw)!
			sub := if x.is_bytes && a[0].is_int() {
				byte_arg(a[0], 'byte')!
			} else {
				x.arg(a[0], 'must be str')!
			}
			from, to := x.span(a[1], a[2])!
			if from > to {
				return v(0)
			}
			part := x.s[from..to]
			return v(if sub == '' { Str{part, x.is_bytes}.len() + 1 } else { part.count(sub) })
		}
		'startswith', 'endswith' {
			a := bind(name, ['/prefix', '/start?', '/end?'], args, kw)!
			from, to := x.span(a[1], a[2])!
			return v(x.affix(name, a[0], from, to)!)
		}
		'removeprefix', 'removesuffix' {
			a := bind(full, ['/prefix'], args, kw)!
			if !x.is_bytes && !a[0].is_str() {
				return type_error('${name}() argument must be str, not ${a[0].full_type_name()}')
			}
			affix := x.arg(a[0], '')!
			return x.make(if name == 'removeprefix' {
				x.s.trim_string_left(affix)
			} else {
				x.s.trim_string_right(affix)
			})
		}
		'replace' {
			a := bind(name, ['/old', '/new', '/count?'], args, kw)!
			for i in 0 .. 2 {
				x.arg(a[i], 'replace() argument ${i + 1} must be str')!
			}
			count := if given(a[2]) { int_arg(a[2])! } else { i64(-1) }
			return x.make(x.replace(a[0].s, a[1].s, count))
		}
		'join' {
			a := bind(full, ['/iterable'], args, kw)!
			items := a[0].iter() or {
				if !is_iterable(a[0]) {
					return type_error('can only join an iterable')
				}
				return err
			}
			mut parts := []string{cap: items.len}
			for i, e in items {
				if e.kind != (if x.is_bytes { value.Kind.bytes } else { value.Kind.text }) {
					return type_error(if x.is_bytes {
						'sequence item ${i}: expected a bytes-like object, ${e.full_type_name()} found'
					} else {
						'sequence item ${i}: expected str instance, ${e.full_type_name()} found'
					})
				}
				parts << e.s
			}
			return x.make(parts.join(x.s))
		}
		'center', 'ljust', 'rjust' {
			a := bind(name, ['/width', '/fillchar?'], args, kw)!
			return x.make(x.justify(name, a)!)
		}
		'zfill' {
			a := bind(full, ['/width'], args, kw)!
			width := int_arg(a[0])!
			if width <= x.len() {
				return x.make(x.s)
			}
			check_width(int(width))!
			n := int(width) - x.len()
			signed := x.s != '' && x.s[0] in [`+`, `-`]
			return x.make(if signed {
				x.s[..1] + '0'.repeat(n) + x.s[1..]
			} else {
				'0'.repeat(n) + x.s
			})
		}
		'expandtabs' {
			a := bind(name, ['tabsize?'], args, kw)!
			return x.make(x.expandtabs(if given(a[0]) { c_int_arg(a[0])! } else { 8 }))
		}
		'isalnum', 'isalpha', 'isascii', 'isdecimal', 'isdigit', 'isidentifier', 'islower',
		'isnumeric', 'isprintable', 'isspace', 'istitle', 'isupper' {
			bind(full, [], args, kw)!
			return v(match name {
				'isalnum' { x.all_runes(unicodedata.is_alnum) }
				'isalpha' { x.all_runes(unicodedata.is_alpha) }
				'isascii' { unicodedata.is_ascii(x.s) }
				'isdecimal' { x.all_runes(unicodedata.is_decimal) }
				'isdigit' { x.all_runes(unicodedata.is_digit) }
				'isidentifier' { is_identifier(x.s) }
				'islower' { x.has_case(false) }
				'isnumeric' { x.all_runes(unicodedata.is_numeric) }
				'isprintable' { x.s == '' || x.all_runes(unicodedata.is_printable) }
				'isspace' {
					x.all_runes(if x.is_bytes { is_byte_space } else { unicodedata.is_space })
				}
				'istitle' { x.is_title() }
				else { x.has_case(true) }
			})
		}
		'translate' {
			return x.translate(args, kw)!
		}
		else {}
	}

	return if x.is_bytes { x.bytes_call(name, args, kw)! } else { x.str_call(name, args, kw)! }
}

// byte_arg is a byte that is given as a number.
fn byte_arg(x Value, what string) !string {
	n := index_of(x)!
	if n.kind == .bigint || n.num < 0 || n.num > 255 {
		return value_error('${what} must be in range(0, 256)')
	}
	return u8(n.num).ascii_str()
}

fn is_byte_space(r rune) bool {
	return r in [` `, `\t`, `\n`, `\r`, `\v`, `\f`]
}

fn (x Str) str_call(name string, args []Value, kw Value) !Value {
	match name {
		'encode' {
			a := bind(name, ['encoding?', 'errors?'], args, kw)!
			encoding := codec_arg(name, a, 0, 'utf-8')!
			return value.bytes(encode(x.s, encoding, codec_arg(name, a, 1, 'strict')!)!)
		}
		'format' {
			return v(str_format(x.s, args, kw)!)
		}
		'format_map' {
			a := bind('str.format_map', ['/mapping'], args, kw)!
			return v(str_format_map(x.s, a[0])!)
		}
		'maketrans' {
			return make_translation(args, kw)!
		}
		else {
			return attribute_error(v(x.s), name)
		}
	}
}

fn (x Str) bytes_call(name string, args []Value, kw Value) !Value {
	match name {
		'decode' {
			a := bind(name, ['encoding?', 'errors?'], args, kw)!
			encoding := codec_arg(name, a, 0, 'utf-8')!
			errors := codec_arg(name, a, 1, 'strict')!
			return v(if x.s == '' { '' } else { decode(x.s, encoding, errors)! })
		}
		'hex' {
			a := bind(name, ['sep?', 'bytes_per_sep?'], args, kw)!
			h := x.s.bytes().hex()
			if !given(a[0]) {
				return v(h)
			}
			if a[0].kind !in [.text, .bytes] {
				return type_error("object of type '${a[0].full_type_name()}' has no len()")
			}
			if a[0].len() != 1 {
				return value_error('sep must be length 1.')
			}
			if !unicodedata.is_ascii(a[0].s) {
				return value_error('sep must be ASCII.')
			}
			per := if given(a[1]) { c_int_arg(a[1])! } else { 1 }
			mut parts := []string{}
			for i in 0 .. x.s.len {
				parts << h[2 * i..2 * i + 2]
				from_end := x.s.len - i - 1
				at := if per > 0 { from_end } else { i + 1 }
				size := if per < 0 { -per } else { per }
				if from_end > 0 && size > 0 && at % size == 0 {
					parts << a[0].s
				}
			}
			return v(parts.join(''))
		}
		'fromhex' {
			a := bind('bytes.fromhex', ['/string'], args, kw)!
			return bytes_fromhex(a[0])!
		}
		else {
			return attribute_error(value.bytes(x.s.bytes()), name)
		}
	}
}

fn bytes_fromhex(x Value) !Value {
	if !x.is_str() {
		return type_error('fromhex() argument must be str, not ${x.full_type_name()}')
	}
	mut out := []u8{}
	mut i := 0
	for i < x.s.len {
		if x.s[i].is_space() {
			i++
			continue
		}
		for j in 0 .. 2 {
			if i + j >= x.s.len || !x.s[i + j].is_hex_digit() {
				return value_error('non-hexadecimal number found in fromhex() arg at position ${i + j}')
			}
		}
		out << u8(hex_value(x.s[i]) * 16 + hex_value(x.s[i + 1]))
		i += 2
	}
	return value.bytes(out)
}

// make_translation is str.maketrans().
fn make_translation(args []Value, kw Value) !Value {
	a := bind('maketrans', ['/x', '/y?', '/z?'], args, kw)!
	d := value.new_dict()
	if !given(a[1]) {
		if !a[0].is_dict() {
			return type_error('if you give only one argument to maketrans it must be a dict')
		}
		vals := a[0].values()
		for i, k in a[0].key_values() {
			if k.is_str() {
				if k.len() != 1 {
					return value_error('string keys in translate table must be of length 1')
				}
				d.set_key(v(int(unicodedata.code_points(k.s)[0])), vals[i])!
			} else {
				d.set_key(index_of(k)!, vals[i])!
			}
		}
		return d
	}
	for i, e in a {
		if given(e) && !e.is_str() {
			return type_error('maketrans() argument ${i + 1} must be str, not ${e.full_type_name()}')
		}
	}
	from := unicodedata.code_points(a[0].s)
	to := unicodedata.code_points(a[1].s)
	if from.len != to.len {
		return value_error('the first two maketrans arguments must have equal length')
	}
	for i, r in from {
		d.set_key(v(int(r)), v(int(to[i])))!
	}
	if given(a[2]) {
		for r in unicodedata.code_points(a[2].s) {
			d.set_key(v(int(r)), none_)!
		}
	}
	return d
}

fn (x Str) translate(args []Value, kw Value) !Value {
	if x.is_bytes {
		a := bind('translate', ['/table', 'delete?'], args, kw)!
		drop := if given(a[1]) { a[1].s } else { '' }
		mut out := []u8{}
		for c in x.s.bytes() {
			if drop.contains_u8(c) {
				continue
			}
			out << if a[0].is_none() { c } else { a[0].s[c] }
		}
		return value.bytes(out)
	}
	a := bind('str.translate', ['/table'], args, kw)!
	mut sb := strings.new_builder(x.s.len)
	for r in unicodedata.code_points(x.s) {
		to := getitem(a[0], v(int(r))) or {
			if err is value.PyError {
				if err.name in ['KeyError', 'IndexError'] {
					unicodedata.write_code_point(mut sb, u32(r))
					continue
				}
			}
			return err
		}
		match to.kind {
			.null {}
			.integer {
				unicodedata.write_code_point(mut sb, u32(to.num))
			}
			.text {
				sb.write_string(to.s)
			}
			else {
				return type_error('character mapping must return integer, None or str')
			}
		}
	}
	return v(sb.str())
}

// --------------------------------------------------------------------
// codecs

fn codec_arg(fname string, args []Value, i int, default string) !string {
	if !given(args[i]) {
		return default
	}
	if !args[i].is_str() {
		what := if i == 0 { 'encoding' } else { 'errors' }
		return type_error("${fname}() argument '${what}' must be str, not ${args[i].full_type_name()}")
	}
	return args[i].s
}

fn codec_name(name string) string {
	n := name.to_lower().replace_each(['-', '', '_', '', ' ', ''])
	return match n {
		'utf8', 'u8', 'cp65001' { 'utf-8' }
		'utf8sig' { 'utf-8-sig' }
		'ascii', 'usascii', '646' { 'ascii' }
		'latin1', 'latin', 'l1', 'iso88591', '88591', 'cp819' { 'latin-1' }
		'utf16', 'u16' { 'utf-16' }
		'utf16le' { 'utf-16-le' }
		'utf16be' { 'utf-16-be' }
		'utf32', 'u32' { 'utf-32' }
		'utf32le' { 'utf-32-le' }
		'utf32be' { 'utf-32-be' }
		'cp1252', 'windows1252', '1252' { 'cp1252' }
		else { '' }
	}
}

// the characters of 0x80 to 0x9f in cp1252, 0 for those that it has not
const cp1252 = [u32(0x20ac), 0, 0x201a, 0x192, 0x201e, 0x2026, 0x2020, 0x2021, 0x2c6, 0x2030, 0x160,
	0x2039, 0x152, 0, 0x17d, 0, 0, 0x2018, 0x2019, 0x201c, 0x201d, 0x2022, 0x2013, 0x2014, 0x2dc,
	0x2122, 0x161, 0x203a, 0x153, 0, 0x17e, 0x178]!

fn put_unit(mut out []u8, n u32, size int, big_endian bool) {
	for i in 0 .. size {
		shift := if big_endian { 8 * (size - 1 - i) } else { 8 * i }
		out << u8(n >> u32(shift))
	}
}

// encode is Python's s.encode(encoding, errors).
pub fn encode(s string, encoding string, errors string) ![]u8 {
	name := codec_name(encoding)
	if name == '' {
		return new_error('LookupError', 'unknown encoding: ${encoding}')
	}
	mut out := []u8{cap: s.len}
	if name.starts_with('utf-') {
		match name {
			'utf-8-sig' { out << [u8(0xef), 0xbb, 0xbf] }
			'utf-16' { out << [u8(0xff), 0xfe] }
			'utf-32' { out << [u8(0xff), 0xfe, 0, 0] }
			else {}
		}
	}
	if name == 'utf-8' && !has_surrogates(s) {
		return s.bytes()
	}
	runes := unicodedata.code_points(s)
	is_be := name.ends_with('be')
	mut i := 0
	for i < runes.len {
		c := u32(runes[i])
		mut ok := true
		match name {
			'utf-8', 'utf-8-sig' {
				if c >= 0xd800 && c < 0xe000 {
					ok = false
				} else {
					out << code_point(c).bytes()
				}
			}
			'ascii' {
				ok = c < 0x80
				if ok {
					out << u8(c)
				}
			}
			'latin-1' {
				ok = c < 0x100
				if ok {
					out << u8(c)
				}
			}
			'cp1252' {
				mut b := i64(-1)
				if c < 0x80 || (c >= 0xa0 && c < 0x100) {
					b = c
				} else {
					for j, e in cp1252 {
						if e == c && e != 0 {
							b = 0x80 + j
						}
					}
				}
				ok = b >= 0
				if ok {
					out << u8(b)
				}
			}
			else {
				if c >= 0xd800 && c < 0xe000 {
					ok = false
				} else if name.starts_with('utf-32') {
					put_unit(mut out, c, 4, is_be)
				} else if c < 0x10000 {
					put_unit(mut out, c, 2, is_be)
				} else {
					put_unit(mut out, 0xd800 + ((c - 0x10000) >> 10), 2, is_be)
					put_unit(mut out, 0xdc00 + ((c - 0x10000) & 0x3ff), 2, is_be)
				}
			}
		}

		if ok {
			i++
			continue
		}
		match errors {
			'ignore' {}
			'replace' {
				out << `?`
			}
			'backslashreplace' {
				out << value.escape_rune(runes[i]).bytes()
			}
			'xmlcharrefreplace' {
				out << '&#${c};'.bytes()
			}
			'surrogateescape' {
				if c >= 0xdc80 && c < 0xdd00 {
					out << u8(c - 0xdc00)
				} else {
					return encode_error(name, runes, i)
				}
			}
			'surrogatepass' {
				if name.starts_with('utf-16') {
					put_unit(mut out, c, 2, is_be)
				} else {
					out << code_point(c).bytes()
				}
			}
			'strict' {
				return encode_error(name, runes, i)
			}
			else {
				return new_error('LookupError', "unknown error handler name '${errors}'")
			}
		}

		i++
	}
	return out
}

fn has_surrogates(s string) bool {
	for i, c in s {
		if c == 0xed && i + 1 < s.len && s[i + 1] >= 0xa0 {
			return true
		}
	}
	return false
}

fn encode_error(name string, runes []rune, at int) IError {
	is_bad := fn [name] (r rune) bool {
		return match name {
			'ascii' { r >= 0x80 }
			'latin-1' { r >= 0x100 }
			else { r >= 0xd800 && r < 0xe000 }
		}
	}
	mut end := at + 1
	for name != 'cp1252' && end < runes.len && is_bad(runes[end]) {
		end++
	}
	codec := if name == 'cp1252' { 'charmap' } else { name }
	why := match name {
		'ascii' { 'ordinal not in range(128)' }
		'latin-1' { 'ordinal not in range(256)' }
		'cp1252' { 'character maps to <undefined>' }
		else { 'surrogates not allowed' }
	}

	return new_error('UnicodeEncodeError', if end == at + 1 {
		"'${codec}' codec can't encode character '${value.escape_rune(runes[at])}' in position ${at}: ${why}"
	} else {
		"'${codec}' codec can't encode characters in position ${at}-${end - 1}: ${why}"
	})
}

// utf8_error is how many bytes of an invalid sequence at s[i] go together, and what is wrong with
// them; 0 for a valid one.
fn utf8_error(s string, i int) (int, string) {
	c := s[i]
	size := if c < 0x80 {
		return 0, ''
	} else if c >= 0xc2 && c < 0xe0 {
		2
	} else if c >= 0xe0 && c < 0xf0 {
		3
	} else if c >= 0xf0 && c < 0xf5 {
		4
	} else {
		return 1, 'invalid start byte'
	}
	for j in 1 .. size {
		if i + j >= s.len {
			return j, 'unexpected end of data'
		}
		b := s[i + j]
		low := if j == 1 && c == 0xe0 {
			u8(0xa0)
		} else if j == 1 && c == 0xf0 {
			u8(0x90)
		} else {
			u8(0x80)
		}
		high := if j == 1 && c == 0xed {
			u8(0x9f)
		} else if j == 1 && c == 0xf4 {
			u8(0x8f)
		} else {
			u8(0xbf)
		}
		if b < low || b > high {
			return j, 'invalid continuation byte'
		}
	}
	return 0, ''
}

// undecodable is what an error handler makes of the bytes of s[at..at + size].
fn undecodable(errors string, codec string, s string, at int, size int, why string) !string {
	bad := s[at..at + size]
	return match errors {
		'strict' {
			new_error('UnicodeDecodeError', if size == 1 {
				"'${codec}' codec can't decode byte 0x${s[at]:02x} in position ${at}: ${why}"
			} else {
				"'${codec}' codec can't decode bytes in position ${at}-${at + size - 1}: ${why}"
			})
		}
		'ignore' {
			''
		}
		'replace' {
			'\ufffd'
		}
		'backslashreplace' {
			bad.bytes().map('\\x${it:02x}').join('')
		}
		'surrogateescape' {
			bad.bytes().map(code_point(u32(it) + 0xdc00)).join('')
		}
		'surrogatepass' {
			bad
		}
		else {
			new_error('LookupError', "unknown error handler name '${errors}'")
		}
	}
}

// decode is Python's s.decode(encoding, errors) of the bytes of a string.
pub fn decode(s string, encoding string, errors string) !string {
	name := codec_name(encoding)
	if name == '' {
		return new_error('LookupError', 'unknown encoding: ${encoding}')
	}
	mut sb := strings.new_builder(s.len + 8)
	mut i := 0
	match name {
		'utf-8', 'utf-8-sig' {
			if name == 'utf-8-sig' && s.starts_with('\xef\xbb\xbf') {
				i = 3
			}
			for i < s.len {
				if s[i] < 0x80 {
					sb.write_u8(s[i])
					i++
					continue
				}
				size, why := utf8_error(s, i)
				if size == 0 {
					n := if s[i] < 0xe0 {
						2
					} else if s[i] < 0xf0 {
						3
					} else {
						4
					}
					sb.write_string(s[i..i + n])
					i += n
					continue
				}
				sb.write_string(undecodable(errors, 'utf-8', s, i, size, why)!)
				i += size
			}
		}
		'ascii', 'latin-1', 'cp1252' {
			for i < s.len {
				c := s[i]
				mut n := u32(c)
				if c >= 0x80 && (name == 'ascii' || (name == 'cp1252' && c < 0xa0)) {
					n = if name == 'cp1252' { cp1252[c - 0x80] } else { u32(0) }
					if n == 0 {
						codec := if name == 'ascii' { 'ascii' } else { 'charmap' }
						why := if name == 'ascii' {
							'ordinal not in range(128)'
						} else {
							'character maps to <undefined>'
						}
						sb.write_string(undecodable(errors, codec, s, i, 1, why)!)
						i++
						continue
					}
				}
				unicodedata.write_code_point(mut sb, n)
				i++
			}
		}
		else {
			size := if name.starts_with('utf-16') { 2 } else { 4 }
			mut is_be := name.ends_with('be')
			if name in ['utf-16', 'utf-32'] && s.len >= size {
				bom := unit_at(s, 0, size, false)
				if bom == 0xfeff {
					i = size
				} else if (size == 2 && bom == 0xfffe) || bom == 0xfffe0000 {
					i = size
					is_be = true
				}
			}
			codec := if is_be { name.trim_string_right('-be') + '-be' } else { name }
			for i < s.len {
				mut n := u32(0)
				mut bad := 0
				mut why := 'truncated data'
				mut used := size
				if i + size > s.len {
					bad = s.len - i
				} else {
					n = unit_at(s, i, size, is_be)
					if size == 2 && n >= 0xd800 && n < 0xdc00 {
						if i + 4 > s.len {
							bad = s.len - i
							why = 'unexpected end of data'
						} else {
							low := unit_at(s, i + 2, 2, is_be)
							if low >= 0xdc00 && low < 0xe000 {
								n = 0x10000 + ((n - 0xd800) << 10) + (low - 0xdc00)
								used = 4
							} else {
								bad = 2
								why = 'illegal UTF-16 surrogate'
							}
						}
					} else if n > 0x10ffff {
						bad = 4
						why = 'code point not in range(0x110000)'
					} else if n >= 0xdc00 && n < 0xe000 {
						bad = size
						why = if size == 2 {
							'illegal encoding'
						} else {
							'code point in surrogate code point range(0xd800, 0xe000)'
						}
					}
				}
				if bad > 0 {
					sb.write_string(undecodable(errors, codec, s, i, bad, why)!)
					i += bad
					continue
				}
				unicodedata.write_code_point(mut sb, n)
				i += used
			}
		}
	}

	return sb.str()
}

fn unit_at(s string, i int, size int, big_endian bool) u32 {
	mut n := u32(0)
	for j in 0 .. size {
		k := if big_endian { j } else { size - 1 - j }
		n = (n << 8) | u32(s[i + k])
	}
	return n
}
