// Copyright 2021-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://kemono.cr/
module kemono

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.|beta\.)?(kemono|coomer)\.(cr|s[tu]|party)'

// site is what the classes have in common.
const site = Class{
	category:       'kemono'
	directory_fmt:  ['{category}', '{service}', '{user}']
	filename_fmt:   '{id}_{title[:180]}_{num:>02}_{filename[:180]}.{extension}'
	archive_fmt:    '{service}_{user}_{id}_{num}'
	root:           'https://kemono.cr'
	cookies_domain: '.kemono.cr'
}

pub const classes = [
	Class{
		...site
		name:        'KemonoUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/([^/?#]+)/user/([^/?#]+)/?(?:\?([^#]+))?(?:$|\?|#)'
		example:     'https://kemono.cr/SERVICE/user/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'KemonoPostsExtractor'
		subcategory: 'posts'
		pattern:     base_pattern + r'/posts()()(?:/?\?([^#]+))?'
		example:     'https://kemono.cr/posts'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'KemonoPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/([^/?#]+)/user/([^/?#]+)/post/([^/?#]+)(/revisions?(?:/(\d*))?)?'
		example:     'https://kemono.cr/SERVICE/user/12345/post/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'KemonoDiscordExtractor'
		subcategory:   'discord'
		directory_fmt: ['{category}', 'discord', '{server_id} {server}', '{channel_id} {channel}']
		filename_fmt:  '{id}_{num:>02}_{filename}.{extension}'
		archive_fmt:   'discord_{server_id}_{id}_{num}'
		pattern:       base_pattern + r'/discord/server/(\d+)[/#](?:channel/)?(\d+)'
		example:       'https://kemono.cr/discord/server/12345/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'KemonoDiscordServerExtractor'
		subcategory: 'discord-server'
		pattern:     base_pattern + r'/discord/server/(\d+)'
		example:     'https://kemono.cr/discord/server/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'KemonoFavoriteExtractor'
		subcategory: 'favorite'
		pattern:     base_pattern + r'/(?:account/)?favorites()()(?:/?\?([^#]+))?'
		example:     'https://kemono.cr/account/favorites/artists'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'KemonoArtistsExtractor'
		subcategory: 'artists'
		pattern:     base_pattern + r'/artists(?:\?([^#]+))?'
		example:     'https://kemono.cr/artists'
		new:         extractor.unported
	},
]
