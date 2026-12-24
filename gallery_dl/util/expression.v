module util

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.expr
import gallery_dl.interrupt
import gallery_dl.unicodedata
import gallery_dl.value { Value, new_error, v }

// none_ is upstream's NONE: a None that supports every operation.
pub const none_ = value.custom_none

// Expression evaluates an expression with a dict of local variables, or None.
// V bug: https://github.com/vlang/v/issues/35888 (value.Value instead of Value, here and below)
pub type Expression = fn (locals value.Value) !value.Value

// Filter tells whether the result of an expression is true.
pub type Filter = fn (kwdict value.Value) !bool

// Environment is what an expression does about errors.
pub enum Environment {
	tryexcept   // its result is NONE
	raw         // it raises them
	defaultdict // it raises them; the globals are a defaultdict of NONE
}

@[heap]
struct State {
mut:
	environment Environment
	flags       Flags
}

const state = &State{}

// set_environment chooses what compile_expression does ("filters-environment").
pub fn set_environment(environment Environment) {
	mut s := unsafe { state }
	s.environment = environment
}

// globals are the names that every expression has, besides Python's built-in functions.
pub const globals = make_globals() or { panic(err) }

fn make_globals() !&expr.Globals {
	mut g := expr.new_globals()
	g.names['contains'] = expr.define('contains', 'values, elements, separator=" "', contains_any)!
	g.names['parse_int'] = expr.define('parse_int', 'value, default=0', fn (a []Value) !Value {
		if !a[0].truthy() {
			return a[1]
		}
		return a[0].to_int() or { a[1] }
	})!
	g.names['abort'] = raises('StopExtraction', stop_extraction)
	g.names['error'] = raises('AbortExtraction', with_message(.abort))
	g.names['terminate'] = raises('TerminateExtraction', with_message(.terminate))
	g.names['restart'] = raises('RestartExtraction', with_message(.restart))
	g.names['hash_sha1'] = expr.define('sha1', 's', fn (a []Value) !Value {
		return v(sha1(hash_input(a[0])!))
	})!
	g.names['hash_md5'] = expr.define('md5', 's', fn (a []Value) !Value {
		return v(md5(hash_input(a[0])!))
	})!
	g.names['exts_image'] = value.new_set(exts_image.map(v(it)))!
	g.names['exts_video'] = value.new_set(exts_video.map(v(it)))!
	g.names['exts_archive'] = value.new_set(exts_archive.map(v(it)))!
	return g
}

// update_globals adds names to the globals ("globals").
pub fn update_globals(names map[string]Value) {
	mut g := unsafe { globals }
	for name, x in names {
		g.names[name] = x
	}
}

// contains_any is contains() for values of any type.
fn contains_any(a []Value) !Value {
	mut values := a[0]
	if values.is_str() && (a[2].truthy() || a[2].is_none()) {
		values = expr.getattr(values, 'split')!.call(a[2])!
	}
	if !a[1].is_list() && !a[1].is_tuple() {
		return v(expr.compare('in', a[1], values)!)
	}
	for e in a[1].arr() {
		if expr.compare('in', e, values)! {
			return v(true)
		}
	}
	return v(false)
}

fn hash_input(s Value) !string {
	if !s.truthy() {
		return ''
	}
	return match s.kind {
		.text { expr.encode(s.s, 'utf-8', 'strict')!.bytestr() }
		.bytes { s.s }
		else { new_error('TypeError', 'object supporting the buffer API required') }
	}
}

type Raise = fn (args []value.Value) IError

// raises makes a function that raises an exception, which gets its arguments.
fn raises(class_name string, make Raise) Value {
	return value.func_kw('raises.<locals>.wrap', fn [class_name, make] (args []Value, kw Value) !Value {
		for name, _ in kw.items() {
			return new_error('TypeError', "raises.<locals>.wrap() got an unexpected keyword argument '${name}'")
		}
		// the classes that take a message also take `fmt`
		most := if class_name == 'StopExtraction' { 1 } else { 2 }
		if args.len > most {
			owner := if most == 1 { class_name } else { 'GalleryDLException' }
			return new_error('TypeError', '${owner}.__init__() takes from 1 to ${most + 1} positional arguments but ${args.len + 1} were given')
		}
		return make(args)
	})
}

fn with_message(kind exception.Kind) Raise {
	return fn [kind] (args []Value) IError {
		message := args[0] or { return exception.new(kind, '') }
		return exception.new(kind, if message.truthy() { message.str() } else { '' })
	}
}

fn stop_extraction(args []Value) IError {
	target := args[0] or { return exception.stop() }
	mut depth := target
	if target.is_none() {
		return exception.stop()
	}
	if !target.is_int() {
		if !target.is_str() {
			return new_error('AttributeError', "'${target.full_type_name()}' object has no attribute 'isdecimal'")
		}
		if target.s == '' || !target.s.runes().all(unicodedata.is_decimal(it)) {
			return &exception.GalleryDLError{
				kind:   .stop
				target: target.s
				depth:  128
			}
		}
		depth = target.to_int() or { return err }
	}
	return &exception.GalleryDLError{
		kind:  .stop
		depth: int(depth.int())
	}
}

@[params]
pub struct ExpressionArgs {
pub:
	name    string // of the expression, in the message of a SyntaxError
	globals &expr.Globals = unsafe { nil }
}

fn (a ExpressionArgs) compile(source string) !&expr.Expression {
	return expr.compile(source, if a.name == '' { '<expr>' } else { a.name })!
}

fn (a ExpressionArgs) has_globals() bool {
	return !isnil(a.globals) && a.globals.names.len > 0
}

// compile_expression makes a function of an expression.
pub fn compile_expression(source string, a ExpressionArgs) !Expression {
	return match state.environment {
		.tryexcept { compile_expression_tryexcept(source, a)! }
		.raw { compile_expression_raw(source, a)! }
		.defaultdict { compile_expression_defaultdict(source, a)! }
	}
}

pub fn compile_expression_raw(source string, a ExpressionArgs) !Expression {
	code := a.compile(source)!
	names := if a.has_globals() { a.globals } else { globals }
	return fn [code, names] (locals Value) !Value {
		return code.eval(locals, names)!
	}
}

pub fn compile_expression_defaultdict(source string, a ExpressionArgs) !Expression {
	code := a.compile(source)!
	names := if a.has_globals() {
		a.globals
	} else {
		&expr.Globals{
			names:        globals.names.clone()
			default_none: true
		}
	}
	return fn [code, names] (locals Value) !Value {
		return code.eval(locals, names)!
	}
}

pub fn compile_expression_tryexcept(source string, a ExpressionArgs) !Expression {
	code := a.compile(source)!
	names := if isnil(a.globals) { globals } else { a.globals }
	return fn [code, names] (locals Value) !Value {
		return code.eval(locals, names) or {
			if exception.is_a(err, .gallery_dl) {
				return err
			}
			return none_
		}
	}
}

// compile_filter makes a function that tells whether an expression, or every one of a list of
// expressions, is true.
pub fn compile_filter(source Value, a ExpressionArgs) !Filter {
	text_ := if source.is_str() {
		source.s
	} else {
		'(' + expr.getattr(v(') and ('), 'join')!.call(source)!.s + ')'
	}
	expression := compile_expression(text_,
		name:    if a.name == '' { '<filter>' } else { a.name }
		globals: a.globals
	)!
	return fn [expression] (kwdict Value) !bool {
		return expression(kwdict)!.truthy()
	}
}

// Flags stop the program at the next file, post, child or download. The value of one is None,
// False to skip what is next, or 'stop', 'abort', 'terminate' or 'restart'.
@[heap]
pub struct Flags {
pub mut:
	file     Value
	post     Value
	child    Value
	download Value
}

// flags are the flags that the `flag` action sets.
pub fn flags() &Flags {
	return unsafe { &state.flags }
}

pub fn (f &Flags) get(name string) !Value {
	return match name {
		'file' { f.file }
		'post' { f.post }
		'child' { f.child }
		'download' { f.download }
		else { new_error('KeyError', value.str_repr(name.to_upper())) }
	}
}

pub fn (mut f Flags) set(name string, x Value) {
	match name {
		'file' { f.file = x }
		'post' { f.post = x }
		'child' { f.child = x }
		'download' { f.download = x }
		else {}
	}
}

// clear unsets all flags.
pub fn (mut f Flags) clear() {
	f.file = value.none_
	f.post = value.none_
	f.child = value.none_
	f.download = value.none_
}

// process does what a flag that is set says: its result is 'skip' or 'pause', or an exception.
pub fn (mut f Flags) process(name string) !string {
	val := f.get(name)!
	if val.is_bool() {
		if name == 'download' {
			f.download = value.none_
			return exception.stop_download()
		}
		return 'skip'
	}
	if val == v('pause') {
		// until something, like the action of a signal, clears it
		for !f.get(name)!.is_none() {
			dt.sleep(1)
			interrupt.check()!
		}
		return 'pause'
	}
	f.set(name, value.none_)

	return match val.str() {
		'abort' { exception.abort() }
		'terminate' { exception.terminate() }
		'restart' { exception.restart() }
		else { exception.stop() }
	}
}
