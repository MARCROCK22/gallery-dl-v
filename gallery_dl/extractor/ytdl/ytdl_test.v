module ytdl

import os
import gallery_dl.config
import gallery_dl.extractor
import gallery_dl.value { v }

const fake_module = os.join_path('gallery_dl', 'ytdl', 'testdata', 'fake_ytdl.py')

// test_enabled: upstream only looks at this option when the module is imported.
fn test_enabled() {
	extractor.add(classes)
	config.clear()
	config.set(['extractor', 'ytdl'], 'module', v(os.join_path(@VMODROOT, fake_module)))
	url := 'https://video.example/1'
	if _ := extractor.from_url('YoutubeDLExtractor', url) {
		assert false
	}

	config.set(['extractor', 'ytdl'], 'enabled', v(true))
	for given in [url, 'ytdl:' + url] {
		mut site := extractor.from_url('YoutubeDLExtractor', given)!
		x := site.base()
		assert x.category == 'ytdl'
		assert x.subcategory == 'Video'
		if mut site is YoutubeDLExtractor {
			assert site.ytdl_url == url
		}
	}
}

fn test_domain() {
	// the results of Python
	for url, expected in {
		'https://example.org/a/b': 'example.org'
		'http://example.org/a':    'example.org'
		'https://example.org':     'example.or'
		'example.org/a':           'example.org'
		'a/b/c':                   ''
		'a':                       ''
		'':                        ''
	} {
		assert domain(url) == expected, url
	}
}
