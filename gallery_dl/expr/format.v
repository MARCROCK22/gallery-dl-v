module expr

import strings
import gallery_dl.unicodedata
import gallery_dl.value { Value, new_error, v }

// Python's three ways to format: format() with its mini-language, str.format(), and `%`.

const max_width = 1 << 31
const max_precision = 1 << 31 - 1

// Spec is a parsed format specification: [[fill]align][sign][#][0][width][grouping][.precision][type]
struct Spec {
mut:
	fill      string = ' '
	align     u8 // 0 without one
	sign      u8 // 0 without one
	alt       bool
	zero      bool // a 0 before the width
	width     int = -1
	sep       u8 // 0, `,` or `_`
	precision int = -1
	kind      rune // 0 without one
}

// read_number reads the digits of a width or a precision, and none when it is over the limit.
fn read_number(s string, from int, limit int) ?(int, int) {
	mut n := 0
	mut i := from
	for i < s.len && s[i].is_digit() {
		d := int(s[i] - `0`)
		if n > (limit - d) / 10 {
			return none
		}
		n = n * 10 + d
		i++
	}
	return n, i
}

fn spec_number(s string, from int) !(int, int) {
	n, i := read_number(s, from, max_int) or {
		return value_error('Too many decimal digits in format string')
	}
	return n, i
}

// check_width is Python's MemoryError for a width that nobody means.
fn check_width(width int) ! {
	if width > max_width {
		return new_error('MemoryError', '')
	}
}

// parse_spec parses a specification for a type whose default code is `default`.
fn parse_spec(spec string, default rune) !Spec {
	mut f := Spec{}
	mut i := 0
	runes := if spec.len > 0 { unicodedata.code_points(spec) } else { []rune{} }
	if runes.len >= 2 && is_align(runes[1]) {
		f.fill = code_point(u32(runes[0]))
		f.align = u8(runes[1])
		i = f.fill.len + 1
	} else if runes.len >= 1 && is_align(runes[0]) {
		f.align = u8(runes[0])
		i = 1
	}
	has_fill := f.align != 0 && i > 1
	if i < spec.len && spec[i] in [`+`, `-`, ` `] {
		f.sign = spec[i]
		i++
	}
	if i < spec.len && spec[i] == `#` {
		f.alt = true
		i++
	}
	if !has_fill && i < spec.len && spec[i] == `0` {
		f.fill = '0'
		f.zero = true
		i++
	}
	width, after := spec_number(spec, i)!
	if after > i {
		check_width(width)!
		f.width = width
		i = after
	} else if f.zero {
		f.width = 0
	}
	if i < spec.len && spec[i] == `,` {
		f.sep = `,`
		i++
	}
	if i < spec.len && spec[i] == `_` {
		if f.sep != 0 {
			return value_error("Cannot specify both ',' and '_'.")
		}
		f.sep = `_`
		i++
	}
	if i < spec.len && spec[i] == `,` {
		if f.sep == `_` {
			return value_error("Cannot specify both ',' and '_'.")
		}
		return value_error("Cannot specify ',' with ','.")
	}
	if i < spec.len && spec[i] == `.` {
		i++
		precision, end := spec_number(spec, i)!
		if end == i {
			return value_error('Format specifier missing precision')
		}
		f.precision = precision
		i = end
	}
	rest := unicodedata.code_points(spec[i..])
	if rest.len > 1 {
		return value_error('Invalid format specifier')
	}
	if rest.len == 1 {
		f.kind = rest[0]
	}
	if f.sep != 0 {
		kind := if f.kind == 0 { default } else { f.kind }
		allowed := if f.sep == `,` {
			[rune(0), `d`, `e`, `f`, `g`, `E`, `G`, `%`, `F`]
		} else {
			[rune(0), `d`, `e`, `f`, `g`, `E`, `G`, `%`, `F`, `b`, `o`, `x`, `X`]
		}
		if kind !in allowed {
			return value_error("Cannot specify '${f.sep.ascii_str()}' with '${shown_code(kind)}'.")
		}
	}
	return f
}

fn is_align(r rune) bool {
	return r in [`<`, `>`, `=`, `^`]
}

fn shown_code(kind rune) string {
	return if kind > 32 && kind < 128 { kind.str() } else { '\\x' + u32(kind).hex() }
}

fn unknown_code(kind rune, name string) IError {
	return value_error("Unknown format code '${shown_code(kind)}' for object of type '${name}'")
}

// format_value is Python's format(x, spec).
pub fn format_value(x Value, spec string) !string {
	match x.kind {
		.text {
			return if spec == '' { x.s } else { format_text(x.s, parse_spec(spec, `s`)!)! }
		}
		.integer, .bigint {
			return if spec == '' { x.repr() } else { format_int(x, spec, 'int')! }
		}
		.boolean {
			return if spec == '' { x.repr() } else { format_int(v(x.num), spec, 'bool')! }
		}
		.float {
			return if spec == '' { x.repr() } else { format_float(x.f64(), parse_spec(spec, 0)!)! }
		}
		.datetime {
			// a NullDatetime has the same text for every format
			return if spec == '' || x.datetime().invalid {
				x.str()
			} else {
				strftime(x.datetime(), spec)!
			}
		}
		.custom_none {
			return 'None'
		}
		.native {
			if n := x.as_native() {
				if n is Date {
					return if spec == '' { x.str() } else { strftime(n.d, spec)! }
				}
				if n is Time {
					return if spec == '' { x.str() } else { strftime(n.d, spec)! }
				}
				if n is Complex {
					return if spec == '' {
						x.repr()
					} else {
						format_complex(*n, parse_spec(spec, 0)!)!
					}
				}
			}
		}
		.object {
			return if spec == '' { x.str() } else { format_text(x.str(), parse_spec(spec, `s`)!)! }
		}
		else {}
	}

	if spec == '' {
		return x.str()
	}
	return type_error('unsupported format string passed to ${x.full_type_name()}.__format__')
}

fn pad(s string, fill string, align u8, width int) string {
	return pad_length(s, s.len_utf8(), fill, align, width)
}

// pad_length pads a string whose length is known.
fn pad_length(s string, len int, fill string, align u8, width int) string {
	if len >= width {
		return s
	}
	n := width - len
	left := match align {
		`>`, `=` { n }
		`^` { n / 2 }
		else { 0 }
	}
	return fill.repeat(left) + s + fill.repeat(n - left)
}

fn format_text(s string, f Spec) !string {
	if f.kind !in [rune(0), `s`] {
		return unknown_code(f.kind, 'str')
	}
	if f.sign != 0 {
		if f.sign == ` ` {
			return value_error('Space not allowed in string format specifier')
		}
		return value_error('Sign not allowed in string format specifier')
	}
	if f.alt {
		return value_error('Alternate form (#) not allowed in string format specifier')
	}
	if f.align == `=` {
		return value_error("'=' alignment not allowed in string format specifier")
	}
	t := if f.precision >= 0 { value.slice(s, 0, f.precision) } else { s }
	return pad(t, f.fill, if f.align == 0 { u8(`<`) } else { f.align }, f.width)
}

// number_layout puts together the sign, the prefix and the digits of a number.
fn number_layout(neg bool, prefix string, digits_ string, tail string, f Spec, group int) string {
	sign := if neg {
		'-'
	} else if f.sign in [`+`, ` `] {
		f.sign.ascii_str()
	} else {
		''
	}
	align := if f.align != 0 {
		f.align
	} else if f.zero {
		u8(`=`)
	} else {
		u8(`>`)
	}
	mut digits := digits_
	if f.sep != 0 && digits != '' {
		// zeros between the sign and the digits are grouped too
		min := if f.fill == '0' && align == `=` {
			f.width - sign.len - prefix.len - tail.len
		} else {
			0
		}
		digits = group_digits(digits, f.sep.ascii_str(), group, min)
	}
	body := digits + tail
	head := sign + prefix
	if align == `=` {
		n := f.width - head.len - body.len_utf8()
		return if n > 0 { head + f.fill.repeat(n) + body } else { head + body }
	}
	return pad(head + body, f.fill, align, f.width)
}

fn group_digits(digits string, sep string, size int, min_width int) string {
	mut groups := []string{}
	mut remaining := digits.len
	mut width := min_width
	for {
		mut l := size
		most := if remaining > width { remaining } else { width }
		if l > most {
			l = if most > 1 { most } else { 1 }
		}
		zeros := if l > remaining { l - remaining } else { 0 }
		chars := l - zeros
		groups << '0'.repeat(zeros) + digits[remaining - chars..remaining]
		remaining -= chars
		width -= l
		if remaining <= 0 && width <= 0 {
			break
		}
		width -= sep.len
	}
	return groups.reverse().join(sep)
}

fn format_int(x Value, spec string, name string) !string {
	f := parse_spec(spec, 0)!
	match f.kind {
		`e`, `E`, `f`, `F`, `g`, `G`, `%` {
			return format_float(float_of(x)!, f)!
		}
		0, `d`, `n`, `b`, `o`, `x`, `X`, `c` {}
		else {
			return unknown_code(f.kind, name)
		}
	}

	if f.precision >= 0 {
		return value_error('Precision not allowed in integer format specifier')
	}
	if f.kind == `c` {
		if f.sign != 0 {
			return value_error("Sign not allowed with integer format specifier 'c'")
		}
		if f.alt {
			return value_error("Alternate form (#) not allowed with integer format specifier 'c'")
		}
		if x.kind == .bigint {
			return overflow('Python int too large to convert to C long')
		}
		if x.num < 0 || x.num > 0x10ffff {
			return overflow('%c arg not in range(0x110000)')
		}
		return pad(code_point(u32(x.num)), f.fill, if f.align == 0 {
			if f.zero { u8(`=`) } else { u8(`>`) }
		} else {
			f.align
		}, f.width)
	}
	base := base_of_kind(f.kind)
	mut digits := int_to_base(x, base)
	neg := digits[0] == `-`
	if neg {
		digits = digits[1..]
	}
	mut prefix := ''
	if f.alt && base != 10 {
		prefix = '0' + f.kind.str()
	}
	if f.kind == `X` {
		digits = digits.to_upper()
	}
	return number_layout(neg, prefix, digits, '', f, if base == 10 { 3 } else { 4 })
}

fn base_of_kind(kind rune) int {
	return match kind {
		`b` { 2 }
		`o` { 8 }
		`x`, `X` { 16 }
		else { 10 }
	}
}

fn format_float(x_ f64, f Spec) !string {
	mut x := x_
	mut kind := f.kind
	mut tail := ''
	mut precision := f.precision
	mut dot0 := false
	match kind {
		0 {
			dot0 = true
			kind = if precision < 0 { `r` } else { `g` }
		}
		`n` {
			kind = `g`
		}
		`%` {
			x *= 100
			kind = `f`
			tail = '%'
		}
		`e`, `E`, `f`, `F`, `g`, `G` {}
		else {
			return unknown_code(f.kind, 'float')
		}
	}

	if precision < 0 {
		precision = 6
	}
	if precision > max_precision {
		return value_error('precision too big')
	}
	s := float_digits(x, u8(kind), precision, f.alt, dot0)
	mut end := 0
	for end < s.len && s[end].is_digit() {
		end++
	}
	return number_layout(is_negative(x), '', s[..end], s[end..] + tail, f, 3)
}

fn is_negative(x f64) bool {
	return x < 0 || (x == 0 && 1.0 / x < 0)
}

fn format_complex(c Complex, f Spec) !string {
	if f.kind !in [rune(0), `e`, `E`, `f`, `F`, `g`, `G`, `n`] {
		return unknown_code(f.kind, 'complex')
	}
	if f.align == `=` {
		return value_error("'=' alignment flag is not allowed in complex format specifier")
	}
	if f.zero {
		return value_error('Zero padding is not allowed in complex format specifier')
	}
	part := Spec{
		...f
		width: -1
		align: 0
	}
	mut re := format_float(c.re, part)!
	im := format_float(c.im, Spec{
		...part
		sign: `+`
	})!
	mut s := re + im + 'j'
	if f.kind == 0 {
		re = trim_dot0(re)
		s = if c.re == 0 && !is_negative(c.re) {
			trim_dot0(format_float(c.im, part)!) + 'j'
		} else {
			'(' + re + trim_dot0(im) + 'j)'
		}
	}
	return pad(s, f.fill, if f.align == 0 { u8(`>`) } else { f.align }, f.width)
}

// --------------------------------------------------------------------
// str.format

// Field is a piece of a format string: literal text, and the replacement field after it if there
// is one.
pub struct Field {
pub:
	text       string
	has_field  bool
	name       string
	spec       string
	conversion string
}

// parse_format splits a format string, as string.Formatter().parse() does.
pub fn parse_format(s string) ![]Field {
	mut out := []Field{}
	mut text := strings.new_builder(s.len)
	mut i := 0
	for i < s.len {
		c := s[i]
		if c != `{` && c != `}` {
			text.write_u8(c)
			i++
			continue
		}
		if i + 1 < s.len && s[i + 1] == c {
			text.write_u8(c)
			i += 2
			continue
		}
		if c == `}` {
			return value_error("Single '}' encountered in format string")
		}
		if i + 1 >= s.len {
			return value_error("Single '{' encountered in format string")
		}
		// the name goes on to the first of }:! that is not in brackets
		i++
		start := i
		mut end := u8(0)
		for i < s.len && end == 0 {
			match s[i] {
				`{` {
					return value_error("unexpected '{' in field name")
				}
				`[` {
					i = s.index_after(']', i) or { s.len }
				}
				`}`, `:`, `!` {
					end = s[i]
				}
				else {}
			}

			i++
		}
		if end == 0 {
			return value_error("expected '}' before end of string")
		}
		name := s[start..i - 1]
		mut conversion := ''
		if end == `!` {
			if i >= s.len {
				return value_error('end of string while looking for conversion specifier')
			}
			conversion = code_point(u32(unicodedata.code_points(s[i..])[0]))
			i += conversion.len
			if i < s.len {
				end = s[i]
				if end !in [`}`, `:`] {
					return value_error("expected ':' after conversion specifier")
				}
				i++
			}
		}
		from := i
		mut depth := if end == `}` { 0 } else { 1 }
		for i < s.len && depth > 0 {
			if s[i] == `{` {
				depth++
			} else if s[i] == `}` {
				depth--
			}
			i++
		}
		if depth > 0 {
			return value_error("unmatched '{' in format spec")
		}
		out << Field{
			text:       text.str()
			has_field:  true
			name:       name
			spec:       if end == `}` { '' } else { s[from..i - 1] }
			conversion: conversion
		}
		text = strings.new_builder(16)
	}
	if text.len > 0 {
		out << Field{
			text: text.str()
		}
	}
	return out
}

// Access is a step of a field name: `.name` or `[key]`.
pub struct Access {
pub:
	is_attr bool
	key     Value // a str, or an int for an index
}

// split_field_name splits `0.name[key]` in its first part and the steps after it.
pub fn split_field_name(name string) !(string, []Access) {
	mut i := 0
	for i < name.len && name[i] !in [`.`, `[`] {
		i++
	}
	first := name[..i]
	mut out := []Access{}
	for i < name.len {
		if name[i] == `.` {
			start := i + 1
			i++
			for i < name.len && name[i] !in [`.`, `[`] {
				i++
			}
			if i == start {
				return value_error('Empty attribute in format string')
			}
			out << Access{true, v(name[start..i])}
		} else if name[i] == `[` {
			end := name.index_after(']', i) or {
				return value_error("Missing ']' in format string")
			}
			key := name[i + 1..end]
			if key == '' {
				return value_error('Empty attribute in format string')
			}
			out << Access{false, if key.bytes().all(it.is_digit()) {
				value.integer(key)
			} else {
				v(key)
			}}
			i = end + 1
			if i < name.len && name[i] !in [`.`, `[`] {
				return value_error("Only '.' or '[' may follow ']' in format field specifier")
			}
		}
	}
	return first, out
}

// Formatting is a call of str.format().
struct Formatting {
	args   []Value
	kwargs Value
	is_map bool // of format_map(), whose mapping can be any object
mut:
	auto int = -1 // the next field that has no number, and -2 when fields have numbers
}

fn (mut f Formatting) run(s string, depth int) !string {
	if depth < 0 {
		return value_error('Max string recursion exceeded')
	}
	mut sb := strings.new_builder(s.len * 2)
	for field in parse_format(s)! {
		sb.write_string(field.text)
		if !field.has_field {
			continue
		}
		mut x := f.value(field.name)!
		if field.conversion !in ['', 's', 'r', 'a'] {
			return value_error('Unknown conversion specifier ${field.conversion}')
		}
		x = convert(x, field.conversion)
		spec := if field.spec.contains_any('{}') {
			f.run(field.spec, depth - 1)!
		} else {
			field.spec
		}
		sb.write_string(format_value(x, spec)!)
	}
	return sb.str()
}

fn (mut f Formatting) value(name string) !Value {
	first, steps := split_field_name(name)!
	mut index := i64(-1)
	if first == '' {
		if f.auto == -2 {
			return value_error('cannot switch from manual field specification to automatic field numbering')
		}
		f.auto++
		index = f.auto
	} else if first.bytes().all(it.is_digit()) {
		if f.auto >= 0 {
			return value_error('cannot switch from automatic field numbering to manual field specification')
		}
		f.auto = -2
		index = first.i64()
	}
	mut x := none_
	if index >= 0 {
		if f.is_map {
			return value_error('Format string contains positional fields')
		}
		if index >= f.args.len {
			return new_error('IndexError', 'Replacement index ${index} out of range for positional args tuple')
		}
		x = f.args[int(index)]
	} else {
		x = getitem(f.kwargs, v(first))!
	}
	for step in steps {
		x = if step.is_attr { getattr(x, step.key.s)! } else { getitem(x, step.key)! }
	}
	return x
}

// str_format is Python's s.format(*args, **kwargs).
pub fn str_format(s string, args []Value, kwargs Value) !string {
	mut f := Formatting{
		args:   args
		kwargs: kwargs
	}
	return f.run(s, 2)!
}

// str_format_map is Python's s.format_map(mapping).
pub fn str_format_map(s string, mapping Value) !string {
	mut f := Formatting{
		kwargs: mapping
		is_map: true
	}
	return f.run(s, 2)!
}

// --------------------------------------------------------------------
// %

// format_percent is `s % args`, of a bytes object too.
fn format_percent(s string, args Value, is_bytes bool) !string {
	mut sb := strings.new_builder(s.len * 2)
	list := if args.is_tuple() { args.arr() } else { [args] }
	is_mapping := args.kind in [.dict, .list, .custom_none, .object]
		|| (args.kind == .bytes && !is_bytes) || args.full_type_name() in ['range', 're.Match']
	mut used := 0
	mut by_name := false
	next := fn [list] (i int) !Value {
		if i >= list.len {
			return type_error('not enough arguments for format string')
		}
		return list[i]
	}
	mut i := 0
	for i < s.len {
		if s[i] != `%` {
			sb.write_u8(s[i])
			i++
			continue
		}
		i++
		if i < s.len && s[i] == `%` {
			sb.write_u8(`%`)
			i++
			continue
		}
		mut arg := none_
		mut has_arg := false
		if i < s.len && s[i] == `(` {
			if !is_mapping {
				return type_error('format requires a mapping')
			}
			mut depth := 1
			start := i + 1
			i++
			for i < s.len && depth > 0 {
				if s[i] == `)` {
					depth--
				} else if s[i] == `(` {
					depth++
				}
				i++
			}
			if depth > 0 {
				return value_error('incomplete format key')
			}
			key := s[start..i - 1]
			arg = getitem(args, if is_bytes { value.bytes(key.bytes()) } else { v(key) })!
			has_arg = true
			by_name = true
		}
		mut f := Spec{
			align: `>`
		}
		mut plus := false
		mut space := false
		for i < s.len {
			match s[i] {
				`-` { f.align = `<` }
				`+` { plus = true }
				` ` { space = true }
				`#` { f.alt = true }
				`0` { f.zero = true }
				else { break }
			}

			i++
		}
		if i < s.len && s[i] == `*` {
			w := next(used)!
			used++
			if !w.is_int() {
				return type_error('* wants int')
			}
			width := int_arg(w)!
			if width < 0 {
				f.align = `<`
			}
			f.width = if width == min_i64 { 0 } else { int(if width < 0 { -width } else { width }) }
			i++
		} else {
			f.width, i = read_number(s, i, max_int) or { return value_error('width too big') }
		}
		check_width(f.width)!
		if i < s.len && s[i] == `.` {
			i++
			f.precision = 0
			if i < s.len && s[i] == `*` {
				p := next(used)!
				used++
				if !p.is_int() {
					return type_error('* wants int')
				}
				f.precision = c_int_arg(p)!
				if f.precision < 0 {
					f.precision = 0
				}
				i++
			} else {
				f.precision, i = read_number(s, i, max_precision) or {
					return value_error('precision too big')
				}
			}
		}
		if i < s.len && s[i] in [`h`, `l`, `L`] {
			i++
		}
		if i >= s.len {
			return value_error('incomplete format')
		}
		c := s[i]
		i++
		if plus {
			f.sign = `+`
		} else if space {
			f.sign = ` `
		}
		if !has_arg {
			arg = next(used)!
			used++
		}
		sb.write_string(percent_field(c, arg, f, is_bytes) or {
			if err is value.PyError {
				if err.name == 'UnsupportedCode' {
					r := unicodedata.code_points(s[i - 1..])[0]
					index := s[..i - 1].len_utf8()
					c_ := if r >= 0x20 && r < 0x7f { r.str() } else { '?' }
					return value_error("unsupported format character '${c_}' (0x${u32(r):x}) at index ${index}")
				}
			}
			return err
		})
	}
	if !by_name && used < list.len && !(!args.is_tuple() && is_mapping) {
		return type_error('not all arguments converted during ${if is_bytes {
			'bytes'
		} else {
			'string'
		}} formatting')
	}
	return sb.str()
}

fn percent_field(c u8, arg Value, spec Spec, is_bytes bool) !string {
	mut f := spec
	if f.align == `>` && f.zero && c !in [`s`, `r`, `a`, `c`, `b`] {
		f.align = `=`
		f.fill = '0'
	}
	f.zero = false
	match c {
		`s`, `r`, `a`, `b` {
			mut s := match c {
				`r` {
					if is_bytes { ascii(arg) } else { arg.repr() }
				}
				`a` { ascii(arg) }
				else { arg.str() }
			}
			if is_bytes && c in [`s`, `b`] {
				if arg.kind != .bytes {
					return type_error("%b requires a bytes-like object, or an object that implements __bytes__, not '${arg.full_type_name()}'")
				}
				s = arg.s
			} else if c == `b` {
				return new_error('UnsupportedCode', '')
			}
			if f.precision >= 0 {
				s = if !is_bytes {
					value.slice(s, 0, f.precision)
				} else if f.precision < s.len {
					s[..f.precision]
				} else {
					s
				}
			}
			return pad_length(s, if is_bytes { s.len } else { s.len_utf8() }, ' ', f.align, f.width)
		}
		`c` {
			mut s := ''
			if arg.is_int() {
				limit := if is_bytes { 0xff } else { 0x10ffff }
				if arg.kind == .bigint || arg.num < 0 || arg.num > limit {
					return overflow('%c arg not in range(${if is_bytes { '256' } else { '0x110000' }})')
				}
				s = if is_bytes { u8(arg.num).ascii_str() } else { code_point(u32(arg.num)) }
			} else if arg.kind == (if is_bytes { value.Kind.bytes } else { value.Kind.text })
				&& arg.len() == 1 {
				s = arg.s
			} else {
				return type_error(if is_bytes {
					'%c requires an integer in range(256) or a single byte'
				} else {
					'%c requires int or char'
				})
			}
			return pad_length(s, 1, ' ', f.align, f.width)
		}
		`d`, `i`, `u`, `o`, `x`, `X` {
			mut n := arg
			if arg.is_float() && c in [`d`, `i`, `u`] {
				n = arg.to_int()!
			} else if arg.kind == .custom_none {
				n = v(0)
			} else if !arg.is_int() {
				code := if c == `i` { `i` } else { c }
				return type_error(if c in [`d`, `i`, `u`] {
					'%${code.ascii_str()} format: a real number is required, not ${arg.full_type_name()}'
				} else {
					'%${code.ascii_str()} format: an integer is required, not ${arg.full_type_name()}'
				})
			}
			base := base_of_kind(c)
			mut digits := int_to_base(if n.is_bool() { v(n.num) } else { n }, base)
			neg := digits[0] == `-`
			if neg {
				digits = digits[1..]
			}
			if f.precision > digits.len {
				digits = '0'.repeat(f.precision - digits.len) + digits
			}
			if c == `X` {
				digits = digits.to_upper()
			}
			prefix := if f.alt && base != 10 { '0' + c.ascii_str() } else { '' }
			return number_layout(neg, prefix, digits, '', f, 3)
		}
		`e`, `E`, `f`, `F`, `g`, `G` {
			if !arg.is_number() && arg.kind != .custom_none {
				return type_error('must be real number, not ${arg.full_type_name()}')
			}
			f.kind = rune(c)
			return format_float(float_of(arg)!, f)!
		}
		else {
			return new_error('UnsupportedCode', '')
		}
	}
}

// ascii is Python's ascii(x).
fn ascii(x Value) string {
	s := x.repr()
	if s.is_ascii() {
		return s
	}
	mut sb := strings.new_builder(s.len * 2)
	for r in unicodedata.code_points(s) {
		if r < 0x80 {
			sb.write_u8(u8(r))
		} else {
			sb.write_string(value.escape_rune(r))
		}
	}
	return sb.str()
}

// code_point is the character with this number; half of a surrogate pair too.
fn code_point(n u32) string {
	return unicodedata.from_code_points([rune(n)])
}
