module x8chan

import gallery_dl.cache
import gallery_dl.config
import gallery_dl.dt
import gallery_dl.extractor { Site }
import gallery_dl.http
import gallery_dl.value { Value, v }

// What the replay tests cannot see: a cookie that is there from the start, and the cookies at the end.

const root = 'https://8chan.moe'

@[heap]
struct Server {
	cookies []string // that every response sets
mut:
	requests []string
}

fn (mut s Server) send(req &http.Prepared) !&http.Response {
	s.requests << '${req.url} ${req.headers.get_or('Referer', '')} ${req.headers.get_or('Cookie', '')}'
	mut headers := [http.Header{
		name: 'Content-Type'
		val:  'text/html; charset=utf-8'
	}]
	for cookie in s.cookies {
		headers << http.Header{
			name: 'Set-Cookie'
			val:  cookie
		}
	}
	return http.new_response(req, 200, 'OK', headers, [])
}

fn prepared(cls int, url string, server &Server) !Site {
	config.clear()
	dt.freeze(1768478400) // 2026-01-15 12:00:00
	extractor.set_transport(server)
	mut extr := classes[cls].from_url(url)!
	extractor.prepare(mut extr)!
	return extr
}

fn test_cookies_tos_name() {
	mut server := &Server{
		cookies: ['a=b; Path=/', 'TOS20260101=1; Path=/']
	}
	mut extr := prepared(0, '${root}/vhs/res/4.html', server)!
	if mut extr is X8chanThread {
		assert extr.cookies_tos_name()! == 'TOS20260101'
		// now it is among the cookies
		assert extr.cookies_tos_name()! == 'TOS20260101'
	} else {
		assert false
	}
	assert server.requests == [
		'${root}/.static/pages/confirmed.html ${root}/.static/pages/disclaimer.html ',
	]
}

fn test_cookies_prepare() {
	expires := 'Expires=Thu, 15 Jan 2026 13:00:00 GMT'
	mut server := &Server{
		cookies: ['captchaid=abc; Path=/; ${expires}',
			'captchaexpiration=Thu, 15 Jan 2026 13:00:00 GMT; Path=/; ${expires}']
	}
	mut extr := prepared(1, '${root}/vhs/', server)!
	if mut extr is X8chanBoard {
		extr.cookies.set_cookie(http.new_cookie('else', '1',
			domain:  'example.org'
			expires: 1768482000
		))
		extr.cookies_prepare()!
		assert extr.cookies.all().map('${it.domain} ${it.name} ${it.value} ${it.expires or { 0 }}') == [
			'8chan.moe captchaexpiration Sat, 14 Feb 2026 12:05:00 GMT 0',
			'8chan.moe captchaid abc 0',
			'example.org else 1 1768482000',
		]
	} else {
		assert false
	}
	assert server.requests == [
		'${root}/captcha.js?d=Thu+Jan+15+2026+12%3A00%3A00+GMT%2B0000+%28UTC%29 ${root}/ ',
	]
}

fn test_cookies_captcha() {
	cache.clear_memory()
	mut server := &Server{
		cookies: ['captchaid=abc; Path=/']
	}
	mut first := prepared(0, '${root}/vhs/res/4.html', server)!
	if mut first is X8chanThread {
		first.cookies_captcha()!
		assert voidptr(first.cookies) == voidptr(first.session.cookies)
	} else {
		assert false
	}

	// the next one has the cookies of the first, but does not send them
	mut second := prepared(0, '${root}/vhs/res/5.html', server)!
	if mut second is X8chanThread {
		second.cookies.set('x', '1', '8chan.moe')
		second.cookies_captcha()!
		assert second.cookies.all().map(it.name) == ['captchaid']
		assert second.session.cookies.all().map(it.name) == ['x']
	} else {
		assert false
	}
	assert server.requests.len == 1
}

fn test_validate() {
	response := fn (expires string, length string, content_type string) Value {
		headers := [
			http.Header{
				name: 'Expires'
				val:  expires
			},
			http.Header{
				name: 'Content-Length'
				val:  length
			},
			http.Header{
				name: 'Content-Type'
				val:  content_type
			},
		]
		return value.object(http.new_response(&http.Prepared{}, 200, 'OK', headers, []))
	}
	assert !validate(response('0', '166', 'image/png'))
	assert validate(response('1', '166', 'image/png'))
	assert validate(response('0', '167', 'image/png'))
	assert validate(response('0', '166', 'image/jpeg'))
}
