// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.weibo.com/
module weibo

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.|m\.)?weibo\.c(?:om|n)'

// site is what the classes have in common.
const site = Class{
	category:         'weibo'
	directory_fmt:    ['{category}', '{user[screen_name]}']
	filename_fmt:     '{status[id]}_{num:>02}.{extension}'
	archive_fmt:      '{status[id]}_{num}'
	root:             'https://weibo.com'
	cookies_domain:   '.weibo.com'
	request_interval: '1.0-2.0'
}

pub const classes = [
	Class{
		...site
		name:        'WeiboUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/(?:(u|n|p(?:rofile)?)/)?([^/?#]+)(?:/home)?(?:\$|#)'
		example:     'https://weibo.com/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'WeiboHomeExtractor'
		subcategory: 'home'
		pattern:     base_pattern + r'/(?:(u|n|p(?:rofile)?)/)?([^/?#]+)(?:/home)?\?tabtype=home'
		example:     'https://weibo.com/USER?tabtype=home'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'WeiboFeedExtractor'
		subcategory: 'feed'
		pattern:     base_pattern + r'/(?:(u|n|p(?:rofile)?)/)?([^/?#]+)(?:/home)?\?tabtype=feed'
		example:     'https://weibo.com/USER?tabtype=feed'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'WeiboVideosExtractor'
		subcategory: 'videos'
		pattern:     base_pattern + r'/(?:(u|n|p(?:rofile)?)/)?([^/?#]+)(?:/home)?\?tabtype=video'
		example:     'https://weibo.com/USER?tabtype=video'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'WeiboNewvideoExtractor'
		subcategory: 'newvideo'
		pattern:     base_pattern + r'/(?:(u|n|p(?:rofile)?)/)?([^/?#]+)(?:/home)?\?tabtype=newVideo'
		example:     'https://weibo.com/USER?tabtype=newVideo'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'WeiboArticleExtractor'
		subcategory: 'article'
		pattern:     base_pattern + r'/(?:(u|n|p(?:rofile)?)/)?([^/?#]+)(?:/home)?\?tabtype=article'
		example:     'https://weibo.com/USER?tabtype=article'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'WeiboAlbumExtractor'
		subcategory: 'album'
		pattern:     base_pattern + r'/(?:(u|n|p(?:rofile)?)/)?([^/?#]+)(?:/home)?\?tabtype=album(?:[:_-]([^&#]+))?'
		example:     'https://weibo.com/USER?tabtype=album'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'WeiboStatusExtractor'
		subcategory: 'status'
		pattern:     base_pattern + r'/(detail|status|\d+)/(\w+)'
		example:     'https://weibo.com/detail/12345'
		new:         extractor.unported
	},
]
