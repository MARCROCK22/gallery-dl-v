// Copyright 2021 Seonghyeon Cho
// Copyright 2022-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://comic.naver.com/
module naverwebtoon

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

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
		new:           fn () Site {
			return &NaverWebtoonEpisode{}
		}
	},
	Class{
		...site
		name:             'NaverWebtoonComicExtractor'
		subcategory:      'comic'
		categorytransfer: true
		pattern:          base_pattern + r'/list(?:\.nhn)?\?([^#]+)'
		example:          'https://comic.naver.com/webtoon/list?titleId=12345'
		new:              fn () Site {
			return &NaverWebtoonComic{}
		}
	},
]

struct NaverWebtoonEpisode {
	extractor.GalleryExtractor
mut:
	title_id Value
	episode  Value
}

fn (mut x NaverWebtoonEpisode) setup() ! {
	path := x.group(0)
	x.page_url = '${x.root}/${path}/detail?${x.group(1)}'

	query := text.parse_query(x.group(1))
	x.title_id = query.get('titleId')
	x.episode = query.get('no')
}

fn (mut x NaverWebtoonEpisode) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x NaverWebtoonEpisode) metadata(page string) !Value {
	mut extr := text.extract_from(page)
	data := value.new_dict()
	data.set('title_id', x.title_id)
	data.set('episode', x.episode)
	data.set('comic', extr.get('titleName: "', '"'))
	data.set('tags', names(extr.get('tagList: [', '],'), '"tagName":"'))
	data.set('title', extr.get('"subtitle":"', '"'))
	data.set('author', names(extr.get('"writers":[', ']'), '"name":"'))
	data.set('artist', names(extr.get('"painters":[', ']'), '"name":"'))
	return data
}

// names are the texts after every `begin`.
fn names(list string, begin string) []string {
	return text.extract_iter(list, begin, '"').map(text.strip(it))
}

fn (mut x NaverWebtoonEpisode) images(page string, emit Emit) ! {
	view_area := text.extr(page, 'id="comic_view_area"', '</div>')
	for url in text.extract_iter(view_area, '<img src="', '"') {
		if !url.contains('/static/') {
			emit(extractor.image(url))!
		}
	}
}

struct NaverWebtoonComic {
	extractor.Extractor
mut:
	title_id Value
	page_no  i64
	sort     Value
}

fn (mut x NaverWebtoonComic) setup() ! {
	query := text.parse_query(x.group(1))
	x.title_id = query.get('titleId')
	x.page_no = text.parse_int(query.get('page'), 1)
	x.sort = query.get_or('sort', 'ASC')
}

fn (mut x NaverWebtoonComic) items() ! {
	url := x.root + '/api/article/list'
	headers := {
		'Accept': 'application/json, text/plain, */*'
	}
	params := value.dict({
		'titleId': x.title_id
		'page':    v(x.page_no)
		'sort':    x.sort
	})

	for {
		data := x.request_json(url, headers: headers, params: params)!

		path :=
			text.lower(data.at('webtoonLevelCode')!.as_str('lower')!).replace_once('_c', 'C')
		base := '${x.root}/${path}/detail?titleId=${data.at('titleId')!}&no='

		for article in data.at('articleList')!.iter()! {
			article.set('_extractor', 'NaverWebtoonEpisodeExtractor')
			x.yield_queue('${base}${article.at('no')!}', article)!
		}

		params.set('page', data.at('pageInfo', 'nextPage')!)
		if !params.get('page').truthy() {
			return
		}
	}
}
