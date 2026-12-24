// Upstream's test/test_text.py. Its functions also accept what is not a string; here that is left to
// the types, except for those that take a Value.
module text

import encoding.hex
import gallery_dl.value { Value, new_dict, new_list, v }

fn nameext(name string, ext string) string {
	return {
		'filename':  name
		'extension': ext
	}.str()
}

fn dict_str(x Value) string {
	mut m := map[string]string{}
	for key, val in x.items() {
		m[key] = val.str()
	}
	return m.str()
}

fn test_remove_html() {
	result := 'Hello World.'
	assert remove_html('') == ''
	assert remove_html('Hello World.') == result
	assert remove_html(' Hello  World.  ') == result
	assert remove_html('Hello<br/>World.') == result
	assert remove_html("<div><b class='a'>Hello</b><i>World.</i></div>") == result

	assert remove_html('<div></div>') == ''
	assert remove_html(' <div>   </div> ') == ''

	assert remove_html('<div</div>') == ''
	assert remove_html('<div<Hello World.</div>') == ''

	assert remove_html('a <b>c</b> <>', repl: '', sep: '') == 'a c <>'
	assert remove_html('<><b>x', repl: '-', sep: '') == '<>-x'
	assert remove_html('1 < 2') == '1 < 2'
}

fn test_split_html() {
	result := ['Hello', 'World.']
	empty := []string{}
	assert split_html('') == empty
	assert split_html('Hello World.') == ['Hello World.']
	assert split_html(' Hello  World.  ') == ['Hello  World.']
	assert split_html('Hello<br/>World.') == result
	assert split_html(' Hello <br/> World.  ') == result
	assert split_html("<div><b class='a'>Hello</b><i>World.</i></div>") == result

	assert split_html('<i>&lt;foo&gt;</i> <i>&lt;bar&gt; </i>') == ['<foo>', '<bar>']
	assert split_html('<b>a</b> &nbsp; <b>&nbsp;</b>') == ['a', '', '']

	// not in upstream's test: only what is a space before unescape() is left out
	assert split_html('<b>a</b>&nbsp;<i> </i>\u00a0<b>b</b>') == ['a', '', 'b']

	assert split_html('<div></div>') == empty
	assert split_html(' <div>   </div> ') == empty

	assert split_html('<div</div>') == empty
	assert split_html('<div<Hello World.</div>') == empty
}

fn test_slugify() {
	assert slugify('Hello World') == 'hello-world'
	assert slugify('-HeLLo---World-') == 'hello-world'
	assert slugify('_-H#e:l#l:o+\t+W?o!rl=d-_') == 'hello-world'
	assert slugify('_Hello_World_') == 'hello_world'

	assert slugify('') == ''
	assert slugify('-') == ''
	assert slugify('--') == ''

	assert slugify('None') == 'none'
	assert slugify('1') == '1'
	assert slugify('2.3') == '23'
}

fn test_sanitize_whitespace() {
	assert sanitize_whitespace('Hello World') == 'Hello World'
	assert sanitize_whitespace('Hello\tWorld') == 'Hello World'
	assert sanitize_whitespace('  Hello   World  ') == 'Hello World'
	assert sanitize_whitespace('\tHello  \n\tWorld  ') == 'Hello World'

	assert sanitize_whitespace('') == ''
	assert sanitize_whitespace(' ') == ''
	assert sanitize_whitespace('      ') == ''
	assert sanitize_whitespace(' \t\n ') == ''
}

fn test_ensure_http_scheme() {
	result := 'https://example.org/filename.ext'
	assert ensure_http_scheme('') == ''
	assert ensure_http_scheme('example.org/filename.ext') == result
	assert ensure_http_scheme('/example.org/filename.ext') == result
	assert ensure_http_scheme('//example.org/filename.ext') == result
	assert ensure_http_scheme('://example.org/filename.ext') == result

	assert ensure_http_scheme(result) == result
	assert ensure_http_scheme('http://example.org/filename.ext') == 'http://example.org/filename.ext'
	assert ensure_http_scheme('htp://example.org/filename.ext') == 'https://htp://example.org/filename.ext'
}

fn test_root_from_url() {
	mut result := 'https://example.org'
	assert root_from_url('https://example.org') == result
	assert root_from_url('https://example.org/') == result
	assert root_from_url('https://example.org/path') == result
	assert root_from_url('example.org/') == result
	assert root_from_url('example.org/path/') == result

	result = 'http://example.org'
	assert root_from_url('http://example.org') == result
	assert root_from_url('http://example.org/') == result
	assert root_from_url('http://example.org/path/') == result
	assert root_from_url('example.org/', 'http://') == result
}

fn test_filename_from_url() {
	result := 'filename.ext'
	assert filename_from_url('') == ''
	assert filename_from_url('filename.ext') == result
	assert filename_from_url('/filename.ext') == result
	assert filename_from_url('example.org/filename.ext') == result
	assert filename_from_url('http://example.org/v2/filename.ext') == result
	assert filename_from_url('http://example.org/v2/filename.ext?param=value#frag') == result
}

fn test_ext_from_url() {
	result := 'ext'
	assert ext_from_url('') == ''
	assert ext_from_url('filename') == ''
	assert ext_from_url('filename.ext') == result
	assert ext_from_url('/filename.ExT') == result
	assert ext_from_url('example.org/filename.ext') == result
	assert ext_from_url('http://example.org/v2/filename.ext') == result
	assert ext_from_url('http://example.org/v2/filename.ext?param=value#frag') == result
}

fn test_nameext_from_url() {
	empty := nameext('', '')
	result := nameext('filename', 'ext')
	assert dict_str(nameext_from_url('')) == empty
	assert dict_str(nameext_from_url('filename.ext')) == result
	assert dict_str(nameext_from_url('/filename.ExT')) == result
	assert dict_str(nameext_from_url('example.org/filename.ext')) == result
	assert dict_str(nameext_from_url('http://example.org/v2/filename.ext')) == result
	assert dict_str(nameext_from_url('http://example.org/v2/filename.ext?param=value#frag')) == result
	assert dict_str(nameext_from_url('http://example.org/v2/foo%202?bar&<>.ext?param=value#frag')) == nameext('foo 2',
		'')

	long := 'httpswww.example.orgpath-path-path-path-path-path-path-path'
	assert dict_str(nameext_from_url(long)) == nameext(long, '')
}

fn test_nameext_from_name() {
	assert dict_str(nameext_from_name('')) == nameext('', '')
	assert dict_str(nameext_from_name('filename.ext')) == nameext('filename', 'ext')
	assert dict_str(nameext_from_name('foo%202?bar&<>.ext')) == nameext('foo%202?bar&<>', 'ext')

	long := 'httpswww.example.orgpath-path-path-path-path-path-path-path'
	assert dict_str(nameext_from_name(long)) == nameext(long, '')

	// into a dict
	data := new_dict()
	data.set('id', 1)
	nameext_from_name('a.b', data)
	assert data.repr() == "{'id': 1, 'filename': 'a', 'extension': 'b'}"
}

fn test_filename_from_contentdisposition() {
	f := filename_from_contentdisposition
	assert f('') == ''
	assert f('inline') == ''

	assert f('attachment; filename=example.pdf') == 'example.pdf'
	assert f('attachment; filename="example.pdf"') == 'example.pdf'
	assert f('attachment; filename=example.pdf; ') == 'example.pdf'
	assert f('attachment; filename="example.pdf"; ') == 'example.pdf'
	assert f('attachment; filename="foo%20bar.pdf"; ') == 'foo%20bar.pdf'

	assert f('attachment; ' + 'filename="example.pdf"; ' + "filename*=UTF-8''%E2%82%ACrates.pdf") == '€rates.pdf'
	assert f('attachment; ' + 'filename="example.pdf"; ' + 'filename*="UTF-8\'\'%E2%82%ACrates.pdf"') == '€rates.pdf'

	date := 'creation-date="Wed, 12 Feb 2025 10:00:00 GMT"'
	assert f('attachment; ' + 'filename=report.csv; ' + date) == 'report.csv'
	assert f('attachment; ' + 'filename="report.csv"; ' + date) == 'report.csv'

	assert f('attachment; ' + 'filename=report2.csv; ' + 'filename*="UTF-8\'\'re%20port.ext"' + date) == 're port.ext'
	assert f('attachment; ' + 'filename="report2.csv"; ' + date + '; ' +
		"filename*=UTF-8''re%20port.ext") == 're port.ext'
}

fn extract_is(txt string, begin string, end string, pos int, want string, want_pos int) bool {
	res, next := extract(txt, begin, end, pos)
	return res == want && next == want_pos
}

fn test_extract() {
	txt := '<a><b>'
	assert extract_is(txt, '<', '>', 0, 'a', 3)
	assert extract_is(txt, 'X', '>', 0, '', 0)
	assert extract_is(txt, '<', 'X', 0, '', 0)
	for i in 1 .. 4 {
		assert extract_is(txt, '<', '>', i, 'b', 6)
	}
	for i in 4 .. 10 {
		assert extract_is(txt, '<', '>', i, '', i)
	}
	// a negative position counts from the end
	assert extract_is(txt, '<', '>', -1, '', -1)
	assert extract_is(txt, '<', '>', -3, 'b', 6)
	assert extract_is(txt, '<', '>', -9, 'a', 3)
}

fn test_extr() {
	txt := '<a><b>'
	assert extr(txt, 'X', '>') == ''
	assert extr(txt, '<', 'X') == ''
	assert extr(txt, '<', '>') == 'a'
	assert extr(txt, '><', '>') == 'b'

	assert extr(txt, '<', 'X', 'none') == 'none'
	assert extr_opt(txt, '<', 'X') == none
	assert extr_opt(txt, '<', '>')? == 'a'
}

fn test_iextr() {
	txt := "foo <b id='e'>/b/a/r/</b> baz"
	assert iextr(txt, '/', '>', '<') == '/b/a/r/'
	assert iextr(txt, 'b', '<', '>') == "b id='e'"
	assert iextr(txt, "'e'", '<', '>') == "b id='e'"
	assert iextr(txt, '=', 'b ', '>') == "id='e'"

	assert iextr(txt, 'z', 'X', '>') == ''
	assert iextr(txt, 'X', '<', '>') == ''
	assert iextr(txt, 'z', '<', '>') == ''
	assert iextr(txt, 'z', '[', ']', 'none') == 'none'
}

fn rextract_is(txt string, begin string, end string, pos int, want string, want_pos int) bool {
	res, next := rextract(txt, begin, end, pos)
	return res == want && next == want_pos
}

fn test_rextract() {
	txt := '<a><b>'
	b, pos := rextract(txt, '<', '>')
	assert b == 'b' && pos == 3
	x, none1 := rextract(txt, 'X', '>')
	assert x == '' && none1 == -1
	y, none2 := rextract(txt, '<', 'X')
	assert y == '' && none2 == -1

	for i := 10; i > 3; i-- {
		assert rextract_is(txt, '<', '>', i, 'b', 3)
	}
	for i := 3; i > 0; i-- {
		assert rextract_is(txt, '<', '>', i, 'a', 0)
	}
}

fn test_rextr() {
	txt := '<a><b>'
	assert rextr(txt, '<', '>') == 'b'
	assert rextr(txt, 'X', '>') == ''
	assert rextr(txt, '<', 'X') == ''

	for i := 10; i > 3; i-- {
		assert rextr(txt, '<', '>', pos: i) == 'b'
	}
	for i := 3; i > 0; i-- {
		assert rextr(txt, '<', '>', pos: i) == 'a'
	}

	assert rextr(txt, '[', ']', pos: -1, default: 'none') == 'none'
	assert rextr(txt, '[', ']', default: 'none') == 'none'
}

fn test_extract_all() {
	txt := '[c][b][a]: xyz! [d][e'
	empty, p0 := extract_all(txt, [])
	assert empty.repr() == '{}' && p0 == 0

	d1, p1 := extract_all(txt, [['C', '[', ']'], ['B', '[', ']'], ['A', '[', ']']])
	assert d1.repr() == "{'C': 'c', 'B': 'b', 'A': 'a'}" && p1 == 9

	d2, p2 := extract_all(txt, [['', '[', ']'], ['', '[', ']'], ['A', '[', ']']])
	assert d2.repr() == "{'A': 'a'}" && p2 == 9
	d3, p3 := extract_all(txt, [['', '[', ']'], ['', '[', ']'], ['', '[', ']']])
	assert d3.repr() == '{}' && p3 == 9

	d4, p4 := extract_all(txt, [['C', '[', ']'], ['X', 'X', 'X'], ['B', '[', ']']])
	assert d4.repr() == "{'C': 'c', 'X': None, 'B': 'b'}" && p4 == 6

	d5, p5 := extract_all(txt, [['B', '[', ']'], ['A', '[', ']']], pos: 1)
	assert d5.repr() == "{'B': 'b', 'A': 'a'}" && p5 == 9

	values := new_dict()
	values.set('A', 'a')
	values.set('B', 'b')
	d6, p6 := extract_all(txt, [['C', '[', ']']], values: values)
	assert d6.repr() == "{'A': 'a', 'B': 'b', 'C': 'c'}" && p6 == 3
	assert d6.same(values)
}

fn test_extract_iter() {
	txt := '[c][b][a]: xyz! [d][e'
	assert extract_iter('', '[', ']') == []
	assert extract_iter('[a]', '[', ']') == ['a']
	assert extract_iter(txt, '[', ']') == ['c', 'b', 'a', 'd']
	assert extract_iter(txt, 'X', 'X') == []
	assert extract_iter(txt, '[', ']', 6) == ['a', 'd']
}

fn test_extract_from() {
	txt := '[c][b][a]: xyz! [d][e'
	mut e := extract_from(txt)
	assert e.get('[', ']') == 'c'
	assert e.get('[', ']') == 'b'
	assert e.get('[', ']') == 'a'
	assert e.get('[', ']') == 'd'
	assert e.get('[', ']') == ''
	assert e.get('[', ']') == ''

	mut f := extract_from(txt, pos: 6, default: 'END')
	assert f.get('[', ']') == 'a'
	assert f.get('[', ']') == 'd'
	assert f.get('[', ']') == 'END'
	assert f.get('[', ']') == 'END'
}

fn test_extract_urls() {
	assert extract_urls('') == []
	assert extract_urls('<p>foo </p> &amp; bar <p> </p>') == []
	txt := '<p>
  <a href="http://www.example.com">Lorem ipsum dolor sit amet</a>.
  Duis aute irure <a href="http://blog.example.org/lorem?foo=bar">
  http://blog.example.org</a>.
</p>'
	assert extract_urls(txt) == ['http://www.example.com', 'http://blog.example.org/lorem?foo=bar',
		'http://blog.example.org']
	assert extract_urls('http http:// https://ä.b/ü\u00a0c hhttp://x\\') == [
		'https://ä.b/ü',
		'http://x',
	]
}

fn test_parse_hex_escapes() {
	assert parse_hex_escapes('') == ''
	assert parse_hex_escapes('foobar') == 'foobar'
	assert parse_hex_escapes('foo bar') == 'foo bar'
	assert parse_hex_escapes('foo\\x20bar') == 'foo bar'
	assert parse_hex_escapes('foo\\x20\\x2f\\x20bar') == 'foo / bar'
	assert parse_hex_escapes('foo\\x1zar') == 'foo\\x1zar'
	assert parse_hex_escapes('\\x20foo\\x20\\x2F barÿ') == ' foo / barÿ'
}

fn test_parse_unicode_escapes() {
	assert parse_unicode_escapes('') == ''
	assert parse_unicode_escapes('foobar') == 'foobar'
	assert parse_unicode_escapes('foo’bar') == 'foo’bar'
	assert parse_unicode_escapes('foo\\u2019bar') == 'foo’bar'
	assert parse_unicode_escapes('foo\\u201bar') == 'foo‛ar'
	assert parse_unicode_escapes('foo\\u201zar') == 'foo\\u201zar'
	assert parse_unicode_escapes('\\u2018foo\\u2019\\u2020bar\\u00ff') == '‘foo’†barÿ'
}

fn test_parse_bytes() {
	assert parse_bytes(0) == 0
	assert parse_bytes(50) == 50
	assert parse_bytes('0') == 0
	assert parse_bytes('50') == 50
	assert parse_bytes('50k') == 50 * i64(1024)
	assert parse_bytes('50m') == 50 * i64(1024) * 1024
	assert parse_bytes('50g') == 50 * i64(1024) * 1024 * 1024
	assert parse_bytes('50t') == 50 * i64(1024) * 1024 * 1024 * 1024
	assert parse_bytes('50p') == 50 * i64(1024) * 1024 * 1024 * 1024 * 1024
	assert parse_bytes(' 50p ') == 50 * i64(1024) * 1024 * 1024 * 1024 * 1024

	assert parse_bytes(123.456) == 123
	assert parse_bytes('123.456') == 123
	assert parse_bytes('123.567') == 124
	assert parse_bytes(' 123.89 ') == 124
	assert parse_bytes('0.5M') == 512 * 1024

	for x in [new_list(), new_dict(), value.none_, v('')] {
		assert parse_bytes(x) == 0
	}
	assert parse_bytes('NaN') == 0
	assert parse_bytes('invalid') == 0
	assert parse_bytes(' 123 kb ') == 0
	assert parse_bytes('invalid', -1) == -1

	assert parse_bytes_base('0', 1000, 0) == 0
	assert parse_bytes_base('50', 1000, 0) == 50
	assert parse_bytes_base('50k', 1000, 0) == 50_000
	assert parse_bytes_base('50m', 1000, 0) == 50_000_000
	assert parse_bytes_base(' 50p ', 10, 0) == 5_000_000
	assert parse_bytes_base('invalid', 1000, -1) == -1
}

fn test_parse_int() {
	assert parse_int(0) == 0
	assert parse_int('0') == 0
	assert parse_int(123) == 123
	assert parse_int('123') == 123

	invalid := [new_list(), new_dict(), value.none_, v('')]
	for x in invalid {
		assert parse_int(x) == 0
	}
	assert parse_int('123.456') == 0
	assert parse_int('zzz') == 0
	assert parse_int([v(1), v(2), v(3)]) == 0
	assert parse_int(value.dict({
		'1': v(2)
	})) == 0

	for x in invalid {
		assert parse_int(x, 7) == 7
		assert parse_int_opt(x) == none
	}
	assert parse_int('zzz', 7) == 7
}

fn test_parse_float() {
	assert parse_float(0) == 0.0
	assert parse_float('0') == 0.0
	assert parse_float(123) == 123.0
	assert parse_float('123') == 123.0
	assert parse_float(123.456) == 123.456
	assert parse_float('123.456') == 123.456

	invalid := [new_list(), new_dict(), value.none_, v('')]
	for x in invalid {
		assert parse_float(x) == 0.0
	}
	assert parse_float('zzz') == 0.0
	assert parse_float([v(1), v(2), v(3)]) == 0.0

	for x in invalid {
		assert parse_float(x, 1.5) == 1.5
	}
	assert parse_float('zzz', 1.5) == 1.5
}

fn test_parse_query() {
	assert parse_query('').repr() == '{}'
	assert parse_query('foo=1').repr() == "{'foo': '1'}"
	assert parse_query('foo=1&bar=2').repr() == "{'foo': '1', 'bar': '2'}"

	assert parse_query('bar').repr() == '{}'
	assert parse_query('bar=').repr() == "{'bar': ''}"
	assert parse_query('bar', true).repr() == "{'bar': ''}"
	assert parse_query('foo=1&bar').repr() == "{'foo': '1'}"
	assert parse_query('foo=1&bar=').repr() == "{'foo': '1', 'bar': ''}"
	assert parse_query('foo=1&bar', true).repr() == "{'foo': '1', 'bar': ''}"
	assert parse_query('foo=1&bar&baz=3').repr() == "{'foo': '1', 'baz': '3'}"
	assert parse_query('foo=1&bar=&baz=3').repr() == "{'foo': '1', 'bar': '', 'baz': '3'}"
	assert parse_query('foo=1&bar&baz=3', true).repr() == "{'foo': '1', 'bar': '', 'baz': '3'}"

	assert parse_query('foo=1&foo=2').repr() == "{'foo': '1'}"
	assert parse_query('foo=1&bar=2&foo=3&bar=4').repr() == "{'foo': '1', 'bar': '2'}"
}

fn test_parse_query_list() {
	assert parse_query_list('', []).repr() == '{}'
	assert parse_query_list('foo=1', []).repr() == "{'foo': '1'}"
	assert parse_query_list('foo=1&bar=2', []).repr() == "{'foo': '1', 'bar': '2'}"
	assert parse_query_list('%C3%A4%26=%E3%81%82%E3%81%A8&%23=%3F', []).repr() == "{'ä&': 'あと', '#': '?'}"

	assert parse_query_list('bar', []).repr() == '{}'
	assert parse_query_list('foo=1&bar', []).repr() == "{'foo': '1'}"
	assert parse_query_list('foo=1&bar&baz=3', []).repr() == "{'foo': '1', 'baz': '3'}"

	assert parse_query_list('foo=1&foo=2', ['foo']).repr() == "{'foo': ['1', '2']}"
	assert parse_query_list('foo=1&bar=2&foo=3&bar=4&foo=5', ['foo', 'baz']).repr() == "{'foo': ['1', '3', '5'], 'bar': '2'}"
}

fn test_build_query() {
	assert build_query(new_dict()) == ''
	assert build_query(v({
		'foo': '1'
	})) == 'foo=1'
	assert build_query(v({
		'foo': '1'
		'bar': '2'
	})) == 'foo=1&bar=2'
	assert build_query(value.dict({
		'foo': v(1)
		'bar': v('2')
	})) == 'foo=1&bar=2'

	assert build_query(v({
		'bar': ''
	})) == 'bar='
	assert build_query(v({
		'foo': '1'
		'bar': ''
		'baz': '3'
	})) == 'foo=1&bar=&baz=3'

	assert build_query(v({
		'ä&': 'あと'
		'#':  '?'
	})) == '%C3%A4%26=%E3%81%82%E3%81%A8&%23=%3F'
}

fn test_decode_utf8() {
	assert decode_utf8('aé—😀'.bytes())! == 'aé—😀'
	assert decode_utf8([]u8{})! == ''
	for data, message in {
		'9f':     'byte 0x9f in position 0: invalid start byte'
		'61e282': 'bytes in position 1-2: unexpected end of data'
		'e220':   'byte 0xe2 in position 0: invalid continuation byte'
		'e28241': 'bytes in position 0-1: invalid continuation byte'
	} {
		decode_utf8(hex.decode(data)!) or {
			assert value.error_name(err) == 'UnicodeDecodeError'
			assert err.msg() == "'utf-8' codec can't decode ${message}"
			continue
		}
		assert false, data
	}
}
