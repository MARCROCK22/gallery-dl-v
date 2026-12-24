// Copyright 2017-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.flickr.com/
module flickr

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.|secure\.|m\.)?flickr\.com'

// site is what the classes have in common.
const site = Class{
	category:             'flickr'
	filename_fmt:         '{category}_{id}.{extension}'
	root:                 'https://www.flickr.com'
	request_interval:     '1.0-2.0'
	request_interval_min: 0.5
}

pub const classes = [
	Class{
		...site
		name:          'FlickrImageExtractor'
		subcategory:   'image'
		directory_fmt: ['{category}', '{user[username]}']
		archive_fmt:   '{id}'
		pattern:       r'(?:https?://)?(?:(?:(?:www\.|secure\.|m\.)?flickr\.com/photos/[^/?#]+/|[\w-]+\.static\.?flickr\.com/(?:\d+/)+)(\d+)|flic\.kr/p/([A-Za-z1-9]+))'
		example:       'https://www.flickr.com/photos/USER/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'FlickrAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{user[username]}', 'Albums', '{album[id]} {album[title]}']
		archive_fmt:   'a_{album[id]}_{id}'
		pattern:       base_pattern + r'/photos/([^/?#]+)/(?:album|set)s(?:/(\d+))?'
		example:       'https://www.flickr.com/photos/USER/albums/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'FlickrGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{user[username]}', 'Galleries',
			'{gallery[gallery_id]} {gallery[title]}']
		archive_fmt:   'g_{gallery[id]}_{id}'
		pattern:       base_pattern + r'/photos/([^/?#]+)/galleries/(\d+)'
		example:       'https://www.flickr.com/photos/USER/galleries/12345/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'FlickrGroupExtractor'
		subcategory:   'group'
		directory_fmt: ['{category}', 'Groups', '{group[groupname]}']
		archive_fmt:   'G_{group[nsid]}_{id}'
		pattern:       base_pattern + '/groups/([^/?#]+)'
		example:       'https://www.flickr.com/groups/NAME/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'FlickrUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{user[username]}']
		archive_fmt:   'u_{user[nsid]}_{id}'
		pattern:       base_pattern + '/photos/([^/?#]+)/?\$'
		example:       'https://www.flickr.com/photos/USER/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'FlickrFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', '{user[username]}', 'Favorites']
		archive_fmt:   'f_{user[nsid]}_{id}'
		pattern:       base_pattern + '/photos/([^/?#]+)/favorites'
		example:       'https://www.flickr.com/photos/USER/favorites'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'FlickrSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'Search', '{search[text]}']
		archive_fmt:   's_{search}_{id}'
		pattern:       base_pattern + r'/search/?\?([^#]+)'
		example:       'https://flickr.com/search/?text=QUERY'
		new:           extractor.unported
	},
]
