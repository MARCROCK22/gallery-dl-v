// Copyright 2016-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Collection of extractors for various imagehosts
module imagehosts

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	basecategory: 'imagehost'
	parent:       true
	archive_fmt:  '{token}'
}

pub const classes = [
	Class{
		...site
		name:        'ImxtoImageExtractor'
		category:    'imxto'
		subcategory: 'image'
		pattern:     r'(?:https?://)?(?:www\.)?((?:imx\.to|img\.yt)/(?:i/|img-)(\w+)(\.html)?)'
		example:     'https://imx.to/i/ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImxtoGalleryExtractor'
		category:    'imxto'
		subcategory: 'gallery'
		pattern:     r'(?:https?://)?(?:www\.)?(imx\.to/g/([^/?#]+))'
		example:     'https://imx.to/g/ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'AcidimgImageExtractor'
		category:    'acidimg'
		subcategory: 'image'
		pattern:     r'(?:https?://)?((?:www\.)?acidimg\.cc/img-([a-z0-9]+)\.html)'
		example:     'https://acidimg.cc/img-abc123.html'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImagevenueImageExtractor'
		category:    'imagevenue'
		subcategory: 'image'
		pattern:     r'(?:https?://)?((?:www|img\d+)\.imagevenue\.com/([A-Z0-9]{8,10}|view/.*|img\.php\?.*))'
		example:     'https://www.imagevenue.com/ME123456789'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImagetwistImageExtractor'
		category:    'imagetwist'
		subcategory: 'image'
		pattern:     r'(?:https?://)?((?:www\.|phun\.)?image(?:twist|haha)\.com/([a-z0-9]{12}))'
		example:     'https://imagetwist.com/123456abcdef/NAME.EXT'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImagetwistGalleryExtractor'
		category:    'imagetwist'
		subcategory: 'gallery'
		pattern:     r'(?:https?://)?((?:www\.|phun\.)?image(?:twist|haha)\.com/(p/[^/?#]+/(\d+)|\?[^#]*\bfld_id=\d+[^#]*&page=\d+))'
		example:     'https://imagetwist.com/p/USER/12345/TITLE'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImgadultImageExtractor'
		category:    'imgadult'
		subcategory: 'image'
		pattern:     r'(?:https?://)?((?:www\.)?imgadult\.com/img-([0-9a-f]+)\.html)'
		example:     'https://imgadult.com/img-0123456789abc.html'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImgspiceImageExtractor'
		category:    'imgspice'
		subcategory: 'image'
		pattern:     r'(?:https?://)?((?:www\.)?imgspice\.com/([^/?#]+))'
		example:     'https://imgspice.com/ID/NAME.EXT.html'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PixhostImageExtractor'
		category:    'pixhost'
		subcategory: 'image'
		root:        'https://pixhost.to'
		pattern:     r'(?:https?://)?(?:www\.)?pixhost\.(?:to|org)(/show/\d+/(\d+)_[^/?#]+)'
		example:     'https://pixhost.to/show/123/12345_NAME.EXT'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PixhostGalleryExtractor'
		category:    'pixhost'
		subcategory: 'gallery'
		root:        'https://pixhost.to'
		pattern:     r'(?:https?://)?(?:www\.)?pixhost\.(?:to|org)(/gallery/([^/?#]+))'
		example:     'https://pixhost.to/gallery/ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PostimgImageExtractor'
		category:    'postimg'
		subcategory: 'image'
		root:        'https://postimg.cc'
		pattern:     r'(?:https?://)?(?:www\.)?(?:postim(?:ages|g)|pixxxels)\.(?:cc|org)(/(?!gallery/)(?:image/)?([^/?#]+)/?)'
		example:     'https://postimg.cc/ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PostimgGalleryExtractor'
		category:    'postimg'
		subcategory: 'gallery'
		root:        'https://postimg.cc'
		pattern:     r'(?:https?://)?(?:www\.)?(?:postim(?:ages|g)|pixxxels)\.(?:cc|org)(/gallery/([^/?#]+))'
		example:     'https://postimg.cc/gallery/ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TurboimagehostImageExtractor'
		category:    'turboimagehost'
		subcategory: 'image'
		pattern:     r'(?:https?://)?((?:www\.)?turboimagehost\.com/p/(\d+)/[^/?#]+\.html)'
		example:     'https://www.turboimagehost.com/p/12345/NAME.EXT.html'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TurboimagehostGalleryExtractor'
		category:    'turboimagehost'
		subcategory: 'gallery'
		pattern:     r'(?:https?://)?((?:www\.)?turboimagehost\.com/album/(\d+)/([^/?#]*))'
		example:     'https://www.turboimagehost.com/album/12345/GALLERY_NAME'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ViprImageExtractor'
		category:    'vipr'
		subcategory: 'image'
		pattern:     r'(?:https?://)?(vipr\.im/(\w+))'
		example:     'https://vipr.im/abc123.html'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImgclickImageExtractor'
		category:    'imgclick'
		subcategory: 'image'
		pattern:     r'(?:https?://)?((?:www\.)?imgclick\.net/([^/?#]+))'
		example:     'http://imgclick.net/abc123/NAME.EXT.html'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FappicImageExtractor'
		category:    'fappic'
		subcategory: 'image'
		pattern:     r'(?:https?://)?(?:www\.|img\d+\.)?fappic\.com/(?:i/\d+/())?(\w{10,})(?:/|\.)\w+'
		example:     'https://fappic.com/abcde12345/NAME.EXT'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PicstateImageExtractor'
		category:    'picstate'
		subcategory: 'image'
		pattern:     r'(?:https?://)?((?:www\.)?picstate\.com/view/full/([^/?#]+))'
		example:     'https://picstate.com/view/full/123'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImgdriveImageExtractor'
		category:    'imgdrive'
		subcategory: 'image'
		pattern:     r'(?:https?://)?(?:www\.)?(img(drive|taxi|wallet)\.(?:com|net)/img-(\w+)\.html)'
		example:     'https://imgdrive.net/img-0123456789abc.html'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SilverpicImageExtractor'
		category:    'silverpic'
		subcategory: 'image'
		root:        'https://silverpic.net'
		pattern:     r'(?:https?://)?(?:www\.)?silverpic\.(?:net|com)(/([a-z0-9]{10,})/[\S]+\.html)'
		example:     'https://silverpic.net/a1b2c3d4f5g6/NAME.EXT.html'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImgpvImageExtractor'
		category:    'imgpv'
		subcategory: 'image'
		root:        'https://imgpv.com'
		pattern:     r'(?:https?://)?(?:www\.)?imgpv\.com(/([a-z0-9]{10,})/[\S]+\.html)'
		example:     'https://www.imgpv.com/a1b2c3d4f5g6/NAME.EXT.html'
		new:         extractor.unported
	},
]
