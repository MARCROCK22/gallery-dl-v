// Copyright 2021-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// String formatters
//
// This string formatter implementation is an extended version of Python's string.Formatter.
// Unnecessary features have been removed (positional arguments, unused argument check) and new
// formatting options have been added.
//
// Extra Conversions:
// - "l": calls str.lower on the target value
// - "u": calls str.upper
// - "c": calls str.capitalize
// - "C": calls string.capwords
// - "g": calls text.slugify()
// - "j": calls json.dumps
// - "t": calls str.strip
// - "T": calls dt.to_ts_string()
// - "d": calls dt.parse_ts()
// - "s": calls str()
// - "S": calls util.to_string()
// - "U": calls urllib.parse.unescape
// - "r": calls repr()
// - "a": calls ascii()
// - Example: {f!l} -> "example"; {f!u} -> "EXAMPLE"
//
// See conversions.v and specifiers.v for all of them, and read:
// https://github.com/mikf/gallery-dl/blob/master/docs/formatting.md
//
// Extra Format Specifiers:
// - "?<before>/<after>/":
//     Adds <before> and <after> to the actual value if it evaluates to True.
//     Otherwise the whole replacement field becomes an empty string.
//     Example: {f:?-+/+-/} -> "-+Example+-" (if "f" contains "Example")
//                          -> ""            (if "f" is None, 0, "")
//
// - "L<maxlen>/<replacement>/":
//     Replaces the output with <replacement> if its length (in characters)
//     exceeds <maxlen>. Otherwise everything is left as is.
//     Example: {f:L5/too long/} -> "foo"      (if "f" is "foo")
//                               -> "too long" (if "f" is "foobar")
//
// - "J<separator>/":
//     Joins elements of a list (or string) using <separator>
//     Example: {f:J - /} -> "a - b - c" (if "f" is ["a", "b", "c"])
//
// - "R<old>/<new>/":
//     Replaces all occurrences of <old> with <new>
//     Example: {f:R /_/} -> "f_o_o_b_a_r" (if "f" is "f o o b a r")
module formatter

import os
import time
import gallery_dl.config
import gallery_dl.expr
import gallery_dl.logging
import gallery_dl.python
import gallery_dl.util
import gallery_dl.value { Value, new_error, v }

// Func is a step on the way from the metadata, or a value of it, to the text.
// V bug: https://github.com/vlang/v/issues/35888 (value.Value instead of Value)
type Func = fn (x value.Value) !value.Value

// Options are what the options 'format-separator' and 'format-operator-dot' change.
@[heap]
pub struct Options {
pub mut:
	separator string = '/'
	// attributes_only makes `{a.b}` the attribute `b` of `a`, and never the item
	attributes_only bool
mut:
	cache map[string]&Formatter
}

const the_options = &Options{}

pub fn options() &Options {
	return unsafe { the_options }
}

@[params]
pub struct ParseArgs {
pub:
	default Value = util.none_ // what a missing field is
	// identity leaves the value of a field as it is, unless there is something else in the format
	// string: `fmt=util.identity`
	identity bool
}

// Formatter applies metadata to a format string.
@[heap]
pub struct Formatter {
	func Func = unsafe { nil }
}

// format_map applies `kwdict` to the format string and returns the result: a string, or any other
// value when the format string is a single field with a conversion, or an expression.
pub fn (f &Formatter) format_map(kwdict Value) !Value {
	return f.func(kwdict)!
}

// parse makes a formatter of a format string.
pub fn parse(format_string string, a ParseArgs) !&Formatter {
	mut o := options()
	key := '${a.identity} ${a.default.kind} ${a.default.repr()} ${format_string}'
	if known := o.cache[key] {
		return known
	}

	mut source := format_string
	mut kind := 'S'
	if format_string.starts_with('\f') {
		kind = format_string[1..].all_before(' ')
		source = if format_string.contains(' ') { format_string.all_after_first(' ') } else { '' }
	}
	func := new_func(kind, source, a) or {
		log := logging.get_logger('formatter')
		log.error("Invalid format string '${source}' (${value.error_name(err)}: ${err.msg()})")
		return err
	}
	res := &Formatter{
		func: func
	}
	o.cache[key] = res
	return res
}

fn new_func(kind string, source string, a ParseArgs) !Func {
	match kind {
		'S' {
			return string_formatter(source, a)!
		}
		'E' {
			return expression_formatter(source)!
		}
		'F' {
			return fstring_formatter(source)!
		}
		'J' {
			return jinja_formatter(source)!
		}
		'M' {
			return module_formatter(source)!
		}
		'T' {
			return string_formatter(read(source)!, a)!
		}
		'TF', 'FT' {
			return fstring_formatter(read(source)!)!
		}
		'TJ', 'JT' {
			return jinja_formatter(read(source)!)!
		}
		else {
			logging.get_logger('formatter').error("Invalid formatter type '${kind}'")
			return string_formatter(source, a)!
		}
	}
}

fn read(path string) !string {
	return util.read_file(util.expand_path(path))!
}

// expression_formatter generates text by evaluating a Python expression.
fn expression_formatter(expression string) !Func {
	evaluate := util.compile_expression(expression)!
	return fn [evaluate] (kwdict Value) !Value {
		return evaluate(kwdict)!
	}
}

// fstring_formatter generates text by evaluating an f-string literal.
fn fstring_formatter(fstring string) !Func {
	return expression_formatter('f"""${fstring}"""')!
}

// jinja_formatter generates text by evaluating a Jinja template string.
fn jinja_formatter(source string) !Func {
	template := python.jinja(source, config.get([]string{}, 'jinja'))!
	return fn [template] (kwdict Value) !Value {
		return template.render(kwdict)!
	}
}

// module_formatter generates text by calling an external function.
fn module_formatter(function_spec string) !Func {
	i := function_spec.last_index(':') or { -1 }
	name := function_spec[i + 1..]
	func := python.import_file(if i < 0 { '' } else { function_spec[..i] })!.get(name)!
	return fn [func] (kwdict Value) !Value {
		return func.call(kwdict)!
	}
}

// --------------------------------------------------------------------
// format strings

// Piece is literal text, or the function for a field.
struct Piece {
	text  string
	field ?Func
}

fn string_formatter(format_string string, a ParseArgs) !Func {
	mut pieces := []Piece{}
	mut fields := 0
	for field in expr.parse_format(format_string)! {
		if field.text != '' {
			pieces << Piece{
				text: field.text
			}
		}
		if field.name != '' {
			pieces << Piece{
				field: field_access(field, a)!
			}
			fields++
		}
	}

	if fields == 0 && literals(format_string) == 1 {
		return fn [format_string] (kwdict Value) !Value {
			return v(format_string)
		}
	}
	if pieces.len == 1 {
		if only := pieces[0].field {
			return only
		}
	}
	identity := a.identity
	return fn [pieces, identity] (kwdict Value) !Value {
		mut out := []u8{}
		for i, piece in pieces {
			field := piece.field or {
				out << piece.text.bytes()
				continue
			}
			x := field(kwdict)!
			if !identity && !x.is_str() {
				return new_error('TypeError', 'sequence item ${i}: expected str instance, ${x.full_type_name()} found')
			}
			out << x.str().bytes()
		}
		return v(out.bytestr())
	}
}

// literals is the number of parts of text in a format string without fields. Python starts a new one
// after each '{{' and '}}', and has the format string as it is when there is only one of them.
fn literals(format_string string) int {
	mut n := 0
	mut pending := false
	mut i := 0
	for i < format_string.len {
		c := format_string[i]
		if c != `{` && c != `}` {
			pending = true
			i++
			continue
		}
		if i + 1 < format_string.len && format_string[i + 1] == c {
			n++
			pending = false
			i += 2
			continue
		}
		// a field without a name
		if pending {
			n++
		}
		pending = false
		mut depth := 1
		i++
		for i < format_string.len && depth > 0 {
			if format_string[i] == `{` {
				depth++
			} else if format_string[i] == `}` {
				depth--
			}
			i++
		}
	}
	return if pending { n + 1 } else { n }
}

// Name is a field name: a key of the metadata, and what happens to its value.
struct Name {
	key     string
	numeric bool // Python has an int for it, which is no key of the metadata
	funcs   []Func
}

fn field_access(field expr.Field, a ParseArgs) !Func {
	fmt := parse_format_spec(field.spec, field.conversion, a.identity)!
	default := a.default

	if field.name.contains('|') {
		mut names := []Name{}
		for name in field.name.split('|') {
			names << parse_field_name(name)!
		}
		return fn [names, fmt, default] (kwdict Value) !Value {
			mut obj := value.none_
			mut found := false
			for name in names {
				obj = name.lookup(kwdict) or {
					obj = value.none_
					continue
				}
				if obj.truthy() {
					found = true
					break
				}
			}
			if !found && obj.is_none() {
				obj = default
			}
			return fmt(obj)!
		}
	}

	name := parse_field_name(field.name)!
	if name.funcs.len == 0 && !is_global(name.key) {
		return fn [name, fmt, default] (kwdict Value) !Value {
			return fmt(if !name.numeric && kwdict.has(name.key) {
				kwdict.get(name.key)
			} else {
				default
			})!
		}
	}
	return fn [name, fmt, default] (kwdict Value) !Value {
		return fmt(name.lookup(kwdict) or { default })!
	}
}

fn (n Name) lookup(kwdict Value) !Value {
	mut obj := if is_global(n.key) {
		global(n.key)
	} else if n.numeric {
		return new_error('KeyError', n.key)
	} else {
		kwdict.at(n.key)!
	}
	for func in n.funcs {
		obj = func(obj)!
	}
	return obj
}

fn is_global(name string) bool {
	return name in ['_env', '_lit', '_now', '_nul']
}

fn global(name string) Value {
	return match name {
		'_env' {
			v(os.environ())
		}
		'_lit' {
			literal
		}
		'_now' {
			now := time.now()
			v(value.new_datetime(now.year, now.month, now.day, now.hour, now.minute, now.second,
				now.nanosecond / 1000) or { value.invalid_datetime })
		}
		else {
			util.none_
		}
	}
}

// Literal is an object whose items are their own keys.
struct Literal {
	value.Plain
}

pub fn (l Literal) class_name() string {
	return 'Literal'
}

pub fn (l Literal) repr() string {
	return '<gallery_dl.formatter.Literal object>'
}

pub fn (l Literal) item(key Value) !Value {
	return key
}

const literal = value.native(&Literal{})

fn parse_format_spec(format_spec string, conversion_ string, identity bool) !Func {
	if conversion_ == '' {
		return build_format_func(format_spec, identity)!
	}
	convert := conversion(conversion_)!
	if format_spec == '' {
		return convert
	}
	fmt := build_format_func(format_spec, identity)!
	return fn [convert, fmt] (obj Value) !Value {
		return fmt(convert(obj)!)!
	}
}

fn parse_field_name(field_name string) !Name {
	if field_name == '' {
		return new_error('IndexError', 'string index out of range')
	}
	if field_name[0] == `'` {
		return Name{
			key:   '_lit'
			funcs: [item_getter(v(value.slice(field_name, 1, -1)))]
		}
	}

	first, rest := expr.split_field_name(field_name)!
	mut funcs := []Func{}
	for step in rest {
		funcs << if step.is_attr {
			attribute_getter(step.key.s)
		} else if step.key.is_str() {
			key_getter(step.key.s)!
		} else {
			// key is an integer
			item_getter(step.key)
		}
	}
	return Name{
		key:     first
		numeric: first != '' && first.bytes().all(it.is_digit())
		funcs:   funcs
	}
}

fn key_getter(key string) !Func {
	if key.contains(':') {
		if key[0] == `b` {
			return slice_getter(key[1..], true)!
		}
		return slice_getter(key, false)!
	}
	if key[0] == `-` {
		return item_getter(py_int(key)!)
	}
	return item_getter(v(key.trim('"\'')))
}

// item_getter is operator.itemgetter(key).
fn item_getter(key Value) Func {
	return fn [key] (obj Value) !Value {
		return expr.getitem(obj, key)!
	}
}

fn attribute_getter(key string) Func {
	if options().attributes_only {
		return fn [key] (obj Value) !Value {
			return expr.getattr(obj, key)!
		}
	}
	if key[0] == `-` || key.bytes().all(it.is_digit()) {
		if index := py_int(key) {
			return item_getter(index)
		}
	}
	return fn [key] (obj Value) !Value {
		return expr.getitem(obj, v(key)) or {
			if value.error_name(err) !in ['TypeError', 'KeyError'] {
				return err
			}
			return expr.getattr(obj, key)!
		}
	}
}

// slice_getter is what an index with colons does: '1:10:2'. A slice of bytes is one of the UTF-8
// form of a string.
fn slice_getter(indices string, of_bytes bool) !Func {
	parts := indices.split_nth(':', 3)
	mut locals := {
		'a': value.none_
		'b': value.none_
		'c': value.none_
	}
	for i, name in ['a', 'b', 'c'] {
		if i < parts.len && parts[i] != '' {
			locals[name] = py_int(parts[i])!
		}
	}
	if of_bytes {
		return python_func('x.encode("utf-8")[a:b:c].decode("utf-8", "ignore")', locals)!
	}
	return python_func('x[a:b:c]', locals)!
}

// python_func makes a function of a Python expression with `x`.
fn python_func(source string, locals map[string]Value) !Func {
	code := expr.compile(source, '<formatter>')!
	return fn [code, locals] (x Value) !Value {
		names := value.dict({
			'x': x
		})
		for name, y in locals {
			names.set(name, y)
		}
		return code.eval(names, util.globals)!
	}
}

fn py_int(s string) !Value {
	return value.parse_int(s, 10) or {
		return new_error('ValueError', 'invalid literal for int() with base 10: ${value.str_repr(s)}')
	}
}
