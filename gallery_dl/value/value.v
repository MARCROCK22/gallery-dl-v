// Python's dynamic values, which gallery-dl's metadata, options and API responses are made of.
module value

import math
import math.big
import strings
import gallery_dl.unicodedata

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
	// what only expressions make
	tuple
	set
	iterator // the result of iter(), map(), a generator expression, ...
	native   // any other object of Python's library: a range, a module, a re.Match
	custom_none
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
pub:
	name  string   // the class of a named tuple
	names []string // and its fields
}

@[heap]
pub struct Dict {
pub mut:
	m    map[string]Value // the values, by the hash_key() of their keys
	keys map[string]Value // the keys that are not strings, by their hash_key()
pub:
	name    string // the class, when it is not dict: Counter, defaultdict, OrderedDict
	factory Value  // what a defaultdict calls to make a missing value
}

// Func is a Python function stored in metadata, such as `_http_validate`.
@[heap]
pub struct Func {
pub:
	name string                   = '<lambda>'
	call fn (args []Value) !Value = unsafe { nil }
	// kwcall is there instead of call when the function has keyword arguments; kwargs is a dict
	kwcall fn (args []Value, kwargs Value) !Value = unsafe { nil }
	// builtin is whether it is one of Python's own
	builtin bool
	// owner is the class of the object that it is a method of
	owner string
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
			ref:  &List{
				a: x
			}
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
			ref:  &Dict{
				m: x
			}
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
		ref:  &Dict{
			m: m
		}
	}
}

// list makes a list: `list([v(1), v('a')])`.
pub fn list(a []Value) Value {
	return Value{
		kind: .list
		ref:  &List{
			a: a
		}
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

// func_kw makes a function that also takes keyword arguments: a dict, which is empty without them.
pub fn func_kw(name string, call fn (args []Value, kwargs Value) !Value) Value {
	return Value{
		kind: .func
		ref:  &Func{
			name:   name
			kwcall: call
		}
	}
}

// builtin makes a function of Python's own.
pub fn builtin(name string, call fn (args []Value, kwargs Value) !Value) Value {
	return Value{
		kind: .func
		ref:  &Func{
			name:    name
			kwcall:  call
			builtin: true
		}
	}
}

// method makes a method of an object of one of Python's own classes.
pub fn method(x Value, name string, call fn (args []Value, kwargs Value) !Value) Value {
	return Value{
		kind: .func
		ref:  &Func{
			name:    name
			kwcall:  call
			builtin: true
			owner:   x.full_type_name()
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
	if neg && s == '9223372036854775808' {
		return v(min_i64)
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

pub fn (x Value) is_tuple() bool {
	return x.kind == .tuple
}

pub fn (x Value) is_set() bool {
	return x.kind == .set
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
		.dict {
			if x.dict_ref().name != '' { x.dict_ref().name } else { 'dict' }
		}
		.datetime { 'datetime' }
		.timedelta { 'timedelta' }
		.func {
			if x.is_builtin() { 'builtin_function_or_method' } else { 'function' }
		}
		.object { 'object' }
		.tuple {
			if x.list_ref().name != '' { x.list_ref().name } else { 'tuple' }
		}
		.set {
			if x.set_ref().frozen { 'frozenset' } else { 'set' }
		}
		.iterator { unsafe { &Iterator(x.ref) }.name }
		.native { x.native_ref().class_name().all_after_last('.') }
		.custom_none { 'CustomNone' }
	}
}

// full_type_name is the name of the type as Python's error messages have it: with its module for
// the types of some modules.
pub fn (x Value) full_type_name() string {
	return match x.kind {
		.datetime { 'datetime.datetime' }
		.timedelta { 'datetime.timedelta' }
		.native { x.native_ref().class_name() }
		.dict {
			name := x.dict_ref().name
			if name in ['defaultdict', 'OrderedDict'] {
				'collections.' + name
			} else {
				x.type_name()
			}
		}
		else { x.type_name() }
	}
}

// truthy is Python's bool(x).
pub fn (x Value) truthy() bool {
	return match x.kind {
		.null { false }
		.boolean, .integer, .timedelta { x.num != 0 }
		.float { x.f64() != 0.0 }
		.text, .bytes { x.s.len > 0 }
		.list, .tuple { x.list_ref().a.len > 0 }
		.dict { x.dict_ref().m.len > 0 }
		.set { x.set_ref().m.len > 0 }
		.datetime { !x.datetime().invalid }
		.native { x.native_ref().truthy() }
		.custom_none { false }
		.bigint, .func, .object, .iterator { true }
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
		.list, .dict, .datetime, .func, .object, .set, .iterator { x.ref == y.ref }
		.tuple { x.ref == y.ref || (x.len() == 0 && y.len() == 0) }
		.native { x.ref == y.ref || x.native_ref().same(y) }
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
			if math.abs(f) >= 9.2e18 {
				return integer(big_of_float(f).str())
			}
			return v(i64(f))
		}
		.custom_none {
			return v(0)
		}
		.text, .bytes {
			return parse_int(x.s, 10) or {
				return new_error('ValueError', 'invalid literal for int() with base 10: ${x.repr()}')
			}
		}
		else {
			return new_error('TypeError',
				"int() argument must be a string, a bytes-like object or a real number, not '${x.full_type_name()}'")
		}
	}
}

// to_f64 is Python's float(x).
pub fn (x Value) to_f64() !f64 {
	match x.kind {
		.boolean, .integer, .float {
			return x.f64()
		}
		.bigint {
			f := x.f64()
			if math.is_inf(f, 0) {
				return new_error('OverflowError', 'int too large to convert to float')
			}
			return f
		}
		.custom_none {
			return 0.0
		}
		.text, .bytes {
			return parse_float(x.s) or {
				return new_error('ValueError', 'could not convert string to float: ${x.repr()}')
			}
		}
		else {
			return new_error('TypeError',
				"float() argument must be a string or a real number, not '${x.full_type_name()}'")
		}
	}
}

// trim_space is Python's s.strip(), which also knows the spaces that are not ASCII.
fn trim_space(s string) string {
	t := s.trim_space()
	if unicodedata.is_ascii(t) {
		return t.trim(' \t\n\r\v\f\x1c\x1d\x1e\x1f')
	}
	r := unicodedata.code_points(t)
	mut from := 0
	mut to := r.len
	for from < to && unicodedata.is_space(r[from]) {
		from++
	}
	for to > from && unicodedata.is_space(r[to - 1]) {
		to--
	}
	return unicodedata.from_code_points(r[from..to])
}

// ascii_digits replaces the decimal digits of other scripts.
fn ascii_digits(s string) string {
	if unicodedata.is_ascii(s) {
		return s
	}
	mut out := []rune{cap: s.len}
	for r in s.runes() {
		d := unicodedata.decimal_value(r)
		out << if d >= 0 { rune(`0` + d) } else { r }
	}
	return out.string()
}

// parse_int parses an integer as int(s, base) does.
pub fn parse_int(str string, base_ int) ?Value {
	mut s := ascii_digits(trim_space(str))
	mut base := base_
	mut neg := false
	if s.len > 0 && (s[0] == `-` || s[0] == `+`) {
		neg = s[0] == `-`
		s = s[1..]
	}
	if s.len > 2 && s[0] == `0` && base in [0, 2, 8, 16] {
		prefix := match s[1] | 0x20 {
			`x` { 16 }
			`o` { 8 }
			`b` { 2 }
			else { 0 }
		}

		if prefix != 0 && base in [0, prefix] {
			base = prefix
			s = s[2..]
			if s[0] == `_` {
				s = s[1..]
			}
		}
	}
	if s.len == 0 || s[0] == `_` || s[s.len - 1] == `_` || s.contains('__') {
		return none
	}
	s = s.replace('_', '')
	if base == 0 {
		// only 0 itself can start with a 0
		if s[0] == `0` && s.trim_left('0') != '' {
			return none
		}
		base = 10
	}
	mut n := u64(0)
	mut large := false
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
			large = true
		}
		n = n * u64(base) + u64(d)
	}
	if large {
		digits := if base == 10 {
			s
		} else {
			i := big.integer_from_radix(s, u32(base)) or { return none }
			i.str()
		}
		return integer(if neg { '-' + digits } else { digits })
	}
	return v(if neg { -i64(n) } else { i64(n) })
}

// parse_float parses a number as float(s) does.
pub fn parse_float(str string) ?f64 {
	s := ascii_digits(trim_space(str)).to_lower()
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
		.timedelta { TimeDelta{x.num}.str() }
		.native { x.native_ref().text() or { x.repr() } }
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
		.tuple {
			return x.tuple_repr()
		}
		.set {
			return x.set_repr()
		}
		.dict {
			return x.dict_repr()
		}
		.datetime {
			return x.datetime().repr()
		}
		.timedelta {
			return TimeDelta{x.num}.repr()
		}
		.func {
			f := unsafe { &Func(x.ref) }
			return if f.owner != '' {
				'<built-in method ${f.name} of ${f.owner} object at 0x${u64(x.ref):x}>'
			} else if f.builtin {
				'<built-in function ${f.name}>'
			} else {
				'<function ${f.name}>'
			}
		}
		.object {
			return unsafe { &ObjectBox(x.ref) }.o.str()
		}
		.iterator {
			name := unsafe { &Iterator(x.ref) }.name
			what := if name == 'generator' { ' <genexpr>' } else { '' }
			return '<${name} object${what} at 0x${u64(x.ref):012x}>'
		}
		.native {
			return x.native_ref().repr()
		}
		.custom_none {
			return 'None'
		}
	}
}

// str_repr is Python's repr() of a str.
pub fn str_repr(s string) string {
	quote := if s.contains("'") && !s.contains('"') { `"` } else { `'` }
	mut sb := strings.new_builder(s.len + 2)
	sb.write_u8(quote)
	for r in unicodedata.code_points(s) {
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
				} else if unicodedata.is_printable(r) {
					unicodedata.write_code_point(mut sb, u32(r))
				} else {
					sb.write_string(escape_rune(r))
				}
			}
		}
	}
	sb.write_u8(quote)
	return sb.str()
}

// escape_rune is the escape sequence of a character in a repr().
pub fn escape_rune(r rune) string {
	c := u32(r)
	if c < 0x100 {
		return '\\x${c:02x}'
	}
	return if c < 0x10000 { '\\u${c:04x}' } else { '\\U${c:08x}' }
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

// as_str is the text of a str, to call the method `method` of it: an AttributeError when the value is
// something else.
pub fn (x Value) as_str(method string) !string {
	if x.kind != .text {
		return new_error('AttributeError',
			"'${x.type_name()}' object has no attribute '${method}'")
	}
	return x.s
}

// to_str is the text of a str, to add it to another: a TypeError when the value is something else.
pub fn (x Value) to_str() !string {
	if x.kind != .text {
		return new_error('TypeError', 'can only concatenate str (not "${x.type_name()}") to str')
	}
	return x.s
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
	return x.call_kw(args, none_)!
}

// call_kw calls a function with keyword arguments: a dict, or None without them.
pub fn (x Value) call_kw(args []Value, kwargs Value) !Value {
	match x.kind {
		.func {
			f := unsafe { &Func(x.ref) }
			if f.kwcall != unsafe { nil } {
				return f.kwcall(args, if kwargs.kind == .dict { kwargs } else { new_dict() })!
			}
			if kwargs.kind == .dict && kwargs.dict_ref().m.len > 0 {
				return new_error('TypeError', '${f.name}() takes no keyword arguments')
			}
			return f.call(args)!
		}
		.native {
			return x.native_ref().call(args, if kwargs.kind == .dict {
				kwargs
			} else {
				new_dict()
			})!
		}
		.custom_none {
			return x
		}
		else {
			return new_error('TypeError', "'${x.full_type_name()}' object is not callable")
		}
	}
}

// is_builtin tells whether it is a function of Python's own.
pub fn (x Value) is_builtin() bool {
	return x.kind == .func && unsafe { &Func(x.ref) }.builtin
}

// func_name is the name of a function value.
pub fn (x Value) func_name() string {
	return if x.kind == .func { unsafe { &Func(x.ref) }.name } else { '' }
}

// --------------------------------------------------------------------
// comparison

pub fn (a Value) == (b Value) bool {
	if a.is_number() && b.is_number() {
		if a.kind == .float || b.kind == .float {
			if math.is_nan(a.f64()) || math.is_nan(b.f64()) {
				return false
			}
		}
		return compare_numbers(a, b) == 0
	}
	if a.kind == .native {
		return a.ref == b.ref || a.native_ref().equals(b)
	}
	if b.kind == .native {
		return b.native_ref().equals(a)
	}
	if a.kind == .custom_none || b.kind == .custom_none {
		return a.kind in [.custom_none, .null] && b.kind in [.custom_none, .null]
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
			x := a.datetime()
			y := b.datetime()
			return (x.offset == none) == (y.offset == none) && x.compare(y) == 0
		}
		.set {
			x := a.set_ref()
			y := b.set_ref()
			if x.m.len != y.m.len {
				return false
			}
			for k, _ in x.m {
				if k !in y.m {
					return false
				}
			}
			return true
		}
		.list, .tuple {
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
		return compare_numbers(a, b)
	}
	if a.kind == .custom_none {
		return -1
	}
	if b.kind == .custom_none {
		return 1
	}
	if a.kind == .native {
		if c := a.native_ref().compare(b) {
			return c
		}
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
				x := a.datetime()
				y := b.datetime()
				if (x.offset == none) != (y.offset == none) {
					return new_error('TypeError', "can't compare offset-naive and offset-aware datetimes")
				}
				return x.compare(y)
			}
			.list, .tuple {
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
		"'<' not supported between instances of '${a.full_type_name()}' and '${b.full_type_name()}'")
}

// compare_numbers compares two numbers exactly; those that are not a number are equal to any.
fn compare_numbers(a Value, b Value) int {
	if a.kind == .bigint || b.kind == .bigint {
		x := a.f64()
		y := b.f64()
		if math.is_nan(x) || math.is_nan(y) {
			return 0
		}
		if (a.kind == .float && math.is_inf(x, 0)) || (b.kind == .float && math.is_inf(y, 0)) {
			return cmp(x, y)
		}
		m := a.big()
		n := b.big()
		if m != n {
			return if m < n { -1 } else { 1 }
		}
		// the fraction of a float this large is 0
		return 0
	}
	if a.kind == .float && b.kind == .float {
		return cmp(a.f64(), b.f64())
	}
	if a.kind == .float {
		return -compare_int_float(b.num, a.f64())
	}
	if b.kind == .float {
		return compare_int_float(a.num, b.f64())
	}
	return cmp(a.num, b.num)
}

fn compare_int_float(i i64, f f64) int {
	if f >= 9223372036854775808.0 {
		return -1
	}
	if f < -9223372036854775808.0 {
		return 1
	}
	if math.is_nan(f) {
		return 0
	}
	t := i64(f)
	if i != t {
		return if i < t { -1 } else { 1 }
	}
	return cmp(f64(0), f - f64(t))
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
