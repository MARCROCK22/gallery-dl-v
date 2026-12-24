// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.xasiat.com
module xasiat

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?xasiat\.com((?:/(fr|ja))?'

// site is what the classes have in common.
const site = Class{
	category:      'xasiat'
	directory_fmt: ['{category}', '{title}']
	archive_fmt:   '{album_url}_{num}'
	root:          'https://www.xasiat.com'
}

pub const classes = [
	Class{
		...site
		name:        'XasiatAlbumExtractor'
		subcategory: 'album'
		pattern:     base_pattern + r'/albums/(\d+)/[^/?#]+)'
		example:     'https://www.xasiat.com/albums/12345/TITLE/'
		new:         fn () Site {
			return &XasiatAlbum{}
		}
	},
	Class{
		...site
		name:          'XasiatVideoExtractor'
		subcategory:   'video'
		directory_fmt: ['{category}']
		filename_fmt:  '{video_id} {title}.{extension}'
		archive_fmt:   '{video_url}'
		pattern:       base_pattern + r'/videos/(\d+)/[^/?#]+)'
		example:       'https://www.xasiat.com/videos/12345/TITLE/'
		new:           fn () Site {
			return &XasiatVideo{}
		}
	},
	Class{
		...site
		name:          'XasiatTagExtractor'
		archive_fmt:   ''
		directory_fmt: ['{category}']
		subcategory:   'tag'
		pattern:       base_pattern + '/(albums/)?tags/[^/?#]+)'
		example:       'https://www.xasiat.com/albums/tags/TAG/'
		new:           fn () Site {
			return &Xasiat{}
		}
	},
	Class{
		...site
		name:          'XasiatCategoryExtractor'
		archive_fmt:   ''
		directory_fmt: ['{category}']
		subcategory:   'category'
		pattern:       base_pattern + '/(albums/)?categories/[^/?#]+)'
		example:       'https://www.xasiat.com/albums/categories/CATEGORY/'
		new:           fn () Site {
			return &Xasiat{}
		}
	},
	Class{
		...site
		name:          'XasiatModelExtractor'
		archive_fmt:   ''
		directory_fmt: ['{category}']
		subcategory:   'model'
		pattern:       base_pattern + '/(albums/)?models/[^/?#]+)'
		example:       'https://www.xasiat.com/albums/models/MODEL/'
		new:           fn () Site {
			return &Xasiat{}
		}
	},
	Class{
		...site
		name:          'XasiatSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}']
		archive_fmt:   ''
		pattern:       base_pattern + '/(search/))([^/?#]+)'
		example:       'https://www.xasiat.com/search/QUERY/'
		new:           fn () Site {
			return &XasiatSearch{}
		}
	},
]

// Xasiat is for the albums or videos of a tag, a category, or a model.
struct Xasiat {
	extractor.Extractor
}

fn (mut x Xasiat) items() ! {
	x.queue_posts(fn [mut x] (emit Emit) ! {
		x.pagination(x.group(0), x.group(1), x.group(2), emit)!
	})!
}

fn (mut x Xasiat) queue_posts(posts fn (Emit) !) ! {
	data := value.dict({
		'_extractor': v(if x.group(2) != '' {
			'XasiatAlbumExtractor'
		} else {
			'XasiatVideoExtractor'
		})
	})
	posts(fn [mut x, data] (url Value) ! {
		x.yield_queue(url.str(), data)!
	})!
}

fn end_marker(lang string) string {
	next := match lang {
		'' { 'Next' }
		'ja' { '次へ' }
		else { 'En avant' }
	}
	return '><span>${next}</span><'
}

fn (mut x Xasiat) pagination(path string, lang string, type_ string, emit Emit) ! {
	url := '${x.root}${path}/'
	kind := if type_ == '' { 'video' } else { 'album' }
	mut pnum := 1
	params := value.dict({
		'mode':     v('async')
		'function': v('get_block')
		'block_id': v('list_${kind}s_common_${kind}s_list')
		'sort_by':  v('post_date')
		'from':     v(pnum)
	})
	headers := {
		'X-Requested-With': 'XMLHttpRequest'
	}

	marker := end_marker(lang)
	find_posts := re.re(r'(?s)class="item  ">\s*<a href="([^"]+)')
	for {
		params.set('_', i64(dt.time() * 1000))

		page := x.request(url, params: params, headers: headers)!.text()
		for post in find_posts.findall(page) {
			emit(v(post))!
		}

		if page.contains(marker) {
			break
		}
		pnum++
		params.set('from', pnum)
	}
}

struct XasiatAlbum {
	extractor.Extractor
}

fn (mut x XasiatAlbum) items() ! {
	path, lang, album_id := x.group(0), x.group(1), x.group(2)
	response := x.request('${x.root}${path}/')!
	mut extr := text.extract_from(response.text())

	title := extr.get('<h1>', '<')
	info := extr.get('class="info-content"', '</div>')
	images := extr.get('class="images"', '</div>')

	urls := text.extract_iter(images, 'href="', '"')
	categories := re.re(r'categories/[^"]+\">\s*(.+)\s*</a').findall(info)
	data := value.dict({
		'title':          v(text.unescape(title))
		'model':          v(re.re(r'top_models1"></i>\s*(.+)\s*</span').findall(info))
		'tags':           v(re.re(r'tags/[^"]+\">\s*(.+)\s*</a').findall(info))
		'album_category': v(categories[0] or { '' })
		'album_url':      v(response.url)
		'album_id':       v(text.parse_int(album_id))
		'count':          v(urls.len)
		'lang':           v(if lang == '' { 'en' } else { lang })
	})

	x.yield_directory(data)!
	for i, url in urls {
		data.set('num', i + 1)
		text.nameext_from_name(name_of(url)!, data)
		x.yield_url(url, data)!
	}
}

// name_of is the last but one part of a URL that ends with a slash.
fn name_of(url string) !string {
	return text.rsplit(url, '/', 2)[1] or {
		return value.new_error('IndexError', 'list index out of range')
	}
}

struct XasiatVideo {
	extractor.Extractor
}

fn (mut x XasiatVideo) items() ! {
	path, lang, video_id := x.group(0), x.group(1), x.group(2)
	response := x.request('${x.root}${path}/')!
	mut extr := text.extract_from(response.text())

	data := new_dict()
	data.set('title', text.unescape(extr.get('property="og:title" content="', '"')))
	data.set('thumbnail', text.unescape(extr.get('property="og:image" content="', '"')))
	data.set('date', dt.parse_iso(extr.get('property="video:release_date" content="', '"')))
	data.set('duration', text.parse_int(extr.get('property="video:duration" content="', '"')))
	data.set('views', text.parse_int(extr.get('"userInteractionCount": "', '"')))
	data.set('likes', text.parse_int(extr.get('"userInteractionCount": "', '"')))
	data.set('width', text.parse_int(extr.get('property="og:video:width" content="', '"')))
	data.set('height', text.parse_int(extr.get('property="og:video:height" content="', '"')))
	data.set('tags', extr.get('property="video:tag" content="', '"').split(', '))
	data.set('video_url', response.url)
	data.set('video_id', text.parse_int(video_id))
	data.set('count', 1)
	data.set('type', 'video')
	data.set('lang', if lang == '' { 'en' } else { lang })

	info := extr.get('class="info-content"', '</div>')

	mut url := ''
	if x.config('format').str() in ['SD', 'sd', '480p'] {
		url = extr.get("video_url: '", "'")
		data.set('format', 'SD')
	} else {
		url = extr.get("video_alt_url: '", "'")
		data.set('format', 'Best Quality')
	}

	data.set('model', re.re(r'top_models1"></i>\s*(.+)\s*</span').findall(info))
	categories := re.re(r'categories/[^"]+\">\s*(.+)\s*</a').findall(info)
	data.set('video_category', categories[0] or { '' })

	x.yield_directory(data)!
	text.nameext_from_name(name_of(url)!, data)
	x.yield_url(url, data)!
}

struct XasiatSearch {
	Xasiat
}

fn (mut x XasiatSearch) items() ! {
	x.queue_posts(fn [mut x] (emit Emit) ! {
		x.pagination(x.group(0), x.group(1), x.group(3), emit)!
	})!
}

fn (mut x XasiatSearch) pagination(path string, lang string, query string, emit Emit) ! {
	url := '${x.root}${path}${query}/'
	params := value.dict({
		'mode':         v('async')
		'function':     v('get_block')
		'block_id':     v('list_albums_albums_list_search_result')
		'q':            v(text.unquote(query))
		'category_ids': v('')
		'sort_by':      v('')
	})
	headers := {
		'X-Requested-With': 'XMLHttpRequest'
	}

	marker := end_marker(lang)
	find_posts := re.re(r'class="item  ">\s*<a href="([^"]+)')
	mut pnum := 1
	for {
		params.set('from_videos', pnum)
		params.set('from_albums', pnum)
		params.set('_', i64(dt.time() * 1000))

		page := x.request(url, params: params, headers: headers)!.text()
		for post in find_posts.findall(page) {
			emit(v(post))!
		}

		if page.contains(marker) {
			break
		}
		pnum++
	}
}
