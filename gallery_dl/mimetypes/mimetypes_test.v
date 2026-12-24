module mimetypes

fn guess(url string) string {
	return guess_type(url) or { 'none' }
}

fn test_guess_type() {
	assert guess('a.png') == 'image/png'
	assert guess('https://example.org/a.b/c.PNG') == 'image/png'
	assert guess('https://example.org/f/video.mp4') == 'video/mp4'
	assert guess('a.swf') in ['application/x-shockwave-flash', 'application/vnd.adobe.flash.movie']
	assert guess('a.xul') in ['text/xul', 'application/vnd.mozilla.xul+xml']
	assert guess('a.') == 'none'
	assert guess('a') == 'none'
	assert guess('') == 'none'
	assert guess('.png') == 'none'
	assert guess('https://example.org/dir.png/file') == 'none'
	assert guess('a.no-such-type') == 'none'
}

fn test_encodings() {
	assert guess('a.svgz') == 'image/svg+xml'
	assert guess('a.svg.gz') == 'image/svg+xml'
	assert guess('a.tgz') == 'application/x-tar'
	assert guess('a.gz') == 'none'
}

fn test_data_urls() {
	assert guess('data:image/png;base64,AAAA') == 'image/png'
	assert guess('data:image/gif,AAAA') == 'image/gif'
	assert guess('data:;charset=utf-8,a') == 'text/plain'
	assert guess('data:,a.png') == 'text/plain'
	assert guess('data:image/png') == 'none'
}

fn test_read() {
	mut t := Types{}
	t.read('# comment\nimage/x-new\t\tnew  newer # other\ntext/none\n\nimage/x-last last')
	assert t.m == {
		'.new':   'image/x-new'
		'.newer': 'image/x-new'
		'.last':  'image/x-last'
	}
}
