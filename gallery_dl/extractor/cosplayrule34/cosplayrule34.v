// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://cosplayrule34.com/
module cosplayrule34

import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.)?cosplayrule34\.com(?:/[a-z]{2})?'

// site is what the classes have in common.
const site = Class{
	category:         'cosplayrule34'
	directory_fmt:    ['{category}', '{title}']
	filename_fmt:     '{id}_{num}.{extension}'
	archive_fmt:      '{id}_{num}'
	root:             'https://cosplayrule34.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'Cosplayrule34PostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/post/(\d+)'
		example:     'https://cosplayrule34.com/post/12345'
		new:         fn () Site {
			return &Cosplayrule34Post{}
		}
	},
	Class{
		...site
		name:        'Cosplayrule34ListingExtractor'
		subcategory: 'listing'
		pattern:     base_pattern + r'(/(model|cosplay|fandom|category|search)/[^/?#]+(?:/?\?[^#]+)?)'
		example:     'https://cosplayrule34.com/model/MODEL'
		new:         fn () Site {
			return &Cosplayrule34Listing{}
		}
	},
	Class{
		...site
		name:        'Cosplayrule34TopExtractor'
		subcategory: 'top'
		pattern:     base_pattern + r'(/top(?:/?\?[^#]+)?)$'
		example:     'https://cosplayrule34.com/top'
		new:         fn () Site {
			return &Cosplayrule34Top{}
		}
	},
	Class{
		...site
		name:        'Cosplayrule34PostsExtractor'
		subcategory: 'posts'
		pattern:     base_pattern + r'(/?(?:\?[^#]+)?)$'
		example:     'https://cosplayrule34.com/'
		new:         fn () Site {
			return &Cosplayrule34Posts{}
		}
	},
]

// Cosplayrule34 is the base of the listings.
struct Cosplayrule34 {
	extractor.Extractor
}

fn (mut x Cosplayrule34) items() ! {
	data := v({
		'_extractor': 'Cosplayrule34PostExtractor'
	})
	find_post_urls := re.re(r'onclick="location\.href=' + r"'(/post/\d+)'" + '"')
	find_next := re.re(r'class="d-none next"[^>]*href="([^"]+)')

	mut url := x.root + x.group(0)
	for {
		page := x.request(url, notfound: x.subcategory)!.text()

		post_urls := util.unique(find_post_urls.findall(page))
		for post_url in post_urls {
			x.yield_queue(x.root + post_url, data)!
		}

		if post_urls.len == 0 {
			break
		}
		match_ := find_next.search(page) or { break }
		url = x.root + text.unescape(match_.group(1))
	}
}

const image_pattern = r'href="(https://cosplayrule34\.com/images/a/1280/[^"]+)"'

// Cosplayrule34Post is for individual cosplayrule34 posts.
struct Cosplayrule34Post {
	extractor.Extractor
}

fn (mut x Cosplayrule34Post) items() ! {
	data, urls := x.extract_post(x.group(0))!
	data.set('count', urls.len)

	x.yield_directory(data)!
	for i, url in urls {
		data.set('num', i + 1)
		x.yield_url(url, text.nameext_from_url(url, data))!
	}
}

fn (mut x Cosplayrule34Post) extract_post(post_id string) !(Value, []string) {
	page := x.request('${x.root}/post/${post_id}', notfound: x.subcategory)!.text()

	mut title := v(text.extr(page, 'const title = "', '";'))
	if title.truthy() {
		title = util.json_loads('"${title}"')!
	} else {
		title = v(text.unescape(text.extr(page, '<h1 class="h6">', '<')))
	}

	description := text.unescape(text.extr(page, '<meta name="description" content="', '"'))

	mut tag_region := text.extr(page, '<div style="padding-top:10px;padding-bottom:10px">',
		'<div class="container mt-4" id="comments"')
	if tag_region == '' {
		tag_region = page
	}

	tags := value.dict({
		'model':   new_list()
		'cosplay': new_list()
		'fandom':  new_list()
	})
	mut seen := map[string]bool{}
	for tag in re.re(r'href="/(model|cosplay|fandom)/[^"]+">([^<]+)</a>').findall_groups(tag_region) {
		key := '${tag[0]}/${tag[1]}'
		if key !in seen {
			seen[key] = true
			tags.at(tag[0])!.push(text.unescape(tag[1]))
		}
	}
	all_tags := new_list()
	for list in tags.values() {
		all_tags.extend(list)
	}

	count := int(text.parse_int(text.extr(page, 'const totalPhotos = ', ';')))
	data := value.dict({
		'id':          v(text.parse_int(post_id))
		'title':       title
		'description': v(description.trim_string_right(' - ' + post_id))
	}).merge(tags).merge(value.dict({
		'tags':        all_tags
		'album_id':    v(text.extr(page, 'const albumId = "', '"'))
		'owner_id':    v(text.extr(page, 'const ownerId = "', '"'))
		'download':    v(text.parse_int(text.extr(page, 'const download = ', ';'), 1))
		'download_id': v(text.parse_int(text.extr(page, 'const downloadId = ', ';')))
		'counter':     v(text.parse_int(text.extr(page, 'let counter = ', ';'), 1))
		'count':       v(count)
	}))

	mut urls := util.unique(re.re(image_pattern).findall(page))
	if count > urls.len {
		urls << x.load_more_photos(data, count, urls.len)!
		urls = recover_sequence(util.unique(urls), count)
	} else if count == 0 {
		data.set('count', urls.len)
	}
	return data, urls
}

fn (mut x Cosplayrule34Post) load_more_photos(data Value, total int, loaded int) ![]string {
	url := x.root + '/cms/load-more-photos.php'
	mut counter := data.at('counter')!
	photos_per_load := 10
	mut offset := loaded
	mut remaining := total - offset
	mut urls := []string{}

	for remaining > 0 {
		response := x.request_json(url,
			method: 'POST'
			json:   value.dict({
				'album_id':    data.at('album_id')!
				'owner_id':    data.at('owner_id')!
				'download':    data.at('download')!
				'download_id': data.at('download_id')!
				'offset':      v(offset)
				'limit':       v(if remaining < photos_per_load {
					remaining
				} else {
					photos_per_load
				})
				'title':       data.at('title')!
				'counter':     counter
			})
			fatal:  .no
		)!

		photos := response.get('photos')
		if !photos.truthy() {
			break
		}

		for photo in photos.iter()! {
			urls << re.re(image_pattern).findall(photo.at('html')!.to_str()!)
			counter = photo.get_or('counter', counter)
		}

		count := photos.len()
		offset += count
		remaining -= count
	}

	return urls
}

// recover_sequence adds the URLs that are missing between 1 and `count`.
fn recover_sequence(urls []string, count int) []string {
	if count <= urls.len {
		return urls
	}

	// upstream formats these as 'None' when there are no URLs at all
	mut prefix, mut extension := 'None', 'None'
	mut numbers := map[i64]string{}

	for i, url in urls {
		base, _, filename := text.rpartition(url, '/')
		stem, dot, ext := text.partition(filename, '.')
		num := text.parse_int(stem, -1)
		if dot == '' || num < 1 {
			return urls
		}

		current_prefix := base + '/'
		current_ext := '.' + ext

		if i == 0 {
			prefix = current_prefix
			extension = current_ext
		} else if prefix != current_prefix || extension != current_ext {
			return urls
		}

		numbers[num] = url
	}

	mut recovered := []string{cap: count}
	for num in 1 .. count + 1 {
		recovered << numbers[i64(num)] or { '${prefix}${num}${extension}' }
	}
	return recovered
}

// Cosplayrule34Listing is for cosplayrule34 post listings.
struct Cosplayrule34Listing {
	Cosplayrule34
}

fn (mut x Cosplayrule34Listing) setup() ! {
	x.set_category(x.cls.category, x.group(1))
}

// Cosplayrule34Top is for cosplayrule34 top pages.
struct Cosplayrule34Top {
	Cosplayrule34
}

// Cosplayrule34Posts is for cosplayrule34 front-page posts.
struct Cosplayrule34Posts {
	Cosplayrule34
}
