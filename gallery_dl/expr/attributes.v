module expr

import gallery_dl.value { Value, new_error, v }

// Attributes and methods.

const list_methods = ['append', 'clear', 'copy', 'count', 'extend', 'index', 'insert', 'pop', 'remove',
	'reverse', 'sort']
const tuple_methods = ['count', 'index']
const named_tuple_methods = ['count', 'index', '_asdict', '_replace']
const dict_methods = ['clear', 'copy', 'fromkeys', 'get', 'items', 'keys', 'pop', 'popitem',
	'setdefault', 'update', 'values']
const counter_methods = ['elements', 'most_common', 'subtract', 'total']
const set_methods = ['add', 'clear', 'copy', 'difference', 'difference_update', 'discard',
	'intersection', 'intersection_update', 'isdisjoint', 'issubset', 'issuperset', 'pop', 'remove',
	'symmetric_difference', 'symmetric_difference_update', 'union', 'update']
const frozenset_methods = ['copy', 'difference', 'intersection', 'isdisjoint', 'issubset', 'issuperset',
	'symmetric_difference', 'union']
const int_methods = ['as_integer_ratio', 'bit_count', 'bit_length', 'conjugate', 'from_bytes',
	'to_bytes']
const float_methods = ['as_integer_ratio', 'conjugate', 'fromhex', 'hex', 'is_integer']

// methods_of are the methods of a class.
fn methods_of(name string) []string {
	return match name {
		'str' {
			str_methods
		}
		'bytes' {
			bytes_methods
		}
		'int', 'bool' {
			int_methods
		}
		'float' {
			float_methods
		}
		'list' {
			list_methods
		}
		'tuple' {
			tuple_methods
		}
		'dict', 'collections.defaultdict' {
			dict_methods
		}
		'collections.OrderedDict' {
			mut all := dict_methods.clone()
			all << 'move_to_end'
			all
		}
		'Counter', 'collections.Counter' {
			mut all := dict_methods.clone()
			all << counter_methods
			all
		}
		'set' {
			set_methods
		}
		'frozenset' {
			frozenset_methods
		}
		'datetime.datetime' {
			datetime_methods
		}
		'datetime.date' {
			date_methods
		}
		'datetime.time' {
			time_methods
		}
		'datetime.timedelta' {
			['total_seconds']
		}
		else {
			[]string{}
		}
	}
}

// has_method tells whether call_method can call this method of an object.
fn has_method(x Value, name string) bool {
	if x.is_tuple() && x.field_names().len > 0 {
		return name in named_tuple_methods
	}
	return x.kind !in [.native, .custom_none, .object, .func, .iterator, .null]
		&& name in methods_of(x.full_type_name())
}

// getattr is x.name.
pub fn getattr(x Value, name string) !Value {
	if name == 'port' && x.type_name() in ['SplitResult', 'ParseResult'] {
		return url_port(x)!
	}
	if y := find_attr(x, name) {
		return y
	}
	if t := as_type_name(x) {
		return new_error('AttributeError', "type object '${t}' has no attribute '${name}'")
	}
	m := as_module(x)
	if m != '' {
		return new_error('AttributeError', "module '${m}' has no attribute '${name}'")
	}
	return attribute_error(x, name)
}

fn as_type_name(x Value) ?string {
	name := as_type(x)
	return if name == '' { none } else { name }
}

// find_attr is an attribute of an object, and none when it does not have it.
fn find_attr(x Value, name string) ?Value {
	match x.kind {
		.custom_none {
			return x
		}
		.native {
			n := x.as_native() or { return none }
			if y := n.attr(name) {
				return y
			}
		}
		.object {
			o := x.as_object() or { return none }
			return o.attr(name)
		}
		.boolean, .integer, .bigint {
			match name {
				'real', 'numerator' { return x.to_int() or { return none } }
				'imag' { return v(0) }
				'denominator' { return v(1) }
				else {}
			}
		}
		.float {
			match name {
				'real' { return x }
				'imag' { return v(0.0) }
				else {}
			}
		}
		.dict {
			if name == 'default_factory' && x.type_name() == 'defaultdict' {
				return x.factory()
			}
		}
		.tuple {
			names := x.field_names()
			if names.len > 0 {
				i := names.index(name)
				if i >= 0 {
					return x.idx(i) or { return none }
				}
				if name == '_fields' {
					return value.tuple(names.map(v(it)))
				}
				if x.type_name() in ['SplitResult', 'ParseResult'] {
					return url_attr(x, name)
				}
			}
		}
		.datetime {
			if y := date_attr(x.datetime(), name) {
				return y
			}
		}
		.timedelta {
			days, secs, micros := x.timedelta().parts()
			match name {
				'days' { return v(days) }
				'seconds' { return v(secs) }
				'microseconds' { return v(micros) }
				else {}
			}
		}
		.func {
			if name in ['__name__', '__qualname__'] {
				return v(x.func_name())
			}
		}
		else {}
	}

	if has_method(x, name) {
		return value.method(x, name, fn [x, name] (args []Value, kw Value) !Value {
			return call_method(x, name, args, kw)!
		})
	}
	return if name.starts_with('__') { dunder(x, name) } else { none }
}

const operator_methods = {
	'add':      '+'
	'sub':      '-'
	'mul':      '*'
	'truediv':  '/'
	'floordiv': '//'
	'mod':      '%'
	'pow':      '**'
	'lshift':   '<<'
	'rshift':   '>>'
	'and':      '&'
	'or':       '|'
	'xor':      '^'
}

const comparison_methods = {
	'eq': '=='
	'ne': '!='
	'lt': '<'
	'le': '<='
	'gt': '>'
	'ge': '>='
}

// dunder are the special methods that stand for an operator or a built-in function, such as the
// __contains__ in `any(map(tags.__contains__, ("a", "b")))`.
fn dunder(x Value, name string) ?Value {
	key := name.trim('_')
	if name != '__${key}__' {
		return none
	}
	if name == '__class__' {
		return type_of(x)
	}
	if name == '__doc__' {
		return none_
	}
	if op := operator_methods[key] {
		binary(op, x, x) or {
			if is_unsupported(err) && !(op == '+' && (x.kind == .datetime || as_date(x) != none))
				&& !(op == '*' && x.kind == .timedelta) {
				return none
			}
		}
		return function(name, ['/value'], fn [x, op] (a []Value) !Value {
			if op == '*' && x.kind in [.text, .bytes, .list, .tuple] {
				return repeat(x, index_of(a[0])!)!
			}
			if (x.is_int() && !a[0].is_int()) || (x.kind == .timedelta && a[0].kind in [
				.text,
				.bytes,
				.list,
				.tuple,
			]) {
				return not_implemented
			}
			return binary(op, x, a[0]) or {
				if is_unsupported(err) {
					return not_implemented
				}
				return err
			}
		})
	}
	if op := comparison_methods[key] {
		return function(name, ['/value'], fn [x, op] (a []Value) !Value {
			return if are_comparable(x, a[0], op) {
				v(compare(op, x, a[0])!)
			} else {
				not_implemented
			}
		})
	}
	if key == 'divmod' && (x.is_number() || x.kind == .timedelta) {
		return function(name, ['/value'], fn [x] (a []Value) !Value {
			return if x.is_int() && !a[0].is_int() { not_implemented } else { divmod(x, a[0])! }
		})
	}
	if key in ['contains', 'getitem', 'len', 'iter']
		&& x.kind in [.null, .boolean, .integer, .bigint, .float, .func, .datetime, .timedelta] {
		return none
	}
	return match key {
		'contains' {
			function(name, ['/key'], fn [x] (a []Value) !Value {
				return v(contains(x, a[0])!)
			})
		}
		'getitem' {
			function(name, ['/key'], fn [x] (a []Value) !Value {
				return getitem(x, a[0])!
			})
		}
		'str', 'repr', 'len', 'iter', 'hash', 'bool', 'int', 'float', 'abs' {
			func(name, fn [x, key] (args []Value, kw Value) !Value {
				bind(key, [], args, kw)!
				return call_builtin(key, [x], kw)!
			})
		}
		'format' {
			function(name, ['/format_spec'], fn [x] (a []Value) !Value {
				return v(format_value(x, a[0].s)!)
			})
		}
		else {
			none
		}
	}
}

// is_unsupported tells whether an operator failed because the types do not have it.
fn is_unsupported(err IError) bool {
	return err.msg().contains('unsupported operand type(s) for ')
}

// are_comparable tells whether the class of x knows how to compare it with y, by itself.
fn are_comparable(x Value, y Value, op string) bool {
	if x.is_int() {
		return y.is_int()
	}
	if x.is_float() {
		return y.is_number()
	}
	if set_like(x) != none {
		return set_like(y) != none
	}
	if x.kind != .native {
		return x.kind == y.kind && (op in ['==', '!='] || x.kind !in [.null, .dict, .func])
	}
	if op in ['==', '!='] {
		return x.type_name() == y.type_name()
	}
	_, ok := object_compare(x, y) or { return true }
	return ok
}

// function is a function whose arguments bind() puts in order.
fn function(name string, params []string, call fn (a []Value) !Value) Value {
	return func(name, fn [name, params, call] (args []Value, kw Value) !Value {
		return call(bind(name, params, args, kw)!)!
	})
}

// type_attr is an attribute of a class: a class method, or the function of a method.
fn type_attr(name string, attr string) ?Value {
	match attr {
		'__name__', '__qualname__' {
			return v(name.all_after_last('.'))
		}
		'__module__' {
			return v(if name.contains('.') { name.all_before_last('.') } else { 'builtins' })
		}
		'__class__' {
			return type_object('type')
		}
		else {}
	}

	if x := class_attr(name, attr) {
		return x
	}
	if attr !in methods_of(name) {
		if attr.starts_with('__') && attr.ends_with('__') && !is_exception_type(name) {
			return func(attr, fn [attr] (args []Value, kw Value) !Value {
				if args.len == 0 {
					return type_error("descriptor '${attr}' needs an argument")
				}
				return call_function(getattr(args[0], attr)!, args[1..], kw)!
			})
		}
		return none
	}
	return func(attr, fn [name, attr] (args []Value, kw Value) !Value {
		if args.len == 0 {
			return type_error('unbound method ${name}.${attr}() needs an argument')
		}
		if !is_subclass(as_type(type_of(args[0])), name) {
			return type_error("descriptor '${attr}' for '${name}' objects doesn't apply to a '${args[0].full_type_name()}' object")
		}
		return call_method(args[0], attr, args[1..], kw)!
	})
}

// class_attr are the attributes of a class that need no instance.
fn class_attr(name string, attr string) ?Value {
	match name {
		'str' {
			if attr == 'maketrans' {
				return func(attr, make_translation)
			}
		}
		'bytes' {
			if attr == 'fromhex' {
				return function('bytes.fromhex', ['/string'], fn (a []Value) !Value {
					return bytes_fromhex(a[0])!
				})
			}
		}
		'dict', 'collections.OrderedDict', 'collections.defaultdict' {
			if attr == 'fromkeys' {
				return func(attr, fn [name] (args []Value, kw Value) !Value {
					return dict_fromkeys(name, args, kw)!
				})
			}
		}
		'int' {
			if attr == 'from_bytes' {
				return func(attr, int_from_bytes)
			}
		}
		'float' {
			if attr == 'fromhex' {
				return function('float.fromhex', ['/string'], fn (a []Value) !Value {
					return float_fromhex(a[0])!
				})
			}
		}
		'itertools.chain' {
			if attr == 'from_iterable' {
				return function('chain.from_iterable', ['/iterable'], fn (a []Value) !Value {
					return chain(iterate(a[0])!)
				})
			}
		}
		else {
			if name.starts_with('datetime.') {
				return date_class_attr(name, attr)
			}
		}
	}

	return none
}

// call_method calls one of the methods that methods_of() has.
fn call_method(x Value, name string, args []Value, kw Value) !Value {
	return match x.kind {
		.text {
			Str{x.s, false}.call(name, args, kw)!
		}
		.bytes {
			Str{x.s, true}.call(name, args, kw)!
		}
		.boolean, .integer, .bigint {
			int_method(x, name, args, kw)!
		}
		.float {
			float_method(x.f64(), name, args, kw)!
		}
		.list {
			list_method(x, name, args, kw)!
		}
		.tuple {
			tuple_method(x, name, args, kw)!
		}
		.dict {
			dict_method(x, name, args, kw)!
		}
		.set {
			set_method(x, name, args, kw)!
		}
		.datetime {
			datetime_method(x.datetime(), name, args, kw)!
		}
		.timedelta {
			bind('timedelta.total_seconds', [], args, kw)!
			v(x.timedelta().total_seconds())
		}
		else {
			call_function(getattr(x, name)!, args, kw)!
		}
	}
}
