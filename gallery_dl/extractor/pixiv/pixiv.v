// Copyright 2014-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.pixiv.net/
module pixiv

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.|touch\.)?ph?ixiv\.net'

// site is what the classes have in common.
const site = Class{
	category:       'pixiv'
	directory_fmt:  ['{category}', '{user[id]} {user[account]}']
	filename_fmt:   '{id}_p{num}.{extension}'
	archive_fmt:    '{id}{suffix}.{extension}'
	root:           'https://www.pixiv.net'
	cookies_domain: '.pixiv.net'
}

pub const classes = [
	Class{
		...site
		name:           'PixivUserExtractor'
		subcategory:    'user'
		cookies_domain: ''
		no_cookies:     true
		dispatch:       true
		pattern:        base_pattern + r'/(?:(?:en/)?u(?:sers)?/|member\.php\?id=|(?:mypage\.php)?#id=)(\d+)(?:$|[?#])'
		example:        'https://www.pixiv.net/en/users/12345'
		new:            extractor.unported
	},
	Class{
		...site
		name:        'PixivArtworksExtractor'
		subcategory: 'artworks'
		pattern:     base_pattern + r'/(?:(?:en/)?users/(\d+)/(?:artworks|illustrations|manga)(?:/([^/?#]+))?/?(?:$|[?#])|member_illust\.php\?id=(\d+)(?:&([^#]+))?)'
		example:     'https://www.pixiv.net/en/users/12345/artworks'
		new:         extractor.unported
	},
	Class{
		...site
		name:         'PixivAvatarExtractor'
		subcategory:  'avatar'
		filename_fmt: 'avatar{date:?_//%Y-%m-%d}.{extension}'
		archive_fmt:  'avatar_{user[id]}_{date}'
		pattern:      base_pattern + r'/(?:en/)?users/(\d+)/avatar'
		example:      'https://www.pixiv.net/en/users/12345/avatar'
		new:          extractor.unported
	},
	Class{
		...site
		name:         'PixivBackgroundExtractor'
		subcategory:  'background'
		filename_fmt: 'background{date:?_//%Y-%m-%d}.{extension}'
		archive_fmt:  'background_{user[id]}_{date}'
		pattern:      base_pattern + r'/(?:en/)?users/(\d+)/background'
		example:      'https://www.pixiv.net/en/users/12345/background'
		new:          extractor.unported
	},
	Class{
		...site
		name:        'PixivMeExtractor'
		subcategory: 'me'
		pattern:     r'(?:https?://)?pixiv\.me/([^/?#]+)'
		example:     'https://pixiv.me/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PixivWorkExtractor'
		subcategory: 'work'
		pattern:     r'(?:https?://)?(?:(?:www\.|touch\.)?ph?ixiv\.net/(?:(?:en/)?artworks/|member_illust\.php\?(?:[^&]+&)*illust_id=)(\d+)|(?:i(?:\d+\.pixiv|\.pximg)\.net/(?:(?:.*/)?img-[^/]+/img/\d{4}(?:/\d\d){5}|img\d+/img/[^/]+)|img\d*\.pixiv\.net/img/[^/]+|(?:www\.)?pixiv\.net/i)/(\d+))'
		example:     'https://www.pixiv.net/artworks/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PixivUnlistedExtractor'
		subcategory: 'unlisted'
		pattern:     base_pattern + r'/(?:en/)?artworks/unlisted/(\w+)'
		example:     'https://www.pixiv.net/en/artworks/unlisted/a1b2c3d4e5f6g7h8i9j0'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'PixivFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', 'bookmarks', '{user_bookmark[id]} {user_bookmark[account]}']
		archive_fmt:   'f_{user_bookmark[id]}_{id}{num}.{extension}'
		pattern:       base_pattern + r'/(?:(?:en/)?users/(\d+)/(bookmarks/artworks|following)(?:/([^/?#]+))?|bookmark\.php)(?:\?([^#]*))?'
		example:       'https://www.pixiv.net/en/users/12345/bookmarks/artworks'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'PixivRankingExtractor'
		subcategory:   'ranking'
		directory_fmt: ['{category}', 'rankings', '{ranking[mode]}', '{ranking[date]}']
		archive_fmt:   'r_{ranking[mode]}_{ranking[date]}_{id}{num}.{extension}'
		pattern:       base_pattern + r'/ranking\.php(?:\?([^#]*))?'
		example:       'https://www.pixiv.net/ranking.php'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'PixivSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'search', '{search[word]}']
		archive_fmt:   's_{search[word]}_{id}{num}.{extension}'
		pattern:       base_pattern + r'/(?:(?:en/)?tags/([^/?#]+)(?:/[^/?#]+)?/?|search\.php)(?:\?([^#]+))?'
		example:       'https://www.pixiv.net/en/tags/TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'PixivFollowedExtractor'
		subcategory:   'followed'
		directory_fmt: ['{category}', 'following']
		archive_fmt:   'F_{user_follow[id]}_{id}{num}.{extension}'
		pattern:       base_pattern + r'/bookmark_new_illust\.php'
		example:       'https://www.pixiv.net/bookmark_new_illust.php'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'PixivPixivisionExtractor'
		subcategory:   'pixivision'
		directory_fmt: ['{category}', 'pixivision', '{pixivision_id} {pixivision_title}']
		archive_fmt:   'V{pixivision_id}_{id}{suffix}.{extension}'
		pattern:       r'(?:https?://)?(?:www\.)?pixivision\.net/(?:en/)?a/(\d+)'
		example:       'https://www.pixivision.net/en/a/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'PixivSeriesExtractor'
		subcategory:   'series'
		directory_fmt: ['{category}', '{user[id]} {user[account]}', '{series[id]} {series[title]}']
		filename_fmt:  '{num_series:>03}_{id}_p{num}.{extension}'
		pattern:       base_pattern + r'/user/(\d+)/series/(\d+)'
		example:       'https://www.pixiv.net/user/12345/series/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'PixivSketchExtractor'
		subcategory:   'sketch'
		directory_fmt: ['{category}', 'sketch', '{user[unique_name]}']
		filename_fmt:  '{post_id} {id}.{extension}'
		archive_fmt:   'S{user[id]}_{id}'
		root:          'https://sketch.pixiv.net'
		pattern:       r'(?:https?://)?sketch\.pixiv\.net/@([^/?#]+)'
		example:       'https://sketch.pixiv.net/@USER'
		new:           extractor.unported
	},
	Class{
		...site
		name:             'PixivNovelNovelExtractor'
		category:         'pixiv-novel'
		subcategory:      'novel'
		request_interval: '0.5-1.5'
		pattern:          base_pattern + r'/n(?:ovel/show\.php\?id=|/)(\d+)'
		example:          'https://www.pixiv.net/novel/show.php?id=12345'
		new:              extractor.unported
	},
	Class{
		...site
		name:             'PixivNovelUserExtractor'
		category:         'pixiv-novel'
		subcategory:      'user'
		request_interval: '0.5-1.5'
		pattern:          base_pattern + r'/(?:en/)?users/(\d+)/novels'
		example:          'https://www.pixiv.net/en/users/12345/novels'
		new:              extractor.unported
	},
	Class{
		...site
		name:             'PixivNovelSeriesExtractor'
		category:         'pixiv-novel'
		subcategory:      'series'
		request_interval: '0.5-1.5'
		pattern:          base_pattern + r'/novel/series/(\d+)'
		example:          'https://www.pixiv.net/novel/series/12345'
		new:              extractor.unported
	},
	Class{
		...site
		name:             'PixivNovelBookmarkExtractor'
		category:         'pixiv-novel'
		subcategory:      'bookmark'
		request_interval: '0.5-1.5'
		pattern:          base_pattern + r'/(?:en/)?users/(\d+)/bookmarks/novels(?:/([^/?#]+))?(?:/?\?([^#]+))?'
		example:          'https://www.pixiv.net/en/users/12345/bookmarks/novels'
		new:              extractor.unported
	},
]
