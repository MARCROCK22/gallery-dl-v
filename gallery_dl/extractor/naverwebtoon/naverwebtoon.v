// Copyright 2021 Seonghyeon Cho
// Copyright 2022-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://comic.naver.com/
module naverwebtoon

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?comic\.naver\.com/(webtoon|challenge|bestChallenge)'

// site is what the classes have in common.
const site = Class{
	category: 'naver-webtoon'
	root:     'https://comic.naver.com'
}

pub const classes = [
	Class{
		...site
		name:          'NaverWebtoonEpisodeExtractor'
		subcategory:   'episode'
		directory_fmt: ['{category}', '{comic}']
		filename_fmt:  '{episode:>03}-{num:>02}.{extension}'
		archive_fmt:   '{title_id}_{episode}_{num}'
		pattern:       base_pattern + r'/detail(?:\.nhn)?\?([^#]+)'
		example:       'https://comic.naver.com/webtoon/detail?titleId=12345&no=1'
		new:           extractor.unported
	},
	Class{
		...site
		name:             'NaverWebtoonComicExtractor'
		subcategory:      'comic'
		categorytransfer: true
		pattern:          base_pattern + r'/list(?:\.nhn)?\?([^#]+)'
		example:          'https://comic.naver.com/webtoon/list?titleId=12345'
		new:              extractor.unported
	},
]
