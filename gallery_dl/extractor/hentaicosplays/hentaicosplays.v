// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://hentai-cosplay-xxx.com/
// (also works for hentai-img-xxx.com and porn-image.com)
module hentaicosplays

import gallery_dl.extractor { Class, Instance }

const family = extractor.new_family('hentaicosplays', [
	Instance{
		category: 'hentaicosplay'
		root:     'https://hentai-cosplay-xxx.com'
		pattern:  r'(?:\w\w\.)?hentai-cosplays?(?:-xxx)?\.com'
	},
	Instance{
		category: 'hentaiimg'
		root:     'https://hentai-img-xxx.com'
		pattern:  r'(?:\w\w\.)?hentai-img(?:-xxx)?\.com'
	},
	Instance{
		category: 'pornimage'
		root:     'https://porn-image.com'
		pattern:  r'(?:\w\w\.)?porn-images?(?:-xxx)?\.com'
	},
])

pub const classes = [
	Class{
		name:          'HentaicosplaysGalleryExtractor'
		subcategory:   'gallery'
		basecategory:  'hentaicosplays'
		directory_fmt: ['{site}', '{title}']
		archive_fmt:   '{title}_{filename}'
		family:        family
		pattern:       r'/(?:image|story)/([\w-]+)'
		example:       'https://hentai-cosplay-xxx.com/image/TITLE/'
		new:           extractor.unported
	},
]
