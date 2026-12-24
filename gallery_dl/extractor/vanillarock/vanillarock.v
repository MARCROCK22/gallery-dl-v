// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://vanilla-rock.com/
module vanillarock

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category: 'vanillarock'
	root:     'https://vanilla-rock.com'
}

pub const classes = [
	Class{
		...site
		name:          'VanillarockPostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{path}']
		filename_fmt:  '{num:>02}.{extension}'
		archive_fmt:   '{filename}'
		pattern:       r'(?:https?://)?(?:www\.)?vanilla-rock\.com(/(?!category/|tag/)[^/?#]+)/?$'
		example:       'https://vanilla-rock.com/TITLE'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'VanillarockTagExtractor'
		subcategory: 'tag'
		pattern:     r'(?:https?://)?(?:www\.)?vanilla-rock\.com(/(?:tag|category)/[^?#]+)'
		example:     'https://vanilla-rock.com/tag/TAG'
		new:         extractor.unported
	},
]
