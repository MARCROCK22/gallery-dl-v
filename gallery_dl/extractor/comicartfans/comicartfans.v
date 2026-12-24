// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.comicartfans.com/
module comicartfans

import gallery_dl.extractor { Class }

const base_pattern = r'(?i)(?:https?://)?(?:www\.)?comicartfans\.com'

// site is what the classes have in common.
const site = Class{
	category: 'comicartfans'
	parent:   true
	root:     'https://www.comicartfans.com'
	browser:  'chrome'
}

pub const classes = [
	Class{
		...site
		name:          'ComicartfansArtworkExtractor'
		subcategory:   'artwork'
		directory_fmt: ['{category}', '{owner}']
		filename_fmt:  '{id}{num:?_//} {title}.{extension}'
		archive_fmt:   '{id}_{num}'
		pattern:       base_pattern + r'/gallerypiece\.asp\?piece=(\d+)'
		example:       'https://www.comicartfans.com/gallerypiece.asp?piece=12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'ComicartfansGalleryExtractor'
		subcategory: 'gallery'
		pattern:     base_pattern + r'/gallerydetail(?:search)?\.asp\?([^#]+)'
		example:     'https://www.comicartfans.com/gallerydetail.asp?gcat=12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ComicartfansSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/searchresult\.asp\?([^#]+)'
		example:     'https://www.comicartfans.com/searchresult.asp?QUERY'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ComicartfansArtistExtractor'
		subcategory: 'artist'
		pattern:     base_pattern + r'/comic-artists/([^/?#]+)\.asp'
		example:     'https://www.comicartfans.com/comic-artists/ARTIST.asp'
		new:         extractor.unported
	},
]
