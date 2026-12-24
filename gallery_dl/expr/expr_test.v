module expr

import os
import gallery_dl.value { PyError, Value, v }

// The tables in testdata are what CPython makes of the same expressions: see
// tools/gen-expr-tests.py.

struct Table {
	cases []Value
	names &Expression
}

fn read_table(name string) !Table {
	// the table was made in UTC
	os.setenv('TZ', 'UTC', true)
	data := value.json_loads(os.read_file(os.join_path(os.dir(@FILE), 'testdata', name))!)!
	return Table{
		cases: data.get('cases').arr()
		names: compile(data.get('names').str(), '<names>')!
	}
}

// globals are the names of the table, new ones for every expression that can change them.
fn (t &Table) globals() !&Globals {
	mut g := new_globals()
	for name, x in t.names.eval(value.new_dict(), g)!.items() {
		g.names[name] = x
	}
	return g
}

fn without_address(s string) string {
	mut out := s
	for {
		i := out.index(' at 0x') or { return out }
		mut end := i + 6
		for end < out.len && out[end].is_hex_digit() {
			end++
		}
		out = out[..i] + out[end..]
	}
	return out
}

fn error_text(err IError) string {
	return if err is PyError {
		'${err.name.all_after_last('.')}: ${err.message}'
	} else {
		'V error: ${err.msg()}'
	}
}

fn shown(expected Value) string {
	return if expected.has('error') {
		expected.get('error').str()
	} else {
		expected.get('value').str()
	}
}

fn evaluate(source string, globals &Globals) string {
	e := compile(source, '<expr>') or { return error_text(err) }
	x := e.eval(value.new_dict(), globals) or { return error_text(err) }
	return without_address(x.repr())
}

fn test_eval() {
	table := read_table('eval.json')!
	mut failed := 0
	for c in table.cases {
		source := c.idx(0)!.str()
		expected := shown(c.idx(1)!)
		got := evaluate(source, table.globals()!)
		if got != expected {
			failed++
			println('${source}\n  expected ${expected}\n  got      ${got}')
		}
	}
	assert table.cases.len > 1900
	assert failed == 0
}

fn test_format() {
	table := read_table('format.json')!
	globals := table.globals()!
	mut failed := 0
	for c in table.cases {
		source := c.idx(0)!.str()
		spec := c.idx(1)!.str()
		expected := shown(c.idx(2)!)
		x := compile(source, '<expr>')!.eval(value.new_dict(), globals)!
		got := format_value(x, spec) or { error_text(err) }
		if got != expected {
			failed++
			println('format(${source}, ${value.str_repr(spec)})\n  expected ${expected}\n  got      ${got}')
		}
	}
	assert table.cases.len > 2200
	assert failed == 0
}

fn test_syntax() {
	table := read_table('syntax.json')!
	mut failed := 0
	for c in table.cases {
		source := c.idx(0)!.str()
		expected := c.idx(1)!.str()
		mut got := 'None'
		compile(source, '<filter>') or { got = error_text(err) }
		if got != expected {
			failed++
			println('${value.str_repr(source)}\n  expected ${expected}\n  got      ${got}')
		}
	}
	assert table.cases.len > 280
	assert failed == 0
}

// --------------------------------------------------------------------
// what the tables cannot have: local variables, globals, util.NONE

fn eval_with(source string, locals map[string]Value, globals &Globals) !Value {
	return compile(source, '<expr>')!.eval(value.dict(locals), globals)!
}

struct Stop {
	Error
}

fn (e Stop) msg() string {
	return 'stop'
}

fn test_upstream_compile_expression() {
	mut g := new_globals()
	g.names['abort'] = value.func('abort', fn (args []Value) !Value {
		return Stop{}
	})
	seven := compile('1 + 2 * 3', '<expr>')!
	assert seven.eval(value.new_dict(), g)!.int() == 7
	assert seven.eval(value.dict({
		'a': v(9)
	}), g)!.int() == 7
	sum := compile('a + b * c', '<expr>')!
	assert sum.eval(value.dict({
		'a': v(1)
		'b': v(2)
		'c': v(3)
	}), g)!.int() == 7
	assert sum.eval(value.dict({
		'a': v(9)
		'b': v(9)
		'c': v(9)
	}), g)!.int() == 90
	assert evaluate('', g) == 'SyntaxError: invalid syntax (<expr>, line 0)'
	assert evaluate('x++', g) == 'SyntaxError: invalid syntax (<expr>, line 1)'
	for source in ['1 and abort()', 'any(abort() for x in "ab")', '[abort()]',
		'sorted([2, 1], key=lambda x: abort())', 'f"{abort()}"', 'list(map(abort, [1]))',
		're.sub("a", lambda m: abort(), "a")', 'max([1, 2], key=lambda x: abort())'] {
		if x := eval_with(source, {}, g) {
			assert false, '${source}: ${x}'
		} else {
			assert err is Stop, source
		}
	}
	assert evaluate('a + b * c', g) == "NameError: name 'a' is not defined"
	assert evaluate('int.param', g) == "AttributeError: type object 'int' has no attribute 'param'"
}

fn test_default_none() {
	mut g := new_globals()
	g.default_none = true
	g.names['b'] = v(5)
	assert eval_with('b', {}, g)!.int() == 5
	assert evaluate('c', g) == "NameError: name 'c' is not defined"
	assert eval_with("len('abc')", {}, g)!.int() == 3
	assert eval_with("(lambda: len('abc'))()", {}, g)!.same(custom_none)
	assert eval_with('list(str(x) for x in (1, 2))', {}, g)!.repr() == '[None, None]'
	assert eval_with('c', {}, g) or { v(err.msg()) } == v("name 'c' is not defined")
	assert compile('a + b * c', '')!.eval(none_, g)!.same(custom_none)
	assert eval_with('a + b * c', {}, g)!.same(custom_none)
	assert evaluate('int.param', g) == "AttributeError: type object 'int' has no attribute 'param'"
}

fn test_define() {
	mut g := new_globals()
	g.names['f'] = define('f', 'a, b=2, *c', fn (a []Value) !Value {
		return value.tuple(a)
	})!
	assert evaluate('f(1)', g) == '(1, 2, ())'
	assert evaluate('f(1, 3, 4)', g) == '(1, 3, (4,))'
	assert evaluate('f(b=1, a=2)', g) == '(2, 1, ())'
	assert evaluate('f()', g) == "TypeError: f() missing 1 required positional argument: 'a'"
	assert evaluate('f(1, a=2)', g) == "TypeError: f() got multiple values for argument 'a'"
	assert evaluate('f(1, d=2)', g) == "TypeError: f() got an unexpected keyword argument 'd'"
	assert evaluate("std.collections.namedtuple('N', 'x y')(1)", g) == "TypeError: N.__new__() missing 1 required positional argument: 'y'"
}

fn test_scopes() {
	g := new_globals()
	locals := {
		'a': v(1)
		'l': v(['x', 'y'])
	}
	// the first iterable of a generator expression is evaluated outside of it
	assert eval_with('list(x for x in l)', locals, g)!.repr() == "['x', 'y']"
	assert eval_with('[x + str(a) for x in l]', locals, g)!.repr() == "['x1', 'y1']"
	assert eval_with('{x: a for x in l}', locals, g)!.repr() == "{'x': 1, 'y': 1}"
	assert eval_with('{a for x in l}', locals, g)!.repr() == '{1}'
	for source in ['list(a for x in l)', '(lambda: a)()', '[(lambda: a)() for x in l]',
		'list(1 for x in l if a)', 'list(1 for x in l for y in l)'] {
		if x := eval_with(source, locals, g) {
			assert false, '${source}: ${x}'
		} else {
			assert err.msg() == "name '${if source.contains('y in l') { 'l' } else { 'a' }}' is not defined"
		}
	}
	assert eval_with('(lambda b=a: b)()', locals, g)!.int() == 1
	assert eval_with('(lambda a: [a for x in "ab"])(3)', locals, g)!.repr() == '[3, 3]'
	assert eval_with('(lambda a: list(a for x in "ab"))(3)', locals, g)!.repr() == '[3, 3]'
	assert eval_with('locals()["a"]', locals, g)!.int() == 1
	assert eval_with('"re" in globals()', locals, g)!.truthy()
	assert eval_with('[x for x in l] and "x" in locals()', locals, g)!.repr() == 'False'
}

fn test_walrus() {
	g := new_globals()
	locals := value.dict({
		'a': v(1)
	})
	assert compile('(y := a + 1) * y', '<expr>')!.eval(locals, g)!.int() == 4
	assert locals.get('y').int() == 2
	assert compile('[(z := x) for x in "ab"] and z', '<expr>')!.eval(locals, g)!.str() == 'b'
	assert !locals.has('z')
	assert (g.names['z'] or { none_ }).str() == 'b'
	assert compile('(lambda: (w := 3) + w)()', '<expr>')!.eval(locals, g)!.int() == 6
	assert !locals.has('w') && 'w' !in g.names
}

fn test_recursion() {
	g := new_globals()
	for source in ['(lambda f: f(f))(lambda f: f(f))',
		'(lambda f: sorted([1, 2], key=lambda x: f(f)))(lambda f: sorted([1, 2], key=lambda x: f(f)))',
		'(lambda f: re.sub("a", lambda m: f(f), "a"))(lambda f: re.sub("a", lambda m: f(f), "a"))'] {
		assert evaluate(source, g) == 'RecursionError: maximum recursion depth exceeded', source
	}
	assert evaluate('(lambda f, n: f(f, n - 1) if n else "end")(lambda f, n: f(f, n - 1) if n else "end", 200)',
		g) == "'end'"
}

fn test_module_proxy() {
	g := new_globals()
	for source in ['std.os is std.os', 'std.os.path is std["os.path"]', 'std["os"] is std.os',
		'std["os"].path is std.os.path', 'std.os is not std.re', 'std.re is re'] {
		assert evaluate(source, g) == 'True', source
	}
	for source in ['std.abcdefghi', 'std["abcdefghi"]', 'std["abc.def.ghi"]', 'std["os.path2"]',
		'std.abcdefghi.foo(1)[2]'] {
		assert eval_with(source, {}, g)!.same(custom_none), source
	}
	assert evaluate('std.os.abc', g) == "AttributeError: module 'os' has no attribute 'abc'"
}

// test_custom_none is upstream's test_universal_none.
fn test_custom_none() {
	mut g := new_globals()
	g.names['obj'] = custom_none
	for source in ['not obj', 'obj == obj', 'obj == None', 'None == obj', 'obj != False', 'obj != 0',
		'obj != ""', 'len(obj) == 0', 'int(obj) == 0', 'hash(obj) == 0', 'str(obj) == str(None)',
		'repr(obj) == repr(None)', 'format(obj) == str(None)', 'format(obj, "%F") == str(None)',
		'obj.attr is obj', 'obj["key"] is obj', 'obj() is obj', 'obj(1, "a") is obj',
		'obj(foo="bar") is obj', 'iter(obj) is obj', 'obj < "foo"', 'obj <= None', 'not obj == 0',
		'not obj != obj', '123 > obj', '1.23 >= obj', 'not obj > 1', 'not obj >= 1',
		'{obj: 123}[obj] == 123', 'obj in {obj: 123}', '[1, 2, 3][obj] == 1',
		'bool(std.time.localtime(obj))', '[x for x in obj] == []', 'obj is not None', 'list(obj) == []',
		'f"{obj:>10}" == "None"', '"%s" % obj == "None"', 'next(obj, 5) == 5'] {
		assert evaluate(source, g) == 'True', source
	}
	for op in ['+', '-', '*', '@', '/', '//', '%', '<<', '>>', '&', '^', '|'] {
		for source in ['obj ${op} 123', '123 ${op} obj', 'obj ${op} obj', 'obj ${op} "a"',
			'[1] ${op} obj'] {
			assert eval_with(source, {}, g)!.same(custom_none), source
		}
	}
	for source in ['-obj', '+obj', '~obj', 'abs(obj)', '"a" + obj', '"a" * obj', 'obj.a.b[1:2](3)'] {
		assert eval_with(source, {}, g)!.same(custom_none), source
	}
	assert value.json_dumps(custom_none) == 'null'
	assert evaluate('obj ** 2', g) == "TypeError: unsupported operand type(s) for ** or pow(): 'CustomNone' and 'int'"
}

struct Path {
	dir string
}

fn (p Path) str() string {
	return p.dir
}

fn (p Path) attr(name string) ?Value {
	return if name == 'directory' { v(p.dir) } else { none }
}

fn test_object() {
	mut g := new_globals()
	g.names['path'] = value.object(Path{'/tmp/a'})
	assert evaluate('path.directory', g) == "'/tmp/a'"
	assert evaluate('path["directory"]', g) == "'/tmp/a'"
	assert evaluate('str(path) + f"{path}|{path:>7}"', g) == "'/tmp/a/tmp/a| /tmp/a'"
	assert evaluate('path.other', g) == "AttributeError: 'object' object has no attribute 'other'"
	assert evaluate('path["other"]', g) == "KeyError: 'other'"
	assert evaluate('std.os.path.join(path, "b")', g) == "'/tmp/a/b'"
}

// test_formatter has the expressions of the tests of upstream's formatter.
fn test_formatter() {
	g := new_globals()
	locals := {
		'a':    v('hElLo wOrLd')
		'name': v('Name')
	}
	assert eval_with("name * 2 + ' ' + a", locals, g)!.str() == 'NameName hElLo wOrLd'
	assert eval_with('f"""{a}"""', locals, g)!.str() == 'hElLo wOrLd'
	assert eval_with('f"""{name}{name} {a}"""', locals, g)!.str() == 'NameName hElLo wOrLd'
	assert eval_with('f"""foo-\'"{a.upper()}"\'-bar"""', locals, g)!.str() == 'foo-\'"HELLO WORLD"\'-bar'
}

fn test_parse_format() {
	fields := parse_format('a{{b{0.x[y]!r:>{w}}}}c{}')!
	assert fields.len == 2
	assert fields[0] == Field{
		text:       'a{b'
		has_field:  true
		name:       '0.x[y]'
		spec:       '>{w}'
		conversion: 'r'
	}
	assert fields[1] == Field{
		text:      '}c'
		has_field: true
	}
	first, steps := split_field_name('0.x[y][12].z')!
	assert first == '0'
	assert steps.map(it.is_attr) == [true, false, false, true]
	assert steps.map(it.key.repr()) == ["'x'", "'y'", '12', "'z'"]
}

fn test_is_subclass() {
	assert is_subclass('FileNotFoundError', 'OSError')
	assert is_subclass('KeyError', 'Exception')
	assert !is_subclass('KeyboardInterrupt', 'Exception')
	assert !is_subclass('OSError', 'FileNotFoundError')
}

fn test_invalid_date() ! {
	date := v(value.invalid_datetime)
	assert format_value(date, '')! == '[Invalid DateTime]'
	assert format_value(date, '%Y-%m-%d')! == '[Invalid DateTime]'
	locals := {
		'd': date
	}
	assert eval_with("d.strftime('%Y-%m-%d')", locals, new_globals())!.str() == '1-01-01'
}
