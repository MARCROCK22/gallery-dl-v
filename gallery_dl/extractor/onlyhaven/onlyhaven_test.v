module onlyhaven

import gallery_dl.config
import gallery_dl.dt
import gallery_dl.extractor
import gallery_dl.http
import gallery_dl.value { Value, new_list, v }

// Upstream ends with a TypeError after its warning about a creator that is not found, so that the replay
// tests cannot have such a case.

const api = 'https://cum.st/api/v1/onlyfans/user/1'

struct Server {
mut:
	requests []string
}

fn (mut s Server) send(req &http.Prepared) !&http.Response {
	s.requests << req.url
	headers := [http.Header{
		name: 'Content-Type'
		val:  'application/json'
	}]
	if req.url == api + '/post/2' {
		return http.new_response(req, 200, 'OK', headers,
			'{"id": "2", "service": "onlyfans", "caption": "c", "attachments": [{"id": "f", "storageKey": "k", "variants": [{"name": "a.jpg"}]}]}'.bytes())
	}
	return http.new_response(req, 404, 'Not Found', headers, '{}'.bytes())
}

fn test_creator_not_found() {
	config.clear()
	dt.freeze(1768478400) // 2026-01-15 12:00:00
	mut server := &Server{}
	extractor.set_transport(server)
	mut extr := classes[3].from_url('https://cum.st/creators/onlyfans/1/post/2')!
	extractor.prepare(mut extr)!
	messages := new_list()
	extractor.run(mut extr, fn [messages] (msg extractor.Message, url string, data Value) ! {
		messages.push(v([v(msg.str()), v(url), data.copy()]))
	})!

	assert server.requests == [api + '/post/2', api + '/profile']
	list := messages.arr()
	assert list.map(it.idx(0)!.str()) == ['directory', 'url']
	assert list[1].idx(1)! == v('https://cdn.cum.st/media/k/a.jpg')
	assert list[1].idx(2)!.at('title')! == v('c')
	assert !list[1].idx(2)!.at('username')!.truthy()
}
