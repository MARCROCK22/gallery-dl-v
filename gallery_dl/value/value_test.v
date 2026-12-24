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
