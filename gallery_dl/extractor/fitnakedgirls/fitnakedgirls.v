// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://fitnakedgirls.com/
module fitnakedgirls

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?fitnakedgirls\.com'

// site is what the classes have in common.
const site = Class{
	category:      'fitnakedgirls'
	directory_fmt: ['{category}', '{title}']
	root:          'https://fitnakedgirls.com'
}

pub const classes = [
	Class{
		...site
		name:        'FitnakedgirlsGalleryExtractor'
		subcategory: 'gallery'
		archive_fmt: '{gallery_id}_{filename}'
		pattern:     base_pattern + r'/photos/gallery/([\w-]+)/?$'
		example:     'https://fitnakedgirls.com/photos/gallery/MODEL-nude/'
		new:         fn () Site {
			return &Gallery{}
		}
	},
	Class{
		...site
		name:          'FitnakedgirlsCategoryExtractor'
		subcategory:   'category'
		directory_fmt: ['{category}']
		pattern:       base_pattern + r'/photos/gallery/category/([\w-]+)'
		example:       'https://fitnakedgirls.com/photos/gallery/category/CATEGORY/'
		new:           fn () Site {
			return &Listing{
				path: 'category'
			}
		}
	},
	Class{
		...site
		name:          'FitnakedgirlsTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}']
		pattern:       base_pattern + r'/photos/gallery/tag/([\w-]+)'
		example:       'https://fitnakedgirls.com/photos/gallery/tag/TAG/'
		new:           fn () Site {
			return &Listing{
				path: 'tag'
			}
		}
	},
	Class{
		...site
		name:        'FitnakedgirlsVideoExtractor'
		subcategory: 'video'
		archive_fmt: '{video_id}_{filename}'
		pattern:     base_pattern + r'/videos/(\d+)/(\d+)/([\w-]+)'
		example:     'https://fitnakedgirls.com/videos/2025/08/VIDEO-TITLE/'
		new:         fn () Site {
			return &Video{}
		}
	},
	Class{
		...site
		name:        'FitnakedgirlsBlogExtractor'
		subcategory: 'blog'
		archive_fmt: '{post_id}_{filename}'
		pattern:     base_pattern + r'/fitblog/([\w-]+)'
		example:     'https://fitnakedgirls.com/fitblog/MODEL-NAME/'
		new:         fn () Site {
			return &Blog{}
		}
	},
]

fn extract_title(mut extr text.ExtractFrom, sep string) string {
	mut title := text.unescape(extr.get('<title>', '<'))
	if title.contains(sep) {
		title = title.all_before_last(sep)
	}
	return text.strip(title)
}

// article is the content of a page, or all of it.
fn article(page string) string {
	content := text.extr(page, 'itemprop="articleBody"', '<!-- .entry-content -->')
	return if content != '' { content } else { page }
}

// Gallery is for fitnakedgirls galleries
struct Gallery {
	extractor.GalleryExtractor
}

fn (mut x Gallery) setup() ! {
	x.page_url = '${x.root}/photos/gallery/${x.group(0)}/'
}

fn (mut x Gallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x Gallery) metadata(page string) !Value {
	mut extr := text.extract_from(page)
	mut title := extract_title(mut extr, ' - ')

	// Strip common patterns to get cleaner model name
	for pattern in [' Nudes', ' Nude', ' nudes', ' nude'] {
		if title.contains(pattern) {
			title = title.all_before(pattern)
			break
		}
	}

	data := new_dict()
	data.set('gallery_id', text.parse_int(extr.get('data-post-id="', '"')))
	data.set('gallery_slug', x.group(0))
	data.set('model', title)
	data.set('title', title)
	data.set('date', dt.parse_iso(extr.get('article:published_time" content="', '"')))
	return data
}

fn (mut x Gallery) images(page string, emit Emit) ! {
	mut results := []string{}

	content := article(page)

	// Extract videos from wp-block-video figures
	for figure in text.extract_iter(content, '<figure class="wp-block-video">', '</figure>') {
		src := text.extr(figure, 'src="', '"')
		if src.contains('/wp-content/uploads/') {
			results << src
		}
	}

	// Extract images from wp-block-image figures (newer template)
	for figure in text.extract_iter(content, '<figure class="wp-block-image', '</figure>') {
		src := text.extr(figure, 'data-src="', '"')
		if src.contains('/wp-content/uploads/') {
			results << src
		}
	}

	// Fallback: Extract images with size-large class (older template)
	if results.len == 0 {
		for img in text.extract_iter(content, '<img ', '>') {
			if img.contains('size-large') {
				src := text.extr(img, 'data-src="', '"')
				if src.contains('/wp-content/uploads/') {
					results << src
				}
			}
		}
	}

	for src in results {
		emit(extractor.image(src))!
	}
}

// Listing is for fitnakedgirls category and tag pages
struct Listing {
	extractor.Extractor
	path string
}

fn (mut x Listing) items() ! {
	data := value.dict({
		'_extractor': v('FitnakedgirlsGalleryExtractor')
	})
	base := '${x.root}/photos/gallery/${x.path}/${x.group(0)}/'
	mut url := base
	mut pnum := 1

	for {
		page := x.request(url)!.text()

		for post in text.extract_iter(page, 'class="entry-body', '</a>') {
			x.yield_queue(text.extr(post, 'href="', '"'), data)!
		}

		pnum++
		url = '${base}page/${pnum}/'
		if !page.contains('href="${url}"') {
			return
		}
	}
}

// Video is for fitnakedgirls video posts
struct Video {
	extractor.Extractor
}

fn (mut x Video) items() ! {
	year, month, slug := x.group(0), x.group(1), x.group(2)
	page := x.request('${x.root}/videos/${year}/${month}/${slug}/')!.text()

	mut extr := text.extract_from(page)
	data := new_dict()
	data.set('slug', slug)
	data.set('title', extract_title(mut extr, ' | '))
	data.set('video_id', text.parse_int(extr.get('data-post-id="', '"')))
	data.set('date', dt.parse_iso(extr.get('article:published_time" content="', '"')))

	x.yield_directory(data)!

	for video in text.extract_iter(article(page), '<video ', '</video>') {
		src := text.extr(video, 'src="', '"')
		if src.contains('/wp-content/uploads/') {
			x.yield_url(src, text.nameext_from_url(src, data))!
		}
	}
}

// Blog is for fitnakedgirls blog posts
struct Blog {
	extractor.Extractor
}

fn (mut x Blog) items() ! {
	slug := x.group(0)
	page := x.request('${x.root}/fitblog/${slug}/')!.text()

	mut extr := text.extract_from(page)
	data := new_dict()
	data.set('slug', slug)
	data.set('title', extract_title(mut extr, ' - '))
	data.set('post_id', text.parse_int(extr.get('data-post-id="', '"')))
	data.set('date', dt.parse_iso(extr.get('article:published_time" content="', '"')))

	x.yield_directory(data)!

	// Extract images from wp-block-image figures
	for figure in text.extract_iter(article(page), '<figure class="wp-block-image', '</figure>') {
		// Try srcset first for highest resolution: its last image is the largest
		mut src := text.extr(figure, 'srcset="', '"').all_after_last(', ').all_before(' ')
		if !src.contains('/wp-content/uploads/') {
			// Fallback to src
			src = text.extr(figure, 'src="', '"')
		}
		if src.contains('/wp-content/uploads/') {
			x.yield_url(src, text.nameext_from_url(src, data))!
		}
	}
}
