// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.wikiart.org/
module wikiart

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.unicodedata
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?wikiart\.org/([a-z]+)'

// site is what the classes have in common.
const site = Class{
	category:     'wikiart'
	filename_fmt: '{id}_{title}.{extension}'
	archive_fmt:  '{id}'
	root:         'https://www.wikiart.org'
}

pub const classes = [
	Class{
		...site
		name:          'WikiartArtistExtractor'
		subcategory:   'artist'
		directory_fmt: ['{category}', '{artist[artistName]}']
		pattern:       base_pattern + r'/(?!\w+-by-)([\w-]+)/?$'
		example:       'https://www.wikiart.org/en/ARTIST'
		new:           fn () Site {
			return &WikiartArtist{}
		}
	},
	Class{
		...site
		name:          'WikiartImageExtractor'
		subcategory:   'image'
		directory_fmt: ['{category}', '{artist[artistName]}']
		pattern:       base_pattern + r'/(?!(?:paintings|artists)-by-)([\w-]+)/([\w-]+)'
		example:       'https://www.wikiart.org/en/ARTIST/TITLE'
		new:           fn () Site {
			return &WikiartImage{}
		}
	},
	Class{
		...site
		name:          'WikiartArtworksExtractor'
		subcategory:   'artworks'
		directory_fmt: ['{category}', 'Artworks by {group!c}', '{type}']
		pattern:       base_pattern + r'/paintings-by-([\w-]+)/([\w-]+)'
		example:       'https://www.wikiart.org/en/paintings-by-GROUP/TYPE'
		new:           fn () Site {
			return &WikiartArtworks{}
		}
	},
	Class{
		...site
		name:        'WikiartArtistsExtractor'
		subcategory: 'artists'
		pattern:     base_pattern + r'/artists-by-([\w-]+)/([\w-]+)'
		example:     'https://www.wikiart.org/en/artists-by-GROUP/TYPE'
		new:         fn () Site {
			return &WikiartArtists{}
		}
	},
]

// Wikiart is the base of the wikiart extractors.
struct Wikiart {
	extractor.Extractor
mut:
	lang string
}

// WikiartSite is a site whose items() is painting_items().
interface WikiartSite {
	Site
mut:
	// metadata returns a dict with general metadata.
	metadata() !Value
	// paintings emits all relevant 'painting' objects.
	paintings(emit Emit) !
}

fn (mut x Wikiart) setup() ! {
	x.lang = x.group(0)
}

// painting_items is upstream's WikiartExtractor.items().
fn painting_items(mut s WikiartSite) ! {
	mut x := s.base()
	data := s.metadata()!
	x.yield_directory(data)!
	s.paintings(fn [mut x, data] (painting Value) ! {
		url := painting.at('image')!.str()
		painting.update(data)
		x.yield_url(url, text.nameext_from_url(url, painting))!
	})!
}

@[params]
struct PaginationArgs {
	extra_params Value
	key          string = 'Paintings'
	stop         bool
}

fn (mut x Wikiart) pagination(url string, emit Emit, a PaginationArgs) ! {
	headers := {
		'X-Requested-With': 'XMLHttpRequest'
		'Referer':          url
	}
	mut pnum := 1
	params := value.dict({
		'json':       v('2')
		'layout':     v('new')
		'page':       v(pnum)
		'resultType': v('masonry')
	})
	if a.extra_params.truthy() {
		params.update(a.extra_params)
	}

	for {
		data := x.request_json(url, headers: headers, params: params)!
		items := data.get(a.key)
		if !items.truthy() {
			return
		}
		for item in items.iter()! {
			emit(item)!
		}
		if a.stop {
			return
		}
		pnum++
		params.set('page', pnum)
	}
}

// WikiartArtist is for an artist's paintings on wikiart.org.
struct WikiartArtist {
	Wikiart
mut:
	artist_name string
	artist      Value
}

fn (mut x WikiartArtist) setup() ! {
	x.Wikiart.setup()!
	x.artist_name = x.group(1)
}

fn (mut x WikiartArtist) items() ! {
	painting_items(mut x)!
}

fn (mut x WikiartArtist) metadata() !Value {
	url := '${x.root}/${x.lang}/${x.artist_name}?json=2'
	x.artist = x.request_json(url)!
	return value.dict({
		'artist': x.artist
	})
}

fn (mut x WikiartArtist) paintings(emit Emit) ! {
	url := '${x.root}/${x.lang}/${x.artist_name}/mode/all-paintings'
	x.pagination(url, emit)!
}

// WikiartImage is for individual paintings on wikiart.org.
struct WikiartImage {
	WikiartArtist
mut:
	title string
}

fn (mut x WikiartImage) setup() ! {
	x.WikiartArtist.setup()!
	x.title = x.group(2)
}

fn (mut x WikiartImage) items() ! {
	painting_items(mut x)!
}

fn (mut x WikiartImage) paintings(emit Emit) ! {
	mut title, sep, year := text.rpartition(x.title, '-')
	if sep == '' || year == '' || !year.runes().all(unicodedata.is_decimal(it)) {
		title = x.title
	}
	name := x.artist.get('artistName').or_(v(x.artist_name))
	url := '${x.root}/${x.lang}/Search/${name} ${title}'
	x.pagination(url, emit, stop: true)!
}

// WikiartArtworks is for artwork collections on wikiart.org.
struct WikiartArtworks {
	Wikiart
mut:
	group_ string
	type_  string
}

fn (mut x WikiartArtworks) setup() ! {
	x.Wikiart.setup()!
	x.group_, x.type_ = x.group(1), x.group(2)
}

fn (mut x WikiartArtworks) items() ! {
	painting_items(mut x)!
}

fn (mut x WikiartArtworks) metadata() !Value {
	return v({
		'group': x.group_
		'type':  x.type_
	})
}

fn (mut x WikiartArtworks) paintings(emit Emit) ! {
	url := '${x.root}/${x.lang}/paintings-by-${x.group_}/${x.type_}'
	x.pagination(url, emit)!
}

// WikiartArtists is for artist collections on wikiart.org.
struct WikiartArtists {
	Wikiart
mut:
	group_ string
	type_  string
}

fn (mut x WikiartArtists) setup() ! {
	x.Wikiart.setup()!
	x.group_, x.type_ = x.group(1), x.group(2)
}

fn (mut x WikiartArtists) items() ! {
	url := '${x.root}/${x.lang}/App/Search/Artists-by-${x.group_}'
	params := v({
		'json':       '3'
		'searchterm': x.type_
	})

	x.pagination(url, fn [mut x] (artist Value) ! {
		artist.set('_extractor', 'WikiartArtistExtractor')
		x.yield_queue(x.root + artist.at('artistUrl')!.to_str()!, artist)!
	}, extra_params: params, key: 'Artists')!
}
