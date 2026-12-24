module value

import math

fn test_v() {
	assert v('a').repr() == "'a'"
	assert v(1).repr() == '1'
	assert v(i64(-5)).repr() == '-5'
	assert v(u64(18446744073709551615)).repr() == '18446744073709551615'
	assert v(true).repr() == 'True'
	assert v(1.5).repr() == '1.5'
	assert v(['a', 'b']).repr() == "['a', 'b']"
	assert v({
		'a': v(1)
	}).repr() == "{'a': 1}"
	assert none_.repr() == 'None'
	assert v(v(1)).repr() == '1'
}

fn test_reference_semantics() {
	d := new_dict()
	e := d
	e.set('a', 1)
	assert d.at('a')!.int() == 1
	c := d.copy()
	c.set('a', 2)
	assert d.at('a')!.int() == 1
	l := new_list()
	d.set('l', l)
	l.push('x')
	assert d.repr() == "{'a': 1, 'l': ['x']}"
	assert d.deepcopy() == d
	assert !d.deepcopy().same(d)
}

fn test_dict() {
	d := dict({
		'a': v(1)
		'b': dict({
			'c': v('x')
		})
	})
	assert d.at('b', 'c')!.str() == 'x'
	assert d.get('z').is_none()
	assert d.get_or('z', 5).int() == 5
	assert d.has('a')
	if _ := d.at('b', 'z') {
		assert false
	} else {
		assert err.msg() == "'z'"
		assert (err as PyError).name == 'KeyError'
	}
	if _ := d.at('a', 'z') {
		assert false
	} else {
		assert err.msg() == "'int' object is not subscriptable"
	}
	assert d.pop('a').int() == 1
	assert !d.has('a')
	assert d.setdefault('n', 1).int() == 1
	assert d.setdefault('n', 2).int() == 1
	d.update(dict({
		'n': v(3)
		'm': v(4)
	}))
	assert d.keys() == ['b', 'n', 'm']
	mut keys := []string{}
	for k, _ in d.items() {
		keys << k
	}
	assert keys == ['b', 'n', 'm']
}

fn test_dict_order_after_delete() {
	d := new_dict()
	for i in 0 .. 50 {
		d.set('k${i}', i)
	}
	for i in 0 .. 40 {
		d.delete('k${i}')
	}
	d.set('k0', 0)
	assert d.keys() == ['k40', 'k41', 'k42', 'k43', 'k44', 'k45', 'k46', 'k47', 'k48', 'k49', 'k0']
}

fn test_list() {
	l := v(['a', 'b', 'c'])
	assert l.idx(-1)!.str() == 'c'
	assert l.idx(0)!.str() == 'a'
	if _ := l.idx(3) {
		assert false
	}
	l.push(1)
	l.insert(0, 'z')
	l.reverse()
	assert l.repr() == "[1, 'c', 'b', 'a', 'z']"
	assert l.pop_idx(0)!.int() == 1
	assert l.contains('z')
	assert !l.contains('y')
	assert l.len() == 4
	assert l.join('-') == 'c-b-a-z'
	l.set_idx(0, 'q')!
	assert l.idx(0)!.str() == 'q'
}

fn test_truthy() {
	assert !none_.truthy()
	assert !v('').truthy()
	assert !v(0).truthy()
	assert !v(0.0).truthy()
	assert !new_list().truthy()
	assert !new_dict().truthy()
	assert !v(invalid_datetime).truthy()
	assert v(DateTime{}).truthy()
	assert v('0').truthy()
	assert v(-1).truthy()
}

fn test_compare() {
	assert v(1) == v(1.0)
	assert v(true) == v(1)
	assert v('1') != v(1)
	assert none_ == none_
	assert v(1).compare(v(2))! == -1
	assert v('b').compare(v('a'))! == 1
	assert v(['a', 'b']).compare(v(['a']))! == 1
	if _ := v('a').compare(v(1)) {
		assert false
	} else {
		assert err.msg() == "'<' not supported between instances of 'str' and 'int'"
	}
}

fn test_float_repr() {
	cases := {
		'1.0':                     1.0
		'0.1':                     0.1
		'123456789.123':           123456789.123
		'1e+16':                   1e16
		'1000000000000000.0':      1e15
		'0.0001':                  0.0001
		'1e-05':                   0.00001
		'1.5e-07':                 0.00000015
		'1.7976931348623157e+308': 1.7976931348623157e+308
		'5e-324':                  5e-324
		'-2.5':                    -2.5
		'3.141592653589793':       math.pi
		'100.0':                   100.0
		'0.0':                     0.0
		'0.3333333333333333':      1.0 / 3.0
	}
	for want, f in cases {
		assert float_repr(f) == want
	}
	assert float_repr(math.inf(-1)) == '-inf'
	assert float_repr(math.nan()) == 'nan'
}

fn test_str_repr() {
	assert str_repr("it's") == '"it\'s"'
	assert str_repr('it\'s "x"') == '\'it\\\'s "x"\''
	assert str_repr('a\n\t\\\x01é') == "'a\\n\\t\\\\\\x01é'"
}

fn test_conversions() {
	assert v(' 12 ').to_int()!.int() == 12
	assert v('-1_000').to_int()!.int() == -1000
	assert v(1.9).to_int()!.int() == 1
	assert v('123456789012345678901234567890').to_int()!.str() == '123456789012345678901234567890'
	assert parse_int('ff', 16) or { none_ }.int() == 255
	assert parse_int('zz', 36) or { none_ }.int() == 1295
	assert parse_int('9', 8) == none
	assert parse_int('', 10) == none
	if _ := v('a').to_int() {
		assert false
	} else {
		assert err.msg() == "invalid literal for int() with base 10: 'a'"
	}
	assert v(' 1.5e3 ').to_f64()! == 1500.0
	assert v('-inf').to_f64()! == math.inf(-1)
	assert parse_float('1.2.3') == none
	assert parse_float('abc') == none
	assert parse_float('.5') or { 0 } == 0.5
	assert parse_float('') == none
}

fn test_as_str() {
	assert v('a').as_str('strip')! == 'a'
	v(1).as_str('strip') or {
		assert error_name(err) == 'AttributeError'
		assert err.msg() == "'int' object has no attribute 'strip'"
		return
	}
	assert false
}

fn test_slice() {
	assert slice('abcdef', 1, 3) == 'bc'
	assert slice('abcdef', -2) == 'ef'
	assert slice('abcdef', 0, -1) == 'abcde'
	assert slice('äöü', 1, 2) == 'ö'
	assert slice('abc', 5) == ''
	assert slice('abc', 2, 1) == ''
	assert slice('abc', -10, 10) == 'abc'
}

fn test_json_loads() {
	x := json_loads(' {"a": [1, -2.5, 1e3, true, false, null], "b": {"c": "\\u00e9\\ud83d\\ude00\\n"}, "n": 12345678901234567890} ')!
	assert x.repr() == "{'a': [1, -2.5, 1000.0, True, False, None], 'b': {'c': 'é😀\\n'}, 'n': 12345678901234567890}"
	assert json_loads('[]')!.repr() == '[]'
	assert json_loads('"\\/\\"\\\\"')!.str() == '/"\\'
	assert json_loads('9223372036854775807')!.int() == max_i64
	errors := {
		'':               'Expecting value: line 1 column 1 (char 0)'
		'<html>':         'Expecting value: line 1 column 1 (char 0)'
		'{"a" 1}':        "Expecting ':' delimiter: line 1 column 6 (char 5)"
		'[1 2]':          "Expecting ',' delimiter: line 1 column 4 (char 3)"
		'{a: 1}':         'Expecting property name enclosed in double quotes: line 1 column 2 (char 1)'
		'1 1':            'Extra data: line 1 column 3 (char 2)'
		'"abc':           'Unterminated string starting at: line 1 column 1 (char 0)'
		'[\n"\\x"]':      'Invalid \\escape: line 2 column 2 (char 3)'
		'{"é": "\t"}':    'Invalid control character at: line 1 column 8 (char 7)'
		'{"a": "\\u12"}': 'Invalid \\uXXXX escape: line 1 column 9 (char 8)'
	}
	for s, want in errors {
		if _ := json_loads(s) {
			assert false, s
		} else {
			assert err.msg() == want
			assert (err as PyError).name == 'JSONDecodeError'
		}
	}
}

fn test_json_dumps() {
	x := dict({
		'b': list([v(1), v(2.0), none_, v(true)])
		'a': v('é😀"\\\n\x01')
		'd': v(DateTime{
			year:  2020
			month: 2
			day:   3
		})
		'e': new_dict()
	})
	assert json_dumps(x) == '{"b":[1,2.0,null,true],"a":"\\u00e9\\ud83d\\ude00\\"\\\\\\n\\u0001","d":"2020-02-03 00:00:00","e":{}}'
	assert json_dumps(x, ensure_ascii: false, sort_keys: true, indent: 2) == '{
  "a": "é😀\\"\\\\\\n\\u0001",
  "b": [
    1,
    2.0,
    null,
    true
  ],
  "d": "2020-02-03 00:00:00",
  "e": {}
}'
}

fn test_datetime() {
	d := new_datetime(2024, 2, 29, 13, 5, 9, 120)!
	assert d.str() == '2024-02-29 13:05:09.000120'
	assert d.isoformat('T') == '2024-02-29T13:05:09.000120'
	assert d.normalize().str() == '2024-02-29 13:05:09'
	assert d.timestamp() == 1709211909
	assert datetime_from_micros(d.micros())! == d
	assert datetime_from_micros(-1)!.str() == '1969-12-31 23:59:59.999999'
	assert d.weekday() == 3
	assert d.yearday() == 60
	assert d.ordinal() == 738945
	assert d.strftime('%Y-%m-%dT%H:%M:%S %a %A %b %B %j %I%p %y %f %% %U %W %V') == '2024-02-29T13:05:09 Thu Thursday Feb February 060 01PM 24 000120 % 08 09 09'
	assert invalid_datetime.strftime('%Y-%m-%dT%H:%M:%S') == '1-01-01T00:00:00'
	assert d.repr() == 'datetime.datetime(2024, 2, 29, 13, 5, 9, 120)'
	assert DateTime{
		...d
		offset: 3600
	}.normalize().str() == '2024-02-29 12:05:09'
	if _ := new_datetime(2023, 2, 29, 0, 0, 0, 0) {
		assert false
	} else {
		assert err.msg() == 'day is out of range for month'
	}
	assert invalid_datetime.str() == '[Invalid DateTime]'
	y, w, wd := DateTime{
		year:  2021
		month: 1
		day:   3
	}.isocalendar()
	assert [y, w, wd] == [2020, 53, 7]
}

fn test_timedelta() {
	assert TimeDelta{0}.str() == '0:00:00'
	assert TimeDelta{90061 * 1_000_000}.str() == '1 day, 1:01:01'
	assert TimeDelta{-1_000_000}.str() == '-1 day, 23:59:59'
	assert TimeDelta{1_500_000}.total_seconds() == 1.5
	a := new_datetime(2020, 1, 1, 0, 0, 0, 0)!
	assert a.add(TimeDelta{86400 * 1_000_000})!.str() == '2020-01-02 00:00:00'
	if _ := invalid_datetime.add(TimeDelta{-1}) {
		assert false
	} else {
		assert error_name(err) == 'OverflowError'
		assert err.msg() == 'date value out of range'
	}
}

fn count_to(n int, emit Emit) ! {
	for i in 0 .. n {
		emit(v(i))!
	}
}

fn test_generators() {
	assert collect(fn (emit Emit) ! {
		count_to(3, emit)!
	})!.map(it.int()) == [i64(0), 1, 2]
	seen := new_list()
	count_to(10, fn [seen] (x Value) ! {
		if x.int() == 4 {
			return stop_iteration()
		}
		seen.push(x)
	}) or { stopped(err)! }
	assert seen.repr() == '[0, 1, 2, 3]'
}

fn test_to_str() {
	assert v('é').to_str()! == 'é'
	for x in [none_, v(1), new_dict()] {
		x.to_str() or {
			assert error_name(err) == 'TypeError'
			assert err.msg() == 'can only concatenate str (not "${x.type_name()}") to str'
			continue
		}
		assert false, x.repr()
	}
}

struct TestObject {}

fn (o TestObject) str() string {
	return 'obj'
}

fn (o TestObject) attr(name string) ?Value {
	return if name == 'x' { v(1) } else { none }
}

fn test_func_and_object() {
	f := func('double', fn (args []Value) !Value {
		return v(args[0].int() * 2)
	})
	assert f.call(v(4))!.int() == 8
	o := object(TestObject{})
	assert o.str() == 'obj'
	assert o.at('x')!.int() == 1
	assert o.get('y').is_none()
}

fn test_tuple() {
	assert tuple([]Value{}).repr() == '()'
	assert tuple([v(1)]).repr() == '(1,)'
	t := tuple([v('a'), none_, tuple([v(1.5)])])
	assert t.repr() == "('a', None, (1.5,))"
	assert t.str() == t.repr()
	assert t.len() == 3
	assert t.idx(-3)!.str() == 'a'
	assert t.contains('a')
	assert !t.contains('b')
	assert t.type_name() == 'tuple'
	assert t.truthy()
	assert !tuple([]Value{}).truthy()
	assert tuple([v(1), v(2)]) == tuple([v(1.0), v(2)])
	assert tuple([v(1)]) != v([v(1)])
	assert tuple([v(1), v(2)]).compare(tuple([v(1), v(3)]))! == -1
	assert json_dumps(t) == '["a",null,[1.5]]'
	if _ := t.idx(3) {
		assert false
	} else {
		assert err.msg() == 'tuple index out of range'
	}
	p := named_tuple('Point', ['x', 'y'], [v(1), v('b')])
	assert p.repr() == "Point(x=1, y='b')"
	assert p == tuple([v(1), v('b')])
	assert p.field_names() == ['x', 'y']
}

fn test_set() {
	s := new_set([v(1), v('a'), v(1.0), v(true)])!
	assert s.repr() == "{1, 'a'}"
	assert s.len() == 2
	assert s.contains(1.0)
	assert !s.contains('b')
	s.add(v('b'))!
	s.add(v('b'))!
	assert s.len() == 3
	assert s.discard(v('b'))!
	assert !s.discard(v('b'))!
	assert s == new_set([v('a'), v(1)])!
	assert s == new_frozenset([v('a'), v(1)])!
	assert new_set([])!.repr() == 'set()'
	assert !new_set([])!.truthy()
	f := new_frozenset([v(2)])!
	assert f.repr() == 'frozenset({2})'
	assert f.is_frozenset()
	assert f.type_name() == 'frozenset'
	assert new_frozenset([])!.repr() == 'frozenset()'
	c := s.copy()
	c.clear()
	assert c.len() == 0
	assert s.len() == 2
	if _ := new_set([v([v(1)])]) {
		assert false
	} else {
		assert err.msg() == "unhashable type: 'list'"
	}
}

fn test_hash_key() {
	same := [
		[v(1), v(1.0), v(true)],
		[v(0), v(-0.0), v(false)],
		[v(1e22), integer('10000000000000000000000')],
		[tuple([v(1), v('a')]), tuple([v(1.0), v('a')]), named_tuple('T', ['a', 'b'], [v(1), v('a')])],
		[new_frozenset([v(1), v(2)])!, new_frozenset([v(2), v(1)])!],
		[v('a')],
		[bytes('a'.bytes())],
		[none_],
		[v('')],
		[v('\0n')],
		[v('\0i1')],
		[tuple([v('a1'), v('b')])],
		[tuple([v('a'), v('1b')])],
		[v(0.5)],
		[v(TimeDelta{5})],
		[v(DateTime{})],
	]
	mut keys := map[string]bool{}
	for group in same {
		key := group[0].hash_key()!
		assert key !in keys
		keys[key] = true
		for x in group {
			assert x.hash_key()! == key, x.repr()
			assert x == group[0]
		}
	}
	for x in [new_list(), new_dict(), new_set([])!, tuple([new_list()])] {
		if _ := x.hash_key() {
			assert false
		} else {
			assert (err as PyError).name == 'TypeError'
		}
	}
}

fn test_dict_keys() {
	d := new_dict()
	d.set_key(v(1), v('int'))!
	d.set_key(v('1'), v('str'))!
	d.set_key(tuple([v(1), none_]), v('tuple'))!
	d.set_key(v(1.0), v('float'))!
	assert d.repr() == "{1: 'float', '1': 'str', (1, None): 'tuple'}"
	assert d.idx(1)!.str() == 'float'
	assert d.get('1').str() == 'str'
	assert d.key_values().map(it.repr()) == ['1', "'1'", '(1, None)']
	assert d.copy().repr() == d.repr()
	d.delete('1')
	assert d.repr() == "{1: 'float', (1, None): 'tuple'}"
	n := new_dict()
	n.set_key(none_, v(1))!
	n.set_key(v(true), v(2))!
	n.set_key(v(2.5), v(3))!
	assert json_dumps(n) == '{"null":1,"true":2,"2.5":3}'
}

fn test_named_dict() {
	assert named_dict('Counter', none_).repr() == 'Counter()'
	c := named_dict('Counter', none_)
	c.set('a', 1)
	c.set('b', 3)
	c.set('c', 1)
	assert c.repr() == "Counter({'b': 3, 'a': 1, 'c': 1})"
	o := named_dict('OrderedDict', none_)
	assert o.repr() == 'OrderedDict()'
	o.set('a', 1)
	assert o.repr() == "OrderedDict([('a', 1)])"
	assert o.type_name() == 'OrderedDict'
	assert o == dict({
		'a': v(1)
	})
	d := named_dict('defaultdict', builtin('len', fn (args []Value, kwargs Value) !Value {
		return none_
	}))
	d.set('a', 1)
	assert d.repr() == "defaultdict(<built-in function len>, {'a': 1})"
}

fn test_big_integers() {
	assert integer('9223372036854775807').kind == .integer
	assert integer('-9223372036854775808') == v(min_i64)
	assert integer('-9223372036854775808').kind == .integer
	assert integer('9223372036854775808').kind == .bigint
	assert integer('-000').repr() == '0'
	big := integer('123456789012345678901234567890')
	assert big.str() == '123456789012345678901234567890'
	assert from_big(big.big() * big.big()).str() == '15241578753238836750495351562536198787501905199875019052100'
	assert big.compare(v(1.5))! == 1
	assert big.compare(v(1e30))! == -1
	assert v(9007199254740993).compare(v(9007199254740992.0))! == 1
	assert v(9007199254740993) != v(9007199254740992.0)
	assert v(1e30).to_int()!.str() == '1000000000000000019884624838656'
	assert big.to_f64()! == 1.2345678901234568e+29
	if _ := integer('1' + '0'.repeat(400)).to_f64() {
		assert false
	} else {
		assert err.msg() == 'int too large to convert to float'
	}
	assert json_dumps(big) == '123456789012345678901234567890'
}

fn test_parse_int() {
	cases := {
		'0x1F':  31
		'0b101': 5
		'0o17':  15
		'10':    10
		'0':     0
		'0_0':   0
		'0x_f':  15
	}
	for s, want in cases {
		assert parse_int(s, 0) or { none_ }.int() == want, s
	}
	assert parse_int('0x1f', 16) or { none_ }.int() == 31
	assert parse_int('\u0663', 10) or { none_ }.int() == 3
	for s in ['010', '1__0', '_1', '1_', '0x', '', '+', '1 2'] {
		assert parse_int(s, 0) == none, s
	}
}

fn test_surrogates() {
	// "\ud800a", which only JSON and escapes can make
	s := json_loads('"\\ud800a\\udc00"')!
	assert s.repr() == "'\\ud800a\\udc00'"
	assert s.len() == 3
	assert s.idx(0)!.repr() == "'\\ud800'"
	assert s.iter()!.map(it.repr()) == ["'\\ud800'", "'a'", "'\\udc00'"]
	assert json_dumps(s) == '"\\ud800a\\udc00"'
	assert slice(s.str(), 1) == s.idx(1)!.str() + s.idx(2)!.str()
}

fn test_iterator() {
	mut left := &Box{3}
	it := iterator('countdown', fn [mut left] () !Value {
		if left.n == 0 {
			return stop_iteration()
		}
		left.n--
		return v(left.n)
	})
	assert it.type_name() == 'countdown'
	assert it.truthy()
	assert it.next()!.int() == 2
	assert it.iter()!.map(it.int()) == [i64(1), 0]
	assert it.iter()!.len == 0
	if _ := v(1).iter() {
		assert false
	} else {
		assert err.msg() == "'int' object is not iterable"
	}
}

@[heap]
struct Box {
mut:
	n int
}

struct Pair {
	Plain
	a int
	b int
}

fn (p Pair) repr() string {
	return '<${p.a}|${p.b}>'
}

fn (p Pair) equals(o Value) bool {
	if n := o.as_native() {
		if n is Pair {
			return n.a == p.a && n.b == p.b
		}
	}
	return false
}

fn (p Pair) len() !int {
	return 2
}

fn (p Pair) item(key Value) !Value {
	return v(if key.int() == 0 { p.a } else { p.b })
}

fn test_native() {
	x := native(&Pair{
		Plain: Plain{
			type_: 'Pair'
		}
		a:     1
		b:     2
	})
	assert x.repr() == '<1|2>'
	assert x.str() == '<1|2>'
	assert x.type_name() == 'Pair'
	assert x.len() == 2
	assert x.idx(1)!.int() == 2
	assert x == native(&Pair{
		a: 1
		b: 2
	})
	assert x != native(&Pair{
		a: 1
		b: 3
	})
	assert !x.same(native(&Pair{
		a: 1
		b: 2
	}))
	if _ := x.iter() {
		assert false
	} else {
		assert err.msg() == "'Pair' object is not iterable"
	}
	if _ := x.call() {
		assert false
	} else {
		assert err.msg() == "'Pair' object is not callable"
	}
}

fn test_custom_none() {
	x := custom_none
	assert x == none_
	assert none_ == x
	assert x != v(false)
	assert x != v('')
	assert !x.is_none()
	assert !x.truthy()
	assert x.len() == 0
	assert x.iter()!.len == 0
	assert x.str() == 'None'
	assert x.repr() == 'None'
	assert x.idx(5)!.same(x)
	assert x.get_or('key', 1).same(x)
	assert x.call(v(1))!.same(x)
	assert !x.same(none_)
	assert json_dumps(x) == 'null'
}

fn test_func_kw() {
	f := func_kw('pair', fn (args []Value, kwargs Value) !Value {
		return tuple([v(args.len), kwargs])
	})
	assert f.call(v(1), v(2))!.repr() == '(2, {})'
	assert f.call_kw([v(1)], dict({
		'a': v(5)
	}))!.repr() == "(1, {'a': 5})"
	assert f.repr() == '<function pair>'
	assert !f.is_builtin()
	m := method(v('a'), 'upper', fn (args []Value, kwargs Value) !Value {
		return v('A')
	})
	assert m.repr().starts_with('<built-in method upper of str object at 0x')
	plain := func('one', fn (args []Value) !Value {
		return v(1)
	})
	if _ := plain.call_kw([], dict({
		'a': v(5)
	}))
	{
		assert false
	} else {
		assert err.msg() == 'one() takes no keyword arguments'
	}
}

fn test_json_dumps_exact() {
	x := dict({
		'a': v(1)
	})
	assert json_dumps(x, indent: 1) == '{\n "a": 1\n}'
	assert json_dumps(x, indent: 1, exact: true) == '{\n "a":1\n}'
}

fn test_json_dumps_delete() {
	assert json_dumps(v('a\x7f')) == '"a\\u007f"'
	assert json_dumps(v('a\x7f'), ensure_ascii: false) == '"a\x7f"'
}

fn test_os_error() {
	missing := os_error(2, "it's")
	assert missing.msg() == '[Errno 2] No such file or directory: "it\'s"'
	assert (missing as PyError).name == 'FileNotFoundError'
	full := os_error(28)
	assert full.msg() == '[Errno 28] No space left on device'
	assert (full as PyError).name == 'OSError'
}
