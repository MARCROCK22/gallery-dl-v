module x8chan

import gallery_dl.config
import gallery_dl.dt
import gallery_dl.extractor { Site }
import gallery_dl.http
import gallery_dl.value { Value, dict, new_list, v }

// Upstream's extractors end with an error before they send a request, which is all that the replay tests
// can see. What is expected here is what upstream does with `_key=None` in its calls of cache().

const root = 'https://8chan.moe'

@[heap]
struct Server {
	cookies   []string // that every response sets
	responses map[string]string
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
	return http.new_response(req, 200, 'OK', headers, s.responses[req.url].bytes())
}

fn prepared(cls int, url string, server &Server) !Site {
	config.clear()
	dt.freeze(1768478400) // 2026-01-15 12:00:00
	extractor.set_transport(server)
	mut extr := classes[cls].from_url(url)!
	extractor.prepare(mut extr)!
	return extr
}

fn collect_into(messages Value) extractor.Sink {
	return fn [messages] (msg extractor.Message, url string, data Value) ! {
		messages.push(v([v(msg.str()), v(url), data.copy()]))
	}
}

fn test_cache_key() {
	assert cache_key('f', 'a')! == '8chan.f-a'
	cache_key('f') or {
		assert value.error_name(err) == 'IndexError'
		return
	}
	assert false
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

fn test_cookies_tos_name_default() {
	mut server := &Server{}
	mut extr := prepared(1, '${root}/vhs/', server)!
	if mut extr is X8chanBoard {
		assert extr.cookies_tos_name()! == 'TOS20250418'
	} else {
		assert false
	}
	assert server.requests.len == 1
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

fn test_thread() {
	mut server := &Server{
		responses: {
			'${root}/vhs/res/4.json': '{"threadId": 4, "boardUri": "vhs", "subject": "s", "files": [
				{"path": "/.media/a.png", "originalName": "one.PNG"}, {"path": "/.media/b", "originalName": "b"}],
				"posts": [{"postId": 5, "files": []}, {"postId": 6, "message": "m", "files": [
				{"path": "/.media/c.webm", "originalName": "c d.webm"}]}, {"postId": 7}]}'
		}
	}
	mut extr := prepared(0, '${root}/vhs/last/4.html', server)!
	messages := new_list()
	if mut extr is X8chanThread {
		extr.sink = collect_into(messages)
		extr.thread_items('TOS20260101')!
	} else {
		assert false
	}
	// request_json() has a 'Referer' of its own
	assert server.requests == ['${root}/vhs/res/4.json ${root}/ TOS20260101=1']

	list := messages.arr()
	assert list.map(it.idx(0)!.str()) == ['directory', 'url', 'url', 'url']
	assert list.map(it.idx(1)!.str()) == ['', '${root}/.media/a.png', '${root}/.media/b',
		'${root}/.media/c.webm']
	assert !list[0].idx(2)!.has('posts')
	assert list[0].idx(2)!.at('postId')! == v(4)
	first, last := list[1].idx(2)!, list[3].idx(2)!
	assert first.pop('_http_validate').is_func()
	assert last.pop('_http_validate').is_func()
	headers := v({
		'Referer': '${root}/vhs/res/4.html'
	})
	assert first == dict({
		'path':          v('/.media/a.png')
		'originalName':  v('one.PNG')
		'threadId':      v(4)
		'boardUri':      v('vhs')
		'subject':       v('s')
		'postId':        v(4)
		'_http_headers': headers
		'num':           v(0)
		'filename':      v('one')
		'extension':     v('png')
	})
	assert list[2].idx(2)!.at('num')! == v(1)
	assert last == dict({
		'path':          v('/.media/c.webm')
		'originalName':  v('c d.webm')
		'threadId':      v(4)
		'boardUri':      v('vhs')
		'subject':       v('s')
		'postId':        v(6)
		'_http_headers': headers
		'message':       v('m')
		'num':           v(0)
		'filename':      v('c d')
		'extension':     v('webm')
	})
}

fn test_board() {
	mut server := &Server{
		responses: {
			'${root}/vhs/2.json': '{"pageCount": 3, "threads": [{"threadId": 1}, {"threadId": 2, "x": 1}]}'
			'${root}/vhs/3.json': '{"threads": [{"threadId": 3}]}'
		}
	}
	mut extr := prepared(1, '${root}/vhs/2.html', server)!
	messages := new_list()
	if mut extr is X8chanBoard {
		extr.sink = collect_into(messages)
		extr.board_items('TOS20250418')!
	} else {
		assert false
	}
	assert server.requests == ['${root}/vhs/2.json ${root}/ TOS20250418=1',
		'${root}/vhs/3.json ${root}/ TOS20250418=1']
	assert messages.arr().map(it.idx(1)!.str()) == ['${root}/vhs/res/1.html', '${root}/vhs/res/2.html',
		'${root}/vhs/res/3.html']
	assert messages.idx(1)!.idx(2)! == dict({
		'threadId':   v(2)
		'x':          v(1)
		'_extractor': v('_8chanThreadExtractor')
	})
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
