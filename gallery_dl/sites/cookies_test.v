// Upstream's test/test_cookies.py
module sites

import math
import os
import time
import gallery_dl.config
import gallery_dl.dt
import gallery_dl.extractor { Site }
import gallery_dl.http
import gallery_dl.logging
import gallery_dl.value { v }

const urls = {
	'nijie': 'https://nijie.info/view.php?id=1'
	'horne': 'https://horne.red/view.php?id=1'
	'test':  'generic:https://example.org/'
}

const tmp = os.join_path(os.vtmp_dir(), 'cookies_test_${os.getpid()}')

fn testsuite_begin() {
	os.setenv('TZ', 'UTC', true)
	os.mkdir_all(tmp)!
	load()
}

fn testsuite_end() {
	os.rmdir_all(tmp)!
}

@[heap]
struct Lines {
mut:
	lines []string
}

fn catch() &Lines {
	mut log := &Lines{}
	mut root := logging.root()
	root.level = logging.debug
	root.handlers = [
		&logging.Handler{
			level:  logging.warning
			format: fn (r &logging.Record) !string {
				return '${r.levelname}:${r.name}:${r.message}'
			}
			write:  fn [mut log] (line string) ! {
				log.lines << line
			}
		},
	]
	return log
}

fn get_site(category string, cookies value.Value) !Site {
	config.clear()
	config.set(['cache'], 'file', v(':memory:'))
	config.set([], 'cookies', cookies)
	mut site := extractor.find(urls[category])!
	extractor.prepare(mut site)!
	return site
}

fn test_cookiefile() {
	path := os.join_path(tmp, 'cookies.txt')
	os.write_file(path, '# HTTP Cookie File\n.example.org\tTRUE\t/\tFALSE\t253402210800\tNAME\tVALUE\n')!
	mut site := get_site('test', v(path))!
	cookies := site.base().cookies.all()
	assert cookies.len == 1
	assert cookies[0].domain == '.example.org'
	assert cookies[0].path == '/'
	assert cookies[0].name == 'NAME'
	assert cookies[0].value == 'VALUE'
}

fn test_invalid_cookiefile() {
	path := os.join_path(tmp, 'invalid.txt')
	os.write_file(path, '# asd\n.example.org\tTRUE/FALSE\t253402210800\tNAME\tVALUE\n')!
	log := catch()
	mut site := get_site('test', v(path))!
	assert site.base().cookies.all().len == 0
	assert log.lines == [
		"warning:generic:cookies: Invalid Netscape cookies.txt file '${path}' (ValueError: not enough values to unpack (expected 7, got 5))",
	]
}

fn test_invalid_filename() {
	path := os.join_path(tmp, 'nothing')
	log := catch()
	mut site := get_site('test', v(path))!
	assert site.base().cookies.all().len == 0
	assert log.lines == [
		"warning:generic:cookies: Failed to load '${path}' (FileNotFoundError: [Errno 2] No such file or directory: '${path}')",
	]
}

fn test_dict() {
	pairs := value.dict({
		'NAME1': v('VALUE1')
		'NAME2': v('VALUE2')
	})
	mut site := get_site('test', pairs)!
	mut cookies := site.base().cookies.all()
	assert cookies.len == 2
	for category in ['nijie', 'horne'] {
		site = get_site(category, pairs)!
		mut x := site.base()
		cookies = x.cookies.all()
		assert cookies.map('${it.name}=${it.value}').sorted() == ['NAME1=VALUE1', 'NAME2=VALUE2']
		assert x.cookies_domain != ''
		assert cookies.all(it.domain == x.cookies_domain)
	}
}

struct NoRequests {}

fn (mut n NoRequests) send(req &http.Prepared) !&http.Response {
	panic('a request of ${req.url} during login()')
}

fn test_cookie_login() {
	extractor.set_transport(&NoRequests{})
	for category, cookie in {
		'nijie': 'nijie_tok'
		'horne': 'horne_tok'
	} {
		mut site := get_site(category, value.dict({
			cookie: v('value')
		}))!
		site.login()!
	}
}

fn test_check_cookies() {
	mut site := get_site('test', value.none_)!
	mut x := site.base()
	assert x.cookies.all().len == 0
	assert x.cookies_domain == ''

	// always returns false when checking for empty cookie list
	assert !x.cookies_check([])

	assert !x.cookies_check(['a'])
	assert !x.cookies_check(['a', 'b'])
	assert !x.cookies_check(['a', 'b', 'c'])

	x.cookies.set('a', '1')
	assert x.cookies_check(['a'])
	assert !x.cookies_check(['a', 'b'])
	assert !x.cookies_check(['a', 'b', 'c'])

	x.cookies.set('b', '2')
	assert x.cookies_check(['a'])
	assert x.cookies_check(['a', 'b'])
	assert !x.cookies_check(['a', 'b', 'c'])
}

fn test_check_cookies_domain() {
	mut site := get_site('test', value.none_)!
	mut x := site.base()
	x.cookies_domain = '.example.org'

	assert !x.cookies_check(['a'])
	assert !x.cookies_check(['a', 'b'])

	x.cookies.set('nd_a', '1')
	assert !x.cookies_check(['nd_a'])

	x.cookies.set('cd_a', '1', x.cookies_domain)
	assert x.cookies_check(['cd_a'])

	x.cookies.set('wd_a', '1', 'www' + x.cookies_domain)
	assert !x.cookies_check(['wd_a'])
	assert x.cookies.all().len == 3

	x.cookies.set('cd_b', '2', x.cookies_domain)
	x.cookies.set('cd_c', '3', x.cookies_domain)
	assert !x.cookies_check(['nd_a', 'cd_b', 'cd_c'])
	assert x.cookies_check(['cd_a', 'cd_b', 'cd_c'])
	assert !x.cookies_check(['wd_a', 'cd_b', 'cd_c'])
	assert x.cookies.all().len == 5
}

fn test_check_cookies_domain_sub() {
	mut site := get_site('test', value.none_)!
	mut x := site.base()
	x.cookies_domain = '.example.org'

	assert !x.cookies_check(['a'], subdomains: true)
	assert !x.cookies_check(['a', 'b'], subdomains: true)

	x.cookies.set('nd_a', '1')
	assert !x.cookies_check(['nd_a'], subdomains: true)

	x.cookies.set('cd_a', '1', x.cookies_domain)
	assert x.cookies_check(['cd_a'], subdomains: true)

	x.cookies.set('wd_a', '1', 'www' + x.cookies_domain)
	assert x.cookies_check(['wd_a'], subdomains: true)

	x.cookies.set('cd_b', '2', x.cookies_domain)
	x.cookies.set('cd_c', '3', x.cookies_domain)
	assert x.cookies.all().len == 5
	assert !x.cookies_check(['nd_a', 'cd_b', 'cd_c'], subdomains: true)
	assert x.cookies_check(['cd_a', 'cd_b', 'cd_c'], subdomains: true)
	assert x.cookies_check(['wd_a', 'cd_b', 'cd_c'], subdomains: true)
}

fn test_check_cookies_expires() {
	mut site := get_site('test', value.none_)!
	mut x := site.base()
	now := i64(math.trunc(dt.time()))
	expired := time.unix(now - 100).custom_format('YYYY-MM-DD HH:mm:ss')
	for left, message in {
		i64(-100):         'expired at ${expired}'
		i64(100):          'will expire in less than 1 hour'
		i64(100 + 7200):   'will expire in less than 3 hours'
		i64(100 + 86_400): ''
	} {
		x.cookies.set_cookie(http.Cookie{
			name:    'a'
			value:   '1'
			domain:  '.example.org'
			expires: now + left
		})
		log := catch()
		assert x.cookies_check(['a']) == (left > 0)
		mut expected := []string{}
		if message != '' {
			expected << 'warning:generic:cookies: example.org/a ${message}'
		}
		assert log.lines == expected
	}
}
