// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for FoolFuuka 4chan archives
module foolfuuka

import gallery_dl.extractor { Class, Instance }

const family = extractor.new_family('foolfuuka', [
	Instance{
		category: '4plebs'
		root:     'https://archive.4plebs.org'
		pattern:  r'(?:archive\.)?4plebs\.org'
	},
	Instance{
		category: 'archivedmoe'
		root:     'https://archived.moe'
		pattern:  r'archived\.moe'
	},
	Instance{
		category: 'archiveofsins'
		root:     'https://archiveofsins.com'
		pattern:  r'(?:www\.)?archiveofsins\.com'
	},
	Instance{
		category: 'b4k'
		root:     'https://arch.b4k.dev'
		pattern:  r'arch\.b4k\.(?:dev|co)'
	},
	Instance{
		category: 'desuarchive'
		root:     'https://desuarchive.org'
		pattern:  r'desuarchive\.org'
	},
	Instance{
		category: 'fireden'
		root:     'https://boards.fireden.net'
		pattern:  r'boards\.fireden\.net'
	},
	Instance{
		category: 'palanq'
		root:     'https://archive.palanq.win'
		pattern:  r'archive\.palanq\.win'
	},
	Instance{
		category: 'rbt'
		root:     'https://rbt.asia'
		pattern:  r'(?:rbt\.asia|(?:archive\.)?rebeccablacktech\.com)'
	},
	Instance{
		category: 'thebarchive'
		root:     'https://thebarchive.com'
		pattern:  r'thebarchive\.com'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'foolfuuka'
	filename_fmt: '{timestamp_ms} {filename_media}.{extension}'
	archive_fmt:  '{board[shortname]}_{num}_{timestamp}'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'FoolfuukaThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board[shortname]}', '{thread_num} {title|comment[:50]}']
		pattern:       r'/([^/?#]+)/thread/(\d+)'
		example:       'https://archived.moe/a/thread/12345/'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'FoolfuukaBoardExtractor'
		subcategory: 'board'
		pattern:     r'/([^/?#]+)(?:/(?:page/)?(\d*))?$'
		example:     'https://archived.moe/a/'
		new:         extractor.unported
	},
	Class{
		...site
		name:             'FoolfuukaSearchExtractor'
		subcategory:      'search'
		directory_fmt:    ['{category}', 'search', '{search}']
		request_interval: '0.5-1.5'
		pattern:          '/([^/?#]+)/search((?:/[^/?#]+/[^/?#]+)+)'
		example:          'https://archived.moe/_/search/text/QUERY/'
		new:              extractor.unported
	},
	Class{
		...site
		name:          'FoolfuukaGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{board}', 'gallery']
		pattern:       r'/([^/?#]+)/gallery(?:/(\d+))?'
		example:       'https://archived.moe/a/gallery'
		new:           extractor.unported
	},
]
