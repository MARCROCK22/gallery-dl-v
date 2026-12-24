// TestRange and TestPredicate of upstream's test/test_util.py
module util

import os
import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.value { DateTime, Value, dict, new_dict, v }

fn parsed(rangespec Value) string {
	ranges := predicate_range_parse(rangespec) or { return '${exception.name(err)}: ${err.msg()}' }
	return ranges.map('${it.start}:${if it.stop == max_i64 { '' } else { it.stop.str() }}:${it.step}').join(' ')
}

fn test_parse_empty() {
	assert parsed(v('')) == ''
	assert parsed(value.new_list()) == ''
}

fn test_parse_digit() {
	assert parsed(v(2)) == '2:3:1'
	assert parsed(v('2')) == '2:3:1'
	assert parsed(v('2, 3, 4')) == '2:3:1 3:4:1 4:5:1'
	assert parsed(v(['2', '3', '4'])) == '2:3:1 3:4:1 4:5:1'
}

fn test_parse_range() {
	assert parsed(v('1-2')) == '1:3:1'
	assert parsed(v('2-')) == '2::1'
	assert parsed(v('-3')) == '1:4:1'
	assert parsed(v('-')) == '1::1'
	assert parsed(v('-2,4,6-8,10-')) == '1:3:1 4:5:1 6:9:1 10::1'
	assert parsed(v(' - 3 , 4-  4, 2-6')) == '1:4:1 4:5:1 2:7:1'
}

fn test_parse_slice() {
	assert parsed(v('2:4')) == '2:4:1'
	assert parsed(v('3::')) == '3::1'
	assert parsed(v(':4:')) == '1:4:1'
	assert parsed(v('::5')) == '1::5'
	assert parsed(v('::')) == '1::1'
	assert parsed(v('2:3:4')) == '2:3:4'
	assert parsed(v('2:4, 4:, :4, :4:, ::4')) == '2:4:1 4::1 1:4:1 1:4:1 1::4'
	assert parsed(v(' : 3 , 4:  4, 2:6')) == '1:3:1 4:4:1 2:6:1'
}

fn test_parse_other() {
	for rangespec, result in {
		'a':     "ValueError: invalid literal for int() with base 10: 'a'"
		'1-b':   "ValueError: invalid literal for int() with base 10: 'b'"
		' ':     "ValueError: invalid literal for int() with base 10: ' '"
		'1:2:0': 'ValueError: range() arg 3 must not be zero'
		'1::-1': '1::-1'
		'1_0':   '10:11:1'
		'+3':    '3:4:1'
		'1--3':  '1:-2:1'
		'-1:5':  '-1:5:1'
		'3-1':   '3:2:1'
		',,3':   '3:4:1'
	} {
		assert parsed(v(rangespec)) == result, rangespec
	}
	assert parsed(v(true)) == "ValueError: invalid literal for int() with base 10: 'True'"
	assert parsed(v([v(1)])) == "TypeError: argument of type 'int' is not iterable"
	assert parsed(v([v(['a'])])) == "TypeError: int() argument must be a string, a bytes-like object or a real number, not 'list'"
	assert parsed(value.none_) == "TypeError: 'NoneType' object is not iterable"
	assert parsed(v([value.none_, v('3')])) == '3:4:1'
}

// results are those of a predicate, until it ends the extraction.
fn results(pred Predicate) string {
	mut res := ''
	for _ in 0 .. 12 {
		res += if pred('', Value{}) or {
			assert exception.is_a(err, .stop)
			return res + '.'
		} {
			'1'
		} else {
			'0'
		}
	}
	return res
}

fn test_predicate_range() {
	assert results(predicate_range(v(' - 3 , 4-  4, 2-6'))!) == '111111.'
	assert results(predicate_range(v('1, 3, 5'))!) == '10101.'
	assert results(predicate_range(v(''))!) == '.'
	assert results(predicate_range(v('5:1:-2'))!) == '.'
	assert results(predicate_range(v('::3'))!) == '100100100100'
}

fn test_predicate_range_skip() {
	mut asked := &Index{}
	mut skip := fn [mut asked] (num int) !int {
		asked.n = num
		return num
	}
	assert results(predicate_range(v('5-6'), skip: skip)!) == '11.'
	assert asked.n == 4
	assert results(predicate_range(v('5'),
		skip: fn (_ int) !int {
			return 3
		}
	)!) == '01.'
	skip = fn [mut asked] (num int) !int {
		asked.n = num
		return 0
	}
	assert results(predicate_range(v('5-6'), skip: skip)!) == '000011.'
	asked.n = 0
	assert results(predicate_range(v('1-2'), skip: skip)!) == '11.'
	assert asked.n == 0
}

fn test_predicate_range_flag() {
	mut f := flags()
	pred := predicate_range(v('2-3'), flag: 'post')!
	assert !pred('', Value{})!
	assert f.post.is_none()
	assert pred('', Value{})!
	assert f.post.is_none()
	assert pred('', Value{})!
	assert f.post == v('stop')
	f.post = Value{}
	assert results(pred) == '.'
	assert f.post.is_none()

	assert results(predicate_range(v(''), flag: 'file')!) == '.'
	assert f.file.is_none()
}

fn test_predicate_unique() {
	pred := predicate_unique()

	// no duplicates
	assert pred('1', Value{})!
	assert pred('2', Value{})!
	assert !pred('1', Value{})!
	assert !pred('2', Value{})!
	assert pred('3', Value{})!
	assert !pred('3', Value{})!

	// duplicates for "text:"
	assert pred('text:123', Value{})!
	assert pred('text:123', Value{})!
	assert pred('text:123', Value{})!
}

fn ints(m map[string]int) Value {
	res := new_dict()
	for name, x in m {
		res.set(name, x)
	}
	return res
}

fn test_predicate_filter() {
	mut pred := predicate_filter(v('a < 3'))!
	assert pred('', ints({
		'a': 2
	}))!
	assert !pred('', ints({
		'a': 3
	}))!

	if _ := predicate_filter(v('('), 'post') {
		assert false
	} else {
		assert exception.name(err) == 'SyntaxError'
		assert err.msg().contains('<post filter>')
	}

	assert !predicate_filter(v('a > 1'))!('', dict({
		'a': value.none_
	}))!
	assert !predicate_filter(v('b > 1'))!('', ints({
		'a': 2
	}))!

	pred = predicate_filter(v(['a < 3', 'b < 4', 'c < 5']))!
	assert pred('', ints({
		'a': 2
		'b': 3
		'c': 4
	}))!
	assert !pred('', ints({
		'a': 3
		'b': 3
		'c': 4
	}))!
	assert !pred('', ints({
		'a': 2
		'b': 4
		'c': 4
	}))!
	assert !pred('', ints({
		'a': 2
		'b': 3
		'c': 5
	}))!
	assert !pred('', ints({
		'a': 2
	}))!

	pred = predicate_filter(v("re.search(r'.+', url)"))!
	assert pred('', dict({
		'url': v('https://example.org/')
	}))!
	assert !pred('', dict({
		'url': v('')
	}))!
}

fn test_predicate_filter_error() {
	set_environment(.raw)
	defer {
		set_environment(.tryexcept)
	}
	kwdict := dict({
		'a': value.none_
	})
	for source, message in {
		'a > 1':      "FilterError: Evaluating filter expression failed (TypeError: '>' not supported between instances of 'NoneType' and 'int')"
		'b':          "FilterError: Evaluating filter expression failed (NameError: name 'b' is not defined)"
		"{}['x']":    "FilterError: Evaluating filter expression failed (KeyError: 'x')"
		"error('x')": 'AbortExtraction: x'
	} {
		predicate_filter(v(source))!('', kwdict) or {
			assert '${exception.name(err)}: ${err.msg()}' == message
			continue
		}
		assert false, source
	}
}

fn tagged[T](tags T) Value {
	return dict({
		'tags': v(tags)
	})
}

fn test_predicate_tags() {
	mut pred := predicate_tags(v(''))!
	assert pred('', new_dict())!
	assert pred('', dict({
		'a': v(3)
	}))!
	assert pred('', tagged([]string{}))!
	assert pred('', tagged(['foo', 'bar']))!
	assert pred('', tagged(['foo', 'bar', 'baz']))!

	pred = predicate_tags(v('baz'))!
	assert pred('', new_dict())!
	assert pred('', dict({
		'a': v(3)
	}))!
	assert pred('', tagged([]string{}))!
	assert pred('', tagged(['foo', 'bar']))!
	assert !pred('', tagged(['foo', 'bar', 'baz']))!

	pred = predicate_tags(v(' t1 , t2,t3,     T4  '))!
	assert pred('', tagged(['foo', 'bar']))!
	assert !pred('', tagged(['foo', 't4', 'bar']))!
	assert !pred('', tagged(['t3', 't2', 't1']))!

	pred = predicate_tags(v(' t1 , t2,t3,     T4  '))!
	assert pred('', tagged('foo, bar, baz'))!
	assert !pred('', tagged('foo, t4, baz'))!
	assert !pred('', tagged('t3, t2, t1'))!
	assert !pred('', tagged('t3 abcde t2 xyz t1'))!
}

fn test_predicate_tags_negate() {
	mut pred := predicate_tags(v(''), true)!
	assert pred('', new_dict())!
	assert pred('', dict({
		'a': v(3)
	}))!
	assert pred('', tagged([]string{}))!
	assert !pred('', tagged(['foo', 'bar']))!
	assert !pred('', tagged(['foo', 'bar', 'baz']))!

	pred = predicate_tags(v('baz'), true)!
	assert pred('', new_dict())!
	assert pred('', dict({
		'a': v(3)
	}))!
	assert pred('', tagged([]string{}))!
	assert !pred('', tagged(['foo', 'bar']))!
	assert pred('', tagged(['foo', 'bar', 'baz']))!

	pred = predicate_tags(v(' t1 , t2,t3,     T4  '), true)!
	assert !pred('', tagged(['foo', 'bar']))!
	assert pred('', tagged(['foo', 't4', 'bar']))!
	assert pred('', tagged(['t3', 't2', 't1']))!

	pred = predicate_tags(v(' t1 , t2,t3,     T4  '), true)!
	assert !pred('', tagged('foo, bar, baz'))!
	assert pred('', tagged('foo, t4, baz'))!
	assert pred('', tagged('t3, t2, t1'))!
	assert pred('', tagged('t3 abcde t2 xyz t1'))!
}

fn test_predicate_tags_file() {
	path := os.join_path(os.vtmp_dir(), 'predicate_test_${os.getpid()}')
	os.write_file(path, '')!
	defer {
		remove_file(path)
	}
	mut pred := predicate_tags(v(path))!
	assert pred('', new_dict())!
	assert pred('', dict({
		'a': v(3)
	}))!
	assert pred('', tagged([]string{}))!
	assert pred('', tagged(['foo', 'bar']))!
	assert pred('', tagged(['foo', 'bar', 'baz']))!

	os.write_file(path, 'baz')!
	pred = predicate_tags(v(path))!
	assert pred('', new_dict())!
	assert pred('', dict({
		'a': v(3)
	}))!
	assert pred('', tagged([]string{}))!
	assert pred('', tagged(['foo', 'bar']))!
	assert !pred('', tagged(['foo', 'bar', 'baz']))!

	os.write_file(path, ' t1 \n t2\nt3\n\n\n     T4  \n')!
	pred = predicate_tags(v(path))!
	assert pred('', tagged(['foo', 'bar']))!
	assert !pred('', tagged(['foo', 't4', 'bar']))!
	assert !pred('', tagged(['t3', 't2', 't1']))!

	os.write_file(path, ' t1 \n t2\nt3\n\n\n     T4  \n')!
	pred = predicate_tags(v(path))!
	assert pred('', tagged('foo, bar, baz'))!
	assert !pred('', tagged('foo, t4, baz'))!
	assert !pred('', tagged('t3, t2, t1'))!
	assert !pred('', tagged('t3 abcde t2 xyz t1'))!
}

fn test_predicate_tags_multi() {
	mut pred := predicate_tags(v('foo baz'))!
	assert pred('', tagged([]string{}))!
	assert pred('', tagged(['foo', 'bar']))!
	assert !pred('', tagged(['foo', 'bar', 'baz']))!

	pred = predicate_tags(v('foo baz, bar foo'))!
	assert pred('', tagged([]string{}))!
	assert !pred('', tagged(['foo', 'bar']))!
	assert !pred('', tagged(['foo', 'bar', 'baz']))!

	pred = predicate_tags(v(' t1 , t2 t3,     T4  t5 t6'))!
	assert pred('', tagged(['foo', 'bar']))!
	assert pred('', tagged(['foo', 't2', 'bar']))!
	assert !pred('', tagged(['foo', 't2', 'bar', 't3']))!
	assert !pred('', tagged(['t3', 't2', 't1']))!
	assert !pred('', tagged(['t6', 't5', 't4', 't3', 't2']))!
	assert pred('', tagged(['t6', 't4', 't2']))!

	pred = predicate_tags(v(' t1 , t2 t3,     T4  t5 t6'))!
	assert pred('', tagged('foo, bar, baz'))!
	assert pred('', tagged('foo, t4, baz'))!
	assert !pred('', tagged('t3, t2, t1'))!
	assert !pred('', tagged('t3 abcde t2 xyz uvw'))!
}

fn test_predicate_tags_minus() {
	mut pred := predicate_tags(v('foo bar -baz'))!
	assert pred('', tagged([]string{}))!
	assert pred('', tagged(['foo']))!
	assert !pred('', tagged(['foo', 'bar']))!
	assert pred('', tagged(['foo', 'bar', 'baz']))!

	pred = predicate_tags(v('foo -bar -baz'))!
	assert pred('', tagged([]string{}))!
	assert !pred('', tagged(['foo']))!
	assert pred('', tagged(['foo', 'bar']))!
	assert pred('', tagged(['foo', 'baz']))!
	assert pred('', tagged(['bar', 'baz']))!

	pred = predicate_tags(v(' -t1 t2 -t3,     T4  -t5 t6'))!
	assert pred('', tagged(['foo', 'bar']))!
	assert !pred('', tagged(['foo', 't2', 'bar']))!
	assert pred('', tagged(['foo', 't2', 'bar', 't3']))!
	assert pred('', tagged(['t1', 'foo', 't2', 'bar']))!
	assert pred('', tagged(['t1', 'foo', 'bar', 't3']))!
	assert pred('', tagged(['t3', 't1']))!
	assert pred('', tagged(['t3', 't2', 't1']))!
	assert pred('', tagged(['t6', 't5', 't4', 't3', 't2']))!
	assert !pred('', tagged(['t6', 't4', 't2']))!

	pred = predicate_tags(v(' t1 , -t2 t3 -T4  -t5 -t6'))!
	assert pred('', tagged('foo, bar, baz'))!
	assert pred('', tagged('foo, t4, baz'))!
	assert pred('', tagged('foo, t4, baz, t3'))!
	assert !pred('', tagged('foo, baz, t3'))!
	assert pred('', tagged('t3, t2'))!
	assert !pred('', tagged('t3, t2, t1'))!
	assert pred('', tagged('t3 abcde t2 xyz uvw'))!
}

fn test_predicate_tags_or() {
	mut pred := predicate_tags(v('~foo ~bar ~baz'))!
	assert pred('', tagged([]string{}))!
	assert !pred('', tagged(['foo']))!
	assert !pred('', tagged(['foo', 'bar']))!
	assert !pred('', tagged(['foo', 'bar', 'baz']))!

	pred = predicate_tags(v('~foo ~bar baz'))!
	assert pred('', tagged([]string{}))!
	assert pred('', tagged(['foo', 'bar']))!
	assert !pred('', tagged(['foo', 'baz']))!
	assert !pred('', tagged(['bar', 'baz']))!

	pred = predicate_tags(v(' ~t1 t2 ~t3,     T4  ~t5 t6'))!
	assert pred('', tagged(['foo', 'bar']))!
	assert pred('', tagged(['foo', 't2', 'bar']))!
	assert !pred('', tagged(['foo', 't2', 'bar', 't3']))!
	assert !pred('', tagged(['t1', 'foo', 't2', 'bar']))!
	assert !pred('', tagged(['t1', 'foo', 't2', 'bar', 't3']))!
	assert !pred('', tagged(['t3', 't2', 't1']))!
	assert !pred('', tagged(['t6', 't5', 't4', 't3', 't2']))!
	assert pred('', tagged(['t6', 't4', 't2']))!

	pred = predicate_tags(v(' t1 , ~t2 t3 ~T4  ~t5 ~t6'))!
	assert pred('', tagged('foo, bar, baz'))!
	assert pred('', tagged('foo, t4, baz'))!
	assert !pred('', tagged('foo, t4, baz, t3'))!
	assert !pred('', tagged('t3, t2'))!
	assert !pred('', tagged('t3, t2, t1'))!
	assert !pred('', tagged('t3 abcde t2 xyz uvw'))!
}

fn tags_result(blacklist Value, kwdict Value) string {
	pred := predicate_tags(blacklist) or { return '${exception.name(err)}: ${err.msg()}' }
	res := pred('', kwdict) or { return '${exception.name(err)}: ${err.msg()}' }
	return res.str()
}

// The results are upstream's.
fn test_predicate_tags_other() {
	json := fn (s string) Value {
		return value.json_loads(s) or { panic(err) }
	}
	for kwdict, result in {
		'{"tags": [{"a": "y", "b": "x"}, {"a": null}]}': 'false'
		'{"tags": [{"a": "z", "b": "x"}, {"a": null}]}': 'true'
		'{"tags": [{"a": "z"}, "y"]}':                   "AttributeError: 'str' object has no attribute 'values'"
		'{"tag_string": "x y"}':                         'true'
		'{"tag_string": "xxxxxxxxxxxxxxxx y"}':          'false'
		'{"tags": [], "tag_string": "x, y"}':            'false'
		'{"tags": "b, y c"}':                            'true'
		'{"tags": {"a": ["y"]}}':                        'KeyError: 0'
		'{"tags": 5}':                                   "TypeError: 'int' object is not subscriptable"
		'{"tags": ["x", {}]}':                           "TypeError: unhashable type: 'dict'"
		'{"tags": ["y", {}]}':                           'false'
	} {
		assert tags_result(v('y'), json(kwdict)) == result, kwdict
	}

	blacklist := v(['# c', '#c', 'A B'])
	assert tags_result(blacklist, tagged(['# c'])) == 'true'
	assert tags_result(blacklist, tagged(['#c'])) == 'false'
	assert tags_result(blacklist, tagged(['a', 'b'])) == 'false'
	assert tags_result(v('ÄÖ'), tagged(['äö'])) == 'false'
	assert tags_result(v('-a'), tagged(['a'])) == 'true'
	assert tags_result(v('-a'), tagged(['b'])) == 'false'
	assert tags_result(v('~a'), tagged(['a'])) == 'false'
	assert tags_result(v([v(1)]), tagged(['a'])) == "AttributeError: 'int' object has no attribute 'strip'"
	assert tags_result(v(true), tagged(['a'])) == "TypeError: 'bool' object is not iterable"
}

// dates is '1' when the predicate is true for a date, '0' when it is not, and '.' when it ends the
// extraction.
fn dates(pred Predicate, strings []string) string {
	mut res := ''
	for s in strings {
		kwdict := new_dict()
		if s != '' {
			kwdict.set('date', dt.parse_iso(s))
		}
		x := pred('', kwdict) or {
			assert exception.is_a(err, .stop)
			res += '.'
			continue
		}
		res += if x { '1' } else { '0' }
	}
	return res
}

@[heap]
struct Asked {
mut:
	date DateTime = dt.none_
}

fn asks(mut asked Asked, result bool) fn (date DateTime) !bool {
	return fn [mut asked, result] (date DateTime) !bool {
		asked.date = date
		return result
	}
}

fn test_predicate_date() {
	list := ['', '2021-11-11 12:34:56', '2021-11-11', '2021-11-10 23:59:59', '2020-10-10 12:34:56',
		'2020-10-10', '2020-10-09']
	before := dt.parse_iso('2021-11-11')
	after := dt.parse_iso('2020-10-10')
	assert dates(predicate_date(before, after: after)!, list) == '10011..'

	mut asked := &Asked{}
	pred := predicate_date(before, after: after, skip: asks(mut asked, true))!
	assert asked.date.isoformat(' ') == '2021-11-11 00:00:00'
	assert dates(pred, list) == '11111..'
}

fn test_predicate_date2() {
	// 'after' > 'before'
	list := ['', '2021-12-12 12:34:56', '2021-11-11 12:34:56', '2021-11-11']
	after := dt.parse_iso('2021-11-11')
	before := dt.parse_iso('2020-10-10')
	assert dates(predicate_date(before, after: after)!, list) == '111.'

	mut asked := &Asked{}
	pred := predicate_date(before, after: after, skip: asks(mut asked, true))!
	assert asked.date.invalid
	assert dates(pred, list) == '111.'
}

fn test_predicate_date_before() {
	list := ['', '2022-11-11', '2020-10-10 12:34:56', '2020-10-10', '2020-10-09 12:34:56', '2020-10-09']
	before := dt.parse_iso('2020-10-10')
	assert dates(predicate_date(before)!, list) == '100011'

	for result in [true, false] {
		mut asked := &Asked{}
		pred := predicate_date(before, skip: asks(mut asked, result))!
		assert asked.date.isoformat(' ') == '2020-10-10 00:00:00'
		assert dates(pred, list) == if result { '111111' } else { '100011' }
	}
}

fn test_predicate_date_after() {
	pred := predicate_date(dt.none_, after: dt.parse_iso('2020-10-10'))!
	assert dates(pred, ['', '2022-11-11', '2020-10-10 12:34:56', '2020-10-10', '2020-10-09 12:34:56',
		'2020-10-09']) == '111...'
}

fn test_predicate_date_type() {
	predicate_date(dt.parse_iso('2020-10-10'))!('', dict({
		'date': v(5)
	})) or {
		assert err.msg() == "'>=' not supported between instances of 'int' and 'datetime.datetime'"
		return
	}
	assert false
}

fn test_predicate_build() {
	mut pred := predicate_build([])
	assert pred('1', Value{})!
	assert pred('1', Value{})!

	pred = predicate_build([predicate_unique()])
	assert pred('1', Value{})!
	assert !pred('1', Value{})!

	pred = predicate_build([predicate_unique(), predicate_range(v('2-3'))!])
	assert !pred('1', Value{})!
	assert !pred('1', Value{})!
	assert pred('2', Value{})!
}
