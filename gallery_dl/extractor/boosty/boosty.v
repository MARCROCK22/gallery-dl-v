// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.boosty.to/
module boosty

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?boosty\.to'

// site is what the classes have in common.
const site = Class{
	category:       'boosty'
	directory_fmt:  ['{category}', '{user[blogUrl]} ({user[id]})',
		'{post[date]:%Y-%m-%d} {post[int_id]}']
	filename_fmt:   '{num:>02} {file[id]}.{extension}'
	archive_fmt:    '{file[id]}'
	root:           'https://www.boosty.to'
	cookies_domain: '.boosty.to'
}

pub const classes = [
	Class{
		...site
		name:        'BoostyUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/([^/?#]+)(?:\?([^#]+))?$'
		example:     'https://boosty.to/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'BoostyMediaExtractor'
		subcategory:   'media'
		directory_fmt: ['{category}', '{user[blogUrl]} ({user[id]})', 'media']
		filename_fmt:  '{post[id]}_{num}.{extension}'
		pattern:       base_pattern + r'/([^/?#]+)/media/([^/?#]+)(?:\?([^#]+))?'
		example:       'https://boosty.to/USER/media/all'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'BoostyFeedExtractor'
		subcategory: 'feed'
		pattern:     base_pattern + r'/(?:\?([^#]+))?(?:$|#)'
		example:     'https://boosty.to/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BoostyPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + '/([^/?#]+)/posts/([0-9a-f-]+)'
		example:     'https://boosty.to/USER/posts/01234567-89ab-cdef-0123-456789abcd'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BoostyFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/app/settings/subscriptions'
		example:     'https://boosty.to/app/settings/subscriptions'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'BoostyDirectMessagesExtractor'
		subcategory:   'direct-messages'
		directory_fmt: ['{category}', '{user[blogUrl]} ({user[id]})', 'Direct Messages']
		pattern:       base_pattern + r'/app/messages/?\?dialogId=(\d+)'
		example:       'https://boosty.to/app/messages?dialogId=12345'
		new:           extractor.unported
	},
]
