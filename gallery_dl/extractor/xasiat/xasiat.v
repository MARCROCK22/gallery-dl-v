// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.xasiat.com
module xasiat

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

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
		new:           extractor.unported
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
		new:           extractor.unported
	},
]

// Xasiat is for the albums of a tag, a category, or a model.
struct Xasiat {
	extractor.Extractor
}

fn (mut x Xasiat) items() ! {
	data := value.dict({
		'_extractor': v('XasiatAlbumExtractor')
	})
	x.posts(fn [mut x, data] (url Value) ! {
		x.yield_queue(url.str(), data)!
	})!
}

fn (mut x Xasiat) posts(emit Emit) ! {
	x.pagination(x.group(0), 1, emit)!
}

fn (mut x Xasiat) pagination(path string, first int, emit Emit) ! {
	mut pnum := first
	url := '${x.root}${path}/'
	find_posts := re.re(r'class="item  ">\s*<a href="([^"]+)')

	for {
		params := value.dict({
			'mode':     v('async')
			'function': v('get_block')
			'block_id': v('list_albums_common_albums_list')
			'sort_by':  v('post_date')
			'from':     v(pnum)
			'_':        v(i64(dt.time() * 1000))
		})

		page := x.request(url, params: params)!.text()
		for post in find_posts.findall(page) {
			emit(v(post))!
		}

		if page.contains('<span>Next</span>') {
			return
		}

		pnum++
	}
}

struct XasiatAlbum {
	extractor.Extractor
}

fn (mut x XasiatAlbum) items() ! {
	path, album_id := x.group(0), x.group(1)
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
	})

	x.yield_directory(data)!
	for i, url in urls {
		data.set('num', i + 1)
		x.yield_url(url, text.nameext_from_url(value.slice(url, 0, -1), data))!
	}
}
