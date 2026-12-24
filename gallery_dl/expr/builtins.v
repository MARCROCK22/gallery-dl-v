module expr

import hash.fnv1a
import math
import math.big
import os
import gallery_dl.unicodedata
import gallery_dl.value { TimeDelta, Value, new_error, stop_iteration, v }

// Python's built-in functions and types.

// builtin_functions has one object for each function, so that `abs is abs`.
const builtin_functions = make_builtins(['abs', 'all', 'any', 'ascii', 'bin', 'callable', 'chr',
	'divmod', 'format', 'getattr', 'hasattr', 'hash', 'hex', 'id', 'isinstance', 'issubclass',
	'iter', 'len', 'max', 'min', 'next', 'oct', 'ord', 'pow', 'print', 'repr', 'round', 'sorted',
	'sum', '__import__'])

fn make_builtins(names []string) map[string]Value {
	mut out := map[string]Value{}
	for name in names {
		out[name] = func(name, fn [name] (args []Value, kw Value) !Value {
			return call_builtin(name, args, kw)!
		})
	}
	return out
}

// builtin is what a name means that is neither a local variable nor a global one.
fn builtin(name string) ?Value {
	if f := builtin_functions[name] {
		return f
	}
	if name in builtin_types || (is_exception_type(name) && !name.contains('.')) {
		return type_object(name)
	}
	return match name {
		'IOError', 'EnvironmentError' { type_object('OSError') }
		'Ellipsis' { ellipsis }
		'NotImplemented' { not_implemented }
		'__debug__' { v(true) }
		else { none }
	}
}

fn call_builtin(name string, args []Value, kw Value) !Value {
	match name {
		'abs' {
			return abs_of(bind(name, ['/x'], args, kw)![0])!
		}
		'all', 'any' {
			it := iterate(bind(name, ['/iterable'], args, kw)![0])!
			for {
				x, ok := next_value(it)!
				if !ok {
					break
				}
				if x.truthy() == (name == 'any') {
					return v(name == 'any')
				}
			}
			return v(name == 'all')
		}
		'ascii' {
			return v(ascii(bind(name, ['/obj'], args, kw)![0]))
		}
		'bin', 'oct', 'hex' {
			x := index_of(bind(name, ['/number'], args, kw)![0])!
			prefix, base := match name {
				'bin' { '0b', 2 }
				'oct' { '0o', 8 }
				else { '0x', 16 }
			}
			s := int_to_base(x, base)
			return v(if s.starts_with('-') { '-' + prefix + s[1..] } else { prefix + s })
		}
		'callable' {
			x := bind(name, ['/obj'], args, kw)![0]
			if x.kind == .native {
				return v(as_type(x) != '' || x.type_name() in ['type', 'partial', 'itemgetter',
					'attrgetter', 'methodcaller'])
			}
			return v(x.kind in [.func, .custom_none])
		}
		'chr' {
			n := c_int_arg(bind(name, ['/i'], args, kw)![0])!
			if n < 0 || n > 0x10ffff {
				return value_error('chr() arg not in range(0x110000)')
			}
			return v(code_point(u32(n)))
		}
		'divmod' {
			a := bind(name, ['/x', '/y'], args, kw)!
			return divmod(a[0], a[1])!
		}
		'format' {
			a := bind(name, ['/value', '/format_spec?'], args, kw)!
			if given(a[1]) && !a[1].is_str() {
				return type_error('format() argument 2 must be str, not ${a[1].full_type_name()}')
			}
			return v(format_value(a[0], if given(a[1]) { a[1].s } else { '' })!)
		}
		'getattr' {
			a := bind(name, ['/object', '/name', '/default?'], args, kw)!
			if !a[1].is_str() {
				return type_error('getattr(): attribute name must be string')
			}
			return getattr(a[0], a[1].s) or {
				if err is value.PyError {
					if err.name == 'AttributeError' && given(a[2]) {
						return a[2]
					}
				}
				return err
			}
		}
		'hasattr' {
			a := bind(name, ['/obj', '/name'], args, kw)!
			if !a[1].is_str() {
				return type_error('hasattr(): attribute name must be string')
			}
			return v(find_attr(a[0], a[1].s) != none)
		}
		'hash' {
			return v(hash(bind(name, ['/obj'], args, kw)![0])!)
		}
		'id' {
			x := bind(name, ['/obj'], args, kw)![0]
			return v(if x.ref != unsafe { nil } {
				i64(x.ref)
			} else {
				i64(fnv1a.sum64_string(x.type_name() + x.repr()) >> 16)
			})
		}
		'isinstance' {
			a := bind(name, ['/obj', '/class_or_tuple'], args, kw)!
			return v(is_instance(a[0], a[1], name)!)
		}
		'issubclass' {
			a := bind(name, ['/cls', '/class_or_tuple'], args, kw)!
			class := as_type(a[0])
			if class == '' {
				return type_error('issubclass() arg 1 must be a class')
			}
			for c in if a[1].is_tuple() { a[1].arr() } else { [a[1]] } {
				of := as_type(c)
				if of == '' {
					return type_error('issubclass() arg 2 must be a class, a tuple of classes, or a union')
				}
				if is_subclass(class, of) {
					return v(true)
				}
			}
			return v(false)
		}
		'iter' {
			a := bind(name, ['/object', '/sentinel?'], args, kw)!
			if !given(a[1]) {
				return iterate(a[0])!
			}
			f := a[0]
			sentinel := a[1]
			return value.iterator('callable_iterator', fn [f, sentinel] () !Value {
				x := call_function(f, [], none_) or { return propagate(err) }
				return if x == sentinel { stop_iteration() } else { x }
			})
		}
		'len' {
			x := bind(name, ['/obj'], args, kw)![0]
			match x.kind {
				.native {
					n := x.as_native() or { return none_ }
					return v(n.len()!)
				}
				.text, .bytes, .list, .tuple, .dict, .set, .custom_none {
					return v(x.len())
				}
				else {
					return type_error("object of type '${x.full_type_name()}' has no len()")
				}
			}
		}
		'max', 'min' {
			return extreme(name, args, kw)!
		}
		'next' {
			a := bind(name, ['/iterator', '/default?'], args, kw)!
			x, ok := next_value(a[0])!
			if ok {
				return x
			}
			return if given(a[1]) { a[1] } else { new_error('StopIteration', '') }
		}
		'ord' {
			x := bind(name, ['/c'], args, kw)![0]
			if x.kind !in [.text, .bytes] {
				return type_error('ord() expected string of length 1, but ${x.full_type_name()} found')
			}
			if x.len() != 1 {
				return type_error('ord() expected a character, but string of length ${x.len()} found')
			}
			return v(if x.kind == .bytes {
				int(x.s[0])
			} else {
				int(unicodedata.code_points(x.s)[0])
			})
		}
		'pow' {
			a := bind(name, ['base', 'exp', 'mod?'], args, kw)!
			if !given(a[2]) || a[2].is_none() {
				return binary('**', a[0], a[1])!
			}
			return pow_mod(a[0], a[1], a[2])!
		}
		'print' {
			return print_values(args, kw)!
		}
		'repr' {
			return v(bind(name, ['/obj'], args, kw)![0].repr())
		}
		'round' {
			a := bind(name, ['number', 'ndigits?'], args, kw)!
			return round(a[0], if given(a[1]) { a[1] } else { none_ })!
		}
		'sorted' {
			if args.len != 1 {
				return type_error('sorted expected 1 argument, got ${args.len}')
			}
			a := bind(name, ['/iterable', '*key?', '*reverse?'], args, kw)!
			return value.list(sort_values(a[0].iter()!, a[1], given(a[2]) && a[2].truthy())!)
		}
		'sum' {
			a := bind(name, ['/iterable', 'start?'], args, kw)!
			start := if given(a[1]) { a[1] } else { v(0) }
			iterate(a[0])!
			match start.kind {
				.text {
					return type_error("sum() can't sum strings [use ''.join(seq) instead]")
				}
				.bytes {
					return type_error("sum() can't sum bytes [use b''.join(seq) instead]")
				}
				else {}
			}

			return sum_of(a[0].iter()!, start)!
		}
		'__import__' {
			a := bind(name, ['name', 'globals?', 'locals?', 'fromlist?', 'level?'], args, kw)!
			return python_module(a[0].str()) or {
				return new_error('ModuleNotFoundError', "No module named '${a[0].str()}'")
			}
		}
		'str' {
			return v(args[0].str())
		}
		else {
			return construct(name, args, kw)!
		}
	}
}

// propagate makes the StopIteration of a function that an iterator calls the end of the iterator.
fn propagate(err IError) IError {
	return if is_stop(err) { stop_iteration() } else { err }
}

fn abs_of(x Value) !Value {
	match x.kind {
		.boolean, .integer, .bigint {
			return if compare('<', x, v(0))! { neg_int(x) } else { x.to_int()! }
		}
		.float {
			return v(math.abs(x.f64()))
		}
		.timedelta {
			return v(TimeDelta{if x.num < 0 { -x.num } else { x.num }})
		}
		.custom_none {
			return x
		}
		else {
			if c := as_complex(x) {
				return v(math.hypot(c.re, c.im))
			}
			return type_error("bad operand type for abs(): '${x.full_type_name()}'")
		}
	}
}

fn divmod(a Value, b Value) !Value {
	if !(a.is_number() && b.is_number()) && a.kind != .timedelta {
		return type_error("unsupported operand type(s) for divmod(): '${a.full_type_name()}' and '${b.full_type_name()}'")
	}
	if (a.is_float() || b.is_float()) && b.is_number() && float_of(b)! == 0 {
		return zero_division('float divmod()')
	}
	return value.tuple([binary('//', a, b)!, binary('%', a, b)!])
}

fn sum_of(items []Value, start Value) !Value {
	mut total := start
	for e in items {
		total = binary('+', total, e)!
	}
	return total
}

// hash is Python's hash(). That of a str is another one in every process there.
fn hash(x Value) !i64 {
	if x.kind == .custom_none {
		return 0
	}
	key := x.hash_key()!
	if x.is_number() && !math.is_nan(x.f64()) {
		n := if x.is_float() {
			f := x.f64()
			if math.is_inf(f, 0) {
				return if f > 0 { i64(314159) } else { i64(-314159) }
			}
			mant, exp := parts_of(f)
			if exp < 0 {
				// mant / 2**-exp in the field of the integers modulo 2**61 - 1
				shift := u64((61 - (-exp) % 61) % 61)
				h := i64((big.integer_from_u64(mant).left_shift(u32(shift)) % hash_modulus).str().i64())
				return if f < 0 { -h } else { h }
			}
			x.to_int()!
		} else {
			x
		}
		h := (n.big().abs() % hash_modulus).str().i64()
		negative := compare('<', n, v(0))!
		return if !negative {
			h
		} else if h == 1 {
			i64(-2)
		} else {
			-h
		}
	}
	return i64(fnv1a.sum64_string(key))
}

const hash_modulus = big.integer_from_i64(0x1fffffffffffffff)

fn extreme(name string, args []Value, kw Value) !Value {
	for k, _ in kw.items() {
		if k !in ['key', 'default'] {
			return type_error("'${k}' is an invalid keyword argument for ${name}()")
		}
	}
	if args.len == 0 {
		return type_error('${name} expected at least 1 argument, got 0')
	}
	has_default := kw.has('default')
	if args.len > 1 && has_default {
		return type_error('Cannot specify a default for ${name}() with multiple positional arguments')
	}
	items := if args.len == 1 { args[0].iter()! } else { args }
	if items.len == 0 {
		if has_default {
			return kw.get('default')
		}
		return value_error('${name}() arg is an empty sequence')
	}
	key := kw.get('key')
	key_of := fn [key] (e Value) !Value {
		return if key.is_none() { e } else { call_function(key, [e], none_)! }
	}
	op := if name == 'max' { '>' } else { '<' }
	mut best := items[0]
	mut best_key := key_of(best)!
	for e in items[1..] {
		k := key_of(e)!
		if compare(op, k, best_key)! {
			best = e
			best_key = k
		}
	}
	return best
}

fn pow_mod(a Value, b Value, mod Value) !Value {
	for x in [a, b, mod] {
		if !x.is_int() {
			if x.is_number() {
				return type_error('pow() 3rd argument not allowed unless all arguments are integers')
			}
			return type_error("unsupported operand type(s) for ** or pow(): '${a.full_type_name()}', '${b.full_type_name()}', '${mod.full_type_name()}'")
		}
	}
	mut m := mod.big()
	if m == big.zero_int {
		return value_error('pow() 3rd argument cannot be 0')
	}
	negative := m < big.zero_int
	m = m.abs()
	mut base := a.big()
	mut exp := b.big()
	if exp < big.zero_int {
		base = floor_mod_big(base, m).mod_inverse(m) or {
			return value_error('base is not invertible for the given modulus')
		}
		exp = exp.neg()
	}
	mut r := floor_mod_big(floor_mod_big(base, m).big_mod_pow(exp, m) or {
		return value_error(err.msg())
	}, m)
	if negative && r != big.zero_int {
		r -= m
	}
	return value.from_big(r)
}

fn floor_mod_big(a big.Integer, m big.Integer) big.Integer {
	r := a % m
	return if r < big.zero_int { r + m } else { r }
}

fn round(x Value, places Value) !Value {
	match x.kind {
		.boolean, .integer, .bigint {
			if places.is_none() {
				return x.to_int()!
			}
			n := index_of(places)!
			if compare('>=', n, v(0))! {
				return x.to_int()!
			}
			if n.kind == .bigint || n.num < -10_000 {
				return v(0)
			}
			unit := pow_ints(v(10), neg_int(n))!
			q, r := divmod_ints(x, unit)!
			twice := mul_ints(r, v(2))
			up := compare('>', twice, unit)!
				|| (twice == unit && binary('%', q, v(2))!.truthy())
			return mul_ints(if up { add_ints(q, v(1)) } else { q }, unit)
		}
		.float {
			f := x.f64()
			if places.is_none() {
				return v(round_half_even(f)).to_int()!
			}
			n := index_of(places)!
			if n.kind == .bigint {
				return if n.s[0] == `-` { v(0.0 * f) } else { x }
			}
			return v(round_float(f, n.num)!)
		}
		else {
			return type_error("type ${x.full_type_name()} doesn't define __round__ method")
		}
	}
}

fn print_values(args []Value, kw Value) !Value {
	a := bind('print', ['*sep?', '*end?', '*file?', '*flush?'], [], kw)!
	sep := if given(a[0]) && !a[0].is_none() { a[0].str() } else { ' ' }
	end := if given(a[1]) && !a[1].is_none() { a[1].str() } else { '\n' }
	text := args.map(it.str()).join(sep) + end
	if given(a[2]) && !a[2].is_none() {
		call_function(getattr(a[2], 'write')!, [v(text)], none_)!
	} else {
		print(text)
	}
	if given(a[3]) && a[3].truthy() {
		flush_stdout()
	}
	return none_
}

// --------------------------------------------------------------------
// types

// construct calls a class.
fn construct(name string, args []Value, kw Value) !Value {
	match name {
		'bool' {
			a := bind(name, ['/x?'], args, kw)!
			return v(given(a[0]) && a[0].truthy())
		}
		'int' {
			a := bind(name, ['/x?', 'base?'], args, kw)!
			if !given(a[0]) {
				if given(a[1]) {
					return type_error('int() missing string argument')
				}
				return v(0)
			}
			if !given(a[1]) {
				return a[0].to_int()!
			}
			base := clamped(a[1])!
			if base != 0 && (base < 2 || base > 36) {
				return value_error('int() base must be >= 2 and <= 36, or 0')
			}
			if a[0].kind !in [.text, .bytes] {
				return type_error("int() can't convert non-string with explicit base")
			}
			return value.parse_int(a[0].s, int(base)) or {
				return value_error('invalid literal for int() with base ${base}: ${a[0].repr()}')
			}
		}
		'float' {
			a := bind(name, ['/x?'], args, kw)!
			return if given(a[0]) { v(a[0].to_f64()!) } else { v(0.0) }
		}
		'complex' {
			a := bind(name, ['real?', 'imag?'], args, kw)!
			if a[0].is_str() {
				if given(a[1]) {
					return type_error("complex() can't take second arg if first is a string")
				}
				c := parse_complex(a[0].s) or {
					return value_error('complex() arg is a malformed string')
				}
				return complex_value(c.re, c.im)
			}
			if a[1].is_str() {
				return type_error("complex() second arg can't be a string")
			}
			mut re := Complex{}
			mut im := Complex{}
			if given(a[0]) {
				re = to_complex(a[0]) or {
					return type_error("complex() first argument must be a string or a number, not '${a[0].full_type_name()}'")
				}
			}
			if given(a[1]) {
				im = to_complex(a[1]) or {
					return type_error("complex() second argument must be a number, not '${a[1].full_type_name()}'")
				}
			}
			// the imaginary part keeps its -0.0 when there is nothing to add to it
			return complex_value(re.re - im.im, if re.im == 0 { im.re } else { re.im + im.re })
		}
		'str' {
			a := bind(name, ['object?', 'encoding?', 'errors?'], args, kw)!
			if !given(a[0]) {
				return v('')
			}
			if !given(a[1]) && !given(a[2]) {
				return v(a[0].str())
			}
			encoding := codec_arg(name, [a[1], a[2]], 0, 'utf-8')!
			errors := codec_arg(name, [a[1], a[2]], 1, 'strict')!
			if a[0].kind == .text {
				return type_error('decoding str is not supported')
			}
			if a[0].kind != .bytes {
				return type_error('decoding to str: need a bytes-like object, ${a[0].full_type_name()} found')
			}
			if a[0].s == '' {
				return v('')
			}
			return v(decode(a[0].s, encoding, errors)!)
		}
		'bytes' {
			return make_bytes(args, kw)!
		}
		'list' {
			a := bind(name, ['/iterable?'], args, kw)!
			return value.list(if given(a[0]) { a[0].iter()!.clone() } else { []Value{} })
		}
		'tuple' {
			a := bind(name, ['/iterable?'], args, kw)!
			if given(a[0]) && a[0].is_tuple() && a[0].field_names().len == 0 {
				return a[0]
			}
			return value.tuple(if given(a[0]) { a[0].iter()!.clone() } else { []Value{} })
		}
		'set', 'frozenset' {
			a := bind(name, ['/iterable?'], args, kw)!
			items := if given(a[0]) { a[0].iter()! } else { []Value{} }
			return if name == 'set' {
				value.new_set(items)!
			} else {
				value.new_frozenset(items)!
			}
		}
		'dict', 'collections.OrderedDict' {
			a := bind(name.all_after('.'), ['/iterable?'], args, value.new_dict())!
			d := if name == 'dict' {
				value.new_dict()
			} else {
				value.named_dict('OrderedDict', none_)
			}
			if given(a[0]) {
				fill_dict(d, a[0])!
			}
			d.update(kw)
			return d
		}
		'collections.defaultdict' {
			factory := if args.len > 0 { args[0] } else { none_ }
			if !factory.is_none() && !call_builtin('callable', [factory], none_)!.truthy() {
				return type_error('first argument must be callable or None')
			}
			d := value.named_dict('defaultdict', factory)
			if args.len > 1 {
				fill_dict(d, args[1])!
			}
			d.update(kw)
			return d
		}
		'collections.Counter' {
			a := bind('Counter', ['/iterable?'], args, value.new_dict())!
			d := value.named_dict('Counter', none_)
			count_into(d, a[0], kw, 1)!
			return d
		}
		'object' {
			bind(name, [], args, kw)!
			return native(&value.Plain{})
		}
		'type' {
			if args.len == 3 {
				return type_error('type() with 3 arguments is not supported')
			}
			if args.len != 1 {
				return type_error('type() takes 1 or 3 arguments')
			}
			return type_of(args[0])
		}
		'range' {
			a := bind(name, ['/start', '/stop?', '/step?'], args, kw)!
			if !given(a[1]) {
				return new_range(0, int_arg(a[0])!, 1)
			}
			start := int_arg(a[0])!
			stop := int_arg(a[1])!
			step := if given(a[2]) { int_arg(a[2])! } else { i64(1) }
			if step == 0 {
				return value_error('range() arg 3 must not be zero')
			}
			return new_range(start, stop, step)
		}
		'slice' {
			a := bind(name, ['/start', '/stop?', '/step?'], args, kw)!
			if !given(a[1]) {
				return new_slice(none_, a[0], none_)
			}
			return new_slice(a[0], a[1], if given(a[2]) { a[2] } else { none_ })
		}
		'enumerate' {
			a := bind(name, ['iterable', 'start?'], args, kw)!
			it := iterate(a[0])!
			mut state := &Box{
				x: if given(a[1]) { index_of(a[1])! } else { v(0) }
			}
			return value.iterator(name, fn [it, mut state] () !Value {
				x := it.next()!
				n := state.x
				state.x = add_ints(n, v(1))
				return value.tuple([n, x])
			})
		}
		'map' {
			if kw.len() > 0 {
				return type_error('map() takes no keyword arguments')
			}
			if args.len < 2 {
				return type_error('map() must have at least two arguments.')
			}
			mut its := []Value{}
			for x in args[1..] {
				its << iterate(x)!
			}
			f := args[0]
			return value.iterator(name, fn [f, its] () !Value {
				mut a := []Value{cap: its.len}
				for it in its {
					a << it.next()!
				}
				return call_function(f, a, none_) or { return propagate(err) }
			})
		}
		'filter' {
			a := bind(name, ['/function', '/iterable'], args, kw)!
			return filter_values(name, a[0], iterate(a[1])!, true)
		}
		'zip' {
			return zip(args, kw)!
		}
		'reversed' {
			x := bind(name, ['/sequence'], args, kw)![0]
			if r := as_range(x) {
				n := r.size()
				return new_range(r.start + (n - 1) * r.step, r.start - r.step, -r.step).as_native() or {
					return none_
				}.iter()!
			}
			if x.kind !in [.list, .tuple, .text, .bytes, .dict]
				&& !(x.kind == .native && x.type_name().starts_with('dict_')) {
				return type_error("'${x.full_type_name()}' object is not reversible")
			}
			return iter_list(match x.kind {
				.list { 'list_reverseiterator' }
				.dict { 'dict_reversekeyiterator' }
				else { name }
			}, x.iter()!.reverse())
		}
		else {}
	}

	if is_exception_type(name) {
		if kw.len() > 0 {
			return type_error('${name}() takes no keyword arguments')
		}
		return native(&Exception{
			name: name
			args: args
		})
	}
	return construct_std(name, args, kw)!
}

// filter_values has the values for which a function is true, or false.
fn filter_values(name string, f Value, it Value, wanted bool) Value {
	return value.iterator(name, fn [f, it, wanted] () !Value {
		for {
			x := it.next()!
			y := if f.is_none() {
				x
			} else {
				call_function(f, [x], none_) or { return propagate(err) }
			}
			if y.truthy() == wanted {
				return x
			}
		}
		return stop_iteration()
	})
}

fn zip(args []Value, kw Value) !Value {
	strict := bind('zip', ['*strict?'], [], kw)![0]
	is_strict := given(strict) && strict.truthy()
	mut its := []Value{}
	for x in args {
		its << iterate(x)!
	}
	mut done := &Counter{}
	return value.iterator('zip', fn [its, is_strict, mut done] () !Value {
		if its.len == 0 || done.n > 0 {
			return stop_iteration()
		}
		mut row := []Value{cap: its.len}
		for i, it in its {
			x, ok := next_value(it)!
			if ok {
				row << x
				continue
			}
			done.n = 1
			if !is_strict {
				return stop_iteration()
			}
			if i > 0 {
				return value_error('zip() argument ${i + 1} is shorter than argument${zip_arguments(i)}')
			}
			for j in 1 .. its.len {
				_, more := next_value(its[j])!
				if more {
					return value_error('zip() argument ${j + 1} is longer than argument${zip_arguments(j)}')
				}
			}
			return stop_iteration()
		}
		return value.tuple(row)
	})
}

fn zip_arguments(n int) string {
	return if n == 1 { ' 1' } else { 's 1-${n}' }
}

fn make_bytes(args []Value, kw Value) !Value {
	a := bind('bytes', ['source?', 'encoding?', 'errors?'], args, kw)!
	x := a[0]
	if given(a[1]) || given(a[2]) {
		encoding := codec_arg('bytes', [a[1], a[2]], 0, 'utf-8')!
		errors := codec_arg('bytes', [a[1], a[2]], 1, 'strict')!
		if x.kind != .text {
			return type_error('encoding without a string argument')
		}
		return value.bytes(encode(x.s, encoding, errors)!)
	}
	if !given(x) {
		return value.bytes([])
	}
	match x.kind {
		.text {
			return type_error('string argument without an encoding')
		}
		.bytes {
			return x
		}
		.boolean, .integer, .bigint {
			if x.kind == .bigint {
				return overflow("cannot fit 'int' into an index-sized integer")
			}
			n := x.num
			if n < 0 {
				return value_error('negative count')
			}
			if n > 1_000_000_000 {
				return new_error('MemoryError', '')
			}
			return value.bytes([]u8{len: int(n)})
		}
		else {}
	}

	items := x.iter() or {
		return type_error("cannot convert '${x.full_type_name()}' object to bytes")
	}
	mut out := []u8{cap: items.len}
	for e in items {
		n := index_of(e)!
		if n.kind == .bigint || n.num < 0 || n.num > 255 {
			return value_error('bytes must be in range(0, 256)')
		}
		out << u8(n.num)
	}
	return value.bytes(out)
}

// --------------------------------------------------------------------
// the methods of numbers

fn big_bits(x Value) int {
	return x.big().abs().bit_len()
}

fn int_method(x Value, name string, args []Value, kw Value) !Value {
	full := 'int.${name}'
	match name {
		'bit_length' {
			bind(full, [], args, kw)!
			return v(big_bits(x))
		}
		'bit_count' {
			bind(full, [], args, kw)!
			return v(int_to_base(x, 2).count('1'))
		}
		'conjugate' {
			bind(full, [], args, kw)!
			return x.to_int()!
		}
		'as_integer_ratio' {
			bind(full, [], args, kw)!
			return value.tuple([x.to_int()!, v(1)])
		}
		'to_bytes' {
			a := bind(full, ['length', 'byteorder', '*signed?'], args, kw)!
			length := int(int_arg(a[0])!)
			is_big := is_big_endian('to_bytes', a[1])!
			if length < 0 {
				return value_error('length argument must be non-negative')
			}
			is_signed := given(a[2]) && a[2].truthy()
			mut n := x.big()
			if n < big.zero_int {
				if !is_signed {
					return overflow("can't convert negative int to unsigned")
				}
				if (n + big.one_int).abs().bit_len() > 8 * length - 1 {
					return overflow('int too big to convert')
				}
				n += big.one_int.left_shift(u32(8 * length))
			} else if n.bit_len() > 8 * length - int(is_signed && length > 0) {
				return overflow('int too big to convert')
			}
			digits, _ := n.bytes()
			mut out := []u8{len: length}
			for i in 0 .. digits.len {
				if i < length {
					out[length - 1 - i] = digits[digits.len - 1 - i]
				}
			}
			return value.bytes(if is_big { out } else { out.reverse() })
		}
		else {
			return int_from_bytes(args, kw)!
		}
	}
}

fn is_big_endian(fname string, order Value) !bool {
	if !order.is_str() {
		return type_error("${fname}() argument 'byteorder' must be str, not ${order.full_type_name()}")
	}
	return match order.s {
		'big' { true }
		'little' { false }
		else { value_error("byteorder must be either 'little' or 'big'") }
	}
}

fn int_from_bytes(args []Value, kw Value) !Value {
	a := bind('int.from_bytes', ['bytes', 'byteorder', '*signed?'], args, kw)!
	mut b := make_bytes([a[0]], value.new_dict())!.s.bytes()
	if !is_big_endian('from_bytes', a[1])! {
		b = b.reverse()
	}
	mut n := big.integer_from_bytes(b)
	if given(a[2]) && a[2].truthy() && b.len > 0 && b[0] >= 0x80 {
		n -= big.one_int.left_shift(u32(8 * b.len))
	}
	return value.from_big(n)
}

fn float_method(f f64, name string, args []Value, kw Value) !Value {
	full := 'float.${name}'
	if name == 'fromhex' {
		return float_fromhex(bind(full, ['/string'], args, kw)![0])!
	}
	bind(full, [], args, kw)!
	match name {
		'is_integer' {
			return v(!math.is_nan(f) && !math.is_inf(f, 0) && math.trunc(f) == f)
		}
		'conjugate' {
			return v(f)
		}
		'hex' {
			return v(float_hex(f))
		}
		else {
			if math.is_nan(f) {
				return value_error('cannot convert NaN to integer ratio')
			}
			if math.is_inf(f, 0) {
				return overflow('cannot convert Infinity to integer ratio')
			}
			mant, exp := parts_of(f)
			mut num := big.integer_from_u64(mant)
			mut den := big.one_int
			if exp >= 0 {
				num = num.left_shift(u32(exp))
			} else {
				den = den.left_shift(u32(-exp))
				common := num.gcd(den)
				num /= common
				den /= common
			}
			return value.tuple([value.from_big(if f < 0 { num.neg() } else { num }),
				value.from_big(den)])
		}
	}
}

fn float_hex(f f64) string {
	if math.is_nan(f) || math.is_inf(f, 0) {
		return value.float_repr(f)
	}
	bits := math.f64_bits(f)
	sign := if bits >> 63 != 0 { '-' } else { '' }
	exp := int((bits >> 52) & 0x7ff)
	mant := bits & 0xfffffffffffff
	if exp == 0 && mant == 0 {
		return sign + '0x0.0p+0'
	}
	e := if exp == 0 { -1022 } else { exp - 1023 }
	return '${sign}0x${int(exp != 0)}.${mant:013x}p${e:+d}'
}

fn float_fromhex(x Value) !Value {
	invalid := value_error('invalid hexadecimal floating-point string')
	mut s := Str{x.s, false}.strip(none_, true, true)!.to_lower()
	negative := s.starts_with('-')
	s = s.trim_left('+-')
	if s in ['inf', 'infinity', 'nan'] {
		return v((if negative { '-' } else { '' } + s).f64())
	}
	s = s.trim_string_left('0x')
	exp := if i := s.index('p') { s[i + 1..].int() } else { 0 }
	digits := s.all_before('p')
	whole := digits.all_before('.')
	fraction := if digits.contains('.') { digits.all_after('.') } else { '' }
	all := whole + fraction
	if all == '' || !all.bytes().all(it.is_hex_digit()) {
		return invalid
	}
	n := big.integer_from_radix(all, 16) or { return invalid }
	f := scale(n, exp - 4 * fraction.len)
	if math.is_inf(f, 0) {
		return overflow('hexadecimal value too large to represent as a float')
	}
	return v(if negative { -f } else { f })
}

fn flush_stdout() {
	mut out := os.stdout()
	out.flush()
}

// is_iterable tells whether iter(x) works.
fn is_iterable(x Value) bool {
	iterate(x) or { return false }
	return true
}
