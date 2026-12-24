module http

import os
import gallery_dl.value

// The expected values of these tables come from requests and urllib3 themselves.

fn prepared_url(url string, params value.Value) string {
	mut req := Prepared{}
	req.prepare_url(url, params) or {
		return if err is HttpError {
			'${err.name}: ${err.msg()}'
		} else {
			err.msg()
		}
	}
	return req.url
}

const urls = {
	'http://example.com':                     'http://example.com/'
	'https://example.com/a b?c d#e f':        'https://example.com/a%20b?c%20d#e%20f'
	'HTTP://EXAMPLE.com/%7euser/%2f%e4':      'http://example.com/~user/%2F%E4'
	'http://example.com?q=1':                 'http://example.com/?q=1'
	'  http://example.com/ ':                 'http://example.com/%20'
	'http://user:pa%20ss@example.com:8080/x': 'http://user:pa%20ss@example.com:8080/x'
	'http://example.com:80/':                 'http://example.com:80/'
	'http://bücher.example/ü?é=è':            'http://xn--bcher-kva.example/%C3%BC?%C3%A9=%C3%A8'
	'http://example.com/a/../b/./c':          'http://example.com/b/c'
	'http://[::1]:81/x':                      'http://[::1]:81/x'
	'mailto:a@b.c':                           'mailto:a@b.c'
	'data:text/plain,hi':                     'data:text/plain,hi'
	'example.com/x':                          "MissingSchema: Invalid URL 'example.com/x': No scheme supplied. Perhaps you meant https://example.com/x?"
	'/x':                                     "MissingSchema: Invalid URL '/x': No scheme supplied. Perhaps you meant https:///x?"
	'http://':                                "InvalidURL: Invalid URL 'http://': No host supplied"
	'http:///x':                              "InvalidURL: Invalid URL 'http:///x': No host supplied"
	'http://*.example.com/':                  'InvalidURL: URL has an invalid label.'
	'http://example.com/100%':                'http://example.com/100%25'
	'http://example.com/%zz?a=%':             'http://example.com/%25zz?a=%25'
	'http://example.com/[a]?b[]=1|2&c=\'"<>': "http://example.com/%5Ba%5D?b%5B%5D=1%7C2&c='%22%3C%3E"
	'http://example.com/;p?q;r':              'http://example.com/;p?q;r'
	'http://example.com/?':                   'http://example.com/'
	'http://example.com/#':                   'http://example.com/'
	'http://.example.com/':                   'InvalidURL: URL has an invalid label.'
	'http://a_b.example.com/':                'http://a_b.example.com/'
	'http://EXAMPLE.com:0080/':               'http://example.com:80/'
}

fn test_prepare_url() {
	for url, expected in urls {
		assert prepared_url(url, value.none_) == expected, url
	}
}

fn test_params() ! {
	params := {
		'a=1&c=True&d=1.5&e=': value.json_loads('{"a": 1, "b": null, "c": true, "d": 1.5, "e": ""}')!
		'a=x&a=y&a=3':         value.json_loads('{"a": ["x", "y", null, 3]}')!
		'a=1&a=2':             value.json_loads('[["a", "1"], ["a", "2"], ["b", null]]')!
		'a=b%20c&d=%C3%BC':    value.v('a=b c&d=ü')
		'raw=%20':             value.bytes('raw=%20'.bytes())
		'k+y=v%26%3D%2B%2F+~': value.json_loads('{"k y": "v&=+/ ~"}')!
		'%C3%BC=%E6%97%A5':    value.json_loads('{"ü": "日"}')!
		'x=k':                 value.json_loads('[["x", {"k": 1}]]')!
	}
	for expected, val in params {
		assert prepared_url('http://example.com/p', val) == 'http://example.com/p?' + expected
		assert prepared_url('http://example.com/p?z=1#f', val) == 'http://example.com/p?z=1&${expected}#f'
	}
	for val in [value.none_, value.new_dict(), value.v('')] {
		assert prepared_url('http://example.com/p', val) == 'http://example.com/p'
		assert prepared_url('http://example.com/p?z=1#f', val) == 'http://example.com/p?z=1#f'
	}
}

const uris = {
	'http://a/%7e%41%2F':    'http://a/~A%2F'
	'http://a/%':            'http://a/%'
	'http://a/%zz %41':      'http://a/%25zz%20%2541'
	'a b':                   'a%20b'
	'http://a/ü%e4':         'http://a/%C3%BC%e4'
	"!#\$%&'()*+,/:;=?@[]~": "!#\$%&'()*+,/:;=?@[]~"
	'x%2':                   'x%2'
}

fn test_requote_uri() {
	for uri, expected in uris {
		assert requote_uri(uri) == expected
	}
}

const references = {
	'g:h':             'g:h'
	'g':               'http://a/b/c/g'
	'./g':             'http://a/b/c/g'
	'g/':              'http://a/b/c/g/'
	'/g':              'http://a/g'
	'//g':             'http://g'
	'?y':              'http://a/b/c/d;p?y'
	'g?y':             'http://a/b/c/g?y'
	'#s':              'http://a/b/c/d;p?q#s'
	'g#s':             'http://a/b/c/g#s'
	'g?y#s':           'http://a/b/c/g?y#s'
	';x':              'http://a/b/c/;x'
	'g;x':             'http://a/b/c/g;x'
	'':                'http://a/b/c/d;p?q'
	'.':               'http://a/b/c/'
	'./':              'http://a/b/c/'
	'..':              'http://a/b/'
	'../':             'http://a/b/'
	'../g':            'http://a/b/g'
	'../..':           'http://a/'
	'../../g':         'http://a/g'
	'../../../g':      'http://a/g'
	'/./g':            'http://a/g'
	'/../g':           'http://a/g'
	'g.':              'http://a/b/c/g.'
	'..g':             'http://a/b/c/..g'
	'./../g':          'http://a/b/g'
	'g/./h':           'http://a/b/c/g/h'
	'g/../h':          'http://a/b/c/h'
	'http:g':          'http://a/b/c/g'
	'http://x/y/../z': 'http://x/y/../z'
}

fn test_urljoin() ! {
	for url, expected in references {
		assert urljoin('http://a/b/c/d;p?q', url)! == expected, url
	}
	for url, expected in {
		'http://u:p@a/x?y#z': 'http://a/x?y'
		'//a/b':              '//a/b'
		'http://a:1/b;c':     'http://a:1/b;c'
	} {
		assert urldefragauth(url)! == expected
	}
}

const moves = [
	['http://a/', 'http://a/x', 'false'],
	['http://a/', 'http://b/', 'true'],
	['http://a/', 'https://a/', 'false'],
	['http://a:80/', 'https://a:443/', 'false'],
	['https://a/', 'http://a/', 'true'],
	['http://a/', 'http://a:80/', 'false'],
	['http://a/', 'http://a:81/', 'true'],
	['http://a:81/', 'https://a/', 'true'],
	['http://A/', 'http://a/', 'false'],
	['https://a:443/', 'https://a/', 'false'],
]

fn test_should_strip_auth() ! {
	for move in moves {
		assert should_strip_auth(move[0], move[1])!.str() == move[2], move.str()
	}
}

const bypasses = [
	['http://192.168.0.1:5000/', '192.168.0.0/24', 'true'],
	['http://192.168.1.1/', '192.168.0.0/24', 'false'],
	['http://192.168.0.1/', '192.168.0.1', 'true'],
	['http://www.example.com/', 'example.com', 'true'],
	['http://www.example.com/', '.example.com', 'true'],
	['http://example.com:8080/', 'example.com:8080', 'true'],
	['http://example.com/', 'example.com:8080', 'false'],
	['http://example.com/', 'a, example.com', 'true'],
	['http://example.com/', '*', 'true'],
	['http://example.org/', 'example.com', 'false'],
	['http://notexample.com/', 'example.com', 'true'],
	['http://localhost/', '', 'false'],
	['file:///x', '', 'true'],
]

fn test_should_bypass_proxies() {
	for name in ['no_proxy', 'NO_PROXY'] {
		os.unsetenv(name)
	}
	for bypass in bypasses {
		assert should_bypass_proxies(bypass[0], bypass[1]).str() == bypass[2], bypass.str()
	}
}

fn test_select_proxy() {
	proxies := {
		'http':     'h'
		'https':    's'
		'all':      'l'
		'http://x': 'hx'
		'all://y':  'ly'
	}
	for url, expected in {
		'http://a/':  'h'
		'https://a/': 's'
		'http://x/':  'hx'
		'http://y/':  'h'
		'https://y/': 's'
		'ftp://a/':   'l'
		'ftp://y/':   'ly'
	} {
		assert select_proxy(url, proxies) == expected
	}
}

fn test_environment_proxies() {
	os.setenv('HTTP_PROXY', 'http://upper', true)
	os.setenv('http_proxy', 'http://lower', true)
	os.setenv('HTTPS_PROXY', 'http://secure', true)
	os.setenv('no_proxy', 'example.org', true)
	defer {
		for name in ['HTTP_PROXY', 'http_proxy', 'HTTPS_PROXY', 'no_proxy'] {
			os.unsetenv(name)
		}
	}
	proxies := environ_proxies('http://example.com/', none)
	assert proxies['http'] == 'http://lower'
	assert proxies['https'] == 'http://secure'
	assert environ_proxies('http://example.org/', none).len == 0
	assert environ_proxies('http://example.org/', 'example.com').len > 0
}

fn test_auth_from_url() {
	for url, expected in {
		'http://u:p@a/':        ['u', 'p']
		'http://u@a/':          ['', '']
		'http://u%40x:p%3a@a/': ['u@x', 'p:']
		'http://a/':            ['', '']
		'http://:p@a/':         ['', 'p']
	} {
		username, password := auth_from_url(url)
		assert [username, password] == expected
	}
}

fn test_header_links() {
	front := {
		'url': 'http:/.../front.jpeg'
	}
	assert parse_header_links('<http:/.../front.jpeg>; rel=front; type="image/jpeg"') == [{
		'url':  'http:/.../front.jpeg'
		'rel':  'front'
		'type': 'image/jpeg'
	}]
	assert parse_header_links('<http:/.../front.jpeg>') == [front]
	assert parse_header_links('<http:/.../front.jpeg>;') == [front]
	assert parse_header_links('<http:/.../front.jpeg>; type="image/jpeg",<http://.../back.jpeg>; rel=back;type="image/jpeg"') == [{
		'url':  'http:/.../front.jpeg'
		'type': 'image/jpeg'
	}, {
		'url':  'http://.../back.jpeg'
		'rel':  'back'
		'type': 'image/jpeg'
	}]
	assert parse_header_links('') == []
	assert parse_header_links('<a,b>; rel="x"; broken; title=y') == [{
		'url': 'a,b'
		'rel': 'x'
	}]
}

fn test_headers() {
	mut h := new_headers({
		'User-Agent': 'x'
		'accept':     '*/*'
	})
	h.set('ACCEPT', 'text/html')
	h.setdefault('Accept', 'y')
	h.set('Referer', 'r')
	assert h.keys() == ['User-Agent', 'ACCEPT', 'Referer']
	assert h.get_or('Accept', '') == 'text/html'
	assert h.get('missing') == none
	merged := h.merged(HeaderMap(value.dict({
		'accept': value.none_
		'X-New':  value.v(1)
	})).headers())
	assert merged.keys() == ['User-Agent', 'Referer', 'X-New']
	assert merged.get_or('x-new', '') == '1'
	assert h.has('accept')
	h.delete('user-agent')
	assert h.len() == 2
	h.clear()
	assert h.len() == 0
}

fn test_prepare_body() ! {
	mut req := Prepared{
		method: 'POST'
	}
	req.prepare_body(value.json_loads('{"a": "x y", "b": [1, 2]}')!, value.none_, [])!
	assert req.body or { []u8{} }.bytestr() == 'a=x+y&b=1&b=2'
	assert req.headers.get_or('Content-Type', '') == 'application/x-www-form-urlencoded'
	assert req.headers.get_or('Content-Length', '') == '13'

	req = Prepared{
		method: 'POST'
	}
	req.prepare_body(value.bytes([u8(0xff), 0]), value.none_, [])!
	assert req.body or { []u8{} } == [u8(0xff), 0]
	assert !req.headers.has('Content-Type')

	req = Prepared{
		method: 'POST'
	}
	req.prepare_body(value.none_, value.json_loads('{"a": "ü", "b": [1, null]}')!, [])!
	assert req.body or { []u8{} }.bytestr() == '{"a": "\\u00fc", "b": [1, null]}'
	assert req.headers.get_or('Content-Type', '') == 'application/json'

	req = Prepared{
		method: 'POST'
	}
	req.prepare_body(value.none_, value.none_, [])!
	assert req.body == none
	assert req.headers.get_or('Content-Length', '') == '0'

	req = Prepared{
		method: 'POST'
	}
	req.prepare_body(value.json_loads('{"field": "value"}')!, value.none_, [
		File{
			name:         'file'
			filename:     'a"b.txt'
			data:         'content'.bytes()
			content_type: 'text/plain'
		},
	])!
	content_type := req.headers.get_or('Content-Type', '')
	boundary := content_type.all_after('multipart/form-data; boundary=')
	assert boundary.len == 32
	assert req.body or { []u8{} }.bytestr() == '--${boundary}\r\nContent-Disposition: form-data; name="field"\r\n\r\nvalue\r\n--${boundary}\r\nContent-Disposition: form-data; name="file"; filename="a%22b.txt"\r\nContent-Type: text/plain\r\n\r\ncontent\r\n--${boundary}--\r\n'

	check_header_validity(Header{ name: 'A', val: 'b c' })!
	check_header_validity(Header{ name: 'A', val: ' b' }) or {
		assert err.msg() == "Invalid leading whitespace, reserved character(s), or return character(s) in header value: ' b'"
		return
	}
	assert false
}
