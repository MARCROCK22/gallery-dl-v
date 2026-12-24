module imgur

import gallery_dl.http
import gallery_dl.value

fn response(url string, history []&http.Response) &http.Response {
	mut r := http.new_response(&http.Prepared{ url: url }, 200, 'OK', [], []u8{})
	r.history = history
	return r
}

fn test_validate() ! {
	mut x := &Imgur{}
	image := value.json_loads('{"id": "abcdefg", "ext": "png", "is_animated": false,
		"created_at": "2016-11-10T14:24:35Z", "metadata": {}}')!
	x.prepare(image)!
	validate := image.at('_http_validate')!

	first := response('https://i.imgur.com/abcdefg.png', [])
	removed := 'https://i.imgur.com/removed.png'
	assert validate.call(value.object(first))!.truthy()
	assert validate.call(value.object(response(removed, [])))!.truthy()
	assert validate.call(value.object(response('https://i.imgur.com/a.png', [first])))!.truthy()
	assert !validate.call(value.object(response(removed, [first])))!.truthy()
}
