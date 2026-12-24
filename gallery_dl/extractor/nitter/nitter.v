// Copyright 2022-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Nitter instances
module nitter

import gallery_dl.extractor { Class, Instance }
import gallery_dl.util

const family = extractor.new_family('nitter', [
	Instance{
		category: 'nitter.net'
		root:     'https://nitter.net'
		pattern:  r'(?:www\.)?nitter\.net'
	},
	Instance{
		category: 'nitter.space'
		root:     'https://nitter.space'
		pattern:  r'(?:www\.)?nitter\.space'
	},
	Instance{
		category: 'nitter.tiekoetter'
		root:     'https://nitter.tiekoetter'
		pattern:  r'(?:www\.)?nitter\.tiekoetter\.com'
	},
	Instance{
		category: 'xcancel'
		root:     'https://xcancel.com'
		pattern:  r'(?:www\.)?xcancel\.com'
	},
	Instance{
		category: 'lightbrd'
		root:     'https://lightbrd.com'
		pattern:  r'(?:www\.)?lightbrd\.com'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory:     'nitter'
	directory_fmt:    ['nitter', '{user[name]}']
	filename_fmt:     '{tweet_id}_{num}.{extension}'
	archive_fmt:      '{tweet_id}_{num}'
	useragent:        util.useragent_gallerydl
	request_interval: '0.5-1.5'
	family:           family
}

pub const classes = [
	Class{
		...site
		name:        'NitterTweetsExtractor'
		subcategory: 'tweets'
		pattern:     r'/(i(?:/user/|d:)(\d+)|[^/?#]+)(?:/tweets)?(?:$|\?|#)'
		example:     'https://nitter.net/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'NitterRepliesExtractor'
		subcategory: 'replies'
		pattern:     r'/(i(?:/user/|d:)(\d+)|[^/?#]+)/with_replies'
		example:     'https://nitter.net/USER/with_replies'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'NitterMediaExtractor'
		subcategory: 'media'
		pattern:     r'/(i(?:/user/|d:)(\d+)|[^/?#]+)/media'
		example:     'https://nitter.net/USER/media'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'NitterSearchExtractor'
		subcategory: 'search'
		pattern:     r'/(i(?:/user/|d:)(\d+)|[^/?#]+)/search'
		example:     'https://nitter.net/USER/search'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'NitterTweetExtractor'
		subcategory: 'tweet'
		pattern:     r'/(i/web|[^/?#]+)/status/(\d+())'
		example:     'https://nitter.net/USER/status/12345'
		new:         extractor.unported
	},
]
