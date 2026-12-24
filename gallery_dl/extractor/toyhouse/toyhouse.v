// Copyright 2022-2026 Mike Fährmann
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
		new:           fn () Site {
			return &ToyhouseCharacterGallery{}
		}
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
	offset int
}

// ToyhouseSite is a site whose items() is post_items().
interface ToyhouseSite {
	Site
mut:
	offset int
	// posts emits the relevant posts.
	posts(emit Emit) !
}

fn (mut x Toyhouse) init() ! {
	x.offset = 0
}

// post_items is upstream's ToyhouseExtractor.items().
fn post_items(mut s ToyhouseSite) ! {
	mut x := s.base()

	s.posts(fn [mut s, mut x] (post Value) ! {
		if s.offset > 0 {
			// V bug: https://github.com/vlang/v/issues/35912 (`s.offset--`)
			s.offset -= 1
			return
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

fn (mut x Toyhouse) skip_files(num int) !int {
	x.offset += num
	return num
}

fn parse_post(post string, needle string) Value {
	mut extr := text.extract_from(post)
	url := extr.get(needle, '"')
	detail := text.split_html(extr.get('class="image-detail', 'class="image-credit'))

	added := extr.get('', '</div')
	date := if added == '' {
		v('')
	} else {
		start := if pos := added.index('mb-1">') { added[pos + 6..] } else { value.slice(added, 5) }
		v(dt.parse(start, '%d %b %Y, %I:%M:%S %p'))
	}

	artists := split(extr.get('<div class="artist-credit', '<div class="image-character'), '</div>',
		' ')
	mut characters := extr.get('', 'class="image-')
	if characters == '' {
		characters = extr.get('', 'id="footer"')
	}
	if characters == '' {
		characters = extr.get('', '\n                </div>')
	}

	return value.dict({
		'url':        v(url)
		'detail':     v(detail#[2..-2].join('\n'))
		'date':       date
		'artists':    v(artists)
		'characters': v(split(characters, '</a>', ''))
		'status':     v(if url.contains('/watermarks/') {
			'watermark'
		} else if url.contains('/thumbnails/') {
			'thumbnail'
		} else {
			'original'
		})
	})
}

// split extracts the texts of links that end with `end`.
fn split(html string, end string, ws string) []string {
	return text.extract_iter(html, '<a', end).map(text.unescape(text.remove_html(after_tag(it),
		repl: ws
		sep:  ws
	)))
}

// after_tag is what follows the first '>', or all of it.
fn after_tag(s string) string {
	return s[(s.index('>') or { -1 }) + 1..]
}

// pagination emits the posts of all pages, and calls `extract` with the first one: upstream's
// _extract_webpage(), which one class overrides.
fn (mut x Toyhouse) pagination(url string, extract fn (page string), emit Emit) ! {
	mut pnum := 1

	for {
		page := x.request(url,
			params: value.dict({
				'page': v(pnum)
			})
		)!.text()

		if pnum == 1 {
			if x.check_content_warning(page)! {
				continue
			}
			extract(page)
		}

		mut cnt := 0
		for post in text.extract_iter(page, '<li class="gallery-item">', '</li>') {
			cnt++
			emit(parse_post(post, ' href="'))!
		}

		if cnt < 18 {
			break
		}
		pnum++
	}
}

fn (mut x Toyhouse) extract_webpage(page string) {
	mut extr := text.extract_from(page)
	kw := x.kwdict
	user := extr.get('class="user-name">', '</')
	if user != '' {
		kw.set('user', text.extr(user, 'href="https://toyhou.se/', '"'))
		kw.set('display_name', text.unescape(user.all_after_last('>')))
	}
	folder := extr.get('class="character-folder', '</a')
	if folder != '' {
		kw.set('folder', text.unescape(folder.all_after_last('>')))
		kw.set('folder_id', text.extr(folder, '/folder:', '"'))
	}
	character := extr.get('class="character-name">', '</')
	if character != '' {
		kw.set('character', text.unescape(character.all_after_last('>')))
		id, _, slug := text.partition(text.extr(character, ' href="/', '"'), '.')
		kw.set('character_id', id)
		kw.set('character_slug', slug)
	}
	tab := x.group(1)
	if tab != '' {
		if tab[0] == `/` {
			id := tab[1..].all_before('.')
			kw.set('variant_id', id)
			kw.set('variant_slug', extr.get('/${id}.', '/'))
		} else {
			id := tab.all_before('.')
			kw.set('tab_id', id)
			kw.set('tab_slug', extr.get('/${id}.', '"'))
			kw.set('tab', text.unescape(text.strip(extr.get('</i>', '<'))))
		}
	}
}

fn (mut x Toyhouse) check_content_warning(page string) !bool {
	if !page.contains('>Content Warning<') {
		return false
	}

	data := value.new_dict()
	for input in text.extract_iter(page, '<input ', '>') {
		data.set(text.extr(input, 'name="', '"'), text.unescape(text.extr(input, 'value="', '"')))
	}

	if !data.get('_token').truthy() {
		return false
	}
	x.log.info("Accepting 'Content Warning'")
	x.request(x.root + '/~account/warnings/accept',
		method:          'POST'
		data:            data
		allow_redirects: false
	)!
	return true
}

// ToyhouseArt is for artworks of a toyhouse user.
struct ToyhouseArt {
	Toyhouse
}

fn (mut x ToyhouseArt) items() ! {
	post_items(mut x)!
}

fn (mut x ToyhouseArt) posts(emit Emit) ! {
	x.pagination('${x.root}/${x.group(0)}/art', fn [mut x] (page string) {
		x.extract_user(page)
	}, emit)!
}

// extract_user is _extract_webpage() of this class.
fn (mut x ToyhouseArt) extract_user(page string) {
	user := text.extr(page, 'class="display-user', '</')
	if user != '' {
		x.kwdict.set('user', text.extr(user, 'href="https://toyhou.se/', '"'))
		x.kwdict.set('display_name', text.unescape(user.all_after_last('>')))
	}
}

// ToyhouseCharacterGallery is for a toyhouse character's gallery.
struct ToyhouseCharacterGallery {
	Toyhouse
}

fn (mut x ToyhouseCharacterGallery) items() ! {
	post_items(mut x)!
}

fn (mut x ToyhouseCharacterGallery) posts(emit Emit) ! {
	character, tab := x.group(0), x.group(1)
	url := if !x.has_group(1) {
		'${x.root}/${character}/gallery'
	} else {
		id, _, name := text.partition(character, '.')
		'${x.root}/${id}.${if name != '' { name } else { 'name' }}/${tab}/gallery'
	}
	x.pagination(url, fn [mut x] (page string) {
		x.extract_webpage(page)
	}, emit)!
}

// ToyhouseImage is for individual toyhouse images.
struct ToyhouseImage {
	Toyhouse
}

fn (mut x ToyhouseImage) items() ! {
	post_items(mut x)!
}

fn (mut x ToyhouseImage) posts(emit Emit) ! {
	path := if x.has_group(0) { x.group(0) } else { '~images' }
	url := '${x.root}/${path}/${x.group(2)}'
	response := x.request(url)!
	mut page := response.text()
	if x.check_content_warning(page)! {
		page = x.request(response.url)!.text()
	}
	x.extract_webpage(page)
	emit(parse_post(page, '<img class="mw-100" src="'))!
}
