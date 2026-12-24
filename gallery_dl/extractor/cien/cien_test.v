module cien

import gallery_dl.config
import gallery_dl.dt
import gallery_dl.extractor
import gallery_dl.http
import gallery_dl.value { Value, new_list, v }

// gallery-dl fails with a TypeError at galleries in the order of the options, which is all that the replay
// tests can see. What is expected here is what it does with `extend(extract_gallery(gallery, self))`.

const api = 'https://ci-en.net/api/creator/gallery'
const query = 'hash=H1&gallery_id=77&time=17'

@[heap]
struct Server {
	responses map[string]string
mut:
	requests []string
}

fn (mut s Server) send(req &http.Prepared) !&http.Response {
	s.requests << req.url
	return http.new_response(req, 200, 'OK', [
		http.Header{
			name: 'Content-Type'
			val:  'text/html; charset=utf-8'
		},
	], s.responses[req.url].bytes())
}

// article_urls has the URLs of the files of an article with a gallery, and the types of its files.
fn article_urls(files Value) ![]Value {
	url := 'https://ci-en.net/creator/123/article/456'
	mut server := &Server{
		responses: {
			url:                                           '<script type="application/ld+json">[{"name": "n", "datePublished": "2024-07-22T00:36:00+09:00"}]</script>
				<vue-image-gallery hash="H1" gallery-id="77" time="17"></vue-image-gallery>
				<figure><div class="file-player-image" data-raw="https://m.example.org/1.png" data-size="8x6"></figure>'
			'${api}/images?${query}':                      '{"imgList": ["a1", 22]}'
			'${api}/imagePath?${query}&page=0&file_id=a1': '{"path": "https://m.example.org/a1.webp?x=1"}'
			'${api}/imagePath?${query}&page=1&file_id=22': '{"path": "https://m.example.org/22.webp"}'
		}
	}
	config.clear()
	if !files.is_none() {
		config.set(['extractor'], 'files', files)
	}
	dt.freeze(1768478400) // 2026-01-15 12:00:00
	extractor.set_transport(server)
	mut extr := classes[0].from_url(url)!
	messages := new_list()
	extractor.run(mut extr, fn [messages] (msg extractor.Message, url string, data Value) ! {
		messages.push(if msg == .url {
			v('${data.get('num')} ${url} ${data.get('filename')}.${data.get('extension')} ${data.get('page')} ${data.get('file_id')}')
		} else {
			v('${msg} ${data.get('count')}')
		})
	})!
	assert server.requests.len == 4
	return messages.arr()
}

fn test_galleries() {
	assert article_urls(value.none_)!.map(it.str()) == [
		'directory 3',
		'1 https://m.example.org/1.png 1.png None None',
		'2 https://m.example.org/a1.webp?x=1 a1.webp 0 a1',
		'3 https://m.example.org/22.webp 22.webp 1 22',
	]
	assert article_urls(v(['galleries']))!.map(it.str()) == [
		'directory 2',
		'1 https://m.example.org/a1.webp?x=1 a1.webp 0 a1',
		'2 https://m.example.org/22.webp 22.webp 1 22',
	]
}
