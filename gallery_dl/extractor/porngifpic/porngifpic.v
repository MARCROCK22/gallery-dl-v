// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.porngifpic.com/
module porngifpic

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?porngifpic\.com'

// site is what the classes have in common.
const site = Class{
	category:     'porngifpic'
	filename_fmt: '{id}_{filename}.{extension}'
	archive_fmt:  '{id}'
	root:         'https://www.porngifpic.com'
}

pub const classes = [
	Class{
		...site
		name:        'PorngifpicPinExtractor'
		subcategory: 'pin'
		pattern:     base_pattern + '/pin/(?:[^/?#]+-)?([0-9a-f]{24})'
		example:     'https://www.porngifpic.com/pin/TITLE-0123456789abcdef01234567'
		new:         fn () Site {
			return &PorngifpicPin{}
		}
	},
	Class{
		...site
		name:          'PorngifpicCategoryExtractor'
		subcategory:   'category'
		directory_fmt: ['{category}', '{tag}']
		pattern:       base_pattern + '/category/([^/?#]+)'
		example:       'https://www.porngifpic.com/category/CATEGORY'
		new:           fn () Site {
			return &PorngifpicCategory{}
		}
	},
	Class{
		...site
		name:          'PorngifpicSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'search', '{search}']
		pattern:       base_pattern + '/search/([^/?#]+)'
		example:       'https://www.porngifpic.com/search/blonde'
		new:           fn () Site {
			return &PorngifpicSearch{}
		}
	},
	Class{
		...site
		name:          'PorngifpicUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{user}']
		pattern:       base_pattern + '/user-profile/([^/?#]+)'
		example:       'https://www.porngifpic.com/user-profile/USER'
		new:           fn () Site {
			return &PorngifpicUser{}
		}
	},
	Class{
		...site
		name:          'PorngifpicBoardExtractor'
		subcategory:   'board'
		directory_fmt: ['{category}', '{board}']
		pattern:       base_pattern + '/board/(?:[^/?#]+-)?([0-9a-f]{24})'
		example:       'https://www.porngifpic.com/board/TITLE-0123456789abcdef01234567'
		new:           fn () Site {
			return &PorngifpicBoard{}
		}
	},
]

// Porngifpic is the base of the porngifpic extractors.
struct Porngifpic {
	extractor.Extractor
mut:
	first bool = true
}

// PinSite is a site whose items() is pin_items().
interface PinSite {
	Site
mut:
	porngifpic() &Porngifpic
	pins(emit Emit) !
}

fn (mut x Porngifpic) porngifpic() &Porngifpic {
	return unsafe { &x }
}

// pin_items is PorngifpicExtractor.items().
fn pin_items(mut s PinSite) ! {
	mut x := s.porngifpic()
	s.pins(fn [mut x] (pin Value) ! {
		if x.first {
			x.first = false
			x.yield_directory(new_dict())!
		}

		url := pin.at('image')!.str()
		data := pin_data(pin)!
		x.yield_url(url, text.nameext_from_url(url, data))!
	})!
}

fn no_callback(data Value) {}

// pagination emits the pins of all pages. `callback` gets the data of the first one.
fn (mut x Porngifpic) pagination(path string, params Value, page_key string, callback fn (Value), emit Emit) ! {
	url := '${x.root}/api${path}'
	mut pnum := 1

	for {
		params.set(page_key, pnum)
		data := x.request_json(url, params: params)!

		pins := data.get('pins')
		if !pins.truthy() {
			break
		}
		if pnum == 1 {
			callback(data)
		}
		for pin in pins.iter()! {
			emit(pin)!
		}

		total_pages := data.get('totalPages')
		if !total_pages.is_none() && v(pnum).compare(total_pages)! >= 0 {
			return
		}
		pnum++
	}
}

fn pin_data(pin Value) !Value {
	data := value.dict({
		'id':         pin.at('_id')!
		'title':      pin.get('title').or_(v(''))
		'tags':       pin.get('tags').or_(value.tuple([]))
		'width':      pin.get('width')
		'height':     pin.get('height')
		'saves':      pin.get('savesCount')
		'media_type': pin.get('mediaType')
	})

	slug := pin.get('slug')
	if slug.truthy() {
		data.set('slug', slug)
	}

	posted_by := pin.get('postedBy')
	if posted_by.truthy() {
		if posted_by.is_dict() {
			data.set('user', posted_by.get('username'))
			data.set('user_id', posted_by.get('_id'))
		} else {
			data.set('user_id', posted_by)
		}
	}

	date := pin.get('createdAt')
	if date.truthy() {
		data.set('date', dt.parse_iso(date))
	}

	return data
}

// PorngifpicPin is for individual pins on porngifpic.com
struct PorngifpicPin {
	Porngifpic
}

fn (mut x PorngifpicPin) items() ! {
	pin_items(mut x)!
}

fn (mut x PorngifpicPin) pins(emit Emit) ! {
	emit(x.request_json('${x.root}/api/pins/${x.group(0)}', notfound: 'pin')!)!
}

// PorngifpicCategory is for category listings on porngifpic.com
struct PorngifpicCategory {
	Porngifpic
}

fn (mut x PorngifpicCategory) items() ! {
	pin_items(mut x)!
}

fn (mut x PorngifpicCategory) pins(emit Emit) ! {
	tag := text.unquote(x.group(0))
	x.kwdict.set('tag', tag)
	x.pagination('/pins', v({
		'tags': tag
	}), 'pg', no_callback, emit)!
}

// PorngifpicSearch is for search results on porngifpic.com
struct PorngifpicSearch {
	Porngifpic
}

fn (mut x PorngifpicSearch) items() ! {
	pin_items(mut x)!
}

fn (mut x PorngifpicSearch) pins(emit Emit) ! {
	term := text.unquote(x.group(0))
	x.kwdict.set('search', term)
	x.pagination('/pins', v({
		'search': term
	}), 'pg', no_callback, emit)!
}

// PorngifpicUser is for user profiles on porngifpic.com
struct PorngifpicUser {
	Porngifpic
}

fn (mut x PorngifpicUser) items() ! {
	pin_items(mut x)!
}

fn (mut x PorngifpicUser) pins(emit Emit) ! {
	user_id := x.group(0)
	x.kwdict.set('user_id', user_id)
	user := x.request_json('${x.root}/api/users/${user_id}', notfound: 'user')!
	x.kwdict.set('user', user.get('username').or_(v(user_id)))
	x.pagination('/users/${user_id}/pins', new_dict(), 'page', no_callback, emit)!
}

// PorngifpicBoard is for boards on porngifpic.com
struct PorngifpicBoard {
	Porngifpic
}

fn (mut x PorngifpicBoard) items() ! {
	pin_items(mut x)!
}

fn (mut x PorngifpicBoard) pins(emit Emit) ! {
	board_id := x.group(0)
	kw := x.kwdict
	x.pagination('/boards/' + board_id, new_dict(), 'pg', fn [kw, board_id] (data Value) {
		board := data.get('board')
		creator := board.get('creator')
		kw.set('board', data.get('boardPreview').get('name').or_(v(board_id)))
		kw.set('board_id', board_id)
		kw.set('board_creator', creator.get('username'))
		kw.set('board_creator_id', creator.get('_id'))
		kw.set('board_description', board.get('description'))
	}, emit)!
}
