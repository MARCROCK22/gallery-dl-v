// Python expressions: what `eval` is in upstream, for filters, `\fE` and `\fF` format strings.
module expr

import gallery_dl.value { Value, new_error }

// Expression is a compiled expression.
@[heap]
pub struct Expression {
pub:
	source string
	name   string
	node   &Node = unsafe { nil }
	// the names that an assignment expression inside of a comprehension makes global
	globals []string
}

// Globals are the names that an expression finds after those of its locals, and before Python's
// built-in ones.
@[heap]
pub struct Globals {
pub mut:
	names map[string]Value
	// default_none makes this a collections.defaultdict() of util.NONE. CPython asks it for the names
	// inside of a lambda or a generator expression, those of built-in functions included, and for
	// all names when there are no locals; any other name that is missing is a NameError.
	default_none bool
}

// new_globals has the names of upstream's util.GLOBALS that Python's library provides: datetime,
// timedelta, re, std and urlsplit.
pub fn new_globals() &Globals {
	return &Globals{
		names: {
			'datetime':  type_object('datetime.datetime')
			'timedelta': type_object('datetime.timedelta')
			're':        re_module
			'std':       std_proxy
			'urlsplit':  func('urlsplit', url_split)
		}
	}
}

// compile parses an expression. `name` is the file name in the message of a SyntaxError, such as
// '<filter>'.
pub fn compile(source string, name string) !&Expression {
	node := parse(source, name, '')!
	mut globals := []string{}
	comprehension_targets(node, false, mut globals)
	return &Expression{
		source:  source
		name:    name
		node:    node
		globals: globals
	}
}

// eval evaluates the expression with a dict of local variables. With None, the globals are the
// locals.
pub fn (e &Expression) eval(locals Value, globals &Globals) !Value {
	mut scope := &Scope{
		top:              true
		locals:           locals
		globals:          unsafe { globals }
		explicit_globals: e.globals
		stack:            stack_pointer()
	}
	return scope.eval(e.node) or {
		if err is value.StopIteration {
			return new_error('StopIteration', '')
		}
		return err
	}
}

// comprehension_targets finds the names that `:=` assigns to inside of a comprehension, which are
// global in an expression.
fn comprehension_targets(n &Node, inside bool, mut names []string) {
	if n.kind == .lambda {
		for param in n.params {
			if param.default != unsafe { nil } {
				comprehension_targets(param.default, inside, mut names)
			}
		}
		return
	}
	if n.kind == .walrus && inside {
		names << n.s
	}
	is_comp := n.kind in [.list_comp, .set_comp, .dict_comp, .generator]
	for c in children(n) {
		comprehension_targets(c, inside || is_comp, mut names)
	}
}

// Scope has the variables of an expression, a comprehension or a lambda.
@[heap]
struct Scope {
	top     bool
	lambda  bool
	parent  &Scope = unsafe { nil }
	locals  Value
	globals &Globals = unsafe { nil }
	// CPython does not let the body of a lambda or of a generator expression see the local
	// variables of eval(); that of a list, set or dict comprehension does since 3.12
	sees_locals      bool = true
	explicit_globals []string
	stack            int // where the stack was when the evaluation began
mut:
	vars map[string]Value
}

fn (s &Scope) child(lambda bool, sees_locals bool) &Scope {
	return &Scope{
		lambda:           lambda
		parent:           unsafe { s }
		locals:           s.locals
		globals:          s.globals
		sees_locals:      sees_locals && s.sees_locals
		explicit_globals: s.explicit_globals
		stack:            s.stack
	}
}

// lookup is the value of a name.
fn (s &Scope) lookup(name string) !Value {
	mut cur := unsafe { s }
	for !cur.top {
		if x := cur.vars[name] {
			return x
		}
		cur = cur.parent
	}
	is_global := !s.sees_locals || name in s.explicit_globals
	if !is_global {
		if x := s.locals.items()[name] {
			return x
		}
	}
	if x := s.globals.names[name] {
		return x
	}
	if s.globals.default_none && (is_global || s.locals.is_none()) {
		mut g := unsafe { s.globals }
		g.names[name] = custom_none
		return custom_none
	}
	if x := builtin(name) {
		return x
	}
	match name {
		'locals', 'vars' {
			return func(name, fn [s] (args []Value, kw Value) !Value {
				if args.len > 0 {
					return type_error('vars() argument must have __dict__ attribute')
				}
				return s.local_dict()
			})
		}
		'globals' {
			return func(name, fn [s] (args []Value, kw Value) !Value {
				return value.dict(s.globals.names.clone())
			})
		}
		else {}
	}

	return new_error('NameError', "name '${name}' is not defined")
}

fn (s &Scope) local_dict() Value {
	if s.top {
		return if s.locals.is_none() { value.dict(s.globals.names.clone()) } else { s.locals }
	}
	return value.dict(s.vars.clone())
}

// assign is `name := x`.
fn (s &Scope) assign(name string, x Value) {
	mut cur := unsafe { s }
	for !cur.top && !cur.lambda {
		cur = cur.parent
	}
	if !cur.top {
		cur.vars[name] = x
	} else if s.top && name !in s.explicit_globals && !s.locals.is_none() {
		s.locals.set(name, x)
	} else {
		mut g := unsafe { s.globals }
		g.names[name] = x
	}
}
