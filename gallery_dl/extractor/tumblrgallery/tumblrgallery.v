// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://tumblrgallery.xyz/
module tumblrgallery

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?tumblrgallery\.xyz'

// site is what the classes have in common.
const site = Class{
	category:      'tumblrgallery'
	directory_fmt: ['{category}', '{gallery_id} {title}']
	filename_fmt:  '{category}_{gallery_id}_{num:>03}_{id}.{extension}'
	archive_fmt:   '{gallery_id}_{num}'
	root:          'https://tumblrgallery.xyz'
	referer:       false
}

pub const classes = [
	Class{
		...site
		name:        'TumblrgalleryTumblrblogExtractor'
		subcategory: 'tumblrblog'
		pattern:     base_pattern + r'(/tumblrblog/gallery/(\d+)\.html)'
		example:     'https://tumblrgallery.xyz/tumblrblog/gallery/12345.html'
		new:         fn () Site {
			return &TumblrgalleryTumblrblog{ images_lazy: true }
		}
	},
	Class{
		...site
		name:        'TumblrgalleryPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'(/post/(\d+)\.html)'
		example:     'https://tumblrgallery.xyz/post/12345.html'
		new:         fn () Site {
			return &TumblrgalleryPost{ images_lazy: true }
		}
	},
	Class{
		...site
		name:          'TumblrgallerySearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', '{search_term}']
		filename_fmt:  '{category}_{num:>03}_{gallery_id}_{id}_{title}.{extension}'
		pattern:       base_pattern + r'(/s\.php\?q=([^&#]+))'
		example:       'https://tumblrgallery.xyz/s.php?q=QUERY'
		new:           fn () Site {
			return &TumblrgallerySearch{ images_lazy: true }
		}
	},
]

// Tumblrgallery is the base of the tumblrgallery extractors.
struct Tumblrgallery {
	extractor.GalleryExtractor
}

fn urls_from_page(page string) []string {
	return text.extract_iter(page, '<div class="report"> <a class="xx-co-me" href="', '"')
}

fn data_from_url(url string) Value {
	filename := text.nameext_from_url(url).get('filename').str()
	parts := filename.split('_')
	id := parts[1] or { filename }
	return v({
		'id': if id != 'inline' || parts.len < 2 { id } else { parts[2] or { filename } }
	})
}

fn title_from_page(page string) string {
	return text.remove_html(text.unescape(text.extr(page, '<title>', '</title>'))).replace('_',
		'-')
}

struct TumblrgalleryTumblrblog {
	Tumblrgallery
mut:
	gallery_id i64
}

fn (mut x TumblrgalleryTumblrblog) setup() ! {
	x.Tumblrgallery.setup()!
	x.gallery_id = text.parse_int(x.group(1))
}

fn (mut x TumblrgalleryTumblrblog) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x TumblrgalleryTumblrblog) metadata(page string) !Value {
	return value.dict({
		'title':      v(text.unescape(text.extr(page, '<h1>', '</h1>')))
		'gallery_id': v(x.gallery_id)
	})
}

fn (mut x TumblrgalleryTumblrblog) images(_ string, emit Emit) ! {
	base := '${x.root}/tumblrblog/gallery/${x.gallery_id}/'
	mut pnum := 1

	for {
		response := x.request('${base}${pnum}.html', allow_redirects: false, fatal: .no)!

		if response.status >= 300 {
			return
		}

		for url in urls_from_page(response.text()) {
			emit(extractor.image(url, data_from_url(url)))!
		}
		pnum++
	}
}

struct TumblrgalleryPost {
	Tumblrgallery
mut:
	gallery_id i64
}

fn (mut x TumblrgalleryPost) setup() ! {
	x.Tumblrgallery.setup()!
	x.gallery_id = text.parse_int(x.group(1))
}

fn (mut x TumblrgalleryPost) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x TumblrgalleryPost) metadata(page string) !Value {
	return value.dict({
		'title':      v(title_from_page(page))
		'gallery_id': v(x.gallery_id)
	})
}

fn (mut x TumblrgalleryPost) images(page string, emit Emit) ! {
	for url in urls_from_page(page) {
		emit(extractor.image(url, data_from_url(url)))!
	}
}

struct TumblrgallerySearch {
	Tumblrgallery
mut:
	search_term string
}

fn (mut x TumblrgallerySearch) setup() ! {
	x.Tumblrgallery.setup()!
	x.search_term = x.group(1)
}

fn (mut x TumblrgallerySearch) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x TumblrgallerySearch) metadata(page string) !Value {
	return v({
		'search_term': x.search_term
	})
}

fn (mut x TumblrgallerySearch) images(_ string, emit Emit) ! {
	mut page_url := 's.php?q=' + x.search_term
	for {
		page := x.request(x.root + '/' + page_url)!.text()

		for gallery_id in text.extract_iter(page, '<div class="title"><a href="post/', '.html') {
			post_page := x.request('${x.root}/post/${gallery_id}.html')!.text()

			for url in urls_from_page(post_page) {
				data := data_from_url(url)
				data.set('gallery_id', gallery_id)
				data.set('title', title_from_page(post_page))
				emit(extractor.image(url, data))!
			}
		}

		next_url := text.extr(page, '</span> <a class="btn btn-primary" href="', '"')
		if next_url == '' || page_url == next_url {
			return
		}
		page_url = next_url
	}
}
