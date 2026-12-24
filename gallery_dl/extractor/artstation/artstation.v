// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.artstation.com/
module artstation

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category:     'artstation'
	filename_fmt: '{category}_{id}_{asset[id]}_{title}.{extension}'
	root:         'https://www.artstation.com'
	tls12:        false
	browser:      'firefox'
}

pub const classes = [
	Class{
		...site
		name:          'ArtstationUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{userinfo[username]}']
		archive_fmt:   '{asset[id]}'
		pattern:       r'(?:https?://)?(?:(?:www\.)?artstation\.com/(?!artwork|projects|search)([^/?#]+)(?:/albums/all)?|((?!www)[\w-]+)\.artstation\.com(?:/projects)?)/?$'
		example:       'https://www.artstation.com/USER'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'ArtstationAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{userinfo[username]}', 'Albums', '{album[id]} - {album[title]}']
		archive_fmt:   'a_{album[id]}_{asset[id]}'
		pattern:       r'(?:https?://)?(?:(?:www\.)?artstation\.com/(?!artwork|projects|search)([^/?#]+)|((?!www)[\w-]+)\.artstation\.com)/albums/(\d+)'
		example:       'https://www.artstation.com/USER/albums/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'ArtstationLikesExtractor'
		subcategory:   'likes'
		directory_fmt: ['{category}', '{userinfo[username]}', 'Likes']
		archive_fmt:   'f_{userinfo[id]}_{asset[id]}'
		pattern:       r'(?:https?://)?(?:www\.)?artstation\.com/(?!artwork|projects|search)([^/?#]+)/likes'
		example:       'https://www.artstation.com/USER/likes'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'ArtstationCollectionExtractor'
		subcategory:   'collection'
		directory_fmt: ['{category}', '{user}', '{collection[id]} {collection[name]}']
		archive_fmt:   'c_{collection[id]}_{asset[id]}'
		pattern:       r'(?:https?://)?(?:www\.)?artstation\.com/(?!artwork|projects|search)([^/?#]+)/collections/(\d+)'
		example:       'https://www.artstation.com/USER/collections/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'ArtstationCollectionsExtractor'
		subcategory:   'collections'
		directory_fmt: ['{category}', '{userinfo[username]}']
		archive_fmt:   '{asset[id]}'
		pattern:       r'(?:https?://)?(?:www\.)?artstation\.com/(?!artwork|projects|search)([^/?#]+)/collections/?$'
		example:       'https://www.artstation.com/USER/collections'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'ArtstationChallengeExtractor'
		subcategory:   'challenge'
		directory_fmt: ['{category}', 'Challenges', '{challenge[id]} - {challenge[title]}']
		filename_fmt:  '{submission_id}_{asset_id}_{filename}.{extension}'
		archive_fmt:   'c_{challenge[id]}_{asset_id}'
		pattern:       r'(?:https?://)?(?:www\.)?artstation\.com/c(?:hallenges|ontests)/[^/?#]+/c(?:ategori|halleng)es/(\d+)/?(?:\?sorting=([a-z]+))?'
		example:       'https://www.artstation.com/challenges/NAME/categories/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'ArtstationSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'Searches', '{search[query]}']
		archive_fmt:   's_{search[query]}_{asset[id]}'
		pattern:       r'(?:https?://)?(?:\w+\.)?artstation\.com/search/?\?([^#]+)'
		example:       'https://www.artstation.com/search?query=QUERY'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'ArtstationArtworkExtractor'
		subcategory:   'artwork'
		directory_fmt: ['{category}', 'Artworks', '{artwork[sorting]!c}']
		archive_fmt:   'A_{asset[id]}'
		pattern:       r'(?:https?://)?(?:\w+\.)?artstation\.com/artwork/?\?([^#]+)'
		example:       'https://www.artstation.com/artwork?sorting=SORT'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'ArtstationImageExtractor'
		subcategory:   'image'
		directory_fmt: ['{category}', '{userinfo[username]}']
		archive_fmt:   '{asset[id]}'
		pattern:       r'(?:https?://)?(?:(?:[\w-]+\.)?artstation\.com/(?:artwork|projects|search)|artstn\.co/p)/(\w+)'
		example:       'https://www.artstation.com/artwork/abcde'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'ArtstationFollowingExtractor'
		subcategory:   'following'
		directory_fmt: ['{category}', '{userinfo[username]}']
		archive_fmt:   '{asset[id]}'
		pattern:       r'(?:https?://)?(?:www\.)?artstation\.com/(?!artwork|projects|search)([^/?#]+)/following'
		example:       'https://www.artstation.com/USER/following'
		new:           extractor.unported
	},
]
