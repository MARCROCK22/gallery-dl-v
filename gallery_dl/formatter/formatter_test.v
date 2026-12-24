module formatter

import os
import time
import gallery_dl.config
import gallery_dl.expr
import gallery_dl.logging
import gallery_dl.re
import gallery_dl.util
import gallery_dl.value { Value, v }

// The table is what upstream does: see tools/gen-formatter-tests.py.
fn table() !Value {
	return value.json_loads(os.read_file(os.join_path(os.dir(@FILE), 'testdata', 'formatter.json'))!)!
}

fn metadata(t Value) !Value {
	return expr.compile(t.get('names').str(), 'names')!.eval(value.new_dict(), util.globals)!
}

const dir = os.join_path(os.temp_dir(), 'gallery-dl-formatter-test-${os.getpid()}')

fn testsuite_begin() {
	logging.root().handlers.clear()
	os.mkdir_all(dir)!
	os.setenv('PYTHONPATH', dir, true)
}

fn testsuite_end() {
	os.rmdir_all(dir) or {}
}

fn test_table() {
	t := table()!
	names := metadata(t)!
	mut wrong := []string{}
	for case in t.get('cases').arr() {
		format_string := case.idx(0)!.str()
		default := if case.idx(1)! == v('NONE') { util.none_ } else { case.idx(1)! }
		name, expected := case.idx(3)!.str(), case.idx(4)!.str()

		mut got_name, mut got := 'ok', ''
		if x := apply(format_string, names, default, case.idx(2)!.truthy()) {
			got = x.repr()
		} else {
			got_name, got = value.error_name(err), err.msg()
		}
		if got_name != name || got != expected {
			wrong << '${value.str_repr(format_string)} ${case.idx(1)!} ${case.idx(2)!}:\n  ${name} ${expected}\n  ${got_name} ${got}'
		}
	}
	println(wrong.join('\n'))
	assert wrong.len == 0
}

fn apply(format_string string, names Value, default Value, identity bool) !Value {
	return parse(format_string, default: default, identity: identity)!.format_map(names)!
}

fn result(format_string string) !string {
	return apply(format_string, metadata(table()!)!, value.none_, false)!.repr()
}

fn with_options(separator string, format_string string) !string {
	mut o := options()
	o.separator = separator
	o.cache.clear()
	defer {
		o.separator = '/'
		o.cache.clear()
	}
	return result(format_string)!
}

fn test_separator() {
	assert with_options('|', '{a:Rh|C|RE|e|RL|l|}')! == "'Cello wOrld'"
	assert with_options('|', '{d[b]!s:R1|Q|R2|A|R0|Y|}')! == "'Y'"

	assert with_options('##', '{l:J-##Rb##E##}')! == "'a-E-c'"
	assert with_options('##', '{l:J-##[1:-1]}')! == "'-b-'"

	assert with_options('\0', '{d[a]:?<\0>\0L1\0too long\0}')! == "'<too long>'"
	assert with_options('\0', '{d[c]:?<\0>\0L5\0too long\0}')! == "''"

	assert with_options('?', '{ds:D%Y-%m-%dT%H:%M:%S%z?%Y%m%d}')! == "'20100101'"
}

fn test_attributes_only() {
	mut o := options()
	o.attributes_only = true
	defer {
		o.attributes_only = false
		o.cache.clear()
	}
	assert result('{dt.year} ')! == "'2010 '"
	assert result('{d.a} ')! == "'None '"
}

fn test_globals_env() {
	os.setenv('FORMATTER_TEST', 'hElLo wOrLd', true)
	assert result('{_env[FORMATTER_TEST]}')! == "'hElLo wOrLd'"
	assert result('{_env[FORMATTER_TEST]!l}')! == "'hello world'"
	assert result('{z|_env[FORMATTER_TEST]}')! == "'hElLo wOrLd'"
}

fn test_globals_now() {
	out1 := result('{_now}')!
	assert re.re(r"^'\d{4}-\d\d-\d\d \d\d:\d\d:\d\d(\.\d+)?'$").match_(out1) != none
	now := time.now()
	assert result('{_now:%Y%m%d}')! == "'${now.year}${now.month:02}${now.day:02}'"
	assert result('{z|_now:%Y}')! == "'${now.year}'"
	time.sleep(time.millisecond)
	assert result('{_now}')! != out1
}

fn test_specifier_offset_local() {
	for name, date in {
		'dt':     time.Time{
			year:  2010
			month: 1
			day:   1
		}
		'dt_dst': time.Time{
			year:  2010
			month: 6
			day:   1
		}
	} {
		local := time.unix(date.unix()).local()
		expected := "'${local.format_ss()}'"
		assert result('{${name}:O}')! == expected
		assert result('{${name}:Olocal}')! == expected
	}
}

fn test_template() {
	path := os.join_path(dir, 'tpl')
	os.write_file(path + '1', '{a}')!
	assert result('\fT ${path}1')! == "'hElLo wOrLd'"
	os.write_file(path + '2', '{a!u:Rh/C/}\nFooBar')!
	assert result('\fT ${path}2')! == "'HELLO WORLD\\nFooBar'"

	assert result('\fTF ${path}1')! == "'hElLo wOrLd'"
	os.write_file(path + '3', 'foo-\'"{a.upper()}"\'-bar')!
	assert result('\fTF ${path}3')! == '\'foo-\\\'"HELLO WORLD"\\\'-bar\''

	for kind in ['T', 'TF', 'TJ'] {
		if _ := parse('\f${kind} /') {
			assert false
		} else {
			assert value.error_name(err) == 'IsADirectoryError'
		}
	}
}

fn error_of(format_string string) string {
	result(format_string) or { return value.error_name(err) }
	return ''
}

fn test_jinja() {
	assert result('\fJ {{a}}')! == "'hElLo wOrLd'"
	assert result('\fJ {{name}}{{name}} {{a}}')! == "'NameName hElLo wOrLd'"
	assert result('\fJ foo-\'"{{a | upper}}"\'-bar')! == '\'foo-\\\'"HELLO WORLD"\\\'-bar\''

	path := os.join_path(dir, 'jinja')
	os.write_file(path + '1', '{{a}}')!
	assert result('\fTJ ${path}1')! == "'hElLo wOrLd'"
	os.write_file(path + '2', 'foo-\'"{{a | upper}}"\'-bar')!
	assert result('\fTJ ${path}2')! == '\'foo-\\\'"HELLO WORLD"\\\'-bar\''
}

fn test_jinja_options() {
	path := os.join_path(dir, 'jinja_filters.py')
	config.set([]string{}, 'jinja', value.dict({
		'environment': value.dict({
			'variable_start_string': v('(((')
			'variable_end_string':   v(')))')
			'keep_trailing_newline': v(true)
		})
		'filters':     v(path)
	}))
	defer {
		config.clear()
	}
	os.write_file(path, r'
import re

def datetime_format(value, format="%H:%M %d-%m-%y"):
    return value.strftime(format)

def sanitize(value):
    return re.sub(r"\s+", " ", value.strip())

__filters__ = {
    "dt_fmt": datetime_format,
    "sanitize_whitespace": sanitize,
}
')!
	template := os.join_path(dir, 'jinja_template.txt')
	os.write_file(template, r'Present Day  is ((( dt | dt_fmt("%B %d, %Y") )))
Present Time is ((( dt | dt_fmt("%H:%M:%S") )))

Hello ((( s | sanitize_whitespace ))).
I hope there is enough "(((S|sanitize_whitespace)))" for you.
')!
	assert apply('\fTJ ${template}', metadata(table()!)!, value.none_, false)!.str() == 'Present Day  is January 01, 2010
Present Time is 00:00:00

Hello SPACE.
I hope there is enough "S P A C E" for you.
'
}

fn test_module() {
	path := os.join_path(dir, 'testmod.py')
	os.write_file(path, r'
def gentext(kwdict):
    name = kwdict.get("Name") or kwdict.get("name") or "foo"
    return "<{title1}< by {}".format(name, **kwdict)

def lengths(kwdict):
    a = 0
    for k, v in kwdict.items():
        if k == k.lower() and k[0] != "_":
            try:
                a += len(v)
            except TypeError:
                pass
    return format(a)

def noarg():
    return ""
'.replace('<', "'"))!
	for name in ['testmod', path] {
		assert result('\fM ${name}:gentext')! == '"\'Title\' by Name"'
		assert result('\fM ${name}:lengths')! == "'139'"
	}
	assert error_of('\fM testmod:missing') == 'AttributeError'
	assert error_of('\fM missing:missing') in ['ImportError', 'ModuleNotFoundError']
	assert error_of('\fM testmod:noarg') == 'TypeError'
}
