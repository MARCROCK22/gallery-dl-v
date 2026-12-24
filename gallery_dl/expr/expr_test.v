module expr

import os
import gallery_dl.value { PyError, Value }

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
	return if err is PyError { '${err.name}: ${err.message}' } else { 'V error: ${err.msg()}' }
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
		message := c.idx(1)!
		expected := if message.is_none() { 'None' } else { 'SyntaxError: ' + message.str() }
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
