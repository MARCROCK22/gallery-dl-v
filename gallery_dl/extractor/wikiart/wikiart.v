// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.wikiart.org/
module wikiart

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?wikiart\.org/([a-z]+)'

// site is what the classes have in common.
const site = Class{
	category:     'wikiart'
	filename_fmt: '{id}_{title}.{extension}'
	archive_fmt:  '{id}'
	root:         'https://www.wikiart.org'
}

pub const classes = [
	Class{
		...site
		name:          'WikiartArtistExtractor'
		subcategory:   'artist'
		directory_fmt: ['{category}', '{artist[artistName]}']
		pattern:       base_pattern + r'/(?!\w+-by-)([\w-]+)/?$'
		example:       'https://www.wikiart.org/en/ARTIST'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'WikiartImageExtractor'
		subcategory:   'image'
		directory_fmt: ['{category}', '{artist[artistName]}']
		pattern:       base_pattern + r'/(?!(?:paintings|artists)-by-)([\w-]+)/([\w-]+)'
		example:       'https://www.wikiart.org/en/ARTIST/TITLE'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'WikiartArtworksExtractor'
		subcategory:   'artworks'
		directory_fmt: ['{category}', 'Artworks by {group!c}', '{type}']
		pattern:       base_pattern + r'/paintings-by-([\w-]+)/([\w-]+)'
		example:       'https://www.wikiart.org/en/paintings-by-GROUP/TYPE'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'WikiartArtistsExtractor'
		subcategory: 'artists'
		pattern:     base_pattern + r'/artists-by-([\w-]+)/([\w-]+)'
		example:     'https://www.wikiart.org/en/artists-by-GROUP/TYPE'
		new:         extractor.unported
	},
]
