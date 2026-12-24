// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://foriio.com/
module foriio

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.)?fori(?:io\.com|\.io)'

// site is what the classes have in common.
const site = Class{
	category: 'foriio'
	root:     'https://foriio.com'
}

pub const classes = [
	Class{
		...site
		name:          'ForiioWorkExtractor'
		subcategory:   'work'
		directory_fmt: ['{category}', '{author[screen_name]} ({author[id]})',
			'{date:%Y-%m-%d} {title[b:230]} ({work_id})']
		filename_fmt:  '{num:>02} {file_id}.{extension}'
		archive_fmt:   '{work_id}/{file_id}/{num}'
		pattern:       base_pattern + r'/works/(\d+)'
		example:       'https://www.foriio.com/works/12345'
		new:           fn () Site {
			return &ForiioWork{}
		}
	},
	Class{
		...site
		name:        'ForiioUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/(?!works/)([^/?#]+)'
		example:     'https://foriio.com/USER'
		new:         fn () Site {
			return &ForiioUser{}
		}
	},
]

const root_api = 'https://api.foriio.com/api'

struct ForiioWork {
	extractor.Extractor
}

fn (mut x ForiioWork) items() ! {
	api_url := '${root_api}/v1/works/${x.group(0)}'
	work := x.request_json(api_url, notfound: x.cls.subcategory)!.at('work')!

	work.delete('related_works')
	work.delete('single_work_og')
	work.delete('og_image_url_for_instagram')
	work.set('work_id', work.at('id')!)
	work.delete('id')
	work.set('date', dt.parse_iso(work.at('published_at')!))

	if work.has('images') {
		files := work.pop('images').iter()!
		work.set('count', files.len)
		x.yield_directory(work)!
		for i, file in files {
			work.set('num', i + 1)
			url := file.at('urls', 'list')!.as_str('partition')!.all_before('?')

			work.set('width', file.at('width')!)
			work.set('height', file.at('height')!)
			work.set('file_id', file.at('id')!)

			x.yield_store(url, work)!
		}
		return
	}

	previews := x.config('previews', v(false)).truthy()
	if work.has('videos') {
		files := work.pop('videos').iter()!
		work.set('count', files.len)
		x.yield_directory(work)!

		video := x.config('videos', v(true)).truthy()
		for i, file in files {
			work.set('num', i + 1)
			video_id := file.get('video_id')
			work.set('file_id', if video_id.truthy() { video_id } else { file.at('title')! })
			work.update(file)
			if video {
				work.set('extension', 'mp4')
				x.yield_url('ytdl:' + file.at('url')!.to_str()!, work)!
			}
			if previews {
				x.yield_store(file.at('picture_url')!.as_str('rfind')!, work)!
			}
		}
		return
	}

	if work.has('sounds') {
		files := work.pop('sounds').iter()!
		work.set('count', files.len)
		x.yield_directory(work)!

		audio := x.config('audio', v(true)).truthy()
		for i, file in files {
			work.set('num', i + 1)
			work.set('file_id', file.at('title')!)
			work.update(file)
			if audio {
				work.set('extension', 'mp3')
				x.yield_url('ytdl:' + file.at('url')!.to_str()!, work)!
			}
			if previews {
				x.yield_store(file.at('picture_url')!.as_str('rfind')!, work)!
			}
		}
		return
	}

	if work.has('web_articles') {
		files := work.pop('web_articles').iter()!
		work.set('count', files.len)
		x.yield_directory(work)!

		external := x.config('external', v(true)).truthy()
		for i, file in files {
			work.set('num', i + 1)
			work.set('file_id', file.at('title')!)
			work.update(file)
			if external {
				x.yield_queue(file.at('url')!.str(), work)!
			}
			if previews {
				x.yield_store(file.at('image')!.as_str('rfind')!, work)!
			}
		}
		return
	}

	if work.has('copy_writing') {
		file := work.at('copy_writing')!
		work.set('count', 1)
		work.set('num', 1)
		work.set('file_id', file.at('id')!)
		url := file.at('image')!.as_str('rfind')!
		x.yield_directory(work)!
		x.yield_store(url, work)!
	} else {
		// 'id' is 'work_id' by now: upstream ends with a KeyError here, and never shows its message
		x.log.error('${work.at('id')!}: Unsupported type ${work.at('type')!.repr()}')
	}
}

// yield_store sends the original of the file that a URL of an image service is for.
fn (mut x ForiioWork) yield_store(url string, work Value) ! {
	name := url.all_after_last('/')
	text.nameext_from_url(name, work)
	x.yield_url(orig(name), work)!
}

struct ForiioUser {
	extractor.Extractor
}

fn (mut x ForiioUser) items() ! {
	option := x.config('posts')
	posts := if !option.truthy() {
		new_list()
	} else if option.is_str() {
		v(option.s.split(','))
	} else {
		v(option.iter()!)
	}

	url := '${root_api}/v1/users/${x.group(0)}/works'
	mut page := 1
	params := value.dict({
		'page':     v(page)
		'per_page': v('20')
	})
	headers := {
		'Referer': x.root + '/'
		'Origin':  x.root
	}

	base := x.root + '/works/'
	for {
		data := x.request_json(url, params: params, headers: headers)!

		for work in data.at('works')!.iter()! {
			if posts.truthy() && !posts.contains(work.get('type')) {
				x.log.debug('${work.at('id')!}: Skipping work of type ${work.at('type')!.repr()}')
				continue
			}
			work.set('_extractor', 'ForiioWorkExtractor')
			x.yield_queue(base + work.at('id')!.str(), work)!
		}

		last := is_last(data) or {
			x.log.traceback(err)
			break
		}
		if last {
			break
		}

		page++
		params.set('page', page)
	}
}

// is_last tells whether there are no more pages.
fn is_last(data Value) !bool {
	meta := data.at('meta')!
	return meta.at('current_page')!.compare(meta.at('total_pages')!)! >= 0
}

fn orig(name string) string {
	return 'https://foriio.imgix.net/store/' + name
}
