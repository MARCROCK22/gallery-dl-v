module value

import gallery_dl.unicodedata

// --------------------------------------------------------------------
// dict

// at is Python's d["a"]["b"]...: a KeyError when a key is missing.
pub fn (x Value) at(keys ...string) !Value {
	mut cur := x
	for key in keys {
		match cur.kind {
			.custom_none {
				return cur
			}
			.native {
				cur = cur.native_ref().item(v(key))!
			}
			.tuple {
				return new_error('TypeError', 'tuple indices must be integers or slices, not str')
			}
			.dict {
				d := cur.dict_ref()
				cur = d.m[key] or { return new_error('KeyError', str_repr(key)) }
			}
			.object {
				o := unsafe { &ObjectBox(cur.ref) }.o
				cur = o.attr(key) or { return new_error('KeyError', str_repr(key)) }
			}
			.text {
				return new_error('TypeError', 'string indices must be integers')
			}
			.list {
				return new_error('TypeError', 'list indices must be integers or slices, not str')
			}
			else {
				return new_error('TypeError', "'${cur.full_type_name()}' object is not subscriptable")
			}
		}
	}
	return cur
}

// get is Python's d.get(key): None when the key is missing, or when x is not a dict.
pub fn (x Value) get(key string) Value {
	if x.kind == .dict {
		return x.dict_ref().m[key] or { none_ }
	}
	if x.kind == .object {
		return unsafe { &ObjectBox(x.ref) }.o.attr(key) or { none_ }
	}
	if x.kind == .custom_none {
		return x
	}
	return none_
}

// get_or is Python's d.get(key, default).
pub fn (x Value) get_or[T](key string, default T) Value {
	if x.kind == .dict {
		return x.dict_ref().m[key] or { v(default) }
	}
	if x.kind == .custom_none {
		return x
	}
	return v(default)
}

// has is Python's `key in d`, for a dict.
pub fn (x Value) has(key string) bool {
	return x.kind == .dict && key in x.dict_ref().m
}

// set is Python's d[key] = val.
pub fn (x Value) set[T](key string, val T) {
	if x.kind == .dict {
		mut d := unsafe { &Dict(x.ref) }
		d.m[key] = v(val)
	}
}

// setdefault is Python's d.setdefault(key, val).
pub fn (x Value) setdefault[T](key string, val T) Value {
	if x.kind != .dict {
		return none_
	}
	mut d := unsafe { &Dict(x.ref) }
	if e := d.m[key] {
		return e
	}
	e := v(val)
	d.m[key] = e
	return e
}

// pop is Python's d.pop(key, None).
pub fn (x Value) pop(key string) Value {
	if x.kind != .dict {
		return none_
	}
	mut d := unsafe { &Dict(x.ref) }
	e := d.m[key] or { return none_ }
	d.m.delete(key)
	d.keys.delete(key)
	return e
}

// delete is Python's d.pop(key, None), without its value.
pub fn (x Value) delete(key string) {
	if x.kind == .dict {
		mut d := unsafe { &Dict(x.ref) }
		d.m.delete(key)
		d.keys.delete(key)
	}
}

// update is Python's d.update(other).
pub fn (x Value) update(other Value) {
	if x.kind != .dict || other.kind != .dict || x.ref == other.ref {
		return
	}
	mut d := unsafe { &Dict(x.ref) }
	for k, e in other.dict_ref().m {
		d.m[k] = e
	}
	for k, e in other.dict_ref().keys {
		d.keys[k] = e
	}
}

// keys are the keys of a dict, in order. A key that is not a string, which only expressions make,
// is its hash_key(); key_values() has the keys themselves.
pub fn (x Value) keys() []string {
	if x.kind != .dict {
		return []
	}
	return x.dict_ref().m.keys()
}

// values are the values of a dict, in order.
pub fn (x Value) values() []Value {
	if x.kind != .dict {
		return []
	}
	return x.dict_ref().m.values()
}

// items is the dict as a map, to go through it: `for key, val in data.items()`. The map must
// not be changed; use set() and delete() for that, and keys() when the loop changes the dict.
pub fn (x Value) items() map[string]Value {
	if x.kind != .dict {
		return map[string]Value{}
	}
	return unsafe { x.dict_ref().m }
}

// sorted_keys are the keys of a dict, sorted.
pub fn (x Value) sorted_keys() []string {
	mut k := x.keys()
	k.sort()
	return k
}

// copy is a shallow copy of a list or dict, as Python's copy().
pub fn (x Value) copy() Value {
	match x.kind {
		.dict {
			return Value{
				kind: .dict
				ref:  &Dict{
					...x.dict_ref()
					m:    x.dict_ref().m.clone()
					keys: x.dict_ref().keys.clone()
				}
			}
		}
		.list {
			return Value{
				kind: .list
				ref:  &List{
					a: x.list_ref().a.clone()
				}
			}
		}
		.set {
			return Value{
				kind: .set
				ref:  &Set{
					m:      x.set_ref().m.clone()
					frozen: x.set_ref().frozen
				}
			}
		}
		else {
			return x
		}
	}
}

// deepcopy copies the lists and dicts inside too.
pub fn (x Value) deepcopy() Value {
	match x.kind {
		.dict {
			mut d := &Dict{
				...x.dict_ref()
				m:    map[string]Value{}
				keys: x.dict_ref().keys.clone()
			}
			for k, e in x.dict_ref().m {
				d.m[k] = e.deepcopy()
			}
			return Value{
				kind: .dict
				ref:  d
			}
		}
		.list, .tuple {
			mut l := &List{
				...x.list_ref()
				a: []Value{cap: x.list_ref().a.len}
			}
			for e in x.list_ref().a {
				l.a << e.deepcopy()
			}
			return Value{
				kind: x.kind
				ref:  l
			}
		}
		else {
			return x
		}
	}
}

// merge is Python's {**x, **y}.
pub fn (x Value) merge(y Value) Value {
	d := x.copy()
	d.update(y)
	return d
}

// --------------------------------------------------------------------
// list

// arr are the elements of a list or tuple, and nothing for any other value:
// `for post in posts.arr()`.
pub fn (x Value) arr() []Value {
	if x.kind !in [.list, .tuple] {
		return []
	}
	return x.list_ref().a
}

// iter are the values that Python's `for e in x` goes through: the elements of a list, the keys of
// a dict, the characters of a str; and a TypeError for what cannot be iterated.
pub fn (x Value) iter() ![]Value {
	match x.kind {
		.list, .tuple { return x.list_ref().a }
		.dict { return x.key_values() }
		.set { return x.set_ref().m.values() }
		.text { return unicodedata.code_points(x.s).map(v(unicodedata.from_code_points([it]))) }
		.bytes { return x.s.bytes().map(v(int(it))) }
		.iterator { return x.drain()! }
		.native { return x.native_ref().iter()!.drain()! }
		.custom_none { return [] }
		else { return new_error('TypeError', "'${x.full_type_name()}' object is not iterable") }
	}
}

// strings are the elements of a list as strings.
pub fn (x Value) strings() []string {
	return x.arr().map(it.str())
}

// len is Python's len(x); 0 for what has no length. That of a str is in characters.
pub fn (x Value) len() int {
	return match x.kind {
		.list, .tuple { x.list_ref().a.len }
		.dict { x.dict_ref().m.len }
		.set { x.set_ref().m.len }
		.native { x.native_ref().len() or { 0 } }
		.text { x.s.len_utf8() }
		.bytes { x.s.len }
		else { 0 }
	}
}

// idx is Python's a[i], which counts from the end when i is negative: an IndexError when there is
// no such element.
pub fn (x Value) idx(i int) !Value {
	match x.kind {
		.list, .tuple {
			a := x.list_ref().a
			j := if i < 0 { a.len + i } else { i }
			if j < 0 || j >= a.len {
				name := if x.kind == .list { 'list' } else { 'tuple' }
				return new_error('IndexError', '${name} index out of range')
			}
			return a[j]
		}
		.native {
			return x.native_ref().item(v(i))!
		}
		.custom_none {
			return x
		}
		.text {
			r := unicodedata.code_points(x.s)
			j := if i < 0 { r.len + i } else { i }
			if j < 0 || j >= r.len {
				return new_error('IndexError', 'string index out of range')
			}
			return v(unicodedata.from_code_points([r[j]]))
		}
		.dict {
			return x.dict_ref().m[int_key(i)] or { return new_error('KeyError', i.str()) }
		}
		else {
			return new_error('TypeError', "'${x.full_type_name()}' object is not subscriptable")
		}
	}
}

// push is Python's a.append(val).
pub fn (x Value) push[T](val T) {
	if x.kind == .list {
		mut l := unsafe { &List(x.ref) }
		l.a << v(val)
	}
}

// extend is Python's a.extend(other).
pub fn (x Value) extend(other Value) {
	if x.kind == .list && other.kind == .list {
		mut l := unsafe { &List(x.ref) }
		l.a << other.list_ref().a.clone()
	}
}

// set_idx is Python's a[i] = val.
pub fn (x Value) set_idx[T](i int, val T) ! {
	if x.kind != .list {
		return new_error('TypeError', "'${x.type_name()}' object does not support item assignment")
	}
	mut l := unsafe { &List(x.ref) }
	j := if i < 0 { l.a.len + i } else { i }
	if j < 0 || j >= l.a.len {
		return new_error('IndexError', 'list assignment index out of range')
	}
	l.a[j] = v(val)
}

// insert is Python's a.insert(i, val).
pub fn (x Value) insert[T](i int, val T) {
	if x.kind == .list {
		mut l := unsafe { &List(x.ref) }
		mut j := if i < 0 { l.a.len + i } else { i }
		if j < 0 {
			j = 0
		}
		if j > l.a.len {
			j = l.a.len
		}
		l.a.insert(j, v(val))
	}
}

// pop_idx is Python's a.pop(i).
pub fn (x Value) pop_idx(i int) !Value {
	e := x.idx(i)!
	if x.kind == .list {
		mut l := unsafe { &List(x.ref) }
		// V bug: https://github.com/vlang/v/issues/35875
		j := if i < 0 { l.a.len + i } else { i }
		l.a.delete(j)
	}
	return e
}

// reverse is Python's a.reverse().
pub fn (x Value) reverse() {
	if x.kind == .list {
		mut l := unsafe { &List(x.ref) }
		l.a.reverse_in_place()
	}
}

// join is Python's sep.join(x), with the elements as strings.
pub fn (x Value) join(sep string) string {
	return x.strings().join(sep)
}

// contains is Python's `e in x`.
pub fn (x Value) contains[T](e T) bool {
	y := v(e)
	return match x.kind {
		.list, .tuple { x.list_ref().a.any(it == y) }
		.dict { (y.hash_key() or { return false }) in x.dict_ref().m }
		.set { (y.hash_key() or { return false }) in x.set_ref().m }
		.native { x.native_ref().contains(y) or { false } }
		.text { y.kind == .text && x.s.contains(y.s) }
		else { false }
	}
}

// slice is Python's s[a:b] of a string, in characters. Leave out b for s[a:].
pub fn slice(s string, a int, b ...int) string {
	if unicodedata.is_ascii(s) {
		from, to := slice_bounds(s.len, a, if b.len > 0 { b[0] } else { s.len })
		return s[from..to]
	}
	r := unicodedata.code_points(s)
	from, to := slice_bounds(r.len, a, if b.len > 0 { b[0] } else { r.len })
	return unicodedata.from_code_points(r[from..to])
}

fn slice_bounds(len int, a int, b int) (int, int) {
	mut from := if a < 0 { a + len } else { a }
	mut to := if b < 0 { b + len } else { b }
	from = if from < 0 {
		0
	} else if from > len {
		len
	} else {
		from
	}
	to = if to < from {
		from
	} else if to > len {
		len
	} else {
		to
	}
	return from, to
}

// collect gathers the values of a generator: `collect(fn [mut x] (emit Emit) ! { x.posts(emit)! })!`.
pub fn collect(gen fn (Emit) !) ![]Value {
	mut l := &List{}
	gen(fn [mut l] (x Value) ! {
		l.a << x
	})!
	return l.a
}

// StopIteration ends a generator from its Emit, as Python's `break` ends the loop over it.
pub struct StopIteration {
	Error
}

pub fn (e StopIteration) msg() string {
	return 'StopIteration'
}

// stop_iteration ends the loop: `return stop_iteration()` in an Emit, and `or { stopped(err)! }` at
// the generator's call.
pub fn stop_iteration() IError {
	return StopIteration{}
}

// stopped passes on every error except StopIteration.
pub fn stopped(err IError) ! {
	if err !is StopIteration {
		return err
	}
}
