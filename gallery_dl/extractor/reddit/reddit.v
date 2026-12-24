// Copyright 2017-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.reddit.com/
module reddit

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?(?:\w+\.)?reddit\.com'

// site is what the classes have in common.
const site = Class{
	category:         'reddit'
	filename_fmt:     '{id}{num:? //>02} {title|link_title:[:220]}.{extension}'
	archive_fmt:      '{filename}'
	cookies_domain:   '.reddit.com'
	request_interval: '0.6'
}

pub const classes = [
	Class{
		...site
		name:          'RedditSubredditExtractor'
		subcategory:   'subreddit'
		directory_fmt: ['{category}', '{subreddit}']
		pattern:       base_pattern + r'(/r/[^/?#]+(?:/([a-z]+))?)/?(?:\?([^#]*))?(?:$|#)'
		example:       'https://www.reddit.com/r/SUBREDDIT/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'RedditHomeExtractor'
		subcategory:   'home'
		directory_fmt: ['{category}', '{subreddit}']
		pattern:       base_pattern + r'((?:/([a-z]+))?)/?(?:\?([^#]*))?(?:$|#)'
		example:       'https://www.reddit.com/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'RedditUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', 'Users', '{user[name]}']
		pattern:       base_pattern + r'/u(?:ser)?/([^/?#]+)(/[a-z]+)?/?(?:\?([^#]*))?$'
		example:       'https://www.reddit.com/user/USER/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'RedditSubmissionExtractor'
		subcategory:   'submission'
		directory_fmt: ['{category}', '{subreddit}']
		pattern:       r'(?:https?://)?(?:(?:www\.)?(?:\w+\.)?reddit\.com/(?:(?:(?:r|u|user)/[^/?#]+/)?comments|gallery)|redd\.it)/([a-z0-9]+)'
		example:       'https://www.reddit.com/r/SUBREDDIT/comments/id/'
		new:           extractor.unported
	},
	Class{
		name:        'RedditImageExtractor'
		category:    'reddit'
		subcategory: 'image'
		archive_fmt: '{filename}'
		pattern:     r'(?:https?://)?((?:i|preview)\.redd\.it|i\.reddituploads\.com)/([^/?#]+)(\?[^#]*)?'
		example:     'https://i.redd.it/NAME.EXT'
		new:         extractor.unported
	},
	Class{
		name:        'RedditRedirectExtractor'
		category:    'reddit'
		subcategory: 'redirect'
		pattern:     base_pattern + '/(?:(r|u|user)/([^/?#]+))/s/([a-zA-Z0-9]{10})'
		example:     'https://www.reddit.com/r/SUBREDDIT/s/abc456GHIJ'
		new:         extractor.unported
	},
]
