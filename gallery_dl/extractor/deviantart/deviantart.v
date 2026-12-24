// Copyright 2015-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.deviantart.com/
module deviantart

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:(?:www\.)?(?:fx)?deviantart\.com/(?!watch/)([\w-]+)|(?!www\.)([\w-]+)\.(?:fx)?deviantart\.com)'

// site is what the classes have in common.
const site = Class{
	category:       'deviantart'
	directory_fmt:  ['{category}', '{username}']
	filename_fmt:   '{category}_{index}_{title}.{extension}'
	root:           'https://www.deviantart.com'
	cookies_domain: '.deviantart.com'
}

pub const classes = [
	Class{
		...site
		name:           'DeviantartUserExtractor'
		subcategory:    'user'
		cookies_domain: ''
		no_cookies:     true
		dispatch:       true
		pattern:        base_pattern + '/?\$'
		example:        'https://www.deviantart.com/USER'
		new:            extractor.unported
	},
	Class{
		...site
		name:        'DeviantartGalleryExtractor'
		subcategory: 'gallery'
		archive_fmt: 'g_{_username}_{index}.{extension}'
		pattern:     base_pattern + r'/gallery(?:/all|/recommended-for-you)?/?(\?(?!q=|catpath=scraps).*)?$'
		example:     'https://www.deviantart.com/USER/gallery/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'DeviantartAvatarExtractor'
		subcategory: 'avatar'
		archive_fmt: 'a_{_username}_{index}'
		pattern:     base_pattern + '/avatar'
		example:     'https://www.deviantart.com/USER/avatar/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'DeviantartBackgroundExtractor'
		subcategory: 'background'
		archive_fmt: 'b_{index}'
		pattern:     base_pattern + '/ba(?:nner|ckground)'
		example:     'https://www.deviantart.com/USER/banner/'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'DeviantartFolderExtractor'
		subcategory:   'folder'
		directory_fmt: ['{category}', '{username}', '{folder[title]}']
		archive_fmt:   'F_{folder[uuid]}_{index}.{extension}'
		pattern:       base_pattern + '/gallery/([^/?#]+)/([^/?#]+)'
		example:       'https://www.deviantart.com/USER/gallery/12345/TITLE'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'DeviantartStashExtractor'
		subcategory: 'stash'
		archive_fmt: '{index}.{extension}'
		pattern:     r'(?:https?://)?(?:(?:www\.)?deviantart\.com/stash|sta\.s(h))/([a-z0-9]+)'
		example:     'https://www.deviantart.com/stash/abcde'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'DeviantartFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', '{username}', 'Favourites']
		archive_fmt:   'f_{_username}_{index}.{extension}'
		pattern:       base_pattern + r'/favourites(?:/all|/?\?catpath=)?/?$'
		example:       'https://www.deviantart.com/USER/favourites/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'DeviantartCollectionExtractor'
		subcategory:   'collection'
		directory_fmt: ['{category}', '{username}', 'Favourites', '{collection[title]}']
		archive_fmt:   'C_{collection[uuid]}_{index}.{extension}'
		pattern:       base_pattern + '/favourites/([^/?#]+)/([^/?#]+)'
		example:       'https://www.deviantart.com/USER/favourites/12345/TITLE'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'DeviantartJournalExtractor'
		subcategory:   'journal'
		directory_fmt: ['{category}', '{username}', 'Journal']
		archive_fmt:   'j_{_username}_{index}.{extension}'
		pattern:       base_pattern + r'/(?:posts(?:/journals)?|journal)/?(?:\?.*)?$'
		example:       'https://www.deviantart.com/USER/posts/journals/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'DeviantartStatusExtractor'
		subcategory:   'status'
		directory_fmt: ['{category}', '{username}', 'Status']
		filename_fmt:  '{category}_{index}_{title}_{date}.{extension}'
		archive_fmt:   'S_{_username}_{index}.{extension}'
		pattern:       base_pattern + '/posts/statuses'
		example:       'https://www.deviantart.com/USER/posts/statuses/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'DeviantartTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', 'Tags', '{search_tags}']
		archive_fmt:   'T_{search_tags}_{index}.{extension}'
		pattern:       r'(?:https?://)?www\.deviantart\.com/tag/([^/?#]+)'
		example:       'https://www.deviantart.com/tag/TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'DeviantartWatchExtractor'
		subcategory: 'watch'
		pattern:     r'(?:https?://)?(?:www\.)?deviantart\.com/(?:watch/deviations|notifications/watch)()()'
		example:     'https://www.deviantart.com/watch/deviations'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'DeviantartWatchPostsExtractor'
		subcategory: 'watch-posts'
		pattern:     r'(?:https?://)?(?:www\.)?deviantart\.com/watch/posts()()'
		example:     'https://www.deviantart.com/watch/posts'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'DeviantartDeviationExtractor'
		subcategory: 'deviation'
		archive_fmt: 'g_{_username}_{index}.{extension}'
		pattern:     base_pattern + r'/(art|journal)/(?:[^/?#]+-)?(\d+)|(?:https?://)?(?:www\.)?(?:fx)?deviantart\.com/(?:view/|deviation/|view(?:-full)?\.php/*\?(?:[^#]+&)?id=)(\d+)|(?:https?://)?fav\.me/d([0-9a-z]+)'
		example:     'https://www.deviantart.com/UsER/art/TITLE-12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'DeviantartScrapsExtractor'
		subcategory:   'scraps'
		directory_fmt: ['{category}', '{username}', 'Scraps']
		archive_fmt:   's_{_username}_{index}.{extension}'
		pattern:       base_pattern + r'/gallery/(?:\?catpath=)?scraps\b'
		example:       'https://www.deviantart.com/USER/gallery/scraps'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'DeviantartSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'Search', '{search_tags}']
		archive_fmt:   'Q_{search_tags}_{index}.{extension}'
		pattern:       r'(?:https?://)?www\.deviantart\.com/search(?:/deviations)?/?\?([^#]+)'
		example:       'https://www.deviantart.com/search?q=QUERY'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'DeviantartGallerySearchExtractor'
		subcategory: 'gallery-search'
		archive_fmt: 'g_{_username}_{index}.{extension}'
		pattern:     base_pattern + r'/gallery/?\?(q=[^#]+)'
		example:     'https://www.deviantart.com/USER/gallery?q=QUERY'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'DeviantartFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/(?:about#)?watching'
		example:     'https://www.deviantart.com/USER/about#watching'
		new:         extractor.unported
	},
]
