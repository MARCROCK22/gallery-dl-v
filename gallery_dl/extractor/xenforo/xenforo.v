// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for XenForo forums
module xenforo

import gallery_dl.extractor { Class, Instance }
import gallery_dl.value { dict, v }

const family = extractor.new_family('xenforo', [
	Instance{
		category: 'simpcity'
		root:     'https://simpcity.cr'
		pattern:  r'(?:www\.)?simpcity\.(?:cr|su)'
		info:     dict({
			'cookies': v([v('ogaddgmetaprof_user')])
		})
	},
	Instance{
		category: 'nudostarforum'
		root:     'https://nudostar.com/forum'
		pattern:  r'(?:www\.)?nudostar\.com/forum'
	},
	Instance{
		category: 'atfforum'
		root:     'https://allthefallen.moe/forum'
		pattern:  r'(?:www\.)?allthefallen\.moe/forum'
	},
	Instance{
		category: 'celebforum'
		root:     'https://celebforum.to'
		pattern:  r'(?:www\.)?celebforum\.to'
	},
	Instance{
		category: 'titsintops'
		root:     'https://titsintops.com/phpBB2'
		pattern:  r'(?:www\.)?titsintops\.com/phpBB2'
	},
	Instance{
		category: 'socialmediagirlsforum'
		root:     'https://forums.socialmediagirls.com'
		pattern:  r'forums\.socialmediagirls\.com'
	},
	Instance{
		category: 'blacktowhite'
		root:     'https://www.blacktowhite.net'
		pattern:  r'(?:www\.)?blacktowhite\.net'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'xenforo'
	archive_fmt:  '{id}'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'XenforoPostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{thread[section]}', '{thread[title]} ({thread[id]})']
		filename_fmt:  '{post[id]}_{num:>02}{id:?_//}_{filename}.{extension}'
		archive_fmt:   '{post[id]}/{type[0]}{id}_{filename}'
		pattern:       r'(/(?:index\.php\?)?threads/[^/?#]+/(?:page-\d+)?#?post-|/posts/)(\d+)'
		example:       'https://simpcity.cr/threads/TITLE.12345/post-54321'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'XenforoThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{thread[section]}', '{thread[title]} ({thread[id]})']
		filename_fmt:  '{post[id]}_{num:>02}{id:?_//}_{filename}.{extension}'
		archive_fmt:   '{post[id]}/{type[0]}{id}_{filename}'
		pattern:       r'(/(?:index\.php\?)?threads/(?:[^/?#]+\.)?\d+)(?:/page-(\d+))?'
		example:       'https://simpcity.cr/threads/TITLE.12345/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'XenforoForumExtractor'
		subcategory:   'forum'
		directory_fmt: ['{category}', '{thread[section]}', '{thread[title]} ({thread[id]})']
		filename_fmt:  '{post[id]}_{num:>02}{id:?_//}_{filename}.{extension}'
		archive_fmt:   '{post[id]}/{type[0]}{id}_{filename}'
		pattern:       r'(/(?:index\.php\?)?forums/(?:[^/?#]+\.)?[^/?#]+)(?:/page-(\d+))?'
		example:       'https://simpcity.cr/forums/TITLE.123/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'XenforoMediaUserExtractor'
		subcategory:   'media-user'
		directory_fmt: ['{category}', 'Media', '{author_slug}']
		pattern:       r'(/(?:index\.php\?)?)me(?:dia/users/([^/?#]+)(?:/page-(\d+))?|mbers/([^/?#]+)/#xfmgMedia)'
		example:       'https://simpcity.cr/media/users/USER.123/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'XenforoMediaAlbumExtractor'
		subcategory:   'media-album'
		directory_fmt: ['{category}', 'Media', 'Albums', '{album[slug]} ({album[id]})']
		pattern:       r'(/(?:index\.php\?)?media/albums/([^/?#]+))(?:/page-(\d+))?'
		example:       'https://simpcity.cr/media/albums/ALBUM.123/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'XenforoMediaCategoryExtractor'
		subcategory:   'media-category'
		directory_fmt: ['{category}', 'Media', 'Category', '{mcategory}']
		pattern:       r'(/(?:index\.php\?)?media/categories/([^/?#]+))(?:/page-(\d+))?'
		example:       'https://simpcity.cr/media/categories/CATEGORY.123/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'XenforoMediaItemExtractor'
		subcategory:   'media-item'
		directory_fmt: ['{category}', 'Media', "{author_slug|''}"]
		pattern:       r'(/(?:index\.php\?)?media/((?:[^/?#]+\.)\d+))'
		example:       'https://simpcity.cr/media/NAME.123/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'XenforoProfileExtractor'
		subcategory:   'profile'
		directory_fmt: ['{category}', 'Profiles', '{profile[name]}']
		filename_fmt:  '{post[id]}_{num:>02}{id:?_//}_{filename}.{extension}'
		pattern:       r'(/(?:index\.php\?)?members/[^/?#]+)(?:/page-(\d+))?'
		example:       'https://simpcity.cr/members/USER.123/'
		new:           extractor.unported
	},
]
