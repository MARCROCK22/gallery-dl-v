// Copyright 2022-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://toyhou.se/
module toyhouse

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

// site is what the classes have in common.
const site = Class{
	category:      'toyhouse'
	directory_fmt: ['{category}', '{user|artists!S}']
	archive_fmt:   '{id}'
	root:          'https://toyhou.se'
}

pub const classes = [
	Class{
		...site
		name:        'ToyhouseArtExtractor'
		subcategory: 'art'
		pattern:     r'(?:https?://)?(?:www\.)?toyhou\.se/([^/?#]+)/art'
		example:     'https://www.toyhou.se/USER/art'
		new:         fn () Site {
			return &ToyhouseArt{}
		}
	},
	Class{
		...site
		name:          'ToyhouseCharacterGalleryExtractor'
		subcategory:   'character-gallery'
		directory_fmt: ['{category}', '{user}', 'Characters', '{character} ({character_id})',
			'{tab:?//}{tab_id:? (/)/}']
		pattern:       r'(?:https?://)?(?:www\.)?toyhou\.se/(\d+\.[\w-]*)/(?:(\d+\.[\w-]*)/)?gallery'
		example:       'https://www.toyhou.se/12345.CHARACTER/gallery'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'ToyhouseImageExtractor'
		subcategory: 'image'
		pattern:     r'(?:https?://)?(?:(?:www\.)?toyhou\.se/(~images|\d+\.[\w-]*(/\d+\.[\w-]*)?)|f\d+\.toyhou\.se/file/[^/?#]+/(?:image|watermark|thumbnail)s)/(\d+)'
		example:     'https://toyhou.se/~images/12345'
		new:         fn () Site {
			return &ToyhouseImage{}
		}
	},
]

// Toyhouse is the base of the toyhouse extractors.
struct Toyhouse {
	extractor.Extractor
mut:
	user   string
	offset int
}

// ToyhouseSite is a site whose items() is post_items().
interface ToyhouseSite {
	Site
mut:
	offset int
	// posts emits the relevant posts.
	posts(emit Emit) !
	// metadata returns a dict with general metadata, or None.
	metadata() Value
}

fn (mut x Toyhouse) setup() ! {
	x.user = x.group(0)
	x.offset = 0
}

// post_items is upstream's ToyhouseExtractor.items().
fn post_items(mut s ToyhouseSite) ! {
	mut x := s.base()
	metadata := s.metadata()

	s.posts(fn [mut s, mut x, metadata] (post Value) ! {
		if s.offset > 0 {
			// V bug: https://github.com/vlang/v/issues/35912 (`s.offset--`)
			s.offset -= 1
			return
		}
		if metadata.truthy() {
			post.update(metadata)
		}
		url := post.at('url')!.str()
		text.nameext_from_url(url, post)
		id, _, hash := text.partition(post.at('filename')!.str(), '_')
		post.set('id', id)
		post.set('hash', hash)
		x.yield_directory(post)!
		x.yield_url(url, post)!
	})!
}

fn (mut x Toyhouse) metadata() Value {
	return value.none_
}

fn (mut x Toyhouse) skip_files(num int) !int {
	x.offset += num
	return num
}

fn parse_post(post string, needle string) Value {
	mut extr := text.extract_from(post)
	return value.dict({
		'url':        v(extr.get(needle, '"'))
		'date':       v(dt.parse(extr.get('</h2>\n            <div class="mb-1">', '<'),
			'%d %b %Y, %I:%M:%S %p'))
		'artists':    v(extr.get('<div class="artist-credit">', '</div>\n                    </div>').split('<div class="ar tist-credit">').map(text.remove_html(it)))
		'characters': v(text.split_html(extr.get('<div class="image-characters', '<div class="image-comments">'))#[2..])
	})
}

fn (mut x Toyhouse) pagination(path string, emit Emit) ! {
	url := x.root + path
	mut pnum := 1

	for {
		page := x.request(url,
			params: value.dict({
				'page': v(pnum)
			})
		)!.text()

		mut cnt := 0
		for post in text.extract_iter(page, '<li class="gallery-item">', '</li>') {
			cnt++
			emit(parse_post(post, '<a href="'))!
		}

		if cnt == 0 && pnum == 1 {
			if x.accept_content_warning(page)! {
				continue
			}
			return
		}

		if cnt < 18 {
			return
		}
		pnum++
	}
}

fn (mut x Toyhouse) accept_content_warning(page string) !bool {
	start := (page.index(' name="_token"') or { -1 }) + 1
	token, pos := text.extract(page, ' value="', '"', start)
	user, _ := text.extract(page, ' value="', '"', pos)
	if token == '' || user == '' {
		return false
	}

	x.request(x.root + '/~account/warnings/accept',
		method:          'POST'
		data:            v({
			'_token': token
			'user':   user
		})
		allow_redirects: false
	)!
	return true
}

struct ToyhouseArt {
	Toyhouse
}

fn (mut x ToyhouseArt) items() ! {
	post_items(mut x)!
}

fn (mut x ToyhouseArt) posts(emit Emit) ! {
	x.pagination('/${x.user}/art', emit)!
}

fn (mut x ToyhouseArt) metadata() Value {
	return v({
		'user': x.user
	})
}

struct ToyhouseImage {
	Toyhouse
}

fn (mut x ToyhouseImage) items() ! {
	post_items(mut x)!
}

fn (mut x ToyhouseImage) posts(emit Emit) ! {
	url := '${x.root}/~images/${x.user}'
	emit(parse_post(x.request(url)!.text(), '<img class="mw-100" src="'))!
}
