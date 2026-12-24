// Copyright 2016-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://seiga.nicovideo.jp/
module seiga

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category:       'seiga'
	archive_fmt:    '{image_id}'
	root:           'https://seiga.nicovideo.jp'
	cookies_domain: '.nicovideo.jp'
}

pub const classes = [
	Class{
		...site
		name:          'SeigaUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{user[id]}']
		filename_fmt:  '{category}_{user[id]}_{image_id}.{extension}'
		pattern:       r'(?:https?://)?(?:www\.|(?:sp\.)?seiga\.)?nicovideo\.jp/user/illust/(\d+)(?:\?(?:[^&]+&)*sort=([^&#]+))?'
		example:       'https://seiga.nicovideo.jp/user/illust/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:         'SeigaImageExtractor'
		subcategory:  'image'
		filename_fmt: '{category}_{image_id}.{extension}'
		pattern:      r'(?:https?://)?(?:(?:seiga\.|www\.)?nicovideo\.jp/(?:seiga/im|image/source/)|sp\.seiga\.nicovideo\.jp/seiga/#!/im|lohas\.nicoseiga\.jp/(?:thumb|(?:priv|o)/[^/]+/\d+)/)(\d+)'
		example:      'https://seiga.nicovideo.jp/seiga/im12345'
		new:          extractor.unported
	},
]
