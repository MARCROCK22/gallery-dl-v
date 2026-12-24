// TestCompileExpression of upstream's test/test_util.py, and tests of GLOBALS and Flags
module util

import gallery_dl.exception
import gallery_dl.expr
import gallery_dl.value { Value, dict, v }

const abc = dict({
	'a': v(1)
	'b': v(2)
	'c': v(3)
})
const nines = dict({
	'a': v(9)
	'b': v(9)
	'c': v(9)
})
const only_a = dict({
	'a': v(2)
})

// raised is the class name and the message of the error of an expression.
fn raised(f Expression, locals Value) string {
	x := f(locals) or { return '${exception.name(err)}: ${err.msg()}' }
	return 'no error: ${x.repr()}'
}

fn compile_error(source string) string {
	compile_expression(source) or { return exception.name(err) }
	return ''
}

fn test_compile_expression() {
	mut f := compile_expression('1 + 2 * 3')!
	assert f(value.none_)! == v(7)
	assert f(abc)! == v(7)
	assert f(nines)! == v(7)

	f = compile_expression('a + b * c')!
	assert f(abc)! == v(7)
	assert f(nines)! == v(90)

	assert compile_error('') == 'SyntaxError'
	assert compile_error('x++') == 'SyntaxError'

	f = compile_expression('1 and abort()')!
	assert raised(f, value.none_).starts_with('StopExtraction: ')
}

fn test_compile_expression_raw() {
	mut f := compile_expression_raw('a + b * c')!
	assert raised(f, value.none_) == "NameError: name 'a' is not defined"
	assert raised(f, only_a) == "NameError: name 'b' is not defined"

	f = compile_expression_raw('int.param')!
	assert raised(f, only_a).starts_with('AttributeError: ')
}

fn test_compile_expression_tryexcept() {
	mut f := compile_expression_tryexcept('a + b * c')!
	assert f(value.none_)!.same(none_)
	assert f(only_a)!.same(none_)

	f = compile_expression_tryexcept('int.param')!
	assert f(only_a)!.same(none_)
}

fn test_compile_expression_defaultdict() {
	mut f := compile_expression_defaultdict('a + b * c')!
	assert f(value.none_)!.same(none_)
	assert f(only_a)!.same(none_)

	f = compile_expression_defaultdict('int.param')!
	assert raised(f, only_a).starts_with('AttributeError: ')

	// CPython only asks the defaultdict for the names of some expressions
	empty := value.new_dict()
	assert raised(compile_expression_defaultdict('a + b * c')!, only_a) == "NameError: name 'b' is not defined"
	assert compile_expression_defaultdict("len('abc')")!(empty)! == v(3)
	assert compile_expression_defaultdict("(lambda: len('abc'))()")!(empty)!.same(none_)
	assert compile_expression_defaultdict('list(str(x) for x in (1,2))')!(empty)!.repr() == '[None, None]'
	assert compile_expression_defaultdict('sorted((1,2))')!(value.none_)!.same(none_)
}

fn test_environment() {
	defer {
		set_environment(.tryexcept)
	}
	assert compile_expression('x')!(only_a)!.same(none_)
	set_environment(.raw)
	assert raised(compile_expression('x')!, only_a) == "NameError: name 'x' is not defined"
	set_environment(.defaultdict)
	assert compile_expression('(lambda: x)()')!(only_a)!.same(none_)
}

fn test_compile_filter() {
	mut f := compile_filter(v('a + b * c'))!
	assert f(abc)!
	assert !f(dict({
		'a': v(0)
		'b': v(0)
		'c': v(9)
	}))!

	f = compile_filter(v(['a % 2 == 0', 'b % 3 == 0', 'c % 5 == 0']))!
	assert f(dict({
		'a': v(4)
		'b': v(6)
		'c': v(10)
	}))!
	assert !f(abc)!

	compile_filter(v([v('a'), v(1)])) or {
		assert exception.name(err) == 'TypeError'
		assert err.msg() == 'sequence item 1: expected str instance, int found'
	}
	compile_filter(v('(')) or {
		assert err.msg().contains('<filter>')
		return
	}
	assert false
}

fn test_custom_globals() {
	kwdict := dict({
		'v': v('foobar')
	})
	result := v('8843d7f92416211de9ebb963ff4ce28125932878')

	mut f := compile_expression('hash_sha1(v)')!
	assert f(kwdict)! == result

	f = compile_expression('hs(v)',
		globals: &expr.Globals{
			names: {
				'hs': globals.names['hash_sha1'] or { panic('') }
			}
		}
	)!
	assert f(kwdict)! == result

	assert compile_expression('hash(v) == 1')!(kwdict)! == v(false)
	update_globals({
		'hash': value.func('hash', fn (args []Value) !Value {
			return v(sha1(args[0].s))
		})
	})
	f = compile_expression('hash(v)')!
	assert f(kwdict)! == result
}

// The results and errors are upstream's.
fn test_globals() {
	for source, result in {
		"parse_int('a', 5), parse_int(None), parse_int(value='7')":              '(5, 0, 7)'
		"parse_int('1', default=3), parse_int('x', default='y')":                "(1, 'y')"
		"parse_int('99999999999999999999')":                                     '99999999999999999999'
		"contains('a b', ('b',)), contains({'a': 1}, 'a')":                      '(True, True)'
		"contains('abc', 'b', ''), contains(' a  b', 'b', None)":                '(True, True)'
		"contains((1, 2), 2), contains('ab', 'a'), contains([1], [{}])":         '(True, False, False)'
		"contains(5, []), contains([1, 2], []), contains('a b', [1])":           '(False, False, False)'
		"exts_image == {'jpg'}, 'jpg' in exts_image, type(exts_image) is set":   '(False, True, True)'
		"'mkv' in exts_video, 'rar' in exts_archive, 'jpg' in exts_archive":     '(True, True, False)'
		"hash_sha1(s='a')":                                                      "'86f7e437faa5a7fce15d1ddcb9eaeaea377667b8'"
		"hash_md5(b'hello')":                                                    "'5d41402abc4b2a76b9719d911017c592'"
		"hash_md5(0) == hash_md5(()) == hash_md5(None) == hash_md5('')":         'True'
		"urlsplit('https://example.org/a').netloc, std.os.path.basename('a/b')": "('example.org', 'b')"
		'datetime(2020, 1, 1) + timedelta(1), bool(re.search("a", "ba"))':       '(datetime.datetime(2020, 1, 2, 0, 0), True)'
	} {
		assert compile_expression_raw(source)!(value.new_dict())!.repr() == result, source
	}

	for source, message in {
		'contains(None, 1)':               "TypeError: argument of type 'NoneType' is not iterable"
		"contains('a', 'a', separator=1)": 'TypeError: must be str or None, not int'
		'contains(1)':                     "TypeError: contains() missing 1 required positional argument: 'elements'"
		'contains({1}, [{}])':             "TypeError: unhashable type: 'dict'"
		'parse_int()':                     "TypeError: parse_int() missing 1 required positional argument: 'value'"
		'hash_md5(5)':                     'TypeError: object supporting the buffer API required'
		'hash_sha1([1])':                  'TypeError: object supporting the buffer API required'
		'abort(1, 2)':                     'TypeError: StopExtraction.__init__() takes from 1 to 2 positional arguments but 3 were given'
		'abort(x=1)':                      "TypeError: raises.<locals>.wrap() got an unexpected keyword argument 'x'"
		'abort(1.5)':                      "AttributeError: 'float' object has no attribute 'isdecimal'"
		"error('a', 'b')":                 'AbortExtraction: a'
		'error([1])':                      'AbortExtraction: [1]'
		"terminate('a')":                  'TerminateExtraction: a'
		'restart(1)':                      'RestartExtraction: 1'
	} {
		assert raised(compile_expression_raw(source)!, value.new_dict()) == message, source
	}

	for source, target in {
		'abort()':     ['', '1']
		'abort(None)': ['', '1']
		'abort(3)':    ['', '3']
		"abort('3')":  ['', '3']
		'abort(0)':    ['', '0']
		"abort('x')":  ['x', '128']
		"abort('-1')": ['-1', '128']
		"abort('')":   ['', '128']
	} {
		compile_expression(source)!(value.new_dict()) or {
			e := exception.get(err)?
			assert e.kind == .stop, source
			assert [e.target, e.depth.str()] == target, source
			continue
		}
		assert false, source
	}
}

fn processed(name string) string {
	mut f := flags()
	return f.process(name) or { exception.name(err) }
}

fn test_flags() {
	mut f := flags()
	assert f.file.is_none() && f.post.is_none() && f.child.is_none() && f.download.is_none()

	for val, name in {
		'stop':      'StopExtraction'
		'abort':     'AbortExtraction'
		'terminate': 'TerminateExtraction'
		'restart':   'RestartExtraction'
	} {
		f.set('post', v(val))
		assert flags().post == v(val)
		assert processed('post') == name
		assert flags().post.is_none()
	}

	f.file = v(false)
	assert processed('file') == 'skip'
	assert f.get('file')! == v(false)
	f.set('file', Value{})
	assert f.file.is_none()

	f.download = v(false)
	assert processed('download') == 'StopDownload'
	assert f.download.is_none()
	assert processed('unknown') == 'KeyError'

	f.file = v('stop')
	f.post = v('abort')
	f.child = v('restart')
	f.download = v(false)
	f.clear()
	assert f.file.is_none() && f.post.is_none() && f.child.is_none() && f.download.is_none()
}
