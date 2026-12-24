// Copyright 2020 Leonardo Taccari
// Copyright 2021-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.webtoons.com/
module webtoons

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?webtoons\.com'

// site is what the classes have in common.
const site = Class{
	category:         'webtoons'
	directory_fmt:    ['{category}', '{comic}']
	filename_fmt:     '{episode_no}-{num:>02}{type:?-//}.{extension}'
	archive_fmt:      '{title_no}_{episode_no}_{num}'
	root:             'https://www.webtoons.com'
	cookies_domain:   '.webtoons.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'WebtoonsEpisodeExtractor'
		subcategory: 'episode'
		pattern:     base_pattern + '/(([^/?#]+)/([^/?#]+)/([^/?#]+)/[^/?#]+)/viewer\\?([^#\'\\"]+)'
		example:     'https://www.webtoons.com/en/GENRE/TITLE/NAME/viewer?title_no=123&episode_no=12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:             'WebtoonsComicExtractor'
		subcategory:      'comic'
		categorytransfer: true
		filename_fmt:     '{type}.{extension}'
		archive_fmt:      '{title_no}_{type}'
		pattern:          base_pattern + r'/(([^/?#]+)/([^/?#]+)/([^/?#]+))/list\?([^#]+)'
		example:          'https://www.webtoons.com/en/GENRE/TITLE/list?title_no=123'
		new:              extractor.unported
	},
	Class{
		...site
		name:        'WebtoonsArtistExtractor'
		subcategory: 'artist'
		pattern:     base_pattern + '/p/community/([^/?#]+)/u/([^/?#]+)'
		example:     'https://www.webtoons.com/p/community/LANG/u/ARTIST'
		new:         extractor.unported
	},
]
