// Python's dynamic values, which gallery-dl's metadata, options and API responses are made of.
module value

import math
import strings

pub enum Kind as u8 {
	null
	boolean
	integer
	bigint // an integer that does not fit in an i64, as its decimal digits
	float
	text
	bytes
	list
	dict
	datetime
	timedelta
	func
	object
}

// Value is a Python object. Lists and dicts are references, as in Python: a copy of the Value
// is the same list or dict.
pub struct Value {
pub:
	kind Kind
	num  i64    // boolean, integer, and the bits of a float
	s    string // text, bytes, and the digits of a bigint
	ref  voidptr
}

@[heap]
pub struct List {
pub mut:
	a []Value
}

@[heap]
pub struct Dict {
pub mut:
	m map[string]Value
}

// Func is a Python function stored in metadata, such as `_http_validate`.
@[heap]
pub struct Func {
pub:
	name string                   = '<lambda>'
	call fn (args []Value) !Value = unsafe { nil }
}

// Object is any other Python object stored in metadata: an extractor class, a path proxy.
pub interface Object {
	str() string
	attr(name string) ?Value // an attribute, or an item
}

@[heap]
struct ObjectBox {
	o Object
}

// Emit receives the values of a generator. A generator is a function whose last parameter is an
// Emit, called once for every value that Python's would `yield`.
pub type Emit = fn (Value) !

// none_ is Python's None.
pub const none_ = Value{}

// v makes a Value of a V value.
pub fn v[T](x T) Value {
	$if T is Value {
		return x
	} $else $if T is string {
		return Value{
			kind: .text
			s:    x
		}
	} $else $if T is bool {
		return Value{
			kind: .boolean
			num:  if x { i64(1) } else { i64(0) }
		}
	} $else $if T is u64 {
		if x > u64(max_i64) {
			return Value{
				kind: .bigint
				s:    x.str()
			}
		}
		return Value{
			kind: .integer
			num:  i64(x)
		}
	} $else $if T is $int {
		return Value{
			kind: .integer
			num:  i64(x)
		}
	} $else $if T is $float {
		return Value{
			kind: .float
			num:  i64(math.f64_bits(f64(x)))
		}
	} $else $if T is DateTime {
		return Value{
			kind: .datetime
			ref:  &DateTime{
				...x
			}
		}
	} $else $if T is TimeDelta {
		return Value{
			kind: .timedelta
			num:  x.micros
		}
	} $else $if T is []Value {
		return Value{
			kind: .list
			ref:  &List{x}
		}
	} $else $if T is []string {
		mut l := &List{
			a: []Value{cap: x.len}
		}
		for e in x {
			l.a << Value{
				kind: .text
				s:    e
			}
		}
		return Value{
			kind: .list
			ref:  l
		}
	} $else $if T is map[string]Value {
		return Value{
			kind: .dict
			ref:  &Dict{x}
		}
	} $else $if T is map[string]string {
		mut d := &Dict{}
		for k, e in x {
			d.m[k] = Value{
				kind: .text
				s:    e
			}
		}
		return Value{
			kind: .dict
			ref:  d
		}
	} $else {
		$compile_error('value.v: no Python type for this type')
	}
	return none_
}

// dict makes a dict: `dict({'id': v(1), 'tags': v(tags)})`.
pub fn dict(m map[string]Value) Value {
	return Value{
		kind: .dict
		ref:  &Dict{m}
	}
}

// list makes a list: `list([v(1), v('a')])`.
pub fn list(a []Value) Value {
	return Value{
		kind: .list
		ref:  &List{a}
	}
}

// new_dict makes an empty dict.
pub fn new_dict() Value {
	return Value{
		kind: .dict
		ref:  &Dict{}
	}
}

// new_list makes an empty list.
pub fn new_list() Value {
	return Value{
		kind: .list
		ref:  &List{}
	}
}

// bytes makes a bytes object.
pub fn bytes(b []u8) Value {
	return Value{
		kind: .bytes
		s:    b.bytestr()
	}
}

// func makes a function that metadata can hold.
pub fn func(name string, call fn (args []Value) !Value) Value {
	return Value{
		kind: .func
		ref:  &Func{
			name: name
			call: call
		}
	}
}

// object makes a Value of any other object.
pub fn object(o Object) Value {
	return Value{
		kind: .object
		ref:  &ObjectBox{o}
	}
}

// integer makes an integer of decimal digits of any length.
pub fn integer(digits string) Value {
	mut neg := false
	mut s := digits
	if s.starts_with('-') || s.starts_with('+') {
		neg = s[0] == `-`
		s = s[1..]
	}
	s = s.trim_left('0')
	if s.len == 0 {
		return v(0)
	}
	if s.len < 19 || (s.len == 19 && s <= '9223372036854775807') {
		mut n := i64(0)
		for c in s {
			n = n * 10 + i64(c - `0`)
		}
		return v(if neg { -n } else { n })
	}
	return Value{
		kind: .bigint
		s:    if neg { '-' + s } else { s }
	}
}

// --------------------------------------------------------------------
// types

pub fn (x Value) is_none() bool {
	return x.kind == .null
}

pub fn (x Value) is_str() bool {
	return x.kind == .text
}

// is_int also accepts booleans, as Python's isinstance(x, int) does.
pub fn (x Value) is_int() bool {
	return x.kind in [.integer, .boolean, .bigint]
}

pub fn (x Value) is_bool() bool {
	return x.kind == .boolean
}

pub fn (x Value) is_float() bool {
	return x.kind == .float
}

pub fn (x Value) is_number() bool {
	return x.kind in [.integer, .boolean, .bigint, .float]
}

pub fn (x Value) is_list() bool {
	return x.kind == .list
}

pub fn (x Value) is_dict() bool {
	return x.kind == .dict
}

pub fn (x Value) is_datetime() bool {
	return x.kind == .datetime
}

pub fn (x Value) is_func() bool {
	return x.kind == .func
}

pub fn (x Value) is_object() bool {
	return x.kind == .object
}

// type_name is the name of the Python type.
pub fn (x Value) type_name() string {
	return match x.kind {
		.null { 'NoneType' }
		.boolean { 'bool' }
		.integer, .bigint { 'int' }
		.float { 'float' }
		.text { 'str' }
		.bytes { 'bytes' }
		.list { 'list' }
		.dict { 'dict' }
		.datetime { 'datetime' }
		.timedelta { 'timedelta' }
		.func { 'function' }
		.object { 'object' }
	}
}

// truthy is Python's bool(x).
pub fn (x Value) truthy() bool {
	return match x.kind {
		.null { false }
		.boolean, .integer, .timedelta { x.num != 0 }
		.float { x.f64() != 0.0 }
		.text, .bytes { x.s.len > 0 }
		.list { x.list_ref().a.len > 0 }
		.dict { x.dict_ref().m.len > 0 }
		.datetime { !x.datetime().invalid }
		.bigint, .func, .object { true }
	}
}

// or_ is Python's `x or y`.
pub fn (x Value) or_(y Value) Value {
	return if x.truthy() { x } else { y }
}

// or_none is the value, or `y` if it is None.
pub fn (x Value) or_none(y Value) Value {
	return if x.is_none() { y } else { x }
}

fn (x Value) list_ref() &List {
	return unsafe { &List(x.ref) }
}

fn (x Value) dict_ref() &Dict {
	return unsafe { &Dict(x.ref) }
}

// same tells whether both are the same object (`x is y`).
pub fn (x Value) same(y Value) bool {
	if x.kind != y.kind {
		return false
	}
	return match x.kind {
		.list, .dict, .datetime, .func, .object { x.ref == y.ref }
		else { x.num == y.num && x.s == y.s }
	}
}

// --------------------------------------------------------------------
// conversions

// int is the number as an i64, 0 when the value is not a number.
pub fn (x Value) int() i64 {
	return match x.kind {
		.boolean, .integer { x.num }
		.float { i64(x.f64()) }
		else { i64(0) }
	}
}

// f64 is the number as an f64, 0 when the value is not a number.
pub fn (x Value) f64() f64 {
	return match x.kind {
		.boolean, .integer { f64(x.num) }
		.float { math.f64_from_bits(u64(x.num)) }
		.bigint { x.s.f64() }
		.timedelta { f64(x.num) / 1_000_000 }
		else { 0.0 }
	}
}

// to_int is Python's int(x).
pub fn (x Value) to_int() !Value {
	match x.kind {
		.boolean, .integer {
			return v(x.num)
		}
		.bigint {
			return x
		}
		.float {
			f := x.f64()
			if math.is_nan(f) {
				return new_error('ValueError', 'cannot convert float NaN to integer')
			}
			if math.is_inf(f, 0) {
				return new_error('OverflowError', 'cannot convert float infinity to integer')
			}
			return v(i64(f))
		}
		.text, .bytes {
			return parse_int(x.s, 10) or {
				return new_error('ValueError', 'invalid literal for int() with base 10: ${x.repr()}')
			}
		}
		else {
			return new_error('TypeError',
				"int() argument must be a string, a bytes-like object or a real number, not '${x.type_name()}'")
		}
	}
}

// to_f64 is Python's float(x).
pub fn (x Value) to_f64() !f64 {
	match x.kind {
		.boolean, .integer, .bigint, .float {
			return x.f64()
		}
		.text, .bytes {
			return parse_float(x.s) or {
				return new_error('ValueError', 'could not convert string to float: ${x.repr()}')
			}
		}
		else {
			return new_error('TypeError',
				"float() argument must be a string or a real number, not '${x.type_name()}'")
		}
	}
}

// parse_int parses an integer as int(s, base) does.
pub fn parse_int(str string, base int) ?Value {
	mut s := str.trim_space()
	mut neg := false
	if s.len > 0 && (s[0] == `-` || s[0] == `+`) {
		neg = s[0] == `-`
		s = s[1..]
	}
	if base == 16 && s.len > 2 && s[0] == `0` && (s[1] | 0x20) == `x` {
		s = s[2..]
	}
	if s.len == 0 || s[0] == `_` || s[s.len - 1] == `_` || s.contains('__') {
		return none
	}
	s = s.replace('_', '')
	mut n := u64(0)
	mut big := false
	for c in s {
		d := match c {
			`0`...`9` { int(c - `0`) }
			`a`...`z` { int(c - `a`) + 10 }
			`A`...`Z` { int(c - `A`) + 10 }
			else { return none }
		}
		if d >= base {
			return none
		}
		if n > (u64(max_i64) - u64(d)) / u64(base) {
			big = true
		}
		n = n * u64(base) + u64(d)
	}
	if big {
		if base != 10 {
			return none
		}
		return integer(if neg { '-' + s } else { s })
	}
	return v(if neg { -i64(n) } else { i64(n) })
}

// parse_float parses a number as float(s) does.
pub fn parse_float(str string) ?f64 {
	s := str.trim_space().to_lower()
	body := if s.len > 0 && (s[0] == `-` || s[0] == `+`) { s[1..] } else { s }
	if body.len == 0 {
		return none
	}
	sign := if s[0] == `-` { -1.0 } else { 1.0 }
	if body in ['inf', 'infinity'] {
		return sign * math.inf(1)
	}
	if body == 'nan' {
		return math.nan()
	}
	mut digits := false
	mut exp := false
	mut dot := false
	for i, c in body {
		match c {
			`0`...`9` {
				digits = true
			}
			`_` {
				if i == 0 || i == body.len - 1 || !body[i - 1].is_digit() || !body[i + 1].is_digit() {
					return none
				}
			}
			`.` {
				if dot || exp {
					return none
				}
				dot = true
			}
			`e` {
				if exp || !digits || i == body.len - 1 {
					return none
				}
				exp = true
			}
			`-`, `+` {
				if body[i - 1] or { return none } != `e` || i == body.len - 1 {
					return none
				}
			}
			else {
				return none
			}
		}
	}
	if !digits {
		return none
	}
	return sign * body.replace('_', '').f64()
}

// str is Python's str(x).
pub fn (x Value) str() string {
	return match x.kind {
		.text { x.s }
		.datetime { x.datetime().str() }
		else { x.repr() }
	}
}

// repr is Python's repr(x).
pub fn (x Value) repr() string {
	match x.kind {
		.null {
			return 'None'
		}
		.boolean {
			return if x.num != 0 { 'True' } else { 'False' }
		}
		.integer {
			return x.num.str()
		}
		.bigint {
			return x.s
		}
		.float {
			return float_repr(x.f64())
		}
		.text {
			return str_repr(x.s)
		}
		.bytes {
			return bytes_repr(x.s)
		}
		.list {
			mut sb := strings.new_builder(64)
			sb.write_u8(`[`)
			for i, e in x.list_ref().a {
				if i > 0 {
					sb.write_string(', ')
				}
				sb.write_string(e.repr())
			}
			sb.write_u8(`]`)
			return sb.str()
		}
		.dict {
			mut sb := strings.new_builder(64)
			sb.write_u8(`{`)
			mut first := true
			for k, e in x.dict_ref().m {
				if !first {
					sb.write_string(', ')
				}
				first = false
				sb.write_string(str_repr(k))
				sb.write_string(': ')
				sb.write_string(e.repr())
			}
			sb.write_u8(`}`)
			return sb.str()
		}
		.datetime {
			return x.datetime().repr()
		}
		.timedelta {
			return TimeDelta{x.num}.str()
		}
		.func {
			return '<function ${unsafe { &Func(x.ref) }.name}>'
		}
		.object {
			return unsafe { &ObjectBox(x.ref) }.o.str()
		}
	}
}

// str_repr is Python's repr() of a str.
pub fn str_repr(s string) string {
	quote := if s.contains("'") && !s.contains('"') { `"` } else { `'` }
	mut sb := strings.new_builder(s.len + 2)
	sb.write_u8(quote)
	for r in s.runes_iterator() {
		match r {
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
			else {
				if r == rune(quote) {
					sb.write_u8(`\\`)
					sb.write_u8(quote)
				} else if r < 0x20 || (r >= 0x7f && r < 0xa1) || r == 0xad {
					sb.write_string('\\x${u32(r):02x}')
				} else {
					sb.write_rune(r)
				}
			}
		}
	}
	sb.write_u8(quote)
	return sb.str()
}

fn bytes_repr(s string) string {
	quote := if s.contains("'") && !s.contains('"') { `"` } else { `'` }
	mut sb := strings.new_builder(s.len + 3)
	sb.write_u8(`b`)
	sb.write_u8(quote)
	for c in s {
		match c {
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
			else {
				if c == quote {
					sb.write_u8(`\\`)
					sb.write_u8(c)
				} else if c < 0x20 || c >= 0x7f {
					sb.write_string('\\x${c:02x}')
				} else {
					sb.write_u8(c)
				}
			}
		}
	}
	sb.write_u8(quote)
	return sb.str()
}

// float_repr is Python's repr() of a float: the shortest digits that read back as the same number.
pub fn float_repr(f f64) string {
	if math.is_nan(f) {
		return 'nan'
	}
	if math.is_inf(f, 0) {
		return if f > 0 { 'inf' } else { '-inf' }
	}
	if f == 0.0 {
		return if math.signbit(f) { '-0.0' } else { '0.0' }
	}
	sci := f.strsci(17) // d.ddde+XX
	mut s := sci
	mut sign := ''
	if s[0] == `-` {
		sign = '-'
		s = s[1..]
	}
	mant := s.all_before('e')
	exp := s.all_after('e').int()
	mut digits := mant.replace('.', '').trim_right('0')
	if digits.len == 0 {
		digits = '0'
	}
	if exp < -4 || exp >= 16 {
		frac := if digits.len > 1 { '.' + digits[1..] } else { '' }
		esign := if exp < 0 { '-' } else { '+' }
		eabs := if exp < 0 { -exp } else { exp }
		return '${sign}${digits[..1]}${frac}e${esign}${eabs:02}'
	}
	if exp < 0 {
		return sign + '0.' + '0'.repeat(-exp - 1) + digits
	}
	if digits.len <= exp + 1 {
		return sign + digits + '0'.repeat(exp + 1 - digits.len) + '.0'
	}
	return sign + digits[..exp + 1] + '.' + digits[exp + 1..]
}

// datetime is the date of a datetime value, and an invalid one otherwise.
pub fn (x Value) datetime() DateTime {
	if x.kind != .datetime {
		return invalid_datetime
	}
	return *unsafe { &DateTime(x.ref) }
}

pub fn (x Value) timedelta() TimeDelta {
	return TimeDelta{if x.kind == .timedelta { x.num } else { i64(0) }}
}

pub fn (x Value) to_bytes() []u8 {
	return x.s.bytes()
}

// as_object is the object of an object value.
pub fn (x Value) as_object() ?Object {
	if x.kind != .object {
		return none
	}
	return unsafe { &ObjectBox(x.ref) }.o
}

// call calls a function value.
pub fn (x Value) call(args ...Value) !Value {
	if x.kind != .func {
		return new_error('TypeError', "'${x.type_name()}' object is not callable")
	}
	f := unsafe { &Func(x.ref) }
	return f.call(args)!
}

// --------------------------------------------------------------------
// comparison

pub fn (a Value) == (b Value) bool {
	if a.is_number() && b.is_number() {
		if a.kind == .bigint || b.kind == .bigint {
			return a.kind == b.kind && a.s == b.s
		}
		if a.kind == .float || b.kind == .float {
			return a.f64() == b.f64()
		}
		return a.num == b.num
	}
	if a.kind != b.kind {
		return false
	}
	match a.kind {
		.null {
			return true
		}
		.text, .bytes {
			return a.s == b.s
		}
		.timedelta {
			return a.num == b.num
		}
		.datetime {
			return a.datetime().compare(b.datetime()) == 0
		}
		.list {
			if a.ref == b.ref {
				return true
			}
			x := a.list_ref().a
			y := b.list_ref().a
			if x.len != y.len {
				return false
			}
			for i in 0 .. x.len {
				if x[i] != y[i] {
					return false
				}
			}
			return true
		}
		.dict {
			if a.ref == b.ref {
				return true
			}
			x := a.dict_ref()
			y := b.dict_ref()
			if x.m.len != y.m.len {
				return false
			}
			for k, e in x.m {
				o := y.m[k] or { return false }
				if e != o {
					return false
				}
			}
			return true
		}
		else {
			return a.ref == b.ref
		}
	}
}

// compare is -1, 0 or 1 as a is less than, equal to or greater than b, and an error when Python
// does not order the two types.
pub fn (a Value) compare(b Value) !int {
	if a.is_number() && b.is_number() {
		if a.kind != .float && b.kind != .float && a.kind != .bigint && b.kind != .bigint {
			return cmp(a.num, b.num)
		}
		return cmp(a.f64(), b.f64())
	}
	if a.kind == b.kind {
		match a.kind {
			.text, .bytes {
				return cmp(a.s, b.s)
			}
			.timedelta {
				return cmp(a.num, b.num)
			}
			.datetime {
				return a.datetime().compare(b.datetime())
			}
			.list {
				x := a.list_ref().a
				y := b.list_ref().a
				for i in 0 .. x.len {
					if i >= y.len {
						return 1
					}
					if x[i] != y[i] {
						return x[i].compare(y[i])!
					}
				}
				return if x.len < y.len { -1 } else { 0 }
			}
			else {}
		}
	}
	return new_error('TypeError',
		"'<' not supported between instances of '${a.type_name()}' and '${b.type_name()}'")
}

fn cmp[T](a T, b T) int {
	return if a < b {
		-1
	} else if a > b {
		1
	} else {
		0
	}
}
