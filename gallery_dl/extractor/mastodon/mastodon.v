// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Mastodon instances
module mastodon

import gallery_dl.extractor { Class, Instance }
import gallery_dl.value { dict, v }

const family = extractor.new_family('mastodon', [
	Instance{
		category: 'mastodon.social'
		root:     'https://mastodon.social'
		pattern:  r'mastodon\.social'
		info:     dict({
			'access-token':  v('Y06R36SMvuXXN5_wiPKFAEFiQaMSQg0o_hGgc86Jj48')
			'client-id':     v('dBSHdpsnOUZgxOnjKSQrWEPakO3ctM7HmsyoOd4FcRo')
			'client-secret': v('DdrODTHs_XoeOsNVXnILTMabtdpWrWOAtrmw91wU1zI')
		})
	},
	Instance{
		category: 'pawoo'
		root:     'https://pawoo.net'
		pattern:  r'pawoo\.net'
		info:     dict({
			'access-token':  v('c12c9d275050bce0dc92169a28db09d70d62d0a75a8525953098c167eacd3668')
			'client-id':     v('978a25f843ec01e53d09be2c290cd75c782bc3b7fdbd7ea4164b9f3c3780c8ff')
			'client-secret': v('9208e3d4a7997032cf4f1b0e12e5df388428ef1fadb446dcfeb4f5ed6872d97b')
		})
	},
	Instance{
		category: 'baraag'
		root:     'https://baraag.net'
		pattern:  r'baraag\.net'
		info:     dict({
			'access-token':  v('53P1Mdigf4EJMH-RmeFOOSM9gdSDztmrAYFgabOKKE0')
			'client-id':     v('czxx2qilLElYHQ_sm-lO8yXuGwOHxLX9RYYaD0-nq1o')
			'client-secret': v('haMaFdMBgK_-BIxufakmI2gFgkYjqmgXGEO2tB-R2xY')
		})
	},
])

// base_pattern is what follows the domain in the patterns of all classes.
const base_pattern = '(?:/web)?'

// site is what the classes have in common.
const site = Class{
	basecategory:  'mastodon'
	directory_fmt: ['mastodon', '{instance}', '{account[username]}']
	filename_fmt:  '{category}_{id}_{media[id]}.{extension}'
	archive_fmt:   '{media[id]}'
	family:        family
}

pub const classes = [
	Class{
		...site
		name:        'MastodonUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/(?:@|users/)([^/?#]+)(?:/media)?/?\$'
		example:     'https://mastodon.social/@USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'MastodonBookmarkExtractor'
		subcategory: 'bookmark'
		pattern:     base_pattern + '/bookmarks'
		example:     'https://mastodon.social/bookmarks'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'MastodonFavoriteExtractor'
		subcategory: 'favorite'
		pattern:     base_pattern + '/favourites'
		example:     'https://mastodon.social/favourites'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'MastodonListExtractor'
		subcategory: 'list'
		pattern:     base_pattern + r'/lists/(\w+)'
		example:     'https://mastodon.social/lists/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'MastodonHashtagExtractor'
		subcategory: 'hashtag'
		pattern:     base_pattern + r'/tags/(\w+)'
		example:     'https://mastodon.social/tags/NAME'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'MastodonFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/(?:@|users/)([^/?#]+)/following'
		example:     'https://mastodon.social/@USER/following'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'MastodonStatusExtractor'
		subcategory: 'status'
		pattern:     base_pattern + '/(?:@[^/?#]+|(?:users/[^/?#]+/)?(?:statuses|notice|objects()))/(?!following)([^/?#]+)'
		example:     'https://mastodon.social/@USER/12345'
		new:         extractor.unported
	},
]
