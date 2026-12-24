// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.newgrounds.com/
module newgrounds

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?newgrounds\.com'

// site is what the classes have in common.
const site = Class{
	category:         'newgrounds'
	directory_fmt:    ['{category}', '{artist[:10]:J, }']
	filename_fmt:     '{category}_{_index}_{title}.{extension}'
	archive_fmt:      '{_type}{_index}'
	root:             'https://www.newgrounds.com'
	cookies_domain:   '.newgrounds.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'NewgroundsImageExtractor'
		subcategory: 'image'
		pattern:     r'(?:https?://)?(?:(?:www\.)?newgrounds\.com/art/view/([^/?#]+)/[^/?#]+|art\.ngfiles\.com/images/\d+/\d+_([^_]+)_([^.]+))'
		example:     'https://www.newgrounds.com/art/view/USER/TITLE'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'NewgroundsMediaExtractor'
		subcategory: 'media'
		pattern:     base_pattern + r'(/(?:portal/view|audio/listen)/\d+)'
		example:     'https://www.newgrounds.com/portal/view/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'NewgroundsArtExtractor'
		subcategory: 'art'
		pattern:     r'(?:https?://)?([\w-]+)\.newgrounds\.com/art(?:(?:/page/|/?\?page=)(\d+))?/?$'
		example:     'https://USER.newgrounds.com/art'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'NewgroundsAudioExtractor'
		subcategory: 'audio'
		pattern:     r'(?:https?://)?([\w-]+)\.newgrounds\.com/audio(?:(?:/page/|/?\?page=)(\d+))?/?$'
		example:     'https://USER.newgrounds.com/audio'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'NewgroundsMoviesExtractor'
		subcategory: 'movies'
		pattern:     r'(?:https?://)?([\w-]+)\.newgrounds\.com/movies(?:(?:/page/|/?\?page=)(\d+))?/?$'
		example:     'https://USER.newgrounds.com/movies'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'NewgroundsGamesExtractor'
		subcategory: 'games'
		pattern:     r'(?:https?://)?([\w-]+)\.newgrounds\.com/games(?:(?:/page/|/?\?page=)(\d+))?/?$'
		example:     'https://USER.newgrounds.com/games'
		new:         extractor.unported
	},
	Class{
		...site
		name:           'NewgroundsUserExtractor'
		subcategory:    'user'
		cookies_domain: ''
		no_cookies:     true
		dispatch:       true
		pattern:        r'(?:https?://)?([\w-]+)\.newgrounds\.com/?$'
		example:        'https://USER.newgrounds.com'
		new:            extractor.unported
	},
	Class{
		...site
		name:          'NewgroundsFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', '{user}', 'Favorites']
		pattern:       r'(?:https?://)?([\w-]+)\.newgrounds\.com/favorites(?!/following)(?:/(art|audio|movies)(?:(?:/page/|/?\?page=)(\d+))?)?'
		example:       'https://USER.newgrounds.com/favorites'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'NewgroundsFollowingExtractor'
		subcategory:   'following'
		directory_fmt: ['{category}', '{user}', 'Favorites']
		pattern:       r'(?:https?://)?([\w-]+)\.newgrounds\.com/favorites/(following)(?:(?:/page/|/?\?page=)(\d+))?'
		example:       'https://USER.newgrounds.com/favorites/following'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'NewgroundsSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'search', '{search_tags}']
		pattern:       base_pattern + r'/search/conduct/([^/?#]+)/?\?([^#]+)'
		example:       'https://www.newgrounds.com/search/conduct/art?terms=QUERY'
		new:           extractor.unported
	},
]
