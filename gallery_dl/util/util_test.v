// The parts of upstream's test/test_util.py for util.v, duration.v and select.v
module util

import math
import os
import rand
import gallery_dl.http
import gallery_dl.logging
import gallery_dl.text
import gallery_dl.value { Value, new_dict, new_list, v }

fn json(s string) Value {
	return value.json_loads(s) or { panic(err) }
}

fn test_code_to_language() {
	assert code_to_language('') == ''
	assert code_to_language('', 'x') == 'x'
	assert code_to_language('xx') == ''
	assert code_to_language('xx', 'x') == 'x'
	assert code_to_language('en') == 'English'
	assert code_to_language('FR') == 'French'
	assert code_to_language('xx', 'default') == 'default'
}

fn test_language_to_code() {
	assert language_to_code('') == ''
	assert language_to_code('', 'x') == 'x'
	assert language_to_code('Nothing') == ''
	assert language_to_code('Nothing', 'x') == 'x'
	assert language_to_code('English') == 'en'
	assert language_to_code('fRENch') == 'fr'
}

fn test_bencode() {
	assert bencode(0) == ''
	assert bencode(123) == '123'
	assert bencode(123, '01') == '1111011'
	assert bencode(123, 'BA') == 'AAAABAA'
}

fn test_bdecode() {
	assert bdecode('') == 0
	assert bdecode('123') == 123
	assert bdecode('1111011', '01') == 123
	assert bdecode('AAAABAA', 'BA') == 123
}

fn test_bencode_bdecode() {
	for _ in 0 .. 100 {
		n := rand.u64n(1000000)!
		for alphabet in ['01', '0123456789', 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ'] {
			assert bdecode(bencode(n, alphabet), alphabet) == n
		}
	}
}

fn test_b36() {
	assert b36encode(0) == ''
	assert b36encode(16) == 'g'
	assert b36encode(37) == '11'
	assert b36encode(123) == '3f'
	assert b36encode(1234567890) == 'kf12oi'

	assert b36decode('')! == v(0)
	assert b36decode('g')! == v(16)
	assert b36decode('11')! == v(37)
	assert b36decode('3f')! == v(123)
	assert b36decode('kf12oi')! == v(1234567890)
	assert b36decode('KF12OI')! == v(1234567890)
	b36decode('a-b') or {
		assert value.error_name(err) == 'ValueError'
		assert err.msg() == "invalid literal for int() with base 36: 'a-b'"
		return
	}
	assert false
}

fn test_b64() {
	for data, encoded in {
		'':            ''
		'foo':         'Zm9v'
		'bar':         'YmFy'
		'foobar':      'Zm9vYmFy'
		'Hello World': 'SGVsbG8gV29ybGQ='
		'Hello Worl':  'SGVsbG8gV29ybA=='
	} {
		assert b64encode(data.bytes()) == encoded.trim_right('=')
		assert b64rencode(data.bytes()) == encoded
		assert b64decode(encoded)! == data
		assert b64decode(encoded.trim_right('='))! == data
		assert b64rdecode(encoded)! == data.bytes()
	}
	assert b64decode('SGVsbG8gV29ybG==')! == 'Hello Worl'
	assert b64decode('SGVsbG8gV29ybG')! == 'Hello Worl'
	for data, expected in {
		'SGVsbG8gV29ybGQ': ['Error', 'Incorrect padding']
		'SGVsbG8gV29ybGé': ['ValueError', 'string argument should contain only ASCII characters']
	} {
		mut raised := []string{}
		b64rdecode(data) or { raised = [value.error_name(err), err.msg()] }
		assert raised == expected
	}
}

fn test_decrypt_xor() {
	assert decrypt_xor('CQAVBwY=', 'ab'.bytes())! == 'hbteg'
	assert decrypt_xor('0a07', 'ab'.bytes(), base64: false, fromhex: true)! == 'ke'

	assert xor_error('CQAVBwY') == 'Error: Incorrect padding'
	assert xor_error('ä') == 'ValueError: string argument should contain only ASCII characters'
	assert xor_error('nw==') == "UnicodeDecodeError: 'utf-8' codec can't decode byte 0xfe in position 0: invalid start byte"
	assert xor_error('eng=', fromhex: true).starts_with('ValueError: non-hexadecimal number found in fromhex() arg')
	assert xor_error('MDA0', fromhex: true).starts_with('ValueError: ')
}

fn xor_error(encrypted string, a DecryptXorArgs) string {
	res := decrypt_xor(encrypted, 'ab'.bytes(), a) or {
		return '${value.error_name(err)}: ${err.msg()}'
	}
	return 'no error: ${res}'
}

fn test_unique() {
	assert unique([]) == []
	assert unique('AABBCC'.split('')) == ['A', 'B', 'C']
	assert unique('ABABABCAABBCC'.split('')) == ['A', 'B', 'C']
	assert unique(['1', '2', '1', '3', '2', '1']) == ['1', '2', '3']
}

fn test_unique_sequence() {
	assert unique_sequence([]) == []
	assert unique_sequence('AABBCC'.split('')).join('') == 'ABC'
	assert unique_sequence('ABABABCAABBCC'.split('')).join('') == 'ABABABCABC'
	assert unique_sequence(['1', '2', '1', '3', '2', '1']).join('') == '121321'
}

fn test_contains() {
	c := json('[1, "2", 3, 4, "5", "foo"]')
	assert contains(c, v(1))
	assert contains(c, v('foo'))
	assert contains(c, json('[1, 3, "5"]'))
	assert contains(c, value.tuple([v(1), v(3), v('5')]))
	assert contains(c, v(['a', 'b', '5']))
	assert !contains(c, v('bar'))
	assert !contains(c, json('[2, 5, "bar"]'))

	mut s := v('1 2 3 asd qwe y(+)c f(+)(-) bar')
	assert contains(s, v('y(+)c'))
	assert contains(s, v(['asd', 'qwe', 'yxc']))
	assert contains(s, v(['sdf', 'dfg', 'qwe']))
	assert !contains(s, v('tag1'))
	assert !contains(s, v(['tag1', 'tag2', 'tag3']))

	assert contains(s, v('(+)'), '')
	assert contains(s, v(['(-)', '(+)']), '')

	s = v('1, 2, 3, asd, qwe, y(+)c, f(+)(-), bar')
	assert contains(s, v('y(+)c'), ', ')
	assert contains(s, v(['sdf', 'dfg', 'qwe']), ', ')
	assert !contains(s, v('tag1'), ', ')
}

fn test_hashes() {
	assert md5('') == 'd41d8cd98f00b204e9800998ecf8427e'
	assert md5('hello') == '5d41402abc4b2a76b9719d911017c592'
	assert md5('ワルド') == '051f29cd6c942cf110a0ccc5729871d2'

	assert sha1('') == 'da39a3ee5e6b4b0d3255bfef95601890afd80709'
	assert sha1('hello') == 'aaf4c61ddcc5e8a2dabede0f3b482cd9aea9434d'
	assert sha1('ワルド') == '0cbe319081aa0e9298448ec2bb16df8c494aa04e'
}

fn is_single(s Selection, val f64) bool {
	for _ in 0 .. 10 {
		if !s.set || s.get() != val {
			return false
		}
	}
	return true
}

fn is_range(s Selection, lower f64, upper f64) bool {
	for _ in 0 .. 10 {
		x := s.get()
		if x < lower || x > upper || (s.integer && x != math.floor(x)) {
			return false
		}
	}
	return s.set
}

fn test_build_selection_func() {
	empty := [v(0), v(0.0), v(''), value.none_, new_list()]
	for x in empty {
		assert !build_selection_func(x)!.set
		assert is_single(build_selection_func(x, min: 1.0)!, 1.0)
	}

	assert is_single(build_selection_func(v(3))!, 3)
	assert is_single(build_selection_func(v(3.0))!, 3)
	assert is_single(build_selection_func(v('3'))!, 3)
	assert is_single(build_selection_func(v('3.0-'))!, 3)
	assert is_single(build_selection_func(v('  3  -'))!, 3)

	assert is_range(build_selection_func(json('[2, 4]'))!, 2, 4)
	assert is_range(build_selection_func(json('[2.0, 4.0]'))!, 2, 4)
	assert is_range(build_selection_func(v('2-4'))!, 2, 4)
	assert is_range(build_selection_func(v('  2.0  - 4 '))!, 2, 4)

	assert is_single(build_selection_func(v('3'), bytes: true)!, 3)
	assert is_single(build_selection_func(v('3.0-'), bytes: true)!, 3)
	assert is_single(build_selection_func(v('  3  -'), bytes: true)!, 3)
	assert is_range(build_selection_func(v('2k-4k'), bytes: true)!, 2048, 4096)
	assert is_range(build_selection_func(v('  2.0k  - 4k '), bytes: true)!, 2048, 4096)

	mut msg := ''
	build_selection_func(v('abc')) or { msg = err.msg() }
	assert msg == "could not convert string to float: 'abc'"
}

fn grows(x string, lower []f64, upper []f64) !bool {
	b := build_duration_func_ex(v(x))!
	for i in 0 .. lower.len {
		val := b.get(i + 1)
		if val < lower[i] || val > upper[i] {
			println('${x}: ${val} is not from ${lower[i]} to ${upper[i]}')
			return false
		}
	}
	return b.set
}

fn grows_to(x string, vals []f64) !bool {
	return grows(x, vals, vals)
}

fn test_build_duration_func_ex() {
	for x in [v(0), v(0.0), v(''), value.none_, new_list()] {
		assert !build_duration_func_ex(x)!.set
	}

	assert grows_to('3', [3.0, 3, 3, 3])!
	assert grows('3-5', [3.0, 3, 3, 3], [5.0, 5, 5, 5])!

	assert grows_to('lin=3', [3.0, 6, 9, 12, 15])!
	assert grows_to('lin:8=3', [11.0, 14, 17, 20, 23])!
	assert grows_to('lin:8:20=5', [13.0, 18, 20, 20, 20])!
	assert grows('lin=2-5', [2.0, 4, 6, 8, 10], [5.0, 10, 15, 20, 25])!
	assert grows('lin:8=2-5', [10.0, 12, 14, 16, 18], [13.0, 18, 23, 28, 33])!
	assert grows('lin:8:20=2-5', [10.0, 12, 14, 16, 18], [13.0, 18, 20, 20, 20])!

	assert grows_to('exp=3', [3.0, 6, 12, 24, 48])!
	assert grows_to('exp:1.5=3', [3.0, 4.5, 6.75, 10.125])!
	assert grows_to('exp::20:40=3', [23.0, 26, 32, 40, 40])!
	assert grows('exp=2-4', [2.0, 4, 8, 16, 32], [4.0, 8, 16, 32, 64])!
	assert grows('exp:3=2-4', [2.0, 6, 18, 54, 162], [4.0, 12, 36, 108, 324])!
	assert grows('exp:3::40=2-4', [2.0, 6, 18, 40, 40], [4.0, 12, 40, 40, 40])!

	mut msg := ''
	build_duration_func_ex(v('foo=3')) or { msg = err.msg() }
	assert msg == "Invalid duration type 'foo'"
}

const extr = Names{'test_category', 'test_subcategory', 'test_basecategory'}
const parent = Names{'test_category', 'test_subcategory_parent', 'test_basecategory'}
const alt = Names{'test_category_alt', 'test_subcategory', 'test_basecategory'}

fn allowed(f ExtractorFilter) []bool {
	return [f(extr), f(parent), f(alt)]
}

fn test_extractor_filter() {
	assert allowed(build_extractor_filter(v(''))) == [true, true, true]
	assert allowed(build_extractor_filter(v('test_category'))) == [false, false, true]
	assert allowed(build_extractor_filter(v('*:test_subcategory'))) == [false, true, false]
	assert allowed(build_extractor_filter(v('test_basecategory'))) == [false, false, false]
	assert allowed(build_extractor_filter(v('test_category:test_subcategory'))) == [
		false,
		true,
		true,
	]
	assert allowed(build_extractor_filter(v(['test_category', '*:test_subcategory']))) == [
		false,
		false,
		false,
	]

	// whitelist
	assert allowed(build_extractor_filter(v(''), whitelist: true)) == [false, false, false]
	assert allowed(build_extractor_filter(v('test_category:test_subcategory'), whitelist: true)) == [
		true,
		false,
		false,
	]
	assert allowed(build_extractor_filter(v(['test_category:test_subcategory',
		'*:test_subcategory_parent']), whitelist: true)) == [true, true, false]

	// special
	f := build_extractor_filter(v(''), special: special_extractors)
	assert allowed(f) == [true, true, true]
	assert !f(Names{'oauth', 'x', ''})
}

fn test_build_proxy_map() {
	assert build_proxy_map(value.none_).is_none()
	assert build_proxy_map(v(5)).is_none()
	assert build_proxy_map(v('//localhost:80')).repr() == "{'http': 'http://localhost:80', 'https': 'http://localhost:80'}"
	assert build_proxy_map(v('socks5://a')).get('https') == v('socks5://a')
	assert build_proxy_map(json('{"https": "a:1", "http": "https://b"}')).repr() == "{'https': 'http://a:1', 'http': 'https://b'}"

	mut lines := []string{}
	mut lines_ref := &lines
	log := &logging.Logger{
		level:     logging.debug
		propagate: false
		handlers:  [&logging.Handler{
			write: fn [mut lines_ref] (line string) ! {
				lines_ref << line
			}
		}]
	}
	build_proxy_map(v(5), log)
	build_proxy_map(v('a:1'), log)
	assert lines == ['Invalid proxy specifier: None',
		"Proxy Map: {'http': 'http://a:1', 'https': 'http://a:1'}"]
}

fn test_extract_headers() {
	headers := [
		http.Header{
			name: 'Content-Disposition'
			val:  'attachment; filename="name.png"'
		},
		http.Header{
			name: 'Last-Modified'
			val:  'Thu, 24 Dec 2026 05:30:37 +0300'
		},
	]
	data := extract_headers(http.new_response(&http.Prepared{}, 200, 'OK', headers, []))
	assert data.get('Last-Modified') == v('Thu, 24 Dec 2026 05:30:37 +0300')
	assert data.get('filename') == v('name')
	assert data.get('extension') == v('png')
	assert data.get('date').repr() == 'datetime.datetime(2026, 12, 24, 5, 30, 37)'
}

fn test_generate_token() {
	mut tokens := map[string]bool{}
	for _ in 0 .. 100 {
		token := generate_token()
		tokens[token] = true
		assert token.len == 16 * 2
		assert token.bytes().all(it in '0123456789abcdef'.bytes())
	}
	assert tokens.len >= 99
	assert generate_token(80).len == 80 * 2
}

fn test_generate_uuid() {
	mut uuids := map[string]bool{}
	for _ in 0 .. 100 {
		uuid := generate_uuid()
		uuids[uuid] = true
		assert uuid.split('-').map(it.len) == [8, 4, 4, 4, 12]
		assert uuid.replace('-', '').bytes().all(it in '0123456789abcdef'.bytes())
		assert uuid[14] == `4`
		assert uuid[19] in [`8`, `9`, `a`, `b`]
	}
	assert uuids.len >= 99
}

fn test_format_bytes() {
	for num, expected in {
		0:                        ['0', '0']
		1:                        ['1', '1']
		12:                       ['12', '12']
		123:                      ['123', '123']
		1023:                     ['1.02K', '1023']
		1024:                     ['1.02K', '1.00Ki']
		1234:                     ['1.23K', '1.21Ki']
		12345:                    ['12.34K', '12.06Ki']
		123456:                   ['123.45K', '120.56Ki']
		1179648:                  ['1.17M', '1.12Mi']
		1234567:                  ['1.23M', '1.18Mi']
		12345678:                 ['12.34M', '11.77Mi']
		123456789:                ['123.45M', '117.74Mi']
		1234567890:               ['1.23G', '1.15Gi']
		i64(1234567890123456789): ['1.23E', '1.07Ei']
	} {
		assert [format_bytes_decimal(num), format_bytes_binary(num)] == expected
	}
}

fn combined(a string, b string) string {
	return json_dumps(combine_dict(json(a), json(b)))
}

fn test_combine_dict() {
	assert combined('{}', '{}') == '{}'
	assert combined('{"1": 1, "2": 2}', '{"2": 4, "4": 8}') == '{"1":1,"2":4,"4":8}'
	assert combined('{"1": {"11": 22, "12": 24}, "2": {"13": 26, "14": 28}}', '{"1": {"11": 33, "13": 39}, "2": "str"}') == '{"1":{"11":33,"12":24,"13":39},"2":"str"}'
	assert combined('{"1": {"2": {"3": {"4": {"1": "a", "2": "b"}}}}}', '{"1": {"2": {"3": {"4": {"1": "A", "3": "C"}}}}}') == '{"1":{"2":{"3":{"4":{"1":"A","2":"b","3":"C"}}}}}'
}

fn test_transform_dict() {
	to_str := fn (x Value) !Value {
		return v(x.str())
	}
	to_int := fn (x Value) !Value {
		return v(text.parse_int(x))
	}
	mut d := new_dict()
	transform_dict(d, to_str)!
	assert d.repr() == '{}'

	d = json('{"1": 123, "2": "123", "3": true, "4": null}')
	transform_dict(d, to_str)!
	assert d.repr() == "{'1': '123', '2': '123', '3': 'True', '4': 'None'}"

	d = json('{"1": 123, "2": "123", "3": "foo", "4": {"11": 321, "12": "321", "13": "bar"}}')
	transform_dict(d, to_int)!
	assert json_dumps(d) == '{"1":123,"2":123,"3":0,"4":{"11":321,"12":321,"13":0}}'
}

fn test_filter_dict() {
	assert filter_dict(new_dict()).repr() == '{}'
	d := json('{"foo": 123, "bar": [], "baz": null}')
	r := filter_dict(d)
	assert r == d
	assert !r.same(d)
	assert filter_dict(json('{"foo": 123, "_bar": [], "__baz__": null}')).repr() == "{'foo': 123}"

	delete_items(d, ['foo', 'x'])
	assert d.repr() == "{'bar': [], 'baz': None}"
}

fn test_number_to_string() {
	assert number_to_string(v(1)) == v('1')
	assert number_to_string(v(1.0)) == v('1.0')
	assert number_to_string(v('1.0')) == v('1.0')
	assert number_to_string(json('[1]')) == json('[1]')
	assert number_to_string(v(true)).repr() == 'True'
	assert number_to_string(value.none_).is_none()
}

fn test_to_string() {
	assert to_string(v(1)) == '1'
	assert to_string(v(1.0)) == '1.0'
	assert to_string(v('1.0')) == '1.0'

	assert to_string(v('')) == ''
	assert to_string(value.none_) == ''
	assert to_string(v(0)) == ''

	assert to_string(v(['a'])) == 'a'
	assert to_string(json('[1]')) == '1'
	assert to_string(v(['a', 'b', 'c'])) == 'a, b, c'
	assert to_string(json('[1, 2, 3]')) == '1, 2, 3'
}

fn test_json() {
	d := json('{"b": [1, {"c": "ä"}], "a": {}}')
	assert json_dumps(d) == '{"b":[1,{"c":"\\u00e4"}],"a":{}}'
	assert dump_json(d, indent: 2, ensure_ascii: false) == '{
  "a": {},
  "b": [
    1,
    {
      "c": "ä"
    }
  ]
}
'
	assert dump_json(d, indent: -1) == '{"a": {}, "b": [1, {"c": "\\u00e4"}]}\n'
}

fn cookie(name string, val string, domain string, path string, secure bool, expires ?i64) http.Cookie {
	return http.Cookie{
		name:               name
		value:              val
		domain:             domain
		domain_specified:   domain.starts_with('.')
		domain_initial_dot: domain.starts_with('.')
		path:               path
		secure:             secure
		expires:            expires
	}
}

fn cookies_txt() []http.Cookie {
	return [
		cookie('n1', 'v1', '.example.org', '/', false, none),
		cookie('n2', 'v2', '.example.org', '/', true, 2145945600),
		http.Cookie{
			...cookie('n3', '', '.example.org', '/path', false, none)
			no_value: true
		},
		cookie('n4', '', 'www.example.org', '/', false, none),
		cookie('n5', 'v5', 'www.example.org', '/path', false, 100),
	]
}

fn test_cookiestxt_load() {
	for content in ['', '\n\n\n', '$ Comment', '# Comment', ' # Comment \n\n $ Comment '] {
		assert cookiestxt_load(content)! == []
	}
	assert cookiestxt_load('.example.org\tTRUE\t/\tTRUE\t0\tname\tvalue')! == [
		cookie('name', 'value', '.example.org', '/', true, none),
	]
	assert cookiestxt_load('.example.org\tTRUE\t/\tTRUE\t\tname\t')! == [
		cookie('name', '', '.example.org', '/', true, none),
	]
	assert cookiestxt_load('\tTRUE\t/\tTRUE\t\tname\t')! == [
		http.Cookie{
			...cookie('name', '', '', '/', true, none)
			domain_specified: true
		},
	]
	assert cookiestxt_load('# Netscape HTTP Cookie File

# default
.example.org	TRUE	/	FALSE	0	n1	v1
.example.org	TRUE	/	TRUE	2145945600	n2	v2
.example.org	TRUE	/path	FALSE	0		n3

  # # extra # #  
www.example.org	FALSE	/	FALSE		n4	
www.example.org	FALSE	/path	FALSE	100	n5	v5
')! == cookies_txt()

	if _ := cookiestxt_load('example.org\tTRUE\t/\tTRUE\t0\tname') {
		assert false
	} else {
		assert value.error_name(err) == 'ValueError'
	}
}

fn test_cookiestxt_store() {
	header := '# Netscape HTTP Cookie File\n\n'
	assert cookiestxt_store([]) == header
	assert cookiestxt_store([cookie('name', 'value', '.example.org', '/', true, none)]) == header +
		'.example.org\tTRUE\t/\tTRUE\t0\tname\tvalue\n'

	mut cookies := cookies_txt()
	cookies << cookie('n6', 'v6', '', '/', true, none)
	assert cookiestxt_store(cookies) == header + '.example.org	TRUE	/	FALSE	0	n1	v1
.example.org	TRUE	/	TRUE	2145945600	n2	v2
.example.org	TRUE	/path	FALSE	0		n3
www.example.org	FALSE	/	FALSE	0	n4	
www.example.org	FALSE	/path	FALSE	100	n5	v5
'
}

fn test_basic_auth() {
	assert basic_auth('', '') == 'Basic Og=='
	assert basic_auth('foo', 'bar') == 'Basic Zm9vOmJhcg=='
	assert basic_auth('ewsxcvbhnjtr', 'RVXQ4i9Ju5ypi86VGJ8MqhDYpDKluS0sxiSRBAG7ymB3Imok') == 'Basic ZXdzeGN2YmhuanRyOlJWWFE0aTlKdTV5cGk4NlZHSjhNcWhEWXBES2x1UzBzeGlTUkJBRzd5bUIzSW1vaw=='
	assert basic_auth('ä', 'b', 'X') == 'X w6Q6Yg=='
}

fn test_expand_path() {
	os.setenv('GDL_TEST_VAR', 'val/ue', true)
	home := os.home_dir().trim_right('/')
	assert expand_path('') == ''
	assert expand_path('/a/b') == '/a/b'
	assert expand_path('~') == home
	assert expand_path('~/x') == home + '/x'
	assert expand_path('x/~') == 'x/~'
	assert expand_path('~root/x') == '/root/x'
	assert expand_path('~no-such-user/x') == '~no-such-user/x'
	assert expand_path('a\$GDL_TEST_VAR/c') == 'aval/ue/c'
	assert expand_path('a\${GDL_TEST_VAR}c') == 'aval/uec'
	assert expand_path('\$GDL_TEST_NONE/\${GDL_TEST_NONE}x\$') == '\$GDL_TEST_NONE/\${GDL_TEST_NONE}x\$'
	assert expand_path('a\${b') == 'a\${b'
	assert expand_path('~gdl-no-such-user/x') == '~gdl-no-such-user/x'
}

fn test_set_mtime() {
	path := os.join_path(os.vtmp_dir(), 'util_test_${os.getpid()}')
	os.write_file(path, 'x')!
	defer {
		remove_file(path)
	}
	set_mtime(path, v(1262304000))
	assert os.file_last_mod_unix(path) == 1262304000
	set_mtime(path, v('Thu, 24 Dec 2015 05:30:37 GMT'))
	assert os.file_last_mod_unix(path) == 1450935037
	set_mtime(path, v('not a date'))
	assert os.file_last_mod_unix(path) == 1450935037
	remove_file(path)
	assert !os.exists(path)
	remove_file(path)
	remove_directory(path)
}

fn test_useragents() {
	assert useragent_gallerydl.starts_with('gallery-dl/1.')
	ff := useragent_firefox.all_after('rv:').int()
	assert ff >= 147 && useragent_firefox.ends_with('Firefox/${ff}.0')
	chrome := useragent_chrome.all_after('Chrome/').int()
	assert chrome >= 143
}

fn test_open_file_exclusive() {
	path := os.join_path(os.vtmp_dir(), 'util_test_x_${os.getpid()}')
	defer {
		remove_file(path)
	}
	mut fp := open_file(path, 'xb')!
	fp.write_string('x')!
	fp.close()
	assert os.read_file(path)! == 'x'
	mut res := ''
	open_file(path, 'x') or { res = '${value.error_name(err)}: ${err.msg()}' }
	assert res == "FileExistsError: [Errno 17] File exists: '${path}'"
	assert os.read_file(path)! == 'x'
}

fn test_target() {
	base := os.join_path(os.vtmp_dir(), 'util_test_l_${os.getpid()}')
	os.mkdir_all(os.join_path(base, 'dir'))!
	defer {
		os.rmdir_all(base) or {}
	}
	real := os.real_path(base)
	new := os.join_path(base, 'new.txt')
	links := {
		'relative': 'new.txt'
		'absolute': new
		'chain':    'relative'
		'in-dir':   os.join_path('dir', 'up')
	}
	for name, link in links {
		os.symlink(link, os.join_path(base, name))!
	}
	os.symlink(os.join_path('..', 'new.txt'), os.join_path(base, 'dir', 'up'))!
	os.symlink('loop', os.join_path(base, 'loop'))!

	for _ in 0 .. 2 {
		for name, _ in links {
			assert target(os.join_path(base, name), 0) == os.join_path(real, 'new.txt'), name
		}
		assert target(os.join_path(base, 'none'), 0) == os.join_path(real, 'none')
		// now with a file
		os.write_file(new, 'x')!
	}
	assert os.file_name(target(os.join_path(base, 'loop'), 0)) == 'loop'
}
