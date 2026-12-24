// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://discord.com/
module discord

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?discord\.com'

// site is what the classes have in common.
const site = Class{
	category:      'discord'
	directory_fmt: ['{category}', '{server_id}_{server}', '{channel_id}_{channel}']
	filename_fmt:  '{message_id}_{num:>02}_{filename[:220]}.{extension}'
	archive_fmt:   '{message_id}_{num}'
	root:          'https://discord.com'
}

pub const classes = [
	Class{
		...site
		name:        'DiscordChannelExtractor'
		subcategory: 'channel'
		pattern:     base_pattern + r'/channels/(\d+)/(?:\d+/threads/)?(\d+)/?$'
		example:     'https://discord.com/channels/1234567890/9876543210'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'DiscordMessageExtractor'
		subcategory: 'message'
		pattern:     base_pattern + r'/channels/(\d+)/(\d+)/(\d+)/?$'
		example:     'https://discord.com/channels/1234567890/9876543210/2468013579'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'DiscordServerAssetsExtractor'
		subcategory:   'server-assets'
		directory_fmt: ['{category}', '{server_id}_{server}', 'Assets', '{label}']
		filename_fmt:  '{name} ({id}).{extension}'
		archive_fmt:   'asset_{server_id}_{id}'
		pattern:       base_pattern + r'/channels/(\d+)/(?:assets?|files)(?:/([\w-]+))?/?$'
		example:       'https://discord.com/channels/1234567890/assets'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'DiscordServerSearchExtractor'
		subcategory: 'server-search'
		pattern:     base_pattern + r'/channels/(\d+)/search/?\?([^#]+)'
		example:     'https://discord.com/channels/1234567890/search?QUERY'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'DiscordServerExtractor'
		subcategory: 'server'
		pattern:     base_pattern + r'/channels/(\d+)/?$'
		example:     'https://discord.com/channels/1234567890'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'DiscordDirectMessagesExtractor'
		subcategory:   'direct-messages'
		directory_fmt: ['{category}', 'Direct Messages', '{channel_id}_{recipients:J,}']
		pattern:       base_pattern + r'/channels/@me/(\d+)/?$'
		example:       'https://discord.com/channels/@me/1234567890'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'DiscordDirectMessageExtractor'
		subcategory:   'direct-message'
		directory_fmt: ['{category}', 'Direct Messages', '{channel_id}_{recipients:J,}']
		pattern:       base_pattern + r'/channels/@me/(\d+)/(\d+)/?$'
		example:       'https://discord.com/channels/@me/1234567890/9876543210'
		new:           extractor.unported
	},
]
