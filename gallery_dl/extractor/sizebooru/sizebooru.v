// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://sizebooru.com/
module sizebooru

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.booru
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?sizebooru\.com'

// site is what the classes have in common.
const site = Class{
	category:         'sizebooru'
	basecategory:     'booru'
	filename_fmt:     '{id}.{extension}'
	archive_fmt:      '{id}'
	root:             'https://sizebooru.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'SizebooruPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/Details/(\d+)'
		example:     'https://sizebooru.com/Details/12345'
		new:         fn () Site {
			return &SizebooruPost{}
		}
	},
	Class{
		...site
		name:          'SizebooruTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       base_pattern + '/Search/([^/?#]+)'
		example:       'https://sizebooru.com/Search/TAG'
		new:           fn () Site {
			return &SizebooruTag{}
		}
	},
	Class{
		...site
		name:          'SizebooruGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{gallery_name} ({gallery_id})']
		pattern:       base_pattern + r'/Galleries/List/(\d+)'
		example:       'https://sizebooru.com/Galleries/List/123'
		new:           fn () Site {
			return &SizebooruGallery{}
		}
	},
	Class{
		...site
		name:          'SizebooruUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', 'Uploads {user}']
		pattern:       base_pattern + '/Profile/Uploads/([^/?#]+)'
		example:       'https://sizebooru.com/Profile/Uploads/USER'
		new:           fn () Site {
			return &SizebooruUser{}
		}
	},
	Class{
		...site
		name:          'SizebooruFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', 'Favorites {user}']
		pattern:       base_pattern + '/Profile/Favorites/([^/?#]+)'
		example:       'https://sizebooru.com/Profile/Favorites/USER'
		new:           fn () Site {
			return &SizebooruFavorite{}
		}
	},
]

struct Sizebooru {
	booru.BooruExtractor
mut:
	extended bool // the 'metadata' option
}

fn (mut x Sizebooru) init() ! {
	x.page_start = 1
	x.extended = x.config('metadata', v(false)).truthy()
}

fn (mut x Sizebooru) file_url(post Value) !Value {
	url := '${x.root}/Picture/${post.at('id')!}'
	post.set('file_url', url)
	return v(url)
}

fn (mut x Sizebooru) prepare(post Value) ! {
	if x.extended {
		x.prepare_metadata(post)!
		return
	}
	post_id := post.at('id')!
	post.set('id', text.parse_int(post_id))
	post.set('filename', post_id)
	if !post.at('extension')!.truthy() {
		post.set('extension', 'jpg')
	}
}

fn (mut x Sizebooru) prepare_metadata(post Value) ! {
	post_id := post.at('id')!
	url := '${x.root}/Details/${post_id}'
	mut extr := text.extract_from(x.request(url)!.text())

	post.set('id', text.parse_int(post_id))
	post.set('date', dt.parse(extr.get('<b>Posted Date:</b> ', '<'), '%m/%d/%Y'))
	post.set('date_approved', dt.parse(extr.get('<b>Approved Date:</b> ', '<'), '%m/%d/%Y'))
	post.set('approver', text.remove_html(extr.get('<b>Approved By:</b>', '</')))
	post.set('uploader', text.remove_html(extr.get('<b>Posted By:</b>', '</')))
	artist := extr.get('<b>Artist:</b> ', '</')
	post.set('artist', if artist == 'N/A' { value.none_ } else { v(text.remove_html(artist)) })
	post.set('views', text.parse_int(extr.get('<b>Views:</b>', '<')))
	source := text.extr(extr.get('<b>Source Link:</b>', '</'), ' href="', '"')
	post.set('source', v(source).or_(value.none_))
	post.set('tags', text.split_html(extr.get('<h6>Related Tags</h6>', '</ul>')))
	post.set('favorite', text.split_html(extr.get('<h6>Favorited By</h6>', '</ul>')))

	filename, _, ext := text.rpartition(extr.get('" alt="', '"'), '.')
	post.set('filename', filename)
	if !post.at('extension')!.truthy() {
		post.set('extension', text.lower(ext))
	}
}

fn (mut x Sizebooru) pagination(url string, callback ?fn (page string), emit Emit) ! {
	mut page_no := x.page_start
	params := value.dict({
		'pageNo':   v(page_no)
		'pageSize': v(x.per_page)
	})

	mut page := x.request(url, params: params)!.text()
	if func := callback {
		func(page)
	}

	for {
		thumbs := text.extract_iter(page, '<a href="/Details/', ';base64')
		for thumb in thumbs {
			_, _, extension := text.rpartition(thumb, '/')
			emit(value.dict({
				'id':        v(value.slice(thumb, 0, thumb.index('?') or { -1 }))
				'extension': v(extension)
			}))!
		}

		if text.extr(page, 'area-label="Next"', '>').contains('disabled') || thumbs.len == 0 {
			return
		}
		page_no++
		params.set('pageNo', page_no)
		page = x.request(url, params: params)!.text()
	}
}

// Extractor for sizebooru posts
struct SizebooruPost {
	Sizebooru
}

fn (mut x SizebooruPost) items() ! {
	booru.items(mut x)!
}

fn (mut x SizebooruPost) posts(emit Emit) ! {
	emit(value.dict({
		'id':        v(x.group(0))
		'extension': value.none_
	}))!
}

// Extractor for sizebooru tag searches
struct SizebooruTag {
	Sizebooru
}

fn (mut x SizebooruTag) items() ! {
	booru.items(mut x)!
}

fn (mut x SizebooruTag) posts(emit Emit) ! {
	tag := x.group(0)
	x.kwdict.set('search_tags', text.unquote(tag))
	x.pagination('${x.root}/Search/${tag}', none, emit)!
}

// Extractor for sizebooru galleries
struct SizebooruGallery {
	Sizebooru
}

fn (mut x SizebooruGallery) items() ! {
	booru.items(mut x)!
}

fn (mut x SizebooruGallery) posts(emit Emit) ! {
	gid := x.group(0)
	x.kwdict.set('gallery_id', text.parse_int(gid))
	x.pagination('${x.root}/Galleries/List/${gid}', fn [mut x] (page string) {
		x.extract_name(page)
	}, emit)!
}

fn (mut x SizebooruGallery) extract_name(page string) {
	x.kwdict.set('gallery_name', text.unescape(text.extr(page, '<title>Gallery: ',
		' - Size Booru<')))
}

// Extractor for a sizebooru user's uploads
struct SizebooruUser {
	Sizebooru
}

fn (mut x SizebooruUser) items() ! {
	booru.items(mut x)!
}

fn (mut x SizebooruUser) posts(emit Emit) ! {
	user := x.group(0)
	x.kwdict.set('user', text.unquote(user))
	x.pagination('${x.root}/Profile/Uploads/${user}', none, emit)!
}

// Extractor for a sizebooru user's favorites
struct SizebooruFavorite {
	Sizebooru
}

fn (mut x SizebooruFavorite) items() ! {
	booru.items(mut x)!
}

fn (mut x SizebooruFavorite) posts(emit Emit) ! {
	user := x.group(0)
	x.kwdict.set('user', text.unquote(user))
	x.pagination('${x.root}/Profile/Favorites/${user}', none, emit)!
}
