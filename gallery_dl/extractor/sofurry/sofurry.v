// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://sofurry.com/
module sofurry

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?sofurry\.com'

// site is what the classes have in common.
const site = Class{
	category:         'sofurry'
	filename_fmt:     '{date:%Y-%m-%d} {id}{title:? //}{num:? //:>02}.{extension}'
	archive_fmt:      '{id}_{num}'
	root:             'https://sofurry.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:          'SofurryUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{author[handle]}']
		no_cookies:    true
		dispatch:      true
		pattern:       base_pattern + r'/u/([^/?#]+)/?(?:$|\?|#)'
		example:       'https://sofurry.com/u/USER'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'SofurryFolderExtractor'
		subcategory:   'folder'
		directory_fmt: ['{category}', '{user[handle]}', '{folder[name]} ({folder[id]})']
		pattern:       base_pattern + r'/u/([^/?#]+)/gallery/?\?folder=([^&#]+)([^#]*)'
		example:       'https://sofurry.com/u/USER/gallery?folder=iD'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'SofurryGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{user[handle]}']
		pattern:       base_pattern + r'/u/([^/?#]+)/gallery(?:/?\?([^#]+))?'
		example:       'https://sofurry.com/u/USER/gallery'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'SofurryFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', '{user[handle]}', 'Likes']
		archive_fmt:   'f{user[handle]}_{id}_{num}'
		pattern:       base_pattern + r'/u/([^/?#]+)/likes(?:/?\?([^#]+))?'
		example:       'https://sofurry.com/u/USER/likes'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'SofurrySubmissionExtractor'
		subcategory:   'submission'
		directory_fmt: ['{category}', '{author[handle]}']
		pattern:       base_pattern + '/s/([^/?#]+)'
		example:       'https://sofurry.com/s/ID'
		new:           extractor.unported
	},
]
