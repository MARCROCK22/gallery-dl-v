module bunkr

import gallery_dl.config
import gallery_dl.http
import gallery_dl.value { Value, v }

fn test_tlds() {
	config.clear()
	assert classes[0].match_('https://bunkr.si/a/ID') != none
	assert classes[0].match_('https://bunkrrr.example/a/ID') == none
	assert classes[1].match_('https://bunkrrr.example/f/ID') == none

	config.set(['extractor', 'bunkr'], 'tlds', v(true))
	m := classes[0].match_('https://bunkrrr.example/a/ID') or { panic('no match') }
	assert m.groups() == ['', 'bunkrrr.example', 'ID']
	assert classes[1].match_('https://bunkrrr.example/f/ID') != none
	config.clear()
}

fn response(target string, history []&http.Response) Value {
	return value.object(&http.Response{
		status:  200
		url:     target
		history: history
		request: &http.Prepared{}
	})
}

fn test_validate() {
	mut extr := classes[0].from_url('https://bunkr.si/a/ID')!
	assert extr is BunkrAlbum
	mut x := extr as BunkrAlbum
	first := &http.Response{
		request: &http.Prepared{}
	}
	assert x.validate(response('https://cdn.example.org/file.mp4', [first]))
	assert x.validate(response('https://cdn.example.org/maint.mp4', []))
	assert !x.validate(response('https://cdn.example.org/maint.mp4', [first]))
	assert !x.validate(response('https://cdn.example.org/maintenance-vid.mp4', [first]))
}
