module expr

import strings
import gallery_dl.value { Value, new_error, stop_iteration, v }

$if msvc {
	#include <intrin.h>
}

fn C._AddressOfReturnAddress() voidptr
fn C.__builtin_frame_address(level u32) voidptr

// max_stack is how much of the stack an evaluation can take, which stands in for Python's limit of
// 1000 calls inside of each other: a thread has 8 MB.
const max_stack = 5 << 20

fn (s &Scope) eval(n &Node) !Value {
	if n.kind == .constant {
		return n.val
	}
	if s.stack - stack_pointer() > max_stack {
		return new_error('RecursionError', 'maximum recursion depth exceeded')
	}
	return s.eval_node(n)!
}

// stack_pointer is where the stack is now; it grows down.
fn stack_pointer() int {
	$if msvc {
		return int(C._AddressOfReturnAddress())
	} $else {
		return int(C.__builtin_frame_address(0))
	}
}

fn (s &Scope) eval_node(n &Node) !Value {
	match n.kind {
		.constant {
			return n.val
		}
		.name {
			return s.lookup(n.s)!
		}
		.attribute {
			return getattr(s.eval(n.a)!, n.s)!
		}
		.subscript {
			x := s.eval(n.a)!
			return getitem(x, s.eval(n.b)!)!
		}
		.slice {
			start := s.eval(n.a)!
			stop := s.eval(n.b)!
			return new_slice(start, stop, s.eval(n.c)!)
		}
		.call {
			return s.call(n)!
		}
		.unary {
			x := s.eval(n.a)!
			return if n.s == 'not' { v(!x.truthy()) } else { unary(n.s, x)! }
		}
		.binary {
			a := s.eval(n.a)!
			return binary(n.s, a, s.eval(n.b)!)!
		}
		.compare {
			mut a := s.eval(n.list[0])!
			mut ok := false
			for i, op in n.ops {
				b := s.eval(n.list[i + 1])!
				ok = compare(op, a, b)!
				if !ok {
					break
				}
				a = b
			}
			return v(ok)
		}
		.bool_op {
			mut x := none_
			for e in n.list {
				x = s.eval(e)!
				if x.truthy() == (n.s == 'or') {
					break
				}
			}
			return x
		}
		.if_exp {
			return if s.eval(n.a)!.truthy() { s.eval(n.b)! } else { s.eval(n.c)! }
		}
		.lambda {
			return s.make_lambda(n)!
		}
		.list {
			return value.list(s.elements(n.list, '')!)
		}
		.tuple {
			return value.tuple(s.elements(n.list, '')!)
		}
		.set {
			return value.new_set(s.elements(n.list, 'set')!)!
		}
		.dict {
			return s.dict(n)!
		}
		.generator {
			return s.generator(n)!
		}
		.list_comp {
			return value.list(s.comprehension(n)!)
		}
		.set_comp {
			return value.new_set(s.comprehension(n)!)!
		}
		.dict_comp {
			d := value.new_dict()
			for pair in s.comprehension(n)! {
				d.set_key(pair.idx(0)!, pair.idx(1)!)!
			}
			return d
		}
		.walrus {
			x := s.eval(n.a)!
			s.assign(n.s, x)
			return x
		}
		.starred {
			return new_error('SyntaxError', "can't use starred expression here")
		}
		.fstring {
			mut sb := strings.new_builder(64)
			for part in n.list {
				if part.kind == .constant {
					sb.write_string(part.val.s)
				} else {
					sb.write_string(s.formatted(part)!)
				}
			}
			return v(sb.str())
		}
		.formatted {
			return v(s.formatted(n)!)
		}
		.double_starred, .yield_, .await_ {
			return new_error('SyntaxError', 'invalid syntax')
		}
	}
}

fn (s &Scope) formatted(n &Node) !string {
	mut x := s.eval(n.a)!
	x = convert(x, n.s)
	spec := if n.b == unsafe { nil } { '' } else { s.eval(n.b)!.s }
	return format_value(x, spec)!
}

// convert applies the conversion of a replacement field: s, r or a.
fn convert(x Value, conversion string) Value {
	return match conversion {
		's' { v(x.str()) }
		'r' { v(x.repr()) }
		'a' { v(ascii(x)) }
		else { x }
	}
}

// elements evaluates the elements of a display, or the arguments of a call. `what` is for the
// error message: what is called, or 'set'.
fn (s &Scope) elements(nodes []&Node, what string) ![]Value {
	mut out := []Value{cap: nodes.len}
	for e in nodes {
		if e.kind != .starred {
			out << s.eval(e)!
			continue
		}
		x := s.eval(e.a)!
		out << x.iter() or {
			if err is value.PyError {
				if what != 'set' && err.message == "'${x.full_type_name()}' object is not iterable" {
					return type_error(if what == '' {
						'Value after * must be an iterable, not ${x.full_type_name()}'
					} else {
						'${what} argument after * must be an iterable, not ${x.full_type_name()}'
					})
				}
			}
			return err
		}
	}
	return out
}

fn (s &Scope) dict(n &Node) !Value {
	d := value.new_dict()
	for i, key in n.list {
		x := n.kws[i].node
		if key.kind == .double_starred {
			other := s.eval(x)!
			if !other.is_dict() {
				return type_error("'${other.full_type_name()}' object is not a mapping")
			}
			d.update(other)
			continue
		}
		k := s.eval(key)!
		d.set_key(k, s.eval(x)!)!
	}
	return d
}

fn (s &Scope) call(n &Node) !Value {
	mut self := none_
	mut f := none_
	mut method := ''
	if n.a.kind == .attribute {
		self = s.eval(n.a.a)!
		if has_method(self, n.a.s) {
			method = n.a.s
		} else {
			f = getattr(self, n.a.s)!
		}
	} else {
		f = s.eval(n.a)!
	}
	mut what := ''
	if n.kws.len > 0 || n.list.any(it.kind == .starred) {
		what = callable_name(f, self, method)
	}
	args := s.elements(n.list, what)!
	kw := value.new_dict()
	for k in n.kws {
		x := s.eval(k.node)!
		if k.name != '' {
			if kw.has(k.name) {
				return type_error("${what} got multiple values for keyword argument '${k.name}'")
			}
			kw.set(k.name, x)
			continue
		}
		if !x.is_dict() {
			return type_error('${what} argument after ** must be a mapping, not ${x.full_type_name()}')
		}
		for key in x.key_values() {
			if !key.is_str() {
				return type_error('keywords must be strings')
			}
			if kw.has(key.s) {
				return type_error("${what} got multiple values for keyword argument '${key.s}'")
			}
			kw.set(key.s, x.get(key.s))
		}
	}
	if method != '' {
		return call_method(self, method, args, kw)!
	}
	return call_function(f, args, kw)!
}

// callable_name is what an error message about the arguments of a call says that was called:
// f, or the method of an object.
fn callable_name(f Value, self Value, method string) string {
	if method != '' {
		return '${self.type_name()}.${method}()'
	}
	if class := as_type_name(f) {
		return class + '()'
	}
	if f.kind != .func {
		return f.str()
	}
	name := f.func_name().all_after_last('.')
	if class := as_type_name(self) {
		return '${class.all_after_last('.')}.${name}()'
	}
	of := as_module(self)
	return if of == '' { '${name}()' } else { '${of}.${name}()' }
}

// unpack assigns a value to the target of a `for`.
fn (s &Scope) unpack(target &Node, x Value) ! {
	match target.kind {
		.name {
			mut vars := unsafe { &s.vars }
			unsafe {
				(*vars)[target.s] = x
			}
		}
		.tuple, .list {
			items := x.iter() or {
				return type_error('cannot unpack non-iterable ${x.full_type_name()} object')
			}
			mut star := -1
			for i, e in target.list {
				if e.kind == .starred {
					star = i
				}
			}
			count := target.list.len
			if star < 0 {
				if items.len > count {
					return value_error('too many values to unpack (expected ${count})')
				}
				if items.len < count {
					return value_error('not enough values to unpack (expected ${count}, got ${items.len})')
				}
				for i, e in target.list {
					s.unpack(e, items[i])!
				}
				return
			}
			if items.len < count - 1 {
				return value_error('not enough values to unpack (expected at least ${count - 1}, got ${items.len})')
			}
			after := count - star - 1
			for i in 0 .. star {
				s.unpack(target.list[i], items[i])!
			}
			s.unpack(target.list[star].a, value.list(items[star..items.len - after].clone()))!
			for i in 0 .. after {
				s.unpack(target.list[star + 1 + i], items[items.len - after + i])!
			}
		}
		.subscript {
			setitem(s.eval(target.a)!, s.eval(target.b)!, x)!
		}
		else {
			return attribute_error(s.eval(target.a)!, target.s)
		}
	}
}

// setitem is x[key] = val.
fn setitem(x Value, key Value, val Value) ! {
	match x.kind {
		.dict {
			x.set_key(key, val)!
		}
		.list {
			x.set_idx(int(index_error(key, 'list')!), val)!
		}
		else {
			return type_error("'${x.full_type_name()}' object does not support item assignment")
		}
	}
}

// Walk is where a comprehension is in its loops.
@[heap]
struct Walk {
mut:
	iters []Value // of the clauses that have started
	done  bool
}

// step goes on to the next round of the innermost loop, and tells whether there is one.
fn (s &Scope) step(n &Node, w &Walk) !bool {
	mut walk := unsafe { w }
	for walk.iters.len > 0 {
		level := walk.iters.len - 1
		x, ok := next_value(walk.iters[level])!
		if !ok {
			walk.iters.pop()
			continue
		}
		clause := n.clauses[level]
		s.unpack(clause.target, x)!
		mut pass := true
		for cond in clause.ifs {
			if !s.eval(cond)!.truthy() {
				pass = false
				break
			}
		}
		if !pass {
			continue
		}
		if level == n.clauses.len - 1 {
			return true
		}
		walk.iters << iterate(s.eval(n.clauses[level + 1].iter)!)!
	}
	return false
}

fn (s &Scope) comprehension(n &Node) ![]Value {
	first := iterate(s.eval(n.clauses[0].iter)!)!
	inner := s.child(false, true)
	walk := &Walk{
		iters: [first]
	}
	mut out := []Value{}
	for inner.step(n, walk)! {
		if n.kind == .dict_comp {
			key := inner.eval(n.a)!
			out << value.tuple([key, inner.eval(n.b)!])
		} else {
			out << inner.eval(n.a)!
		}
	}
	return out
}

fn (s &Scope) generator(n &Node) !Value {
	first := iterate(s.eval(n.clauses[0].iter)!)!
	inner := s.child(false, false)
	mut walk := &Walk{
		iters: [first]
	}
	return value.iterator('generator', fn [inner, n, mut walk] () !Value {
		if walk.done {
			return stop_iteration()
		}
		return inner.next_of(n, walk) or {
			walk.done = true
			if err is value.PyError {
				if err.name == 'StopIteration' {
					return new_error('RuntimeError', 'generator raised StopIteration')
				}
			}
			return err
		}
	})
}

fn (s &Scope) next_of(n &Node, walk &Walk) !Value {
	if s.step(n, walk)! {
		return s.eval(n.a)!
	}
	return stop_iteration()
}

fn (s &Scope) make_lambda(n &Node) !Value {
	defaults := s.defaults(n.params)!
	return value.func_kw('<lambda>', fn [s, n, defaults] (args []Value, kw Value) !Value {
		mut scope := s.child(true, false)
		bind_params('<lambda>', n.params, defaults, args, kw, mut scope.vars)!
		return scope.eval(n.a)!
	})
}

fn (s &Scope) defaults(params []Param) !map[string]Value {
	mut res := map[string]Value{}
	for p in params {
		if p.default != unsafe { nil } {
			res[p.name] = s.eval(p.default)!
		}
	}
	return res
}

// define makes a function as Python's `def` does. `params` are its parameters, such as
// "value, default=0"; `call` gets their values, in this order.
pub fn define(name string, params string, call fn (a []Value) !Value) !Value {
	node := parse('lambda ${params}: 0', name, '')!
	scope := &Scope{
		top:     true
		locals:  value.new_dict()
		globals: &Globals{}
		stack:   stack_pointer()
	}
	defaults := scope.defaults(node.params)!
	return value.func_kw(name, fn [name, node, defaults, call] (args []Value, kw Value) !Value {
		mut vars := map[string]Value{}
		bind_params(name, node.params, defaults, args, kw, mut vars)!
		return call(node.params.map(vars[it.name] or { none_ }))!
	})
}

fn quoted_names(names []string) string {
	quoted := names.map("'${it}'")
	if quoted.len == 1 {
		return quoted[0]
	}
	if quoted.len == 2 {
		return quoted.join(' and ')
	}
	return quoted[..quoted.len - 1].join(', ') + ', and ' + quoted.last()
}

// bind_params gives the parameters of a function that is written in Python their values.
fn bind_params(fname string, params []Param, defaults map[string]Value, args []Value, kw Value, mut vars map[string]Value) ! {
	positional := params.filter(it.kind in [u8(0), `/`])
	has_star := params.any(it.kind == `*`)
	for i, p in positional {
		if i < args.len {
			vars[p.name] = args[i]
		}
	}
	extra := value.new_dict()
	mut takes_extra := false
	for p in params {
		if p.kind == `*` {
			vars[p.name] = value.tuple(if args.len > positional.len {
				args[positional.len..].clone()
			} else {
				[]Value{}
			})
		} else if p.kind == `d` {
			vars[p.name] = extra
			takes_extra = true
		}
	}
	for name, x in kw.items() {
		p := params.filter(it.name == name && it.kind in [u8(0), `k`])
		if p.len == 0 {
			if takes_extra {
				extra.set(name, x)
				continue
			}
			if params.any(it.name == name && it.kind == `/`) {
				return type_error("${fname}() got some positional-only arguments passed as keyword arguments: '${name}'")
			}
			return type_error("${fname}() got an unexpected keyword argument '${name}'")
		}
		if name in vars {
			return type_error("${fname}() got multiple values for argument '${name}'")
		}
		vars[name] = x
	}
	if args.len > positional.len && !has_star {
		n := positional.len
		least := positional.filter(it.name !in defaults).len
		takes := if least < n { 'from ${least} to ${n}' } else { n.str() }
		were := if args.len == 1 { 'was' } else { 'were' }
		return type_error('${fname}() takes ${takes} positional argument${if n == 1 && least == n {
			''
		} else {
			's'
		}} but ${args.len} ${were} given')
	}
	mut absent := []string{}
	mut absent_kw := []string{}
	for p in params {
		if p.kind in [`*`, `d`] || p.name in vars {
			continue
		}
		if d := defaults[p.name] {
			vars[p.name] = d
		} else if p.kind == `k` {
			absent_kw << p.name
		} else {
			absent << p.name
		}
	}
	if absent.len > 0 {
		return type_error('${fname}() missing ${absent.len} required positional argument${plural(absent.len)}: ${quoted_names(absent)}')
	}
	if absent_kw.len > 0 {
		return type_error('${fname}() missing ${absent_kw.len} required keyword-only argument${plural(absent_kw.len)}: ${quoted_names(absent_kw)}')
	}
}
