// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://artfight.net/
module artfight

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?artfight\.net'

// site is what the classes have in common.
const site = Class{
	category:         'artfight'
	filename_fmt:     '{id}_{num}_{title}.{extension}'
	root:             'https://artfight.net'
	cookies_domain:   '.artfight.net'
	tls12:            false
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:           'ArtfightUserExtractor'
		subcategory:    'user'
		directory_fmt:  ['{category}', '{artist}', '{type!c}s']
		archive_fmt:    '{id}_{num}'
		cookies_domain: ''
		no_cookies:     true
		dispatch:       true
		pattern:        base_pattern + '/~([^/?#]+)\$'
		example:        'https://artfight.net/~USER'
		new:            extractor.unported
	},
	Class{
		...site
		name:          'ArtfightCharactersExtractor'
		subcategory:   'characters'
		directory_fmt: ['{category}', '{username}', 'Characters']
		archive_fmt:   'c{id}_{num}'
		pattern:       base_pattern + '/~([^/?#]+)/characters'
		example:       'https://artfight.net/~USER/characters'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'ArtfightAttacksExtractor'
		subcategory:   'attacks'
		directory_fmt: ['{category}', '{username}', 'Attacks']
		archive_fmt:   'a{id}_{num}'
		pattern:       base_pattern + '/~([^/?#]+)/attacks'
		example:       'https://artfight.net/~USER/attacks'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'ArtfightDefensesExtractor'
		subcategory:   'defenses'
		directory_fmt: ['{category}', '{username}Defenses']
		archive_fmt:   'd{id}_{num}'
		pattern:       base_pattern + '/~([^/?#]+)/defenses'
		example:       'https://artfight.net/~USER/defenses'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'ArtfightPostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{artist}', '{type!c}s']
		archive_fmt:   '{id}_{num}'
		pattern:       base_pattern + r'(/(?:character|attack)/\d+(?:\.[^/?#]+)?)'
		example:       'https://artfight.net/attack/12345.SLUG'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'ArtfightAssetsExtractor'
		subcategory:   'assets'
		directory_fmt: ['{category}', 'Art Assets']
		filename_fmt:  '{num:>03}_{filename}.{extension}'
		archive_fmt:   'art_assets/{filename}'
		pattern:       base_pattern + '/info/art-assets'
		example:       'https://artfight.net/info/art-assets'
		new:           extractor.unported
	},
]
