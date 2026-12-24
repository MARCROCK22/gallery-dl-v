//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://framedsc.com/
module framedsc

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:cdn\.|www\.)?framedsc.com'
const relations = ['<', '=', '>']

// site is what the classes have in common.
const site = Class{
	category:    'framedsc'
	archive_fmt: '{filename}'
}

pub const classes = [
	Class{
		...site
		name:        'FramedscImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'/HallOfFramed/?\?[^#]*\bimageId=(\d+)'
		example:     'https://framedsc.com/HallOfFramed/?imageId=12345'
		new:         fn () Site {
			return &FramedscImage{}
		}
	},
	Class{
		...site
		name:        'FramedscRawExtractor'
		subcategory: 'raw'
		pattern:     base_pattern + '/images(/[^/?#]+)'
		example:     'https://cdn.framedsc.com/images/12345_NAME.EXT'
		new:         fn () Site {
			return &FramedscRaw{}
		}
	},
	Class{
		...site
		name:        'FramedscSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/HallOfFramed/?\?(?![^#]*\bimageId=)([^#]*)'
		example:     'https://framedsc.com/HallOfFramed/?author=AUTHOR&title=TITLE'
		new:         fn () Site {
			return &FramedscSearch{}
		}
	},
]

// FramedscSite is a site whose items() is framedsc_items().
interface FramedscSite {
	Site
mut:
	framedsc() &Framedsc
	// images emits images of the database.
	images(emit Emit) !
}

struct Framedsc {
	extractor.Extractor
mut:
	image_db  Value
	author_db Value
}

fn (mut x Framedsc) framedsc() &Framedsc {
	return unsafe { &x }
}

fn (mut x Framedsc) load_db() !Value {
	base := 'https://raw.githubusercontent.com/originalnicodrgitbot/hall-of-framed-db/main/'
	return value.tuple([
		x.request_json(base + 'shotsdb.json')!.at('_default')!,
		x.request_json(base + 'authorsdb.json')!.at('_default')!,
	])
}

// framedsc_items is FramedscExtractor.items().
fn framedsc_items(mut s FramedscSite) ! {
	mut x := s.framedsc()
	db := x.cache('framedsc._load_db', fn [mut x] () !Value {
		return x.load_db()!
	})!
	x.image_db = db.idx(0)!
	x.author_db = db.idx(1)!

	s.images(fn [mut x] (img Value) ! {
		url := img.at('shotUrl')!.str()
		image := text.nameext_from_url(url, img.copy())
		image.set('date', dt.parse_iso(image.at('date')!))
		x.yield_directory(image)!
		x.yield_url(url, image)!
	})!
}

// FramedscImage is for a single framedsc image.
struct FramedscImage {
	Framedsc
}

fn (mut x FramedscImage) items() ! {
	framedsc_items(mut x)!
}

fn (mut x FramedscImage) images(emit Emit) ! {
	image_id := v(x.group(0)).to_int()!
	for image in x.image_db.values() {
		if image.at('epochTime')! == image_id {
			emit(image)!
			return
		}
	}
}

// FramedscRaw is for a single framedsc image (raw image link).
struct FramedscRaw {
	Framedsc
}

fn (mut x FramedscRaw) items() ! {
	framedsc_items(mut x)!
}

fn (mut x FramedscRaw) images(emit Emit) ! {
	filename := x.group(0)
	for image in x.image_db.values() {
		if image.at('shotUrl')!.str().ends_with(filename) {
			emit(image)!
			return
		}
	}
}

// FramedscSearch is for framedsc image searches.
struct FramedscSearch {
	Framedsc
}

fn (mut x FramedscSearch) items() ! {
	framedsc_items(mut x)!
}

// clean_filters returns the filters of a query, or None if all values of one of them are invalid.
fn (mut x FramedscSearch) clean_filters(unclean_filters Value) !Value {
	filters := dict({
		'author': new_list()
		'title':  new_list()
		'on':     new_list()
		'before': new_list()
		'after':  new_list()
		'color':  new_list()
		'width':  integer_filter()
		'height': integer_filter()
		'score':  integer_filter()
	})

	for field, quoted in unclean_filters.items() {
		val := text.unquote(quoted.str())

		match field {
			'author' {
				filters.get(field).push(x.find_author(val)!)
			}
			'title' {
				filters.get(field).push(val.replace('+', ' '))
			}
			'width', 'height', 'score' {
				relation := if val == '' || val[0] !in [`<`, `>`] { '=' } else { val[..1] }
				// also without the first digit of a number that has nothing before it, as upstream
				filters.get(field).get(relation).push(value.slice(val, 1))
			}
			else {
				if filters.has(field) {
					filters.get(field).push(val)
				}
			}
		}
	}

	for field in ['on', 'before', 'after'] {
		if filters.get(field).truthy() {
			dates := new_list()
			for date in filters.get(field).arr() {
				parsed := v(dt.parse_iso(date))
				if parsed.truthy() {
					dates.push(parsed)
				}
			}
			filters.set(field, dates)
			if !dates.truthy() {
				return value.none_
			}
		}
	}

	for field in ['width', 'height', 'score'] {
		filter := filters.get(field)
		mut field_exists := false
		for relation in relations {
			// upstream only keeps this of the last relation
			field_exists = filter.get(relation).truthy()
			integers := new_list()
			for integer in filter.get(relation).arr() {
				integers.push(value.parse_int(integer.str(), 10) or { continue })
			}
			filter.set(relation, integers)
		}

		if field_exists && relations.all(!filter.get(it).truthy()) {
			return value.none_
		}
	}

	return filters
}

fn integer_filter() Value {
	return dict({
		'>': new_list()
		'<': new_list()
		'=': new_list()
	})
}

fn (mut x FramedscSearch) find_author(author_nick string) !Value {
	for author in x.author_db.values() {
		if author.at('authorNick')! == v(author_nick) {
			return author.at('authorid')!
		}
	}
	return exception.not_found('author')
}

fn (mut x FramedscSearch) images(emit Emit) ! {
	unclean_filters := text.parse_query(x.group(0))
	filters := x.clean_filters(unclean_filters)!

	if !filters.truthy() {
		// upstream returns all images here, but from a generator, which then has none
		return
	}

	for image in x.image_db.values() {
		author := any_match(image.at('author')!, filters.get('author'))
		title := title_check(image.at('gameName')!, filters.get('title'))
		color := any_match(image.at('colorName')!, filters.get('color'))

		date := v(dt.parse_iso(value.slice(image.at('date')!.str(), 0, 10)))
		before := any_less(date, filters.get('before'))!
		on := any_match(date, filters.get('on'))
		after := any_greater(date, filters.get('after'))!

		width := integer_field_check(image, 'width', filters)!
		height := integer_field_check(image, 'height', filters)!
		score := integer_field_check(image, 'score', filters)!

		if author && title && color && before && on && after && width && height && score {
			emit(image)!
		}
	}
}

fn any_greater_strict(image_field Value, target_fields Value) !bool {
	mut any := false
	for target_field in target_fields.arr() {
		any = image_field.compare(target_field)! >= 0 || any
	}
	return any
}

fn any_less_strict(image_field Value, target_fields Value) !bool {
	mut any := false
	for target_field in target_fields.arr() {
		any = image_field.compare(target_field)! <= 0 || any
	}
	return any
}

fn any_match(image_field Value, target_fields Value) bool {
	return !target_fields.truthy() || target_fields.contains(image_field)
}

fn any_greater(image_field Value, target_fields Value) !bool {
	return !target_fields.truthy() || any_greater_strict(image_field, target_fields)!
}

fn any_less(image_field Value, target_fields Value) !bool {
	return !target_fields.truthy() || any_less_strict(image_field, target_fields)!
}

fn integer_field_check(image Value, field string, filters Value) !bool {
	filter := filters.get(field)
	filter_dne := relations.all(!filter.get(it).truthy())

	image_field := image.at(field)!
	equal := filter.get('=').contains(image_field)
	greater := any_greater_strict(image_field, filter.get('>'))!
	less := any_less_strict(image_field, filter.get('<'))!

	return filter_dne || equal || greater || less
}

fn title_check(title Value, target_titles Value) bool {
	return !target_titles.truthy() || target_titles.arr().any(title.contains(it))
}
