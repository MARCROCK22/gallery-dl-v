// The parts of upstream's test/test_util.py, test_formatter.py and test_postprocessor.py that run
// Python code, and tests of the way of values to Python and back
module python

import os
import time
import gallery_dl.exception
import gallery_dl.expr
import gallery_dl.interrupt
import gallery_dl.logging
import gallery_dl.util
import gallery_dl.value { Value, dict, new_dict, new_list, v }

const dir = os.join_path(os.vtmp_dir(), 'python_test_${os.getpid()}')

fn testsuite_begin() {
	os.mkdir_all(dir)!
	os.setenv('PYTHONPATH', dir, true)
	os.write_file(os.join_path(dir, 'testmod.py'), '
def echo(x, *args, **kwargs):
    return x

def representation(x):
    return repr(x)

def gentext(kwdict):
    name = kwdict.get("Name") or kwdict.get("name") or "foo"
    return "\'{title1}\' by {}".format(name, **kwdict)

def noarg():
    return ""
')!
}

fn testsuite_end() {
	os.rmdir_all(dir)!
}

// write_file writes a Python file into a directory of its own: Python does not see a new file in a
// directory that it has looked at a moment ago.
fn write_file(name string, source string) string {
	path := os.join_path(dir, name, name + '.py')
	os.mkdir_all(os.dir(path)) or { panic(err) }
	os.write_file(path, source) or { panic(err) }
	return path
}

fn write_module(name string, source string) Module {
	return import_file(write_file(name, source)) or { panic('${name}: ${err}') }
}

fn message(err IError) string {
	return '${exception.name(err)}: ${err.msg()}'
}

fn test_import_file() {
	module_ := import_file('datetime')!
	assert module_.get('__name__')! == v('datetime')

	m := write_module('module_test', '
import datetime
key = "foobar"
value = 123
')
	assert m.get('__name__')! == v('module_test')
	assert m.get('key')! == v('foobar')
	assert m.get('value')! == v(123)
	assert m.get('datetime')!.same(module_.object)
	names := m.names()!
	assert names['value'] or { value.none_ } == v(123)
	assert '__name__' in names

	import_file('missing-module') or {
		assert message(err) == "ModuleNotFoundError: No module named 'missing_module'"
		return
	}
	assert false
}

fn test_syntax_error() {
	import_file(write_file('bad', 'x = = 1\n')) or {
		assert message(err) == 'SyntaxError: invalid syntax (bad.py, line 1)'
		return
	}
	assert false
}

fn test_custom_globals() {
	kwdict := dict({
		'v': v('foobar')
	})
	result := v('8843d7f92416211de9ebb963ff4ce28125932878')
	m := write_module('module_sha1', '
import hashlib
def hash(value):
    return hashlib.sha1(value.encode()).hexdigest()
')
	mut f := util.compile_expression_raw('hash(v)', globals: &expr.Globals{ names: m.names()! })!
	assert f(kwdict)! == result

	util.update_globals(m.names()!)
	f = util.compile_expression('hash(v)')!
	assert f(kwdict)! == result
}

// test_postprocessor is PythonTest of upstream's test_postprocessor.py.
fn test_postprocessor() {
	m := write_module('module', '
def calc(kwdict):
    kwdict["_result"] = kwdict["_value"] * 2
')
	kwdict := dict({
		'_value': v(12)
	})
	assert m.call('calc', [kwdict])! == value.none_
	assert kwdict.repr() == "{'_value': 12, '_result': 24}"

	f := import_file('module')!.get('calc')!
	assert f.type_name() == 'function'
	kwdict.set('_value', 123)
	f.call(kwdict)!
	assert kwdict.get('_result') == v(246)
}

// test_formatter is test_module() of upstream's test_formatter.py.
fn test_formatter() {
	kwdict := dict({
		'title1': v('Title')
		'name':   v('Name')
	})
	m := import_file('testmod')!
	assert m.call('gentext', [kwdict])! == v("'Title' by Name")
	assert import_file(os.join_path(dir, 'testmod.py'))!.call('gentext', [kwdict])! == v("'Title' by Name")
	if x := m.call('noarg', [kwdict]) {
		assert false, x.str()
	} else {
		assert message(err) == 'TypeError: noarg() takes 0 positional arguments but 1 was given'
	}
	assert m.has('noarg')
	assert !m.has('missing')
	m.get('missing') or {
		assert message(err) == "AttributeError: module 'testmod' has no attribute 'missing'"
		return
	}
	assert false
}

fn test_values() {
	m := import_file('testmod')!
	names := expr.new_globals()
	for source in ['None', 'True', '-5', '123456789012345678901234567890', '1.5', '1e300', '-0.0',
		"float('inf')", "''", '\'aä\\U0001f600\\0"\\n\'', "'\\ud800'", 'b"\\x00\\xff"', '[]',
		"[1, [2, 'a'], {}]", "{'a': {'b': [None]}, 1: 2, (1, 2): 3, None: 4, '\$': 5, '@': 6}",
		'()', '(1,)', "((), ['a'])", 'set()', '{1}', "frozenset({'a'})", 'datetime(2010, 1, 1)',
		'datetime(2010, 1, 2, 3, 4, 5, 678)', 'timedelta(-1, 5, 7)',
		"std.collections.namedtuple('N', 'x y')(1, [2])",
		"datetime.strptime('2010-01-01 +0230', '%Y-%m-%d %z')"] {
		x := expr.compile(source, '')!.eval(new_dict(), names)!
		assert m.call('representation', [x])! == v(x.repr()), source
		y := m.call('echo', [value.tuple([x])])!
		assert y.repr() == '(${x.repr()},)', source
		assert y.idx(0)!.type_name() == x.type_name()
	}
}

fn test_none() {
	m := write_module('none_test', '
def test(x, date):
    assert not x and x == None and x.a["b"](1) is x and len(x) == 0 and str(x) == "None"
    assert x < 5 and 5 > x and list(x) == [] and x + 1 is x and hash(x) == 0
    assert not date and f"{date} {date!s}" == "[Invalid DateTime] [Invalid DateTime]"
    return [x, date]
')
	res := m.call('test', [value.custom_none, v(value.invalid_datetime)])!
	assert res.idx(0)!.same(value.custom_none)
	assert res.idx(1)!.datetime().invalid
}

// test_identity: a list, dict, function or object of Python's comes back as the same one.
fn test_identity() {
	m := import_file('testmod')!
	x := new_list()
	f := value.func('f', fn (args []Value) !Value {
		return v(1)
	})
	y := m.call('echo', [v([x, x, f])])!
	assert y.idx(0)!.same(x) && y.idx(1)!.same(x) && y.idx(2)!.same(f)
	z := m.call('echo', [value.tuple([x])])!
	assert z.idx(0)!.same(x)
	echo := m.get('echo')!
	assert echo.same(m.call('echo', [echo])!)
	assert echo.call_kw([v(1), v(2)], dict({
		'a': v(3)
	}))! == v(1)
}

fn test_changes() {
	m := write_module('changes', '
def change(kwdict, seen):
    user = kwdict["user"]
    user["name"] = "x"
    user["posts"].append({"id": 3, "user": user})
    kwdict["again"] = user["posts"]
    kwdict["new"] = new = {"a": [1, 2]}
    kwdict["new2"] = [new, new]
    del kwdict["old"]
    kwdict[5] = b"bytes"
    seen.add("y")
    return new

def order(d):
    d["a"] = d.pop("a")

def fail(d):
    d["a"] = 1
    raise ValueError("no")

def same(d):
    d["n"] = [d]
')
	posts := v([v(1), v(2)])
	user := dict({
		'name':  v('u')
		'posts': posts
	})
	callback := value.func('callback', fn (args []Value) !Value {
		return v(1)
	})
	kwdict := dict({
		'old':       v(1)
		'user':      user
		'_callback': callback
	})
	seen := value.new_set([v('x')])!
	res := m.call('change', [kwdict, seen])!

	assert v(kwdict.key_values()).repr() == "['user', '_callback', 'again', 'new', 'new2', 5]"
	assert kwdict.get('user').same(user)
	assert user.get('name') == v('x')
	assert user.get('posts').same(posts)
	assert posts.len() == 3
	assert posts.idx(2)!.get('user').same(user)
	assert kwdict.get('again').same(posts)
	assert kwdict.get('_callback').same(callback)
	assert res.repr() == "{'a': [1, 2]}"
	assert kwdict.get('new').same(res)
	assert kwdict.get('new2').idx(1)!.same(res)
	assert seen == value.new_set([v('x'), v('y')])!

	order := dict({
		'a': v(1)
		'b': v(2)
	})
	m.call('order', [order])!
	assert order.keys() == ['b', 'a']

	failed := new_dict()
	if x := m.call('fail', [failed]) {
		assert false, x.str()
	} else {
		assert message(err) == 'ValueError: no'
	}
	assert failed.get('a') == v(1)

	own := new_dict()
	for _ in 0 .. 2 {
		m.call('same', [own])!
		assert own.get('n').idx(0)!.same(own)
	}
}

fn raised_by(m Module, source string) string {
	x := m.call('run', [v(source)]) or { return message(err) }
	return 'no error: ${x}'
}

fn test_exceptions() {
	m := write_module('exceptions', '
from gallery_dl import exception

class Own(Exception):
    pass

class Stop(exception.StopExtraction):
    pass

def run(source):
    exec(source, globals())
')
	for source, result in {
		'{}["a"]':                                  "KeyError: 'a'"
		'raise Own("a", 1)':                        "Own: ('a', 1)"
		'raise ValueError':                         'ValueError: '
		'open("/missing")':                         "FileNotFoundError: [Errno 2] No such file or directory: '/missing'"
		'raise exception.AbortExtraction("text")':  'AbortExtraction: text'
		'raise exception.TerminateExtraction()':    'TerminateExtraction: '
		'raise exception.NotFoundError("user")':    'NotFoundError: Requested user could not be found'
		'raise exception.AuthorizationError()':     'AuthorizationError: Insufficient privileges to access this resource'
		'raise exception.StopDownload()':           'StopDownload: '
		'raise exception.FilterError(KeyError(1))': 'FilterError: Evaluating filter expression failed (KeyError: 1)'
	} {
		assert raised_by(m, source) == result, source
	}

	for source, target in {
		'raise exception.StopExtraction':      ['', '1']
		'raise Stop(3)':                       ['', '3']
		'raise exception.StopExtraction("a")': ['a', '128']
	} {
		m.call('run', [v(source)]) or {
			e := exception.get(err)?
			assert e.kind == .stop
			assert [e.target, e.depth.str()] == target, source
			continue
		}
		assert false, source
	}

	for source, status in {
		'raise SystemExit':          0
		'import sys; sys.exit(5)':   5
		'raise SystemExit("error")': 1
	} {
		m.call('run', [v(source)]) or {
			assert err is exception.Exit, source
			assert err.code() == status, source
			continue
		}
		assert false, source
	}
}

fn test_objects() {
	m := write_module('objects', '
import pathlib

class Box():
    kind = "box"

    def __init__(self, *items, name="b"):
        self.items = items
        self.name = name

    def __repr__(self):
        return f"<{self.name}>"

    def __str__(self):
        return self.name

    def __len__(self):
        return len(self.items)

    def __iter__(self):
        return iter(self.items)

    def __getitem__(self, key):
        return self.items[key]

    def __contains__(self, item):
        return item in self.items

    def __eq__(self, other):
        return isinstance(other, Box) and self.items == other.items

    def __hash__(self):
        return hash(self.items)

    def __lt__(self, other):
        return self.items < other.items

    def __gt__(self, other):
        return self.items > other.items

    def join(self, sep, end=""):
        return sep.join(self.items) + end

def numbers(n):
    yield from range(n)

box = Box("a", "b")
path = pathlib.Path("/a/b.c")
')
	names := &expr.Globals{
		names: m.names()!
	}
	for source, result in {
		'box':                                                          '<b>'
		'str(box)':                                                     "'b'"
		'f"{box} {box!r}"':                                             "'b <b>'"
		'len(box), bool(box), bool(Box())':                             '(2, True, False)'
		'list(box), [x for x in box], box[1]':                          "(['a', 'b'], ['a', 'b'], 'b')"
		"'a' in box, 'c' in box":                                       '(True, False)'
		'box.kind, box.join("-"), box.join("-", end="!")':              "('box', 'a-b', 'a-b!')"
		'Box("a", "b", name="c")':                                      '<c>'
		'Box("a", "b") == box, Box("a") == box, box is box':            '(True, False, True)'
		'Box("a") < box, box < Box("a")':                               '(True, False)'
		'len({box, Box("a", "b"), Box("c")}), {box: 1}[Box("a", "b")]': '(2, 1)'
		'getattr(box, "missing", 5), box.name':                         "(5, 'b')"
		'path.name, path.parent.name, str(path)':                       "('b.c', 'a', '/a/b.c')"
		'list(numbers(3)), sum(numbers(4)), next(numbers(1))':          '([0, 1, 2], 6, 0)'
	} {
		x := expr.compile(source, '')!.eval(new_dict(), names)!
		assert x.repr() == result, source
	}
	for source, result in {
		'box[5]':           'IndexError: tuple index out of range'
		'box()':            "TypeError: 'Box' object is not callable"
		'next(numbers(0))': 'StopIteration: '
		'len(path)':        "TypeError: object of type 'PosixPath' has no len()"
	} {
		expr.compile(source, '')!.eval(new_dict(), names) or {
			assert message(err) == result, source
			continue
		}
		assert false, source
	}
}

@[heap]
struct Lines {
mut:
	a []string
}

fn test_output_and_logging() {
	mut lines := &Lines{}
	mut root := logging.root()
	handlers := root.handlers.clone()
	level := root.level
	defer {
		root.handlers = handlers
		root.level = level
	}
	root.level = logging.info
	root.handlers = [
		&logging.Handler{
			format: fn (r &logging.Record) !string {
				return '${r.name} ${r.levelname} ${r.message}'
			}
			write:  fn [mut lines] (s string) ! {
				lines.a << s
			}
		},
	]
	m := write_module('logs', '
import sys
import logging
log = logging.getLogger("user")

def run():
    print("on stdout")
    print("on stderr", file=sys.stderr)
    log.debug("debug")
    log.info("%s %d", "info", 5)
    try:
        1/0
    except Exception:
        log.exception("failed")
    return "done"
')
	assert m.call('run', [])! == v('done')
	assert lines.a.len == 2
	assert lines.a[0].trim_space() == 'user info info 5'
	assert lines.a[1].starts_with('user error failed\nTraceback (most recent call last):\n')
	assert lines.a[1].trim_space().ends_with('\nZeroDivisionError: division by zero')
}

const metadata = dict({
	'a':    v('hElLo wOrLd')
	'name': v('Name')
	's':    v(' \n\r\tSPACE    ')
	'S':    v(' \n\r\tS  P         A\tC\nE    ')
	'dt':   v(value.DateTime{
		year: 2010
	})
})

fn rendered(source string, config Value) string {
	template := jinja(source, config) or { return message(err) }
	res := template.render(metadata) or { return message(err) }
	return res.s
}

// has_jinja tells whether jinja2 is installed, which it is in CI.
fn has_jinja() bool {
	import_file('jinja2') or {
		jinja('', value.none_) or {
			assert message(err) == "ModuleNotFoundError: No module named 'jinja2'"
			eprintln('skipped: no jinja2')
			return false
		}
		assert false
	}
	return true
}

fn test_jinja() {
	if !has_jinja() {
		return
	}
	assert rendered('{{a}}', value.none_) == 'hElLo wOrLd'
	assert rendered('{{name}}{{name}} {{a}}', value.none_) == 'NameName hElLo wOrLd'
	assert rendered('foo-\'"{{a | upper}}"\'-bar', new_dict()) == 'foo-\'"HELLO WORLD"\'-bar'
	assert rendered('{{a', value.none_).starts_with('TemplateSyntaxError: ')
	assert rendered('{{a.b.c}}', value.none_) == "UndefinedError: 'str object' has no attribute 'b'"
}

fn test_jinja_opts() {
	if !has_jinja() {
		return
	}
	filters := write_file('jinja_filters', '
import re

def datetime_format(value, format="%H:%M %d-%m-%y"):
    return value.strftime(format)

def sanitize(value):
    return re.sub(r"\\s+", " ", value.strip())

__filters__ = {
    "dt_fmt": datetime_format,
    "sanitize_whitespace": sanitize,
}
')
	tests := write_file('jinja_tests', '
def loud(value):
    return value.isupper()
')

	config := dict({
		'environment': dict({
			'variable_start_string': v('(((')
			'variable_end_string':   v(')))')
			'keep_trailing_newline': v(true)
		})
		'policies':    dict({
			'truncate.leeway': v(0)
		})
		'filters':     v(filters)
		'tests':       v(tests)
	})
	assert rendered('Present Day  is ((( dt | dt_fmt("%B %d, %Y") )))
Present Time is ((( dt | dt_fmt("%H:%M:%S") )))

Hello ((( s | sanitize_whitespace ))).
I hope there is enough "(((S|sanitize_whitespace)))" for you.
', config) == 'Present Day  is January 01, 2010
Present Time is 00:00:00

Hello SPACE.
I hope there is enough "S P A C E" for you.
'
	assert rendered('((( a is loud ))) ((( "A" is loud )))', config) == 'False True'
	assert rendered('((( "abcdef" | truncate(5) )))', config) == 'ab...'
}

fn test_no_python() {
	path := os.getenv('PATH')
	defer {
		os.setenv('PATH', path, true)
	}
	os.setenv('PATH', dir, true)
	mut s := &Server{}
	s.request('import', [v('os')]) or {
		assert message(err) == 'ImportError: python3 is needed to run Python code, and it is not installed'
		return
	}
	assert false
}

fn test_python_ends() {
	mut s := &Server{}
	module_ := s.request('import', [v('os')])!
	f := s.request('getattr', [module_, v('_exit')])!
	for _ in 0 .. 2 {
		s.request('call', [f, value.tuple([v(3)]), new_dict()]) or {
			assert message(err) == 'RuntimeError: python3 has ended with status 3'
			continue
		}
		assert false
	}
}

fn test_calls() {
	m := write_module('calls', '
import threading

def call(func, *args):
    return func(*args)

def catch(func):
    try:
        func()
    except (KeyError, OSError) as exc:
        return f"{exc.__class__.__name__} {exc}"
    except SystemExit:
        return "exit"

def catch_all(func):
    try:
        func()
    except Exception as exc:
        return f"{exc.__class__.__name__} {exc}"

def threads(func, count):
    res = [None] * count
    def run(i):
        res[i] = [func(i, n) for n in range(20)]
    threads = [threading.Thread(target=run, args=(i,)) for i in range(count)]
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join()
    return res

def store(func):
    global stored
    stored = func

def call_stored(x):
    return stored(x)
')
	add := value.func('add', fn (args []Value) !Value {
		return v([args[0], v(args[1].int() + 1)])
	})
	assert m.call('call', [add, dict({
		'a': v(1)
	}), v(2)])!.repr() == "[{'a': 1}, 3]"

	// the function calls Python in turn, which calls it again
	countdown := value.func('countdown', fn [m] (args []Value) !Value {
		if args[1].int() == 0 {
			return v('done')
		}
		return v([args[1], m.call('call', [args[0], args[0], v(args[1].int() - 1)])!])
	})
	assert m.call('call', [countdown, countdown, v(3)])!.repr() == "[3, [2, [1, 'done']]]"

	multiply := value.func('multiply', fn (args []Value) !Value {
		return v(args[0].int() * args[1].int())
	})
	results := m.call('threads', [multiply, v(8)])!
	for i in 0 .. 8 {
		for n in 0 .. 20 {
			assert results.idx(i)!.idx(n)! == v(i * n)
		}
	}

	m.call('store', [multiply])!
	if x := m.call('call_stored', [v(1)]) {
		assert false, x.str()
	} else {
		assert message(err) == "TypeError: 'NoneType' object is not callable"
	}
	m.call('store', [keep(value.func('kept', fn (args []Value) !Value {
		return v(args[0].int() * 2)
	}))])!
	for i in 0 .. 3 {
		assert m.call('call_stored', [v(i)])! == v(i * 2)
	}
}

fn failing(err IError) Value {
	return value.func('failing', fn [err] (_ []Value) !Value {
		return err
	})
}

// test_errors_of_calls: an error goes through Python and stays the same one.
fn test_errors_of_calls() {
	m := import_file('calls')!
	stop := exception.stop('user')
	for error_ in [stop, exception.exit(3), value.new_error('KeyError', 'a'), error('text')] {
		m.call('call', [failing(error_)]) or {
			assert exception.name(err) == exception.name(error_)
			assert err.msg() == error_.msg()
			if e := exception.get(err) {
				assert e.target == 'user' && e.depth == 128
			}
			continue
		}
		assert false, error_.msg()
	}
	assert m.call('catch', [failing(value.new_error('KeyError', 'a'))])! == v("KeyError 'a'")
	assert m.call('catch', [failing(value.os_error(2, '/a'))])! == v("FileNotFoundError [Errno 2] No such file or directory: '/a'")
	assert m.call('catch', [failing(exception.exit(3))])! == v('exit')
	assert m.call('catch_all', [failing(exception.abort('text'))])! == v('AbortExtraction text')
	assert m.call('catch_all', [failing(value.new_error('Unknown', 'text'))])! == v('RuntimeError text')
	assert m.call('catch_all', [failing(value.new_error('KeyboardInterrupt', ''))]) or {
		v(message(err))
	} == v('KeyboardInterrupt: ')
}

fn test_traceback() {
	m := write_module('tracebacks', '
class Own(Exception):
    pass

def outer(cls):
    inner(cls)

def inner(cls):
    raise cls("text")
')
	m.call('outer', [m.get('Own')!]) or {
		assert err is value.PyError
		if err is value.PyError {
			assert err.package == 'tracebacks'
			lines := err.traceback.split_into_lines()
			assert lines[0] == 'Traceback (most recent call last):'
			assert lines.last() == 'tracebacks.Own: text'
			assert err.traceback.contains(', line 6, in outer\n    inner(cls)\n')
			assert err.traceback.contains(', line 9, in inner\n    raise cls("text")\n')
			assert !err.traceback.contains('in answer')
		}
		m.get('missing') or {
			assert err is value.PyError
			if err is value.PyError {
				assert err.package == ''
			}
			return
		}
	}
	assert false
}

// test_interrupt: Ctrl+C ends what Python does, and Python goes on with the next request.
fn test_interrupt() {
	m := write_module('interrupts', '
import os
import signal
import threading
import time

LOG = []

def wait(func):
    try:
        func()
        time.sleep(30)
    except BaseException as exc:
        LOG.append(type(exc).__name__)
        raise
    finally:
        LOG.append("finally")

def press(name, seconds):
    number = getattr(signal, name)
    threading.Timer(seconds, os.kill, (os.getppid(), number)).start()
    time.sleep(30)

def ignore(func):
    try:
        func()
        time.sleep(30)
    except BaseException as exc:
        return type(exc).__name__

def own_signal():
    os.kill(os.getpid(), signal.SIGINT)
    time.sleep(0.1)
    return "not interrupted"

def log():
    res = LOG[:]
    LOG.clear()
    return res
')
	interrupt.install()
	stop := value.func('stop', fn (_ []Value) !Value {
		interrupt.set()
		return value.none_
	})
	nested := value.func('nested', fn [m, stop] (_ []Value) !Value {
		return m.call('wait', [stop])!
	})
	failing := value.func('failing', fn (_ []Value) !Value {
		interrupt.set()
		interrupt.check()!
		return value.none_
	})
	nothing := value.func('nothing', fn (_ []Value) !Value {
		return value.none_
	})
	watch := time.new_stopwatch()
	for i, func in [stop, failing, nested] {
		m.call('wait', [func]) or { assert message(err) == 'KeyboardInterrupt: ', i.str() }
		assert interrupt.take(), i.str()
		assert m.call('log', [])!.strings() == ['KeyboardInterrupt', 'finally'].repeat(if i == 2 {
			2
		} else {
			1
		}), i.str()
	}
	for seconds in [0.0, 0.3] {
		m.call('press', [v('SIGINT'), v(seconds)]) or {
			assert message(err) == 'KeyboardInterrupt: '
		}
		assert interrupt.take()
	}
	// one that is still there is for the next request, too
	interrupt.set()
	for _ in 0 .. 2 {
		m.call('wait', [nothing]) or { assert message(err) == 'KeyboardInterrupt: ' }
		assert interrupt.is_set()
	}
	assert interrupt.take()
	assert m.call('ignore', [stop])! == v('KeyboardInterrupt')
	assert interrupt.take()
	assert watch.elapsed() < 20 * time.second
	assert m.call('own_signal', [])! == v('not interrupted')
	m.call('log', [])!

	// what a log message has raised is an exception of the function that logs it
	abort := value.func('abort', fn (_ []Value) !Value {
		interrupt.raise(exception.abort('enough'))
		return value.none_
	})
	for i in 0 .. 2 {
		m.call('wait', [abort]) or { assert message(err) == 'AbortExtraction: enough', i.str() }
		assert !interrupt.is_set()
		assert m.call('log', [])!.strings() == ['AbortExtraction', 'finally']
	}
	assert m.call('ignore', [abort])! == v('AbortExtraction')
	assert !interrupt.is_set()

	// what the handler of a signal has raised comes again if someone ignores it
	$if !windows {
		interrupt.handle(int(os.Signal.usr1), fn () ! {
			return exception.terminate('signal')
		})!
		m.call('press', [v('SIGUSR1'), v(0.3)]) or {
			assert message(err) == 'TerminateExtraction: signal'
		}
		assert !interrupt.is_set()
		usr1 := value.func('usr1', fn (_ []Value) !Value {
			C.kill(i32(os.getpid()), i32(os.Signal.usr1))
			return value.none_
		})
		assert m.call('ignore', [usr1])! == v('TerminateExtraction')
		mut res := ''
		interrupt.check() or { res = message(err) }
		assert res == 'TerminateExtraction: signal'
		assert !interrupt.is_set()
	}
	assert watch.elapsed() < 25 * time.second
}

fn test_load() {
	m := load('_test_load', '
class Box():
    pass

def abort():
    raise exception.AbortExtraction("text")

def is_exception():
    from gallery_dl.exception import AbortExtraction
    return AbortExtraction is exception.AbortExtraction
')!
	m.call('abort', []) or {
		assert message(err) == 'AbortExtraction: text'
		assert m.call('is_exception', [])! == v(true)
		assert import_file('_test_load')!.object.same(m.object)
		box := m.call('Box', [])!
		assert box.repr().contains('Box object at')
		release(box)!
		assert box.repr() == 'None'
		return
	}
	assert false
}
