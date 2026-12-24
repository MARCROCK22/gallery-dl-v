module value

import math
import math.big
import strings

// The kinds that only expressions make: tuples, sets, iterators, and the objects of Python's
// library.

// custom_none is gallery-dl's util.NONE: a None that supports every operation.
pub const custom_none = Value{
	kind: .custom_none
}

@[heap]
pub struct Set {
pub mut:
	m map[string]Value // the elements, by their hash_key()
pub:
	frozen bool
}

// Iterator is what Python's iter() makes. `next` returns stop_iteration() at the end.
@[heap]
pub struct Iterator {
pub:
	name string       = 'generator'
	next fn () !Value = unsafe { nil }
}

// Native is an object of Python's library with behaviour of its own. Embed Plain, which has the
// behaviour of an object() for every operation, and define those that the type has.
pub interface Native {
	class_name() string // with its module, if Python's error messages have it
	repr() string
	text() ?string // what str() is, when it is not repr()
	truthy() bool
	len() !int
	iter() !Value // an iterator
	same(o Value) bool
	equals(o Value) bool
	compare(o Value) ?int
	hash_key() ?string // none when it is not hashable
	attr(name string) ?Value
	item(key Value) !Value
	contains(e Value) !bool
	call(args []Value, kwargs Value) !Value
}

pub struct Plain {
pub:
	type_ string = 'object'
}

pub fn (p Plain) class_name() string {
	return p.type_
}

pub fn (p Plain) repr() string {
	return '<${p.type_} object>'
}

pub fn (p Plain) text() ?string {
	return none
}

pub fn (p Plain) truthy() bool {
	return true
}

pub fn (p Plain) len() !int {
	return new_error('TypeError', "object of type '${p.type_}' has no len()")
}

pub fn (p Plain) iter() !Value {
	return new_error('TypeError', "'${p.type_}' object is not iterable")
}

pub fn (p Plain) same(o Value) bool {
	return false
}

pub fn (p Plain) equals(o Value) bool {
	return false
}

pub fn (p Plain) compare(o Value) ?int {
	return none
}

pub fn (p Plain) hash_key() ?string {
	return ''
}

pub fn (p Plain) attr(name string) ?Value {
	return none
}

pub fn (p Plain) item(key Value) !Value {
	return new_error('TypeError', "'${p.type_}' object is not subscriptable")
}

pub fn (p Plain) contains(e Value) !bool {
	return new_error('TypeError', "argument of type '${p.type_}' is not iterable")
}

pub fn (p Plain) call(args []Value, kwargs Value) !Value {
	return new_error('TypeError', "'${p.type_}' object is not callable")
}

@[heap]
struct NativeBox {
	n Native
}

// native makes a Value of an object of Python's library.
pub fn native(n Native) Value {
	return Value{
		kind: .native
		ref:  &NativeBox{n}
	}
}

fn (x Value) native_ref() Native {
	return unsafe { &NativeBox(x.ref) }.n
}

// as_native is the object of a native value.
pub fn (x Value) as_native() ?Native {
	if x.kind != .native {
		return none
	}
	return x.native_ref()
}

// tuple makes a tuple.
pub fn tuple(a []Value) Value {
	return Value{
		kind: .tuple
		ref:  &List{
			a: a
		}
	}
}

// named_tuple makes a tuple of a class with field names, such as the result of urlsplit().
pub fn named_tuple(name string, names []string, a []Value) Value {
	return Value{
		kind: .tuple
		ref:  &List{
			a:     a
			name:  name
			names: names
		}
	}
}

// field_names are the field names of a named tuple.
pub fn (x Value) field_names() []string {
	return if x.kind == .tuple { x.list_ref().names } else { []string{} }
}

// new_set makes a set of the elements, and a TypeError when one is not hashable.
pub fn new_set(a []Value) !Value {
	return make_set(a, false)!
}

// new_frozenset makes a frozenset of the elements.
pub fn new_frozenset(a []Value) !Value {
	return make_set(a, true)!
}

fn make_set(a []Value, frozen bool) !Value {
	mut m := map[string]Value{}
	for e in a {
		k := e.hash_key()!
		if k !in m {
			m[k] = e
		}
	}
	return Value{
		kind: .set
		ref:  &Set{
			m:      m
			frozen: frozen
		}
	}
}

fn (x Value) set_ref() &Set {
	return unsafe { &Set(x.ref) }
}

// is_frozenset tells whether x is a frozenset.
pub fn (x Value) is_frozenset() bool {
	return x.kind == .set && x.set_ref().frozen
}

// add is Python's s.add(e) of a set.
pub fn (x Value) add(e Value) ! {
	k := e.hash_key()!
	if x.kind == .set {
		mut s := unsafe { &Set(x.ref) }
		if k !in s.m {
			s.m[k] = e
		}
	}
}

// discard is Python's s.discard(e) of a set; it tells whether e was there.
pub fn (x Value) discard(e Value) !bool {
	k := e.hash_key()!
	if x.kind != .set || k !in x.set_ref().m {
		return false
	}
	mut s := unsafe { &Set(x.ref) }
	s.m.delete(k)
	return true
}

// clear is Python's x.clear() of a list, dict or set.
pub fn (x Value) clear() {
	match x.kind {
		.list {
			mut l := unsafe { &List(x.ref) }
			l.a = []Value{}
		}
		.dict {
			mut d := unsafe { &Dict(x.ref) }
			d.m = map[string]Value{}
			d.keys = map[string]Value{}
		}
		.set {
			mut s := unsafe { &Set(x.ref) }
			s.m = map[string]Value{}
		}
		else {}
	}
}

// named_dict makes an empty dict of a subclass: Counter, OrderedDict or defaultdict, whose
// factory makes the missing values.
pub fn named_dict(name string, factory Value) Value {
	return Value{
		kind: .dict
		ref:  &Dict{
			name:    name
			factory: factory
		}
	}
}

// factory is the default_factory of a defaultdict.
pub fn (x Value) factory() Value {
	return if x.kind == .dict { x.dict_ref().factory } else { none_ }
}

// iterator makes an iterator: `next` returns stop_iteration() after the last value.
pub fn iterator(name string, next fn () !Value) Value {
	return Value{
		kind: .iterator
		ref:  &Iterator{
			name: name
			next: next
		}
	}
}

// next is the next value of an iterator, and stop_iteration() at its end.
pub fn (x Value) next() !Value {
	if x.kind == .iterator {
		it := unsafe { &Iterator(x.ref) }
		return it.next()!
	}
	if x.kind == .custom_none {
		return stop_iteration()
	}
	return new_error('TypeError', "'${x.full_type_name()}' object is not an iterator")
}

// drain are the values that are left in an iterator.
fn (x Value) drain() ![]Value {
	mut out := []Value{}
	for {
		out << x.next() or {
			stopped(err)!
			break
		}
	}
	return out
}

// --------------------------------------------------------------------
// hashing

fn int_key(n i64) string {
	return '\0i${n}'
}

// hash_key identifies the value among the keys of a dict or the elements of a set, as hash() and
// == do together: that of a string is the string itself. It is a TypeError when Python cannot
// hash the value.
pub fn (x Value) hash_key() !string {
	match x.kind {
		.text {
			return if x.s.len > 0 && x.s[0] == 0 { '\0s' + x.s } else { x.s }
		}
		.null {
			return '\0n'
		}
		.custom_none {
			return '\0N'
		}
		.boolean, .integer {
			return int_key(x.num)
		}
		.bigint {
			return '\0i' + x.s
		}
		.float {
			f := x.f64()
			if !math.is_nan(f) && !math.is_inf(f, 0) && math.trunc(f) == f {
				return '\0i' + x.to_int()!.str()
			}
			return '\0f' + x.num.str()
		}
		.bytes {
			return '\0b' + x.s
		}
		.datetime {
			d := x.datetime()
			return if d.offset == none { '\0d${d.micros()}' } else { '\0z${d.utc_micros()}' }
		}
		.timedelta {
			return '\0t${x.num}'
		}
		.tuple {
			mut sb := strings.new_builder(32)
			sb.write_string('\0(')
			for e in x.list_ref().a {
				k := e.hash_key()!
				sb.write_string('${k.len}:')
				sb.write_string(k)
			}
			return sb.str()
		}
		.set {
			if !x.set_ref().frozen {
				return unhashable(x)
			}
			mut keys := x.set_ref().m.keys()
			keys.sort()
			return '\0{' + keys.map('${it.len}:${it}').join('')
		}
		.list, .dict {
			return unhashable(x)
		}
		.native {
			k := x.native_ref().hash_key() or { return unhashable(x) }
			return if k == '' { '\0p${u64(x.ref)}' } else { '\0o${x.full_type_name()} ${k}' }
		}
		.func, .object, .iterator {
			return '\0p${u64(x.ref)}'
		}
	}
}

fn unhashable(x Value) IError {
	return new_error('TypeError', "unhashable type: '${x.type_name()}'")
}

// set_key is Python's d[key] = val for a key of any type.
pub fn (x Value) set_key(key Value, val Value) ! {
	k := key.hash_key()!
	if x.kind == .dict {
		mut d := unsafe { &Dict(x.ref) }
		if key.kind != .text && k !in d.m {
			d.keys[k] = key
		}
		d.m[k] = val
	}
}

// key_of is the key of a dict that has this hash_key().
fn (d &Dict) key_of(k string) Value {
	if d.keys.len > 0 {
		if key := d.keys[k] {
			return key
		}
	}
	return Value{
		kind: .text
		s:    k
	}
}

// key_values are the keys of a dict, in order.
pub fn (x Value) key_values() []Value {
	if x.kind != .dict {
		return []
	}
	d := x.dict_ref()
	mut out := []Value{cap: d.m.len}
	for k, _ in d.m {
		out << d.key_of(k)
	}
	return out
}

// --------------------------------------------------------------------
// repr

fn (x Value) tuple_repr() string {
	l := x.list_ref()
	mut parts := []string{cap: l.a.len}
	for i, e in l.a {
		parts << if i < l.names.len { '${l.names[i]}=${e.repr()}' } else { e.repr() }
	}
	if l.name != '' {
		return '${l.name}(' + parts.join(', ') + ')'
	}
	return if parts.len == 1 { '(' + parts[0] + ',)' } else { '(' + parts.join(', ') + ')' }
}

fn (x Value) set_repr() string {
	s := x.set_ref()
	if s.m.len == 0 {
		return x.type_name() + '()'
	}
	body := '{' + s.m.values().map(it.repr()).join(', ') + '}'
	return if s.frozen { 'frozenset(' + body + ')' } else { body }
}

fn (x Value) dict_repr() string {
	d := x.dict_ref()
	mut sb := strings.new_builder(64)
	match d.name {
		'' {}
		'defaultdict' {
			sb.write_string('defaultdict(${d.factory.repr()}, ')
		}
		'OrderedDict' {
			if d.m.len == 0 {
				return 'OrderedDict()'
			}
			sb.write_string('OrderedDict([')
			mut first := true
			for k, e in d.m {
				if !first {
					sb.write_string(', ')
				}
				first = false
				sb.write_string('(${d.key_of(k).repr()}, ${e.repr()})')
			}
			sb.write_string('])')
			return sb.str()
		}
		else {
			if d.m.len == 0 {
				return d.name + '()'
			}
			sb.write_string(d.name + '(')
		}
	}

	mut keys := d.m.keys()
	if d.name == 'Counter' {
		// the most common first
		keys.sort_with_compare(fn [d] (a &string, b &string) int {
			x := d.m[*a] or { none_ }
			y := d.m[*b] or { none_ }
			return y.compare(x) or { 0 }
		})
	}
	sb.write_u8(`{`)
	for i, k in keys {
		if i > 0 {
			sb.write_string(', ')
		}
		sb.write_string(d.key_of(k).repr())
		sb.write_string(': ')
		sb.write_string((d.m[k] or { none_ }).repr())
	}
	sb.write_u8(`}`)
	if d.name != '' {
		sb.write_u8(`)`)
	}
	return sb.str()
}

// --------------------------------------------------------------------
// integers of any size

// big is the number as an integer of any size; a float loses its fraction.
pub fn (x Value) big() big.Integer {
	return match x.kind {
		.boolean, .integer { big.integer_from_i64(x.num) }
		.bigint { big.integer_from_string(x.s) or { big.zero_int } }
		.float { big_of_float(x.f64()) }
		else { big.zero_int }
	}
}

// big_of_float is the integer part of a finite float.
fn big_of_float(f f64) big.Integer {
	bits := math.f64_bits(f)
	exp := int((bits >> 52) & 0x7ff)
	mut mant := bits & 0xfffffffffffff
	if exp == 0x7ff || exp < 1023 {
		return big.zero_int
	}
	mant |= u64(1) << 52
	shift := exp - 1075
	n := if shift >= 0 {
		big.integer_from_u64(mant).left_shift(u32(shift))
	} else {
		big.integer_from_u64(mant >> u32(-shift))
	}
	return if bits >> 63 != 0 { n.neg() } else { n }
}

// from_big makes an integer.
pub fn from_big(n big.Integer) Value {
	return integer(n.str())
}
