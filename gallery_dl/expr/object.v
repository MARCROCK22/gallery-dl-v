module expr

import gallery_dl.value { Value, new_error, stop_iteration, v }

// Objects of Python's that `value` has no kind for.

const none_ = value.none_
const custom_none = value.custom_none

fn type_error(msg string) IError {
	return new_error('TypeError', msg)
}

fn value_error(msg string) IError {
	return new_error('ValueError', msg)
}

fn attribute_error(x Value, name string) IError {
	return new_error('AttributeError', "'${x.full_type_name()}' object has no attribute '${name}'")
}

// native is value.native for a type that is a struct with a Plain in it.
fn native(n value.Native) Value {
	return value.native(n)
}

// V bug: https://github.com/vlang/v/issues/35888 (value.Value instead of Value)
type Builtin = fn (args []value.Value, kw value.Value) !value.Value

fn func(name string, call Builtin) Value {
	return value.builtin(name, call)
}

// --------------------------------------------------------------------
// arguments

// missing is an argument that the call does not have.
const missing = Value{
	s: 'missing'
}

fn given(x Value) bool {
	return x.kind != .null || x.s == ''
}

fn plural(n int) string {
	return if n == 1 { '' } else { 's' }
}

// bind puts the arguments of a call in the order of the parameters. In front of the name of a
// parameter, `/` means that it has no keyword and `*` that it needs its keyword; `?` after it, that
// it is optional.
fn bind(fname string, params []string, args []Value, kw Value) ![]Value {
	mut out := []Value{len: params.len, init: missing}
	mut positional := 0
	mut required := 0
	mut only_positional := true
	for p in params {
		if p[0] != `*` {
			positional++
			if !p.ends_with('?') {
				required++
			}
			if p[0] != `/` {
				only_positional = false
			}
		}
	}
	short := fname.all_after_last('.')
	// the functions of datetime do not tell their name
	call := if fname == 'function' { fname } else { short + '()' }
	if args.len > positional {
		if params.len == 0 {
			return type_error('${fname}() takes no arguments (${args.len} given)')
		}
		if only_positional && positional == 1 && required == 1 {
			return type_error('${fname}() takes exactly one argument (${args.len} given)')
		}
		if only_positional {
			most := if required == positional { '' } else { 'at most ' }
			return type_error('${short} expected ${most}${positional} argument${plural(positional)}, got ${args.len}')
		}
		most := if required == positional { 'exactly' } else { 'at most' }
		if args.len + kw.len() <= params.len {
			return type_error('${call} takes ${most} ${positional} positional argument${plural(positional)} (${args.len} given)')
		}
		return type_error('${call} takes ${most} ${params.len} argument${plural(params.len)} (${args.len + kw.len()} given)')
	}
	for i, a in args {
		out[i] = a
	}
	if kw.len() > 0 {
		if params.len == 0 || (only_positional && positional == params.len) {
			return type_error('${fname}() takes no keyword arguments')
		}
		for name, a in kw.items() {
			mut found := false
			for i, p in params {
				if p[0] != `/` && p.trim('*?') == name {
					if given(out[i]) {
						return type_error("argument for ${call} given by name ('${name}') and position (${i + 1})")
					}
					out[i] = a
					found = true
				}
			}
			if !found {
				return type_error("'${name}' is an invalid keyword argument for ${if fname == 'function' {
					'this function'
				} else {
					call
				}}")
			}
		}
	}
	for i, p in params {
		if !p.ends_with('?') && !given(out[i]) {
			if only_positional {
				if positional == 1 {
					return type_error('${fname}() takes exactly one argument (${args.len} given)')
				}
				least := if required == positional { '' } else { 'at least ' }
				return type_error('${short} expected ${least}${required} argument${plural(required)}, got ${args.len}')
			}
			if p[0] == `*` {
				return type_error("${short}() missing 1 required keyword-only argument: '${p.trim('*')}'")
			}
			return type_error("${call} missing required argument '${p}' (pos ${i + 1})")
		}
	}
	return out
}

// index_of is the integer that an object can be used as (its __index__).
fn index_of(x Value) !Value {
	return match x.kind {
		.integer, .bigint { x }
		.boolean { v(x.num) }
		.custom_none { v(0) }
		else { type_error("'${x.full_type_name()}' object cannot be interpreted as an integer") }
	}
}

// int_arg is an argument that CPython reads as a Py_ssize_t.
fn int_arg(x Value) !i64 {
	i := index_of(x)!
	if i.kind == .bigint {
		return overflow('Python int too large to convert to C ssize_t')
	}
	return i.num
}

// clamped is an integer as an i64, the nearest one when it is not in its range.
fn clamped(x Value) !i64 {
	i := index_of(x)!
	return if i.kind != .bigint {
		i.num
	} else if i.s[0] == `-` {
		min_i64
	} else {
		max_i64
	}
}

// c_int_arg is an argument that CPython reads as an int.
fn c_int_arg(x Value) !int {
	i := index_of(x)!
	if i.kind == .bigint || i.num < min_i32 || i.num > max_i32 {
		return overflow('Python int too large to convert to C int')
	}
	return int(i.num)
}

// --------------------------------------------------------------------
// types

// Type is a class: `str`, `datetime.datetime`, `KeyError`.
struct Type {
	value.Plain
	name string // with its module
}

fn type_object(name string) Value {
	return native(&Type{
		Plain: value.Plain{
			type_: 'type'
		}
		name:  name
	})
}

fn (t Type) repr() string {
	return "<class '${t.name}'>"
}

fn (t Type) same(o Value) bool {
	return t.equals(o)
}

fn (t Type) equals(o Value) bool {
	return as_type(o) == t.name
}

fn (t Type) hash_key() ?string {
	return t.name
}

fn (t Type) attr(name string) ?Value {
	return type_attr(t.name, name)
}

fn (t Type) call(args []Value, kwargs Value) !Value {
	return construct(t.name, args, kwargs)!
}

fn (t Type) item(_ Value) !Value {
	// list[int] and the like
	if t.name in ['list', 'dict', 'tuple', 'set', 'frozenset', 'type'] {
		return type_object(t.name)
	}
	return type_error("'type' object is not subscriptable")
}

// as_type is the name of the class that x is, or ''.
fn as_type(x Value) string {
	if n := x.as_native() {
		if n is Type {
			return n.name
		}
	}
	return ''
}

fn type_of(x Value) Value {
	return type_object(x.full_type_name())
}

const exception_bases = {
	'Exception':                    'BaseException'
	'KeyboardInterrupt':            'BaseException'
	'SystemExit':                   'BaseException'
	'GeneratorExit':                'BaseException'
	'StopIteration':                'Exception'
	'ArithmeticError':              'Exception'
	'FloatingPointError':           'ArithmeticError'
	'OverflowError':                'ArithmeticError'
	'ZeroDivisionError':            'ArithmeticError'
	'AssertionError':               'Exception'
	'AttributeError':               'Exception'
	'BufferError':                  'Exception'
	'EOFError':                     'Exception'
	'ImportError':                  'Exception'
	'ModuleNotFoundError':          'ImportError'
	'LookupError':                  'Exception'
	'IndexError':                   'LookupError'
	'KeyError':                     'LookupError'
	'MemoryError':                  'Exception'
	'NameError':                    'Exception'
	'UnboundLocalError':            'NameError'
	'OSError':                      'Exception'
	'BlockingIOError':              'OSError'
	'ChildProcessError':            'OSError'
	'ConnectionError':              'OSError'
	'BrokenPipeError':              'ConnectionError'
	'ConnectionAbortedError':       'ConnectionError'
	'ConnectionRefusedError':       'ConnectionError'
	'ConnectionResetError':         'ConnectionError'
	'FileExistsError':              'OSError'
	'FileNotFoundError':            'OSError'
	'InterruptedError':             'OSError'
	'IsADirectoryError':            'OSError'
	'NotADirectoryError':           'OSError'
	'PermissionError':              'OSError'
	'ProcessLookupError':           'OSError'
	'TimeoutError':                 'OSError'
	'ReferenceError':               'Exception'
	'RuntimeError':                 'Exception'
	'NotImplementedError':          'RuntimeError'
	'RecursionError':               'RuntimeError'
	'SyntaxError':                  'Exception'
	'IndentationError':             'SyntaxError'
	'SystemError':                  'Exception'
	'TypeError':                    'Exception'
	'ValueError':                   'Exception'
	'UnicodeError':                 'ValueError'
	'UnicodeDecodeError':           'UnicodeError'
	'UnicodeEncodeError':           'UnicodeError'
	'json.decoder.JSONDecodeError': 'ValueError'
	'binascii.Error':               'ValueError'
	're.error':                     'Exception'
	'Warning':                      'Exception'
	'DeprecationWarning':           'Warning'
	'UserWarning':                  'Warning'
	'RuntimeWarning':               'Warning'
}

const builtin_types = ['bool', 'bytes', 'dict', 'enumerate', 'filter', 'float', 'frozenset', 'int',
	'list', 'map', 'object', 'range', 'reversed', 'set', 'slice', 'str', 'tuple', 'type', 'zip',
	'complex']

// base_of is the class that a class derives from; '' for object.
fn base_of(name string) string {
	return match name {
		'object' { '' }
		'bool' { 'int' }
		'datetime.datetime' { 'datetime.date' }
		'collections.OrderedDict', 'collections.defaultdict', 'collections.Counter', 'Counter' {
			'dict'
		}
		'BaseException' { 'object' }
		'urllib.parse.SplitResult', 'urllib.parse.ParseResult', 'SplitResult', 'ParseResult',
		'time.struct_time' {
			'tuple'
		}
		else { exception_bases[name] or { 'object' } }
	}
}

// is_subclass tells whether a class, given by its name, is another one or derives from it.
pub fn is_subclass(name string, of string) bool {
	mut n := name
	for n != '' {
		if n == of || (n == 'Counter' && of == 'collections.Counter') {
			return true
		}
		n = base_of(n)
	}
	return false
}

fn is_exception_type(name string) bool {
	return name == 'BaseException' || name in exception_bases
}

// is_instance is isinstance(x, class), where class can be a tuple of classes.
fn is_instance(x Value, class Value, fname string) !bool {
	if class.is_tuple() {
		for c in class.arr() {
			if is_instance(x, c, fname)! {
				return true
			}
		}
		return false
	}
	name := as_type(class)
	if name == '' {
		if class.is_none() && class.s == '' && fname == 'union' {
			return x.is_none()
		}
		return type_error('isinstance() arg 2 must be a type, a tuple of types, or a union')
	}
	if x.is_tuple() && x.field_names().len > 0 && name == 'tuple' {
		return true
	}
	return is_subclass(as_type(type_of(x)), name)
}

// Exception is an instance of an exception class.
struct Exception {
	value.Plain
	name string
	args []Value
}

fn (e Exception) class_name() string {
	return e.name
}

fn (e Exception) repr() string {
	return e.name.all_after_last('.') + '(' + e.args.map(it.repr()).join(', ') + ')'
}

fn (e Exception) text() ?string {
	return match e.args.len {
		0 { '' }
		1 {
			if e.name == 'KeyError' { e.args[0].repr() } else { e.args[0].str() }
		}
		else { value.tuple(e.args).repr() }
	}
}

fn (e Exception) attr(name string) ?Value {
	return if name == 'args' { value.tuple(e.args) } else { none }
}

// --------------------------------------------------------------------
// singletons

struct Singleton {
	value.Plain
	name string
}

fn (s Singleton) repr() string {
	return s.name
}

fn (s Singleton) same(o Value) bool {
	return s.equals(o)
}

fn (s Singleton) equals(o Value) bool {
	if n := o.as_native() {
		if n is Singleton {
			return n.name == s.name
		}
	}
	return false
}

fn (s Singleton) hash_key() ?string {
	return s.name
}

const ellipsis = value.native(&Singleton{
	Plain: value.Plain{
		type_: 'ellipsis'
	}
	name:  'Ellipsis'
})

const not_implemented = value.native(&Singleton{
	Plain: value.Plain{
		type_: 'NotImplementedType'
	}
	name:  'NotImplemented'
})

// --------------------------------------------------------------------
// range and slice

struct Range {
	value.Plain
	start i64
	stop  i64
	step  i64 = 1
}

fn new_range(start i64, stop i64, step i64) Value {
	return native(&Range{
		Plain: value.Plain{
			type_: 'range'
		}
		start: start
		stop:  stop
		step:  step
	})
}

fn (r Range) size() i64 {
	if r.step > 0 {
		return if r.stop > r.start { (r.stop - r.start - 1) / r.step + 1 } else { 0 }
	}
	return if r.stop < r.start { (r.start - r.stop - 1) / -r.step + 1 } else { 0 }
}

fn (r Range) repr() string {
	return if r.step == 1 {
		'range(${r.start}, ${r.stop})'
	} else {
		'range(${r.start}, ${r.stop}, ${r.step})'
	}
}

fn (r Range) truthy() bool {
	return r.size() > 0
}

fn (r Range) len() !int {
	return int(r.size())
}

fn (r Range) iter() !Value {
	mut p := &Counter{}
	size := r.size()
	return value.iterator('range_iterator', fn [mut p, r, size] () !Value {
		if p.n >= size {
			return stop_iteration()
		}
		p.n++
		return v(r.start + (p.n - 1) * r.step)
	})
}

fn (r Range) equals(o Value) bool {
	if x := as_range(o) {
		n := r.size()
		return n == x.size() && (n == 0 || (r.start == x.start && (n == 1 || r.step == x.step)))
	}
	return false
}

fn (r Range) hash_key() ?string {
	return '${r.size()} ${r.start} ${r.step}'
}

fn (r Range) contains(e Value) !bool {
	if e.kind == .bigint || !e.is_number() {
		return false
	}
	if e.is_float() && e != v(i64(e.f64())) {
		return false
	}
	return r.position(e.int()) >= 0
}

fn (r Range) position(n i64) i64 {
	if (r.step > 0 && (n < r.start || n >= r.stop))
		|| (r.step < 0 && (n > r.start || n <= r.stop)) {
		return -1
	}
	d := n - r.start
	return if d % r.step == 0 { d / r.step } else { -1 }
}

fn (r Range) item(key Value) !Value {
	size := r.size()
	if s := as_slice(key) {
		start, stop, step, _ := s.indices(int(size))!
		return new_range(r.start + i64(start) * r.step, r.start + i64(stop) * r.step,
			i64(step) * r.step)
	}
	mut i := index_error(key, 'range')!
	if i < 0 {
		i += size
	}
	if i < 0 || i >= size {
		return new_error('IndexError', 'range object index out of range')
	}
	return v(r.start + i * r.step)
}

fn (r Range) attr(name string) ?Value {
	return match name {
		'start' {
			v(r.start)
		}
		'stop' {
			v(r.stop)
		}
		'step' {
			v(r.step)
		}
		'index' {
			func('index', fn [r] (args []Value, kw Value) !Value {
				a := bind('range.index', ['/x'], args, kw)!
				i := if a[0].is_int() { r.position(a[0].int()) } else { i64(-1) }
				if i < 0 {
					return value_error('${a[0].repr()} is not in range')
				}
				return v(i)
			})
		}
		'count' {
			func('count', fn [r] (args []Value, kw Value) !Value {
				a := bind('range.count', ['/x'], args, kw)!
				return v(if r.contains(a[0])! { 1 } else { 0 })
			})
		}
		else {
			none
		}
	}
}

fn as_range(x Value) ?Range {
	if n := x.as_native() {
		if n is Range {
			return *n
		}
	}
	return none
}

struct Slice {
	value.Plain
	start Value
	stop  Value
	step  Value
}

fn new_slice(start Value, stop Value, step Value) Value {
	return native(&Slice{
		Plain: value.Plain{
			type_: 'slice'
		}
		start: start
		stop:  stop
		step:  step
	})
}

fn (s Slice) repr() string {
	return 'slice(${s.start.repr()}, ${s.stop.repr()}, ${s.step.repr()})'
}

fn (s Slice) hash_key() ?string {
	return none
}

fn (s Slice) equals(o Value) bool {
	if x := as_slice(o) {
		return x.start == s.start && x.stop == s.stop && x.step == s.step
	}
	return false
}

fn (s Slice) attr(name string) ?Value {
	return match name {
		'start' {
			s.start
		}
		'stop' {
			s.stop
		}
		'step' {
			s.step
		}
		'indices' {
			func('indices', fn [s] (args []Value, kw Value) !Value {
				a := bind('slice.indices', ['/len'], args, kw)!
				len := int(int_arg(a[0])!)
				if len < 0 {
					return value_error('length should not be negative')
				}
				start, stop, step, _ := s.indices(len)!
				return value.tuple([v(start), v(stop), v(step)])
			})
		}
		else {
			none
		}
	}
}

fn as_slice(x Value) ?Slice {
	if n := x.as_native() {
		if n is Slice {
			return *n
		}
	}
	return none
}

fn slice_index(x Value, len int, default int, low int, high int) !int {
	if x.is_none() {
		return default
	}
	if x.kind !in [.integer, .boolean, .bigint, .custom_none] {
		return type_error('slice indices must be integers or None or have an __index__ method')
	}
	if x.kind == .bigint {
		return if x.s[0] == `-` { low } else { high }
	}
	mut i := x.num
	if i < 0 {
		i += len
		return if i < low { low } else { int(i) }
	}
	return if i > high { high } else { int(i) }
}

// indices are the first index, the last one (which is not part of the slice), the step, and the
// number of elements, for a sequence of this length.
fn (s Slice) indices(len int) !(int, int, int, int) {
	step := if s.step.is_none() {
		i64(1)
	} else {
		clamped(s.step) or {
			return type_error('slice indices must be integers or None or have an __index__ method')
		}
	}
	if step == 0 {
		return value_error('slice step cannot be zero')
	}
	st := if step > max_int {
		max_int
	} else if step < -max_int {
		-max_int
	} else {
		int(step)
	}
	if st > 0 {
		start := slice_index(s.start, len, 0, 0, len)!
		stop := slice_index(s.stop, len, len, 0, len)!
		n := if stop > start { (stop - start - 1) / st + 1 } else { 0 }
		return start, stop, st, n
	}
	start := slice_index(s.start, len, len - 1, -1, len - 1)!
	stop := slice_index(s.stop, len, -1, -1, len - 1)!
	n := if stop < start { (start - stop - 1) / -st + 1 } else { 0 }
	return start, stop, st, n
}

// --------------------------------------------------------------------
// iterators

// Counter is a number that a closure changes.
@[heap]
struct Counter {
mut:
	n i64
}

// iterate is Python's iter(x).
fn iterate(x Value) !Value {
	match x.kind {
		.iterator, .custom_none {
			return x
		}
		.native {
			n := x.as_native() or { return x }
			return n.iter()!
		}
		else {
			name := match x.kind {
				.text { 'str_iterator' }
				.list { 'list_iterator' }
				.tuple { 'tuple_iterator' }
				.dict { 'dict_keyiterator' }
				.set { 'set_iterator' }
				.bytes { 'bytes_iterator' }
				else { '' }
			}

			return iter_list(name, x.iter()!)
		}
	}
}

fn iter_list(name string, list []Value) Value {
	mut p := &Counter{}
	return value.iterator(name, fn [mut p, list] () !Value {
		if p.n >= list.len {
			return stop_iteration()
		}
		p.n++
		return list[int(p.n - 1)]
	})
}

// View is what the keys(), values() and items() of a dict are.
struct View {
	value.Plain
	d    Value
	what string
}

fn new_view(d Value, what string) Value {
	return native(&View{
		Plain: value.Plain{
			type_: 'dict_' + what
		}
		d:     d
		what:  what
	})
}

fn (w View) elements() []Value {
	return match w.what {
		'keys' {
			w.d.key_values()
		}
		'values' {
			w.d.values()
		}
		else {
			vals := w.d.values()
			mut out := []Value{cap: vals.len}
			for i, k in w.d.key_values() {
				out << value.tuple([k, vals[i]])
			}
			out
		}
	}
}

fn (w View) repr() string {
	return w.type_ + '(' + value.list(w.elements()).repr() + ')'
}

fn (w View) truthy() bool {
	return w.d.len() > 0
}

fn (w View) len() !int {
	return w.d.len()
}

fn (w View) iter() !Value {
	return iter_list('dict_' + w.what.trim_right('s') + 'iterator', w.elements())
}

fn (w View) contains(e Value) !bool {
	if w.what == 'keys' {
		return e.hash_key()! in w.d.items()
	}
	return w.elements().any(it == e)
}

fn (w View) hash_key() ?string {
	return none
}

fn (w View) equals(o Value) bool {
	if w.what == 'values' {
		return false
	}
	a := w.to_set() or { return false }
	return a == (set_like(o) or { return false })
}

fn (w View) to_set() !Value {
	return value.new_set(w.elements())!
}

fn (w View) attr(name string) ?Value {
	if name == 'isdisjoint' && w.what != 'values' {
		return func('isdisjoint', fn [w] (args []Value, kw Value) !Value {
			return call_method(w.to_set()!, 'isdisjoint', args, kw)!
		})
	}
	return none
}

// is_set_view tells whether x is the keys or the items of a dict.
fn is_set_view(x Value) bool {
	if n := x.as_native() {
		return n is View && n.what != 'values'
	}
	return false
}

// set_like is the set that a set, or a view of the keys or items of a dict, is.
fn set_like(x Value) ?Value {
	if x.is_set() {
		return x
	}
	if n := x.as_native() {
		if n is View && n.what != 'values' {
			return n.to_set() or { return none }
		}
	}
	return none
}

// --------------------------------------------------------------------
// modules

// Module is a module of Python's library. `find` has its attributes.
struct Module {
	value.Plain
	name string
	find fn (name string) ?Value = unsafe { nil }
}

fn module_(name string, find fn (name string) ?Value) Value {
	return native(&Module{
		Plain: value.Plain{
			type_: 'module'
		}
		name:  name
		find:  find
	})
}

fn (m Module) repr() string {
	return "<module '${m.name}'>"
}

fn (m Module) same(o Value) bool {
	return m.equals(o)
}

fn (m Module) equals(o Value) bool {
	return as_module(o) == m.name
}

fn (m Module) hash_key() ?string {
	return m.name
}

fn (m Module) attr(name string) ?Value {
	return if name == '__name__' { v(m.name) } else { m.find(name) }
}

fn as_module(x Value) string {
	if n := x.as_native() {
		if n is Module {
			return n.name
		}
	}
	return ''
}
