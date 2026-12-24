// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://cyberfile.me/
module cyberfile

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?cyberfile\.me'

// site is what the classes have in common.
const site = Class{
	category: 'cyberfile'
	root:     'https://cyberfile.me'
}

pub const classes = [
	Class{
		...site
		name:        'CyberfileFolderExtractor'
		subcategory: 'folder'
		pattern:     base_pattern + '/folder/([0-9a-f]+)'
		example:     'https://cyberfile.me/folder/0123456789abcdef/NAME'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'CyberfileSharedExtractor'
		subcategory: 'shared'
		pattern:     base_pattern + '/shared/([a-zA-Z0-9]+)'
		example:     'https://cyberfile.me/shared/AbCdEfGhIjK'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'CyberfileFileExtractor'
		subcategory:   'file'
		directory_fmt: ['{category}', '{uploader}', '{folder}']
		pattern:       base_pattern + '/([a-zA-Z0-9]+)'
		example:       'https://cyberfile.me/AbCdE'
		new:           extractor.unported
	},
]
