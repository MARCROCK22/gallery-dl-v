// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Misskey instances
module misskey

import gallery_dl.extractor { Class, Instance }

const family = extractor.new_family('misskey', [
	Instance{
		category: 'misskey.io'
		root:     'https://misskey.io'
		pattern:  r'misskey\.io'
	},
	Instance{
		category: 'misskey.design'
		root:     'https://misskey.design'
		pattern:  r'misskey\.design'
	},
	Instance{
		category: 'misskey.art'
		root:     'https://misskey.art'
		pattern:  r'misskey\.art'
	},
	Instance{
		category: 'lesbian.energy'
		root:     'https://lesbian.energy'
		pattern:  r'lesbian\.energy'
	},
	Instance{
		category: 'sushi.ski'
		root:     'https://sushi.ski'
		pattern:  r'sushi\.ski'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory:  'misskey'
	directory_fmt: ['misskey', '{instance}', '{user[username]}']
	filename_fmt:  '{category}_{id}_{file[id]}.{extension}'
	archive_fmt:   '{id}_{file[id]}'
	family:        family
}

pub const classes = [
	Class{
		...site
		name:        'MisskeyUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     '/@([^/?#]+)/?\$'
		example:     'https://misskey.io/@USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'MisskeyNotesExtractor'
		subcategory: 'notes'
		pattern:     '/@([^/?#]+)/notes'
		example:     'https://misskey.io/@USER/notes'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'MisskeyInfoExtractor'
		subcategory: 'info'
		pattern:     '/@([^/?#]+)/info'
		example:     'https://misskey.io/@USER/info'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'MisskeyAvatarExtractor'
		subcategory: 'avatar'
		pattern:     '/@([^/?#]+)/avatar'
		example:     'https://misskey.io/@USER/avatar'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'MisskeyBackgroundExtractor'
		subcategory: 'background'
		pattern:     '/@([^/?#]+)/ba(?:nner|ckground)'
		example:     'https://misskey.io/@USER/banner'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'MisskeyFollowingExtractor'
		subcategory: 'following'
		pattern:     '/@([^/?#]+)/following'
		example:     'https://misskey.io/@USER/following'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'MisskeyNoteExtractor'
		subcategory: 'note'
		pattern:     r'/notes/(\w+)'
		example:     'https://misskey.io/notes/98765'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'MisskeyFavoriteExtractor'
		subcategory: 'favorite'
		pattern:     '/(?:my|api/i)/favorites'
		example:     'https://misskey.io/my/favorites'
		new:         extractor.unported
	},
]
