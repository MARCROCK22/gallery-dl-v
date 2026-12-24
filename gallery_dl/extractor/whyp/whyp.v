// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://whyp.it/
module whyp

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value }

const base_pattern = r'(?:https?://)?(?:www\.)?whyp\.it'

// site is what the classes have in common.
const site = Class{
	category:      'whyp'
	directory_fmt: ['{category}', '{user[username]} ({user[id]})']
	filename_fmt:  '{id} {title}.{extension}'
	archive_fmt:   '{id}'
	root:          'https://whyp.it'
}

pub const classes = [
	Class{
		...site
		name:        'WhypAudioExtractor'
		subcategory: 'audio'
		pattern:     base_pattern + r'/tracks/(?:([^/?#]+-\w+)|(\d+)(?:/[^/?#]+)?)/?(?:\?([^#]+))?'
		example:     'https://whyp.it/tracks/NAME-ID'
		new:         fn () Site {
			return &WhypAudio{}
		}
	},
	Class{
		...site
		name:        'WhypUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/users/(?:([^/?#]+-\w+)|(\d+)(?:/[^/?#]+)?)/?(?:\?([^#]+))?'
		example:     'https://whyp.it/users/NAME-ID'
		new:         fn () Site {
			return &WhypUser{}
		}
	},
	Class{
		...site
		name:        'WhypCollectionExtractor'
		subcategory: 'collection'
		pattern:     base_pattern + r'/collections/(?:([^/?#]+-\w+)|(\d+)(?:/[^/?#]+)?)/?(?:\?([^#]+))?'
		example:     'https://whyp.it/collections/NAME-ID'
		new:         fn () Site {
			return &WhypCollection{}
		}
	},
]

const root_api = 'https://api.whyp.it'

// Whyp is the base of the whyp extractors.
struct Whyp {
	extractor.Extractor
mut:
	headers_api map[string]string
}

// TrackSite is a site whose items() is track_items().
interface TrackSite {
	Site
mut:
	tracks(emit Emit) !
}

fn (mut x Whyp) init() ! {
	x.headers_api = {
		'Accept':         'application/json'
		'Origin':         x.root
		'Referer':        x.root + '/'
		'Sec-Fetch-Dest': 'empty'
		'Sec-Fetch-Mode': 'cors'
		'Sec-Fetch-Site': 'same-site'
	}
}

// track_items is WhypExtractor.items().
fn track_items(mut s TrackSite) ! {
	mut x := s.base()
	s.tracks(fn [mut x] (track Value) ! {
		mut url := track.get('lossless_url')
		if url.truthy() {
			track.set('original', true)
		} else {
			url = track.at('lossy_url')!
			track.set('original', false)
		}

		if track.has('created_at') {
			track.set('date', dt.parse_iso(track.get('created_at')))
		}

		x.yield_directory(track)!
		x.yield_url(url.str(), text.nameext_from_url(url.str(), track))!
	})!
}

struct WhypAudio {
	Whyp
}

fn (mut x WhypAudio) items() ! {
	track_items(mut x)!
}

fn (mut x WhypAudio) tracks(emit Emit) ! {
	tid, qs := x.group(0), x.group(1)
	url := '${root_api}/api/tracks/${tid}'
	params := text.parse_query(qs)
	data := x.request_json(url, params: params, headers: x.headers_api)!
	emit(data.at('track')!)!
}

struct WhypUser {
	Whyp
}

fn (mut x WhypUser) items() ! {
	track_items(mut x)!
}

fn (mut x WhypUser) tracks(emit Emit) ! {
	uid, qs := x.group(0), x.group(1)

	url := '${root_api}/api/users/${uid}/tracks'
	params := text.parse_query(qs)

	for {
		data := x.request_json(url, params: params, headers: x.headers_api)!

		for track in data.at('tracks')!.iter()! {
			emit(track)!
		}

		cursor := data.get('next_cursor')
		if !cursor.truthy() {
			break
		}
		params.set('cursor', cursor)
	}
}

struct WhypCollection {
	Whyp
}

fn (mut x WhypCollection) items() ! {
	track_items(mut x)!
}

fn (mut x WhypCollection) tracks(emit Emit) ! {
	cid, qs := x.group(0), x.group(1)

	mut url := '${root_api}/api/collections/${cid}'
	mut params := text.parse_query(qs)
	mut data := x.request_json(url, params: params, headers: x.headers_api)!
	collection := data.at('collection')!
	x.kwdict.set('collection', collection)

	url = '${root_api}/api/collections/${cid}/tracks'
	params = value.dict({
		'token': collection.at('token')!
	})
	data = x.request_json(url, params: params, headers: x.headers_api)!
	for track in data.at('tracks')!.iter()! {
		emit(track)!
	}
}
