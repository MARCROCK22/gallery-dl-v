// The user's own Python code: modules for format strings, post processors and global names, Jinja
// templates, and yt-dlp. It runs in a python3 process, which starts when it is needed for the first
// time.
module python

import gallery_dl.value { Value, new_dict, v }

// ask calls one of the server's functions.
fn ask(name string, args ...Value) !Value {
	mut s := unsafe { python_server }
	return s.request(name, args)!
}

// Module is a Python module.
pub struct Module {
pub:
	object Value
}

// import_file imports a Python module from a filesystem path, or by its name.
pub fn import_file(path string) !Module {
	return Module{ask('import', v(path))!}
}

// load makes a module out of source code that is part of this program. It has the module
// gallery_dl.exception under the name `exception`, and import_file().
pub fn load(name string, source string) !Module {
	return Module{ask('load', v(name), v(source))!}
}

// keep makes Python able to call a function after the call that has the function as an argument.
pub fn keep(func Value) Value {
	mut s := unsafe { python_server }
	s.keep(func)
	return func
}

// release tells Python that an object of its own is not needed anymore.
pub fn release(object Value) ! {
	ask('release', object)!
}

// dump is a text that tells whether a value has changed: it is another one, then.
pub fn dump(x Value) string {
	mut codec := Codec{}
	return value.json_dumps(codec.encode(x))
}

// get is an attribute of the module, such as a function, which can be called like any other: but a
// list, dict or set that a function changes is changed in Python only when it is an argument.
pub fn (m Module) get(name string) !Value {
	return ask('getattr', m.object, v(name))!
}

// has tells whether the module has an attribute.
pub fn (m Module) has(name string) bool {
	m.get(name) or { return false }
	return true
}

// call calls a function of the module. The lists, dicts and sets in `args` have what the function
// leaves in them.
pub fn (m Module) call(name string, args []Value) !Value {
	return m.get(name)!.call_kw(args, value.none_)!
}

// names are all names of the module: its __dict__.
pub fn (m Module) names() !map[string]Value {
	return ask('vars', m.object)!.items()
}

// Template is a Jinja template.
pub struct Template {
	render Value
}

// jinja makes a Jinja template. `config` is the "jinja" option: environment, policies, filters and
// tests.
pub fn jinja(source string, config Value) !Template {
	template := ask('jinja', v(source), config)!
	return Template{ask('getattr', template, v('render'))!}
}

pub fn (t Template) render(kwdict Value) !Value {
	return t.render.call(kwdict)!
}

// Remote is an object of Python's that has no kind of its own here.
@[heap]
struct Remote {
	value.Plain
	number int
}

fn remote(number int, class_name string) Value {
	return value.native(&Remote{
		Plain:  value.Plain{
			type_: class_name
		}
		number: number
	})
}

fn (r Remote) object() Value {
	return remote(r.number, r.type_)
}

pub fn (r Remote) repr() string {
	x := ask('repr', r.object()) or { return '<${r.type_} object>' }
	return x.s
}

pub fn (r Remote) text() ?string {
	x := ask('str', r.object()) or { return none }
	return x.s
}

pub fn (r Remote) truthy() bool {
	x := ask('bool', r.object()) or { return true }
	return x.truthy()
}

pub fn (r Remote) len() !int {
	return int(ask('len', r.object())!.int())
}

pub fn (r Remote) iter() !Value {
	return ask('iter', r.object())!
}

pub fn (r Remote) same(o Value) bool {
	n := o.as_native() or { return false }
	return n is Remote && n.number == r.number
}

pub fn (r Remote) equals(o Value) bool {
	x := ask('eq', r.object(), o) or { return false }
	return x.truthy()
}

pub fn (r Remote) compare(o Value) ?int {
	if (ask('lt', r.object(), o) or { return none }).truthy() {
		return -1
	}
	if (ask('gt', r.object(), o) or { return none }).truthy() {
		return 1
	}
	return 0
}

pub fn (r Remote) hash_key() ?string {
	x := ask('key', r.object()) or { return none }
	return 'python ${x.int()}'
}

pub fn (r Remote) attr(name string) ?Value {
	return ask('getattr', r.object(), v(name)) or { return none }
}

pub fn (r Remote) item(key Value) !Value {
	return ask('getitem', r.object(), key)!
}

pub fn (r Remote) contains(e Value) !bool {
	return ask('contains', r.object(), e)!.truthy()
}

pub fn (r Remote) call(args []Value, kwargs Value) !Value {
	return ask('call', r.object(), value.tuple(args), kwargs.or_(new_dict()))!
}
