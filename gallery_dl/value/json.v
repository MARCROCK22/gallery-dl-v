module value

import math
import strings

// --------------------------------------------------------------------
// decoding

struct JsonParser {
	s string
mut:
	i int
}

// json_loads is Python's json.loads(s).
pub fn json_loads(s string) !Value {
	mut p := JsonParser{
		s: s
	}
	p.skip_space()
	x := p.value()!
	p.skip_space()
	if p.i != s.len {
		return p.fail('Extra data', p.i)
	}
	return x
}

fn (p &JsonParser) fail(msg string, at int) IError {
	mut line := 1
	mut start := 0
	for i in 0 .. at {
		if p.s[i] == `\n` {
			line++
			start = i + 1
		}
	}
	col := p.s[start..at].len_utf8() + 1
	return new_error('JSONDecodeError',
		'${msg}: line ${line} column ${col} (char ${p.s[..at].len_utf8()})')
}

@[inline]
fn (mut p JsonParser) skip_space() {
	for p.i < p.s.len && p.s[p.i] in [` `, `\t`, `\n`, `\r`] {
		p.i++
	}
}

fn (p &JsonParser) starts(lit string) bool {
	return p.i + lit.len <= p.s.len && p.s[p.i..p.i + lit.len] == lit
}

fn (mut p JsonParser) value() !Value {
	if p.i >= p.s.len {
		return p.fail('Expecting value', p.i)
	}
	c := p.s[p.i]
	match c {
		`"` {
			p.i++
			return Value{
				kind: .text
				s:    p.string()!
			}
		}
		`{` {
			return p.object()
		}
		`[` {
			return p.array()
		}
		`-`, `0`...`9` {
			return p.number()
		}
		else {}
	}

	literals := {
		'null':     none_
		'true':     v(true)
		'false':    v(false)
		'NaN':      v(math.nan())
		'Infinity': v(math.inf(1))
	}
	for lit, x in literals {
		if p.starts(lit) {
			p.i += lit.len
			return x
		}
	}
	return p.fail('Expecting value', p.i)
}

fn (mut p JsonParser) number() !Value {
	start := p.i
	if p.starts('-Infinity') {
		p.i += 9
		return v(math.inf(-1))
	}
	if p.s[p.i] == `-` {
		p.i++
	}
	if p.i >= p.s.len || !p.s[p.i].is_digit() {
		return p.fail('Expecting value', start)
	}
	if p.s[p.i] == `0` {
		p.i++
	} else {
		for p.i < p.s.len && p.s[p.i].is_digit() {
			p.i++
		}
	}
	mut float := false
	if p.i + 1 < p.s.len && p.s[p.i] == `.` && p.s[p.i + 1].is_digit() {
		float = true
		p.i++
		for p.i < p.s.len && p.s[p.i].is_digit() {
			p.i++
		}
	}
	if p.i < p.s.len && (p.s[p.i] | 0x20) == `e` {
		mut j := p.i + 1
		if j < p.s.len && p.s[j] in [`+`, `-`] {
			j++
		}
		if j < p.s.len && p.s[j].is_digit() {
			float = true
			for j < p.s.len && p.s[j].is_digit() {
				j++
			}
			p.i = j
		}
	}
	lit := p.s[start..p.i]
	return if float { v(lit.f64()) } else { integer(lit) }
}

// string reads a string whose opening quote has been read.
fn (mut p JsonParser) string() !string {
	start := p.i
	// most strings have no escapes
	for p.i < p.s.len {
		c := p.s[p.i]
		if c == `"` {
			p.i++
			return p.s[start..p.i - 1].clone()
		}
		if c == `\\` || c < 0x20 {
			break
		}
		p.i++
	}
	mut sb := strings.new_builder(p.i - start + 32)
	unsafe { sb.write_ptr(p.s.str + start, p.i - start) }
	for p.i < p.s.len {
		c := p.s[p.i]
		if c == `"` {
			p.i++
			return sb.str()
		}
		if c < 0x20 {
			return p.fail('Invalid control character at', p.i)
		}
		if c != `\\` {
			sb.write_u8(c)
			p.i++
			continue
		}
		if p.i + 1 >= p.s.len {
			return p.fail('Unterminated string starting at', start - 1)
		}
		e := p.s[p.i + 1]
		p.i += 2
		match e {
			`"`, `\\`, `/` {
				sb.write_u8(e)
			}
			`b` {
				sb.write_u8(8)
			}
			`f` {
				sb.write_u8(12)
			}
			`n` {
				sb.write_u8(`\n`)
			}
			`r` {
				sb.write_u8(`\r`)
			}
			`t` {
				sb.write_u8(`\t`)
			}
			`u` {
				mut r := p.hex4()!
				if r >= 0xd800 && r <= 0xdbff && p.starts('\\u') {
					save := p.i
					p.i += 2
					low := p.hex4()!
					if low >= 0xdc00 && low <= 0xdfff {
						r = 0x10000 + ((r - 0xd800) << 10) + (low - 0xdc00)
					} else {
						p.i = save
					}
				}
				write_code_point(mut sb, r)
			}
			else {
				return p.fail('Invalid \\escape', p.i - 2)
			}
		}
	}
	return p.fail('Unterminated string starting at', start - 1)
}

// write_code_point writes a code point as UTF-8; half of a surrogate pair too, as its three bytes.
fn write_code_point(mut sb strings.Builder, r u32) {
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

fn (mut p JsonParser) hex4() !u32 {
	if p.i + 4 > p.s.len {
		return p.fail('Invalid \\uXXXX escape', p.i - 1)
	}
	mut r := u32(0)
	for j in p.i .. p.i + 4 {
		c := p.s[j]
		d := match c {
			`0`...`9` { u32(c - `0`) }
			`a`...`f` { u32(c - `a`) + 10 }
			`A`...`F` { u32(c - `A`) + 10 }
			else { return p.fail('Invalid \\uXXXX escape', p.i - 1) }
		}

		r = r * 16 + d
	}
	p.i += 4
	return r
}

fn (mut p JsonParser) object() !Value {
	mut d := &Dict{}
	p.i++
	p.skip_space()
	if p.i < p.s.len && p.s[p.i] == `}` {
		p.i++
		return Value{
			kind: .dict
			ref:  d
		}
	}
	for {
		if p.i >= p.s.len || p.s[p.i] != `"` {
			return p.fail('Expecting property name enclosed in double quotes', p.i)
		}
		p.i++
		key := p.string()!
		p.skip_space()
		if p.i >= p.s.len || p.s[p.i] != `:` {
			return p.fail("Expecting ':' delimiter", p.i)
		}
		p.i++
		p.skip_space()
		d.m[key] = p.value()!
		p.skip_space()
		if p.i < p.s.len && p.s[p.i] == `}` {
			p.i++
			return Value{
				kind: .dict
				ref:  d
			}
		}
		if p.i >= p.s.len || p.s[p.i] != `,` {
			return p.fail("Expecting ',' delimiter", p.i)
		}
		p.i++
		p.skip_space()
	}
	return none_
}

fn (mut p JsonParser) array() !Value {
	mut l := &List{}
	p.i++
	p.skip_space()
	if p.i < p.s.len && p.s[p.i] == `]` {
		p.i++
		return Value{
			kind: .list
			ref:  l
		}
	}
	for {
		l.a << p.value()!
		p.skip_space()
		if p.i < p.s.len && p.s[p.i] == `]` {
			p.i++
			return Value{
				kind: .list
				ref:  l
			}
		}
		if p.i >= p.s.len || p.s[p.i] != `,` {
			return p.fail("Expecting ',' delimiter", p.i)
		}
		p.i++
		p.skip_space()
	}
	return none_
}

// --------------------------------------------------------------------
// encoding

// JsonOptions are the arguments of Python's json.dumps.
@[params]
pub struct JsonOptions {
pub:
	indent       int  = -1 // -1 is Python's None: everything on one line
	ensure_ascii bool = true
	sort_keys    bool
	item_sep     string = ','
	key_sep      string = ':'
	indent_with  string = ' ' // what every one of `indent` is
}

// json_dumps is gallery-dl's util.json_dumps: without spaces unless `indent` is given.
pub fn json_dumps(x Value, o JsonOptions) string {
	mut sb := strings.new_builder(256)
	opts := if o.indent >= 0 && o.key_sep == ':' {
		JsonOptions{
			...o
			key_sep: ': '
		}
	} else {
		o
	}
	json_write(mut sb, x, opts, 0)
	return sb.str()
}

fn json_newline(mut sb strings.Builder, o JsonOptions, level int) {
	if o.indent >= 0 {
		sb.write_u8(`\n`)
		for _ in 0 .. o.indent * level {
			sb.write_string(o.indent_with)
		}
	}
}

// json_key is the string that json.dumps writes for a key that is not a string.
fn json_key(k Value) string {
	return match k.kind {
		.null, .custom_none { 'null' }
		.boolean {
			if k.num != 0 { 'true' } else { 'false' }
		}
		else { k.str() }
	}
}

fn json_write(mut sb strings.Builder, x Value, o JsonOptions, level int) {
	match x.kind {
		.null, .custom_none {
			sb.write_string('null')
		}
		.boolean {
			sb.write_string(if x.num != 0 { 'true' } else { 'false' })
		}
		.integer {
			sb.write_string(x.num.str())
		}
		.bigint {
			sb.write_string(x.s)
		}
		.float {
			f := x.f64()
			sb.write_string(if math.is_nan(f) {
				'NaN'
			} else if math.is_inf(f, 1) {
				'Infinity'
			} else if math.is_inf(f, -1) {
				'-Infinity'
			} else {
				float_repr(f)
			})
		}
		.list, .tuple {
			a := x.list_ref().a
			if a.len == 0 {
				sb.write_string('[]')
				return
			}
			sb.write_u8(`[`)
			for i, e in a {
				if i > 0 {
					sb.write_string(o.item_sep)
				}
				json_newline(mut sb, o, level + 1)
				json_write(mut sb, e, o, level + 1)
			}
			json_newline(mut sb, o, level)
			sb.write_u8(`]`)
		}
		.dict {
			d := x.dict_ref()
			if d.m.len == 0 {
				sb.write_string('{}')
				return
			}
			sb.write_u8(`{`)
			keys := if o.sort_keys { x.sorted_keys() } else { d.m.keys() }
			for i, k in keys {
				if i > 0 {
					sb.write_string(o.item_sep)
				}
				json_newline(mut sb, o, level + 1)
				json_write_string(mut sb, if key := d.keys[k] { json_key(key) } else { k }, o.ensure_ascii)
				sb.write_string(o.key_sep)
				json_write(mut sb, d.m[k] or { none_ }, o, level + 1)
			}
			json_newline(mut sb, o, level)
			sb.write_u8(`}`)
		}
		else {
			json_write_string(mut sb, x.str(), o.ensure_ascii)
		}
	}
}

fn json_write_string(mut sb strings.Builder, s string, ensure_ascii bool) {
	sb.write_u8(`"`)
	mut i := 0
	for i < s.len {
		c := s[i]
		if c >= 0x80 {
			r, n := decode_utf8(s, i)
			if !ensure_ascii {
				unsafe { sb.write_ptr(s.str + i, n) }
			} else if r >= 0x10000 {
				u := r - 0x10000
				sb.write_string('\\u${0xd800 + (u >> 10):04x}\\u${0xdc00 + (u & 0x3ff):04x}')
			} else {
				sb.write_string('\\u${r:04x}')
			}
			i += n
			continue
		}
		match c {
			`"` {
				sb.write_string('\\"')
			}
			`\\` {
				sb.write_string('\\\\')
			}
			`\n` {
				sb.write_string('\\n')
			}
			`\r` {
				sb.write_string('\\r')
			}
			`\t` {
				sb.write_string('\\t')
			}
			8 {
				sb.write_string('\\b')
			}
			12 {
				sb.write_string('\\f')
			}
			else {
				if c < 0x20 {
					sb.write_string('\\u${c:04x}')
				} else {
					sb.write_u8(c)
				}
			}
		}
		i++
	}
	sb.write_u8(`"`)
}

// decode_utf8 is the code point at s[i] and the number of its bytes; U+FFFD for an invalid byte.
fn decode_utf8(s string, i int) (u32, int) {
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
