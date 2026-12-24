module http

import time

// The expected values of these tables come from Python's http.cookiejar and requests themselves.

// describe has what is set in a cookie.
fn describe(c Cookie) string {
	mut s := '${c.domain}|${c.path}|${c.name}|' + if c.no_value { 'None' } else { c.value }
	if port := c.port {
		s += '|port=${port}'
	}
	if c.secure {
		s += '|secure'
	}
	if expires := c.expires {
		s += '|expires=${expires}'
	}
	if c.discard {
		s += '|discard'
	}
	if c.domain_specified {
		s += '|specified'
	}
	if c.domain_initial_dot {
		s += '|dot'
	}
	if c.path_specified {
		s += '|path'
	}
	return s
}

struct Extraction {
	url      string
	headers  []string
	expected []string
}

const extractions = [
	Extraction{'http://www.example.com/a/b', ['k=v'], ['www.example.com|/a|k|v|discard']},
	Extraction{'http://www.example.com/a/b', ['k=v; Path=/'], ['www.example.com|/|k|v|discard|path']},
	Extraction{'http://www.example.com/a/b/', ['k=v; Path=/x/'], ['www.example.com|/x/|k|v|discard|path']},
	Extraction{'http://www.example.com/', ['k=v; Domain=example.com; Path=/; Secure; HttpOnly'], ['.example.com|/|k|v|secure|discard|specified|path']},
	Extraction{'http://www.example.com/', ['k=v; Domain=.example.com'], ['.example.com|/|k|v|discard|specified|dot']},
	Extraction{'http://www.example.com/', ['k=v; Domain=.www.example.com'], ['.www.example.com|/|k|v|discard|specified|dot']},
	Extraction{'http://www.example.com/', ['k=v; Domain=other.com'], []string{}},
	Extraction{'http://www.example.com/', ['k=v; Domain=.com'], []string{}},
	Extraction{'http://a.b.example.com/', ['k=v; Domain=example.com'], ['.example.com|/|k|v|discard|specified']},
	Extraction{'http://localhost/', ['k=v'], ['localhost.local|/|k|v|discard']},
	Extraction{'http://localhost:8080/', ['k=v; Domain=localhost'], []string{}},
	Extraction{'http://127.0.0.1:8080/x', ['k=v; Domain=127.0.0.1'], ['.127.0.0.1|/|k|v|discard|specified']},
	Extraction{'http://127.0.0.1/', ['k=v'], ['127.0.0.1|/|k|v|discard']},
	Extraction{'http://www.example.com/', ['k=v; Expires=Fri, 01 Jan 2100 00:00:00 GMT'], ['www.example.com|/|k|v|expires=4102444800']},
	Extraction{'http://www.example.com/', ['k=v; Expires=Friday, 01-Jan-00 00:00:00 GMT'], []string{}},
	Extraction{'http://www.example.com/', ['k=v; Expires=never'], ['www.example.com|/|k|v|discard']},
	Extraction{'http://www.example.com/', ['k=v; Expires="Fri, 01 Jan 2100 00:00:00 GMT"'], ['www.example.com|/|k|v|expires=4102444800']},
	Extraction{'http://www.example.com/', ['a=1', 'b=2; Path=/', 'a=3'], ['www.example.com|/|a|3|discard',
		'www.example.com|/|b|2|discard|path']},
	Extraction{'http://www.example.com/', ['a=1; Path=/, b=2; Path=/'], ['www.example.com|/,%20b=2|a|1|discard|path']},
	Extraction{'http://www.example.com/', ['k'], ['www.example.com|/|k|None|discard']},
	Extraction{'http://www.example.com/', ['=v'], []string{}},
	Extraction{'http://www.example.com/', ['k="quoted value"; Path=/'], ['www.example.com|/|k|"quoted value"|discard|path']},
	Extraction{'http://www.example.com/', ['k="a\\"b"; Path="/"'], ['www.example.com|%22/%22|k|"ab"|discard|path']},
	Extraction{'http://www.example.com/', ['k=a=b=c; path=/; SameSite=None; Priority=High'], ['www.example.com|/|k|a=b=c|discard|path']},
	Extraction{'http://www.example.com/', ['k = v ; path = /'], ['www.example.com|/|k|v|discard|path']},
	Extraction{'http://www.example.com/', ['k=v; Path'], []string{}},
	Extraction{'http://www.example.com/', ['k=v; Domain='], []string{}},
	Extraction{'http://www.example.com/', ['k=v; Max-Age=0', 'j=1'], ['www.example.com|/|j|1|discard']},
	Extraction{'http://www.example.com/', ['k=v; Port="80,81"'], []string{}},
	Extraction{'http://www.example.com/', ['k=v; Version=1'], ['www.example.com|/|k|v|discard']},
	Extraction{'http://www.example.com/', ['k=;Path=/'], ['www.example.com|/|k||discard|path']},
	Extraction{'http://www.example.com/', [''], []string{}},
	Extraction{'http://www.example.com/', ['k=v;;; Path=/;'], ['www.example.com|/|k|v|discard|path']},
	Extraction{'http://www.example.com/', ['PHPSESSID=abc; path=/',
		'__cf_bm=x.y-z; path=/; expires=Fri, 01 Jan 2100 00:00:00 GMT; domain=.example.com; HttpOnly; Secure; SameSite=None'], ['.example.com|/|__cf_bm|x.y-z|secure|expires=4102444800|specified|dot|path',
		'www.example.com|/|PHPSESSID|abc|discard|path']},
	Extraction{'http://www.example.com/a%20b/ü', ['k=v'], ['www.example.com|/a%20b|k|v|discard']},
	Extraction{'http://www.example.com', ['k=v'], ['www.example.com|/|k|v|discard']},
	Extraction{'http://WWW.Example.com/', ['k=v; Domain=EXAMPLE.com'], ['.example.com|/|k|v|discard|specified']},
	Extraction{'https://www.example.com/', ['expires=v; Path=/'], ['www.example.com|/|expires|v|discard|path']},
	Extraction{'https://www.example.com/', ['k=v; Path=a/b'], ['www.example.com|a/b|k|v|discard|path']},
	Extraction{'https://example.co.uk/', ['k=v; Domain=.co.uk'], ['.co.uk|/|k|v|discard|specified|dot']},
	Extraction{'https://example.com/', ['k=v, w; Path=/'], ['example.com|/|k|v, w|discard|path']},
]

fn test_extract() {
	for e in extractions {
		mut jar := new_cookie_jar()
		jar.extract(e.url, e.headers)
		assert jar.all().map(describe(it)) == e.expected, e.str()
	}
}

const headers_for = {
	'http://example.com/':          'root=1; dot=2; any=7'
	'https://example.com/':         'root=1; dot=2; sec=5; any=7'
	'http://www.example.com/':      'root=1; dot=2; www=3; any=7'
	'http://www.example.com/a/b/c': 'deep=4; root=1; dot=2; www=3; any=7'
	'http://www.example.com/a/bc':  'root=1; dot=2; www=3; any=7'
	'http://www.example.com/a/b':   'deep=4; root=1; dot=2; www=3; any=7'
	'http://sub.www.example.com/':  'root=1; dot=2; www=3; any=7'
	'http://example.com:8080/':     'root=1; dot=2; port=9; any=7'
	'http://other.com/':            'any=7; other=8'
	'http://www.other.com/':        'any=7; other=8'
	'http://localhost/':            'any=7; local2=11'
	'http://localhost:81/':         'any=7; local2=11'
	'http://127.0.0.1/':            'any=7; ip=12'
	'http://space.org/':            'any=7; sp=a b;c; q="x y"; nov'
	'http://notexample.com/':       'any=7'
	'http://EXAMPLE.com/':          'root=1; dot=2; any=7'
}

fn test_header_for() {
	for url, expected in headers_for {
		mut jar := new_cookie_jar()
		jar.set('root', '1', 'example.com')
		jar.set('dot', '2', '.example.com')
		jar.set('www', '3', 'www.example.com')
		jar.set_cookie(new_cookie('deep', '4', domain: '.example.com', path: '/a/b'))
		jar.set_cookie(new_cookie('sec', '5', domain: '.example.com', secure: true))
		jar.set_cookie(new_cookie('old', '6', domain: '.example.com', expires: 1))
		jar.set('any', '7')
		jar.set('other', '8', 'other.com')
		jar.set_cookie(new_cookie('port', '9', domain: '.example.com', port: '8080'))
		jar.set('local', '10', 'localhost')
		jar.set('local2', '11', 'localhost.local')
		jar.set('ip', '12', '127.0.0.1')
		jar.set('sp', 'a b;c', 'space.org')
		jar.set('q', '"x y"', 'space.org')
		jar.set_cookie(Cookie{
			...new_cookie('nov', '', domain: 'space.org')
			no_value: true
		})
		assert jar.len() == 15
		assert jar.header_for(url) == expected, url
		// the expired one is gone now
		assert jar.all().map(it.name + it.domain + it.path) == ['any/', 'dot.example.com/',
			'port.example.com/', 'sec.example.com/', 'deep.example.com/a/b', 'ip127.0.0.1/',
			'rootexample.com/', 'locallocalhost/', 'local2localhost.local/', 'otherother.com/',
			'novspace.org/', 'qspace.org/', 'spspace.org/', 'wwwwww.example.com/']
	}
}

const times = {
	'Wed, 09 Feb 1994 22:23:32 GMT':     '760832612'
	'Wed, 09-Feb-94 22:23:32 GMT':       '760832612'
	'Wednesday, 09-Feb-94 22:23:32 GMT': '760832612'
	'09 Feb 1994 22:23:32 GMT':          '760832612'
	'09-Feb-1994 22:23:32 GMT':          '760832612'
	'09-Feb-94':                         '760752000'
	'1994-02-09 22:23:32':               'None'
	'1994-02-09T22:23:32Z':              'None'
	'19940209T222332':                   'None'
	'1994-02-03 14:15:29 -0100':         'None'
	'Feb  3  1994':                      'None'
	'Wed Feb  9 22:23:32 1994':          'None'
	'Thu, 31 Feb 1994 00:00:00 GMT':     '762652800'
	'':                                  'None'
	'garbage':                           'None'
	'Wed, 09 Feb 1994 24:23:32 GMT':     '760839812'
	'Wed, 09 Feb 1994 22:23 GMT':        '760832580'
	'08-Jan-02 01:00 PM':                'None'
	'Tue, 19 Jan 2038 03:14:08 GMT':     '2147483648'
	'Thu, 01 Jan 1970 00:00:00 GMT':     '0'
	'Mon, 1 Jan 0001 00:00:00 GMT':      '978307200'
	'Wed, 09 Feb 1994 22:23:32 +0200':   '760825412'
	'Wed, 09 Feb 1994 22:23:32 EST':     'None'
	'Sun Nov 6 08:49:37 1994 GMT':       'None'
}

fn test_http2time() {
	for text, expected in times {
		result := if t := http2time(text) { t.str() } else { 'None' }
		assert result == expected, text
	}
}

fn test_max_age() {
	mut jar := new_cookie_jar()
	now := time.now().unix()
	jar.extract('http://example.com/', [
		'k=v; Max-Age=3600; Expires=Thu, 01 Jan 1970 00:00:00 GMT',
		'j=1',
	])
	assert jar.len() == 2
	expires := jar.all()[1].expires or { 0 }
	assert expires >= now + 3600 && expires <= now + 3700
	// a cookie that has expired removes the one there is
	jar.extract('http://example.com/', ['k=; Max-Age=0'])
	assert jar.all().map(it.name) == ['j']
}

fn test_jar() {
	mut jar := new_cookie_jar()
	jar.set('a', '1', '.a.com')
	jar.set('a', '2', '.b.com')
	jar.set('empty', '', '.b.com')
	assert jar.get('a') or { '' } == '1'
	assert jar.get('a', '.b.com') or { '' } == '2'
	assert jar.get_or('a', 'x', '.c.com') == 'x'
	assert jar.get('empty') == none
	assert jar.has('a')
	assert !jar.has('empty')
	mut other := jar.copy()
	other.delete('a', '.a.com')
	assert other.get('a') or { '' } == '2'
	assert jar.len() == 3
	other.set('a', '3', '.b.com')
	jar.update(other)
	assert jar.get('a', '.b.com') or { '' } == '3'
	assert jar.remove('.b.com', '/', 'a')
	assert !jar.remove('.b.com', '/', 'a')
	assert !jar.remove('.c.com', '/', 'a')
	assert jar.get('a') or { '' } == '1'
	jar.delete('a')
	assert jar.len() == 1
	jar.clear()
	assert jar.len() == 0
	assert jar.all().len == 0
}
