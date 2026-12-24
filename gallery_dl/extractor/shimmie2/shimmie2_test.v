module shimmie2

import gallery_dl.config
import gallery_dl.extractor
import gallery_dl.value { dict, v }

// None of the known instances has cookies, and the replay tests cannot add an instance: upstream
// reads those of the configuration before the first case.
fn test_instance_of_the_configuration() {
	config.clear()
	config.set(['extractor', 'shimmie2'], 'example', dict({
		'root':     v('https://booru.example.org/')
		'cookies':  v({
			'ui-tnc-agreed': 'true'
		})
		'file_url': v('{0}/x/{2}.{4}')
		'quote':    v('"')
	}))

	mut site := classes[0].from_url('https://booru.example.org/post/list/tag/1')!
	extractor.prepare(mut site)!
	x := site as Shimmie2Tag
	assert x.category == 'example'
	assert x.root == 'https://booru.example.org'
	assert x.cookies.get('ui-tnc-agreed', 'booru.example.org') or { '' } == 'true'
	assert x.file_url_fmt == '{0}/x/{2}.{4}'
	assert x.quote_type("<link rel='icon'>") == '"'
	config.clear()
}
