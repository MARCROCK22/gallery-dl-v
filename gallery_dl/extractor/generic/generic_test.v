module generic

import gallery_dl.config
import gallery_dl.extractor
import gallery_dl.logging
import gallery_dl.value { v }

@[heap]
struct Lines {
mut:
	a []string
}

// Without a prefix, the extractor has to be enabled.
fn test_enabled() {
	config.clear()
	extractor.add(classes)
	mut lines := &Lines{}
	mut root := logging.root()
	root.level = logging.info
	root.handlers = [
		&logging.Handler{
			write: fn [mut lines] (line string) ! {
				lines.a << line
			}
		},
	]

	extractor.from_url('GenericExtractor', 'generic:example.org/a')!
	if _ := extractor.from_url('GenericExtractor', 'example.org/a') {
		assert false
	}
	assert lines.a == []

	config.set(['extractor', 'generic'], 'enabled', v(true))
	for url, expected in {
		'example.org/a?b=c#d e':  'https://example.org/a?b=c#d e'
		'http://example.org/a b': 'http://example.org/a b'
		'https://example.org':    'https://example.org'
	} {
		mut site := extractor.from_url('GenericExtractor', url)!
		x := site.base()
		assert x.url == expected
		assert x.subcategory == 'example.org'
		assert x.root == expected.all_before('.org') + '.org'
		assert lines.a.pop() == 'Falling back on generic information extractor.'
	}
	mut site := extractor.from_url('GenericExtractor', 'g:https://example.org/')!
	assert site.base().url == 'https://example.org/'
	assert lines.a == []
}

fn test_dirname() {
	for path, dir in {
		'https://example.org/a/b': 'https://example.org/a'
		'https://example.org/a':   'https://example.org'
		'https://example.org':     'https:'
		'/a':                      '/'
		'//':                      '//'
		'a':                       ''
	} {
		assert dirname(path) == dir
	}
}
