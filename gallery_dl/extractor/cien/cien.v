// Copyright 2024-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://ci-en.net/
module cien

import gallery_dl.dt
import gallery_dl.extractor { Class, Extractor, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Value, new_list, v }

const base_pattern = r'(?:https?://)?ci-en\.(?:net|dlsite\.com)'

// site is what the classes have in common.
const site = Class{
	category:         'cien'
	root:             'https://ci-en.net'
	request_interval: '1.0-2.0'
}

pub const classes = [
	Class{
		...site
		name:          'CienArticleExtractor'
		subcategory:   'article'
		directory_fmt: ['{category}', '{author[name]}', '{post_id} {name}']
		filename_fmt:  '{num:>02} {filename}.{extension}'
		archive_fmt:   '{post_id}_{num}'
		pattern:       base_pattern + r'/creator/(\d+)/article/(\d+)'
		example:       'https://ci-en.net/creator/123/article/12345'
		new:           fn () Site {
			return &CienArticle{}
		}
	},
	Class{
		...site
		name:        'CienCreatorExtractor'
		subcategory: 'creator'
		pattern:     base_pattern + r'/creator/(\d+)(?:/article(?:\?([^#]+))?)?/?$'
		example:     'https://ci-en.net/creator/123'
		new:         fn () Site {
			return &CienCreator{}
		}
	},
	Class{
		...site
		name:        'CienRecentExtractor'
		subcategory: 'recent'
		pattern:     base_pattern + r'/mypage/recent(?:\?([^#]+))?'
		example:     'https://ci-en.net/mypage/recent'
		new:         fn () Site {
			return &CienRecent{}
		}
	},
	Class{
		...site
		name:        'CienFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/mypage/subscription(/following)?'
		example:     'https://ci-en.net/mypage/subscription'
		new:         fn () Site {
			return &CienFollowing{}
		}
	},
]

struct Cien {
	Extractor
}

fn (mut x Cien) setup() ! {
	x.root = text.root_from_url(x.url)
}

fn (mut x Cien) init() ! {
	x.cookies.set('accepted_rating', 'r18g', 'ci-en.dlsite.com')
}

fn (mut x Cien) pagination_articles(url string, params Value) ! {
	data := value.dict({
		'_extractor': v('CienArticleExtractor')
	})
	params.set('page', text.parse_int(params.get('page'), 1))

	for {
		page := x.request(url, params: params)!.text()

		for card in text.extract_iter(page, ' class="c-cardCase-item', '</figure>') {
			article_url := text.extr(card, ' href="', '"')
			x.yield_queue(article_url, data)!
		}

		if !page.contains(' rel="next"') {
			return
		}
		params.set('page', params.get('page').int() + 1)
	}
}

// article_files finds the files of an article in the order of its page.
const article_files = re.re(r'(?s)(?:class="file-player-image(.+?)</figure>|<vue-file-player(.+?)</vue-file-player>|class="downloadBlock(.+?)</div>|<vue-image-gallery(.+?)</vue-image-gallery>)')

struct CienArticle {
	Cien
}

fn (mut x CienArticle) items() ! {
	author_id, post_id := x.group(0), x.group(1)
	url := '${x.root}/creator/${author_id}/article/${post_id}'
	page := x.request(url, notfound: x.cls.subcategory)!.text()

	files := x.extract_files(page)!
	post := x.extract_jsonld(page)!.idx(0)!
	post.set('post_url', url)
	post.set('post_id', text.parse_int(post_id))
	post.set('count', files.len())
	post.set('date', dt.parse_iso(post.at('datePublished')!))

	if post.get('author').is_dict() {
		post.get('author').set('id', text.parse_int(author_id))
		if post.has('publisher') {
			post.delete('publisher')
			post.delete('sameAs')
		}
	}

	x.yield_directory(post)!
	for i, file in files.arr() {
		post.set('num', i + 1)
		post.update(file)
		file_url := file.at('url')!.str()
		if !file.has('extension') {
			text.nameext_from_url(file_url, post)
		}
		x.yield_url(file_url, post)!
	}
}

fn (mut x CienArticle) extract_files(page string) !Value {
	files := new_list()

	mut filetypes := x.config('files')
	if filetypes.is_str() {
		filetypes = v(filetypes.s.split(','))
	}
	// docs/configuration.rst calls this option 'order', which upstream does not look at either
	if x.config('order-files') == v('article') {
		every := filetypes.is_none()
		if !every && filetypes.contains('cover') {
			extract_files_cover(page, files)
		}
		dl_image := every || filetypes.contains('image')
		dl_video := every || filetypes.contains('video')
		dl_gallery := every || filetypes.contains('gallery')
		dl_download := every || filetypes.contains('download')

		for groups in article_files.findall_groups(page) {
			image, video, download, gallery := groups[0], groups[1], groups[2], groups[3]
			if image != '' && dl_image {
				files.push(extract_image(image))
			} else if video != '' && dl_video {
				files.push(extract_video(video))
			} else if download != '' && dl_download {
				files.push(extract_download(download))
			} else if gallery != '' && dl_gallery {
				files.extend(x.extract_gallery(gallery)!)
			}
		}
	} else if filetypes.is_none() {
		extract_files_image(page, files)
		extract_files_video(page, files)
		extract_files_download(page, files)
		x.extract_files_gallery(page, files)!
	} else {
		for ft in filetypes.iter()! {
			name := ft.as_str('rstrip')!.trim_right('s')
			match name {
				'cover' { extract_files_cover(page, files) }
				'image' { extract_files_image(page, files) }
				'video' { extract_files_video(page, files) }
				'download' { extract_files_download(page, files) }
				'gallery', 'gallerie' { x.extract_files_gallery(page, files)! }
				else { return value.new_error('KeyError', value.str_repr(name)) }
			}
		}
	}

	return files
}

fn extract_files_cover(page string, files Value) {
	url := text.extr(page, 'property="og:image"\n          content="', '"')
	if url != '' {
		files.push(value.dict({
			'url':  v(url)
			'type': v('cover')
		}))
	}
}

fn extract_files_image(page string, files Value) {
	for image in text.extract_iter(page, 'class="file-player-image"', '</figure>') {
		files.push(extract_image(image))
	}
}

fn extract_files_video(page string, files Value) {
	for video in text.extract_iter(page, '<vue-file-player', '</vue-file-player>') {
		files.push(extract_video(video))
	}
}

fn extract_files_download(page string, files Value) {
	for download in text.extract_iter(page, 'class="downloadBlock', '</div>') {
		files.push(extract_download(download))
	}
}

// extract_files_gallery ends with a TypeError in gallery-dl, which calls `files.extend(gallery, self)`.
fn (mut x CienArticle) extract_files_gallery(page string, files Value) ! {
	for gallery in text.extract_iter(page, '<vue-image-gallery', '</vue-image-gallery>') {
		files.extend(x.extract_gallery(gallery)!)
	}
}

fn extract_image(html string) Value {
	size := text.extr(html, ' data-size="', '"')
	w, _, h := text.partition(size, 'x')
	return value.dict({
		'url':    v(text.extr(html, ' data-raw="', '"'))
		'width':  v(text.parse_int(w))
		'height': v(text.parse_int(h))
		'type':   v('image')
	})
}

fn extract_video(html string) Value {
	path := text.extr(html, ' base-path="', '"')
	name := text.extr(html, ' file-name="', '"')
	auth := text.extr(html, ' auth-key="', '"')

	return text.nameext_from_name(name, value.dict({
		'url':  v('${path}video-web.mp4?${auth}')
		'type': v('video')
	}))
}

fn extract_download(html string) Value {
	name, _, _ := text.rpartition(text.extr(html, '<p>', '<'), ' ')

	return text.nameext_from_url(name, value.dict({
		'url':  v(text.extr(html, ' href="', '"'))
		'type': v('download')
	}))
}

fn (mut x CienArticle) extract_gallery(html string) !Value {
	mut url := x.root + '/api/creator/gallery/images'
	params := v({
		'hash':       text.extr(html, ' hash="', '"')
		'gallery_id': text.extr(html, ' gallery-id="', '"')
		'time':       text.extr(html, ' time="', '"')
	})
	data := x.request_json(url, params: params)!

	files := new_list()
	url = x.root + '/api/creator/gallery/imagePath'
	for i, file_id in data.at('imgList')!.iter()! {
		params.set('page', i)
		params.set('file_id', file_id)
		file := params.copy()
		file.set('url', x.request_json(url, params: params)!.at('path')!)
		files.push(file)
	}
	return files
}

struct CienCreator {
	Cien
}

fn (mut x CienCreator) items() ! {
	url := '${x.root}/creator/${x.group(0)}/article'
	params := text.parse_query(x.group(1))
	params.set('mode', 'list')
	x.pagination_articles(url, params)!
}

struct CienRecent {
	Cien
}

fn (mut x CienRecent) items() ! {
	url := x.root + '/mypage/recent'
	params := text.parse_query(x.group(0))
	x.pagination_articles(url, params)!
}

struct CienFollowing {
	Cien
}

fn (mut x CienFollowing) items() ! {
	url := x.root + '/mypage/subscription' + x.group(0)
	page := x.request(url)!.text()
	data := value.dict({
		'_extractor': v('CienCreatorExtractor')
	})

	for subscription in text.extract_iter(page, 'class="c-grid-subscriptionInfo', '</figure>') {
		x.yield_queue(text.extr(subscription, ' href="', '"'), data)!
	}
}
