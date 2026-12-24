// Copyright 2022 Ailothaen
// Copyright 2024-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Wikimedia sites
module wikimedia

import gallery_dl.extractor { Class, Instance }
import gallery_dl.util
import gallery_dl.value { dict, v }

const family = extractor.new_family('wikimedia', [
	Instance{
		category: 'wikimedia'
		pattern:  r'[a-z]{2,}\.wik(?:i(?:pedia|quote|books|source|news|versity|data|voyage)|tionary)\.org'
		info:     dict({
			'api-path': v('/w/api.php')
		})
	},
	Instance{
		category: 'wikispecies'
		root:     'https://species.wikimedia.org'
		pattern:  r'species\.wikimedia\.org'
		info:     dict({
			'api-path': v('/w/api.php')
		})
	},
	Instance{
		category: 'wikimediacommons'
		root:     'https://commons.wikimedia.org'
		pattern:  r'commons\.wikimedia\.org'
		info:     dict({
			'api-path': v('/w/api.php')
		})
	},
	Instance{
		category: 'mediawiki'
		root:     'https://www.mediawiki.org'
		pattern:  r'(?:www\.)?mediawiki\.org'
		info:     dict({
			'api-path': v('/w/api.php')
		})
	},
	Instance{
		category: 'fandom'
		pattern:  r'[\w-]+\.fandom\.com'
		info:     dict({
			'api-path': v('/api.php')
		})
	},
	Instance{
		category: 'wikigg'
		pattern:  r'\w+\.wiki\.gg'
		info:     dict({
			'api-path': v('/api.php')
		})
	},
	Instance{
		category: 'mariowiki'
		root:     'https://www.mariowiki.com'
		pattern:  r'(?:www\.)?mariowiki\.com'
		info:     dict({
			'api-path': v('/api.php')
		})
	},
	Instance{
		category: 'bulbapedia'
		root:     'https://bulbapedia.bulbagarden.net'
		pattern:  r'(?:bulbapedia|archives)\.bulbagarden\.net'
		info:     dict({
			'api-path': v('/w/api.php')
		})
	},
	Instance{
		category: 'pidgiwiki'
		root:     'https://www.pidgi.net'
		pattern:  r'(?:www\.)?pidgi\.net'
		info:     dict({
			'api-path': v('/wiki/api.php')
		})
	},
	Instance{
		category: 'azurlanewiki'
		root:     'https://azurlane.koumakan.jp'
		pattern:  r'azurlane\.koumakan\.jp'
		info:     dict({
			'api-path':  v('/w/api.php')
			'useragent': v('Googlebot-Image/1.0')
		})
	},
	Instance{
		category: 'mgewiki'
		root:     'https://mgewiki.moe'
		pattern:  r'(?:www\.)?mgewiki\.moe'
		info:     dict({
			'api-path': v('/api.php')
		})
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory:     'wikimedia'
	filename_fmt:     '{filename} ({sha1[:8]}).{extension}'
	archive_fmt:      '{sha1}'
	useragent:        util.useragent_gallerydl
	request_interval: '1.0-2.0'
	family:           family
}

pub const classes = [
	Class{
		...site
		name:          'WikimediaArticleExtractor'
		subcategory:   'article'
		directory_fmt: ['{category}', '{page}']
		pattern:       '/(?!static/)([^?#]+)'
		example:       'https://en.wikipedia.org/wiki/TITLE'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'WikimediaWikiExtractor'
		subcategory: 'wiki'
		pattern:     '/?\$'
		example:     'https://en.wikipedia.org/'
		new:         extractor.unported
	},
]
