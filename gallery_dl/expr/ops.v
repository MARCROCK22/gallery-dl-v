module expr

import math
import gallery_dl.unicodedata
import gallery_dl.value { TimeDelta, Value, new_error, stop_iteration, v }

// binary is `a op b` for the operators + - * / // % @ ** << >> & | ^.
pub fn binary(op string, a Value, b Value) !Value {
	// the % of a str takes anything, and util.NONE has no **
	if a.kind == .text && op == '%' {
		return v(format_percent(a.s, b, false)!)
	}
	if (a.kind == .custom_none || b.kind == .custom_none) && op != '**' {
		return custom_none
	}
	if a.is_number() && b.is_number() {
		return number_op(op, a, b)!
	}
	if op in ['+', '-', '*', '/', '**'] && (is_complex(a) || is_complex(b)) {
		if x := to_complex(a) {
			if y := to_complex(b) {
				return complex_op(op, x, y)!
			}
		}
	}
	match op {
		'+' {
			match a.kind {
				.text {
					if b.kind == .text {
						return v(a.s + b.s)
					}
					return type_error('can only concatenate str (not "${b.full_type_name()}") to str')
				}
				.bytes {
					if b.kind == .bytes {
						return value.bytes((a.s + b.s).bytes())
					}
					return type_error("can't concat ${b.full_type_name()} to bytes")
				}
				.list, .tuple {
					if a.kind == b.kind {
						mut all := a.arr().clone()
						all << b.arr()
						return if a.kind == .list { value.list(all) } else { value.tuple(all) }
					}
					name := if a.kind == .list { 'list' } else { 'tuple' }
					return type_error('can only concatenate ${name} (not "${b.full_type_name()}") to ${name}')
				}
				.dict {
					if a.type_name() == 'Counter' && b.type_name() == 'Counter' {
						return counter_op(op, a, b)!
					}
				}
				else {
					x, ok := date_op(op, a, b)!
					if ok {
						return x
					}
				}
			}
		}
		'-' {
			if a.type_name() == 'Counter' && b.type_name() == 'Counter' {
				return counter_op(op, a, b)!
			}
			if is_set_operation(a, b) {
				return set_operation(op, a, b)!
			}
			x, ok := date_op(op, a, b)!
			if ok {
				return x
			}
		}
		'*' {
			if a.kind in [.text, .bytes, .list, .tuple] {
				return repeat(a, b)!
			}
			if b.kind in [.text, .bytes, .list, .tuple] {
				return repeat(b, a)!
			}
			x, ok := date_op(op, a, b)!
			if ok {
				return x
			}
		}
		'/', '//' {
			x, ok := date_op(op, a, b)!
			if ok {
				return x
			}
		}
		'%' {
			if a.kind == .bytes {
				return value.bytes(format_percent(a.s, b, true)!.bytes())
			}
			x, ok := date_op(op, a, b)!
			if ok {
				return x
			}
		}
		'&', '|', '^' {
			if a.is_dict() && b.is_dict() && (op == '|' || a.type_name() == 'Counter') {
				if a.type_name() == 'Counter' && b.type_name() == 'Counter' {
					return counter_op(op, a, b)!
				}
				if op == '|' {
					return a.merge(b)
				}
			}
			if is_set_operation(a, b) {
				return set_operation(op, a, b)!
			}
		}
		else {}
	}

	name := if op == '**' { '** or pow()' } else { op }
	return type_error("unsupported operand type(s) for ${name}: '${a.full_type_name()}' and '${b.full_type_name()}'")
}

fn number_op(op string, a Value, b Value) !Value {
	if a.is_float() || b.is_float() {
		if op in ['<<', '>>', '&', '|', '^', '@'] {
			return type_error("unsupported operand type(s) for ${op}: '${a.type_name()}' and '${b.type_name()}'")
		}
		x := float_of(a)!
		y := float_of(b)!
		match op {
			'+' {
				return v(x + y)
			}
			'-' {
				return v(x - y)
			}
			'*' {
				return v(x * y)
			}
			'/' {
				if y == 0 {
					return zero_division('float division by zero')
				}
				return v(x / y)
			}
			'//' {
				if y == 0 {
					return zero_division('float floor division by zero')
				}
				return v(floor_div(x, y))
			}
			'%' {
				if y == 0 {
					return zero_division('float modulo')
				}
				return v(floor_mod(x, y))
			}
			else {
				return pow_floats(x, y)!
			}
		}
	}
	match op {
		'+' {
			return add_ints(a, b)
		}
		'-' {
			return sub_ints(a, b)
		}
		'*' {
			return mul_ints(a, b)
		}
		'/' {
			return v(div_ints(a, b)!)
		}
		'//' {
			q, _ := divmod_ints(a, b)!
			return q
		}
		'%' {
			_, r := divmod_ints(a, b)!
			return r
		}
		'**' {
			return pow_ints(a, b)!
		}
		'<<', '>>' {
			return shift_int(op, a, b)!
		}
		'&', '|', '^' {
			if a.is_bool() && b.is_bool() {
				return v(bitwise(op, a, b).num != 0)
			}
			return bitwise(op, a, b)
		}
		else {
			return type_error("unsupported operand type(s) for ${op}: '${a.type_name()}' and '${b.type_name()}'")
		}
	}
}

// repeat is a str, bytes, list or tuple times an integer.
fn repeat(x Value, times Value) !Value {
	if !times.is_int() {
		return type_error("can't multiply sequence by non-int of type '${times.full_type_name()}'")
	}
	n := if times.num < 0 { i64(0) } else { times.num }
	len := if x.kind in [.text, .bytes] { x.s.len } else { x.len() }
	if times.kind == .bigint {
		return overflow("cannot fit 'int' into an index-sized integer")
	}
	if len > 0 && n > 1_000_000_000 / len {
		return new_error('MemoryError', '')
	}
	count := if len == 0 { 0 } else { int(n) }
	match x.kind {
		.text {
			return v(x.s.repeat(count))
		}
		.bytes {
			return value.bytes(x.s.repeat(count).bytes())
		}
		else {
			a := x.arr()
			mut all := []Value{cap: a.len * count}
			for _ in 0 .. count {
				all << a
			}
			return if x.kind == .list { value.list(all) } else { value.tuple(all) }
		}
	}
}

// is_set_operation tells whether the operands are sets, or one of them the keys or items of a dict:
// the other one can be anything iterable then.
fn is_set_operation(a Value, b Value) bool {
	return (a.is_set() && b.is_set()) || is_set_view(a) || is_set_view(b)
}

fn set_operation(op string, a Value, b Value) !Value {
	if a.is_set() && b.is_set() {
		return set_op(op, a, b)!
	}
	x := value.new_set(a.iter()!)!
	y := value.new_set(b.iter()!)!
	if op != '&' {
		return set_op(op, x, y)!
	}
	// the elements are those of the other operand, unless that is a larger set
	view, other := if is_set_view(a) { x, y } else { y, x }
	from_view := if is_set_view(a) && is_set_view(b) {
		other.len() > view.len()
	} else {
		(a.is_set() || b.is_set()) && other.len() >= view.len()
	}
	return value.new_set(if from_view {
		view.iter()!.filter(other.contains(it))
	} else {
		other.iter()!.filter(view.contains(it))
	})!
}

fn set_op(op string, a Value, b Value) !Value {
	x := a.iter()!
	y := b.iter()!
	mut out := []Value{}
	match op {
		'&' {
			// the elements are those of the smaller one
			out = if y.len > x.len { x.filter(b.contains(it)) } else { y.filter(a.contains(it)) }
		}
		'|' {
			out = x.clone()
			out << y
		}
		'-' {
			out = x.filter(!b.contains(it))
		}
		else {
			out = x.filter(!b.contains(it))
			out << y.filter(!a.contains(it))
		}
	}

	return if a.is_frozenset() { value.new_frozenset(out)! } else { value.new_set(out)! }
}

// unary is -x, +x or ~x.
fn unary(op string, x Value) !Value {
	match x.kind {
		.custom_none {
			return x
		}
		.boolean, .integer, .bigint {
			return match op {
				'-' { neg_int(x) }
				'+' { x.to_int()! }
				else { sub_ints(neg_int(x), v(1)) }
			}
		}
		.float {
			if op != '~' {
				return if op == '-' { v(-x.f64()) } else { x }
			}
		}
		.timedelta {
			if op != '~' {
				return v(TimeDelta{if op == '-' { -x.num } else { x.num }})
			}
		}
		.dict {
			if op != '~' && x.type_name() == 'Counter' {
				nothing := value.named_dict('Counter', none_)
				return if op == '-' {
					counter_op(op, nothing, x)!
				} else {
					counter_op(op, x, nothing)!
				}
			}
		}
		.native {
			if c := as_complex(x) {
				if op != '~' {
					return if op == '-' { complex_value(-c.re, -c.im) } else { x }
				}
			}
		}
		else {}
	}

	return type_error("bad operand type for unary ${op}: '${x.full_type_name()}'")
}

// --------------------------------------------------------------------
// comparison

// compare is `a op b` for the operators == != < <= > >= is, is not, in and not in.
pub fn compare(op string, a Value, b Value) !bool {
	match op {
		'==' {
			return a == b
		}
		'!=' {
			return !(a == b)
		}
		'is' {
			return is_same(a, b)
		}
		'is not' {
			return !is_same(a, b)
		}
		'in' {
			return contains(b, a)!
		}
		'not in' {
			return !contains(b, a)!
		}
		else {}
	}

	if a.kind == .custom_none {
		return op in ['<', '<=']
	}
	if b.kind == .custom_none {
		return op in ['>', '>=']
	}
	if a.is_float() || b.is_float() {
		if math.is_nan(a.f64()) || math.is_nan(b.f64()) {
			if a.is_number() && b.is_number() {
				return false
			}
		}
	}
	if x := set_like(a) {
		if y := set_like(b) {
			return match op {
				'<=' { is_subset(x, y) }
				'<' { x.len() < y.len() && is_subset(x, y) }
				'>=' { is_subset(y, x) }
				else { y.len() < x.len() && is_subset(y, x) }
			}
		}
	}
	if a.kind == b.kind && a.kind in [.list, .tuple] {
		x := a.arr()
		y := b.arr()
		for i in 0 .. x.len {
			if i >= y.len {
				break
			}
			if x[i] != y[i] {
				return compare(op, x[i], y[i])!
			}
		}
		return compare_result(op, if x.len < y.len {
			-1
		} else if x.len > y.len {
			1
		} else {
			0
		})
	}
	c, ok := object_compare(a, b)!
	if ok {
		return compare_result(op, c)
	}
	comparable := (a.is_number() && b.is_number())
		|| (a.kind == b.kind && a.kind in [.text, .bytes, .datetime, .timedelta])
	if !comparable {
		return type_error("'${op}' not supported between instances of '${a.full_type_name()}' and '${b.full_type_name()}'")
	}
	return compare_result(op, a.compare(b)!)
}

fn compare_result(op string, c int) bool {
	return match op {
		'<' { c < 0 }
		'<=' { c <= 0 }
		'>' { c > 0 }
		else { c >= 0 }
	}
}

fn is_same(a Value, b Value) bool {
	return a.same(b)
}

fn is_subset(a Value, b Value) bool {
	for e in a.iter() or { return false } {
		if !b.contains(e) {
			return false
		}
	}
	return true
}

// contains is `e in x`.
pub fn contains(x Value, e Value) !bool {
	match x.kind {
		.text {
			if e.kind != .text {
				return type_error("'in <string>' requires string as left operand, not ${e.full_type_name()}")
			}
			return x.s.contains(e.s)
		}
		.bytes {
			if e.kind == .bytes {
				return x.s.contains(e.s)
			}
			n := index_of(e) or {
				return type_error("a bytes-like object is required, not '${e.full_type_name()}'")
			}
			if n.kind == .bigint || n.num < 0 || n.num > 255 {
				return value_error('byte must be in range(0, 256)')
			}
			return x.s.contains_u8(u8(n.num))
		}
		.list, .tuple {
			return x.arr().any(it == e || is_same(it, e))
		}
		.dict {
			return e.hash_key()! in x.items()
		}
		.set {
			if e.is_set() {
				return x.contains(value.new_frozenset(e.iter()!)!)
			}
			e.hash_key()!
			return x.contains(e)
		}
		.native {
			n := x.as_native() or { return false }
			return n.contains(e)!
		}
		.iterator {
			for {
				y := x.next() or {
					value.stopped(err)!
					return false
				}
				if y == e {
					return true
				}
			}
			return false
		}
		.custom_none {
			return false
		}
		else {
			return type_error("argument of type '${x.full_type_name()}' is not iterable")
		}
	}
}

// --------------------------------------------------------------------
// subscripts

// getitem is x[key].
pub fn getitem(x Value, key Value) !Value {
	match x.kind {
		.dict {
			k := key.hash_key()!
			if e := x.items()[k] {
				return e
			}
			if x.type_name() == 'Counter' {
				return v(0)
			}
			factory := x.factory()
			if !factory.is_none() {
				e := factory.call()!
				x.set_key(key, e)!
				return e
			}
			return new_error('KeyError', key.repr())
		}
		.list, .tuple {
			a := x.arr()
			name := if x.is_list() { 'list' } else { 'tuple' }
			if s := as_slice(key) {
				start, _, step, n := s.indices(a.len)!
				mut out := []Value{cap: n}
				for i in 0 .. n {
					out << a[start + i * step]
				}
				return if x.is_list() { value.list(out) } else { value.tuple(out) }
			}
			mut i := index_error(key, name)!
			if i < 0 {
				i += a.len
			}
			if i < 0 || i >= a.len {
				return new_error('IndexError', '${name} index out of range')
			}
			return a[int(i)]
		}
		.text {
			if s := as_slice(key) {
				if unicodedata.is_ascii(x.s) {
					start, _, step, n := s.indices(x.s.len)!
					if step == 1 {
						return v(x.s[start..start + n])
					}
					mut out := []u8{cap: n}
					for i in 0 .. n {
						out << x.s[start + i * step]
					}
					return v(out.bytestr())
				}
				r := unicodedata.code_points(x.s)
				start, _, step, n := s.indices(r.len)!
				mut out := []rune{cap: n}
				for i in 0 .. n {
					out << r[start + i * step]
				}
				return v(unicodedata.from_code_points(out))
			}
			mut i := index_error(key, 'string')!
			len := x.s.len_utf8()
			if i < 0 {
				i += len
			}
			if i < 0 || i >= len {
				return new_error('IndexError', 'string index out of range')
			}
			return x.idx(int(i))!
		}
		.bytes {
			if s := as_slice(key) {
				start, _, step, n := s.indices(x.s.len)!
				mut out := []u8{cap: n}
				for i in 0 .. n {
					out << x.s[start + i * step]
				}
				return value.bytes(out)
			}
			mut i := index_error(key, 'byte')!
			if i < 0 {
				i += x.s.len
			}
			if i < 0 || i >= x.s.len {
				return new_error('IndexError', 'index out of range')
			}
			return v(int(x.s[int(i)]))
		}
		.native {
			n := x.as_native() or { return none_ }
			return n.item(key)!
		}
		.object {
			o := x.as_object() or { return none_ }
			return o.attr(key.str()) or { return new_error('KeyError', key.repr()) }
		}
		.custom_none {
			return x
		}
		.func {
			return type_error("'${x.full_type_name()}' object is not subscriptable")
		}
		else {
			return type_error("'${x.full_type_name()}' object is not subscriptable")
		}
	}
}

// index_error is the index of a sequence, or the TypeError for what is not one.
fn index_error(key Value, name string) !i64 {
	i := index_of(key) or {
		if name == 'string' {
			return type_error('string indices must be integers')
		}
		return type_error('${name} indices must be integers or slices, not ${key.full_type_name()}')
	}
	if i.kind == .bigint {
		return new_error('IndexError', "cannot fit 'int' into an index-sized integer")
	}
	return i.num
}

// call_function calls a value with arguments.
fn call_function(f Value, args []Value, kw Value) !Value {
	return f.call_kw(args, kw)!
}

// next_value is the next value of an iterator, and none at its end.
fn next_value(it Value) !(Value, bool) {
	x := it.next() or {
		if err is value.StopIteration {
			return none_, false
		}
		return err
	}
	return x, true
}

// is_stop tells whether an error is Python's StopIteration.
fn is_stop(err IError) bool {
	if err is value.StopIteration {
		return true
	}
	if err is value.PyError {
		return err.name == 'StopIteration'
	}
	return false
}
