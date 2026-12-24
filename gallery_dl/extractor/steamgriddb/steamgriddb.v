// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.steamgriddb.com
module steamgriddb

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?steamgriddb\.com'

// site is what the classes have in common.
const site = Class{
	category:      'steamgriddb'
	directory_fmt: ['{category}', '{subcategory}', '{game[id]}']
	filename_fmt:  '{game[id]}_{id}_{num:>02}.{extension}'
	archive_fmt:   '{filename}'
	root:          'https://www.steamgriddb.com'
}

pub const classes = [
	Class{
		...site
		name:        'SteamgriddbAssetExtractor'
		subcategory: 'asset'
		pattern:     base_pattern + r'/(grid|hero|logo|icon)/(\d+)'
		example:     'https://www.steamgriddb.com/grid/1234'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SteamgriddbGridsExtractor'
		subcategory: 'grids'
		pattern:     base_pattern + r'/(game|collection)/(\d+)/grids(?:/(\d+))?'
		example:     'https://www.steamgriddb.com/game/1234/grids'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SteamgriddbHeroesExtractor'
		subcategory: 'heroes'
		pattern:     base_pattern + r'/(game|collection)/(\d+)/heroes(?:/(\d+))?'
		example:     'https://www.steamgriddb.com/game/1234/heroes'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SteamgriddbLogosExtractor'
		subcategory: 'logos'
		pattern:     base_pattern + r'/(game|collection)/(\d+)/logos(?:/(\d+))?'
		example:     'https://www.steamgriddb.com/game/1234/logos'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SteamgriddbIconsExtractor'
		subcategory: 'icons'
		pattern:     base_pattern + r'/(game|collection)/(\d+)/icons(?:/(\d+))?'
		example:     'https://www.steamgriddb.com/game/1234/icons'
		new:         extractor.unported
	},
]
