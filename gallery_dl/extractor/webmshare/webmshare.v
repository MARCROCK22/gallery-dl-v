// Copyright 2022-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://webmshare.com/
module webmshare

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { v }

pub const classes = [
	Class{
		name:        'WebmshareSearchExtractor'
		category:    'webmshare'
		subcategory: 'search'
		root:        'https://webmshare.com'
		pattern:     r'(?:https?://)?webmshare\.com/results\?q=([^&#]+)'
		example:     'https://webmshare.com/results?q=QUERY'
		new:         fn () Site {
			return &WebmshareSearch{}
		}
	},
	Class{
		name:         'WebmshareVideoExtractor'
		category:     'webmshare'
		subcategory:  'video'
		filename_fmt: '{id}{title:? //}.{extension}'
		archive_fmt:  '{id}'
		root:         'https://webmshare.com'
		pattern:      r'(?:https?://)?(?:s\d+\.)?webmshare\.com/(?:play/|download-webm/)?(\w{3,})'
		example:      'https://webmshare.com/_ID_'
		new:          fn () Site {
			return &WebmshareVideo{}
		}
	},
]

// Webmshare is the base of the webmshare extractors.
struct Webmshare {
	extractor.Extractor
}

fn (mut x Webmshare) init() ! {
	if x.cookies.get('is_adult', 'webmshare.com') == none {
		x.cookies.set('is_adult', 'eyJpdiI6Iis4UmlSK1wvM3ZRTVwvQ0lEVmtaU3hFdz09Iiwid' +
			'mFsdWUiOiJKR0tRUytMeHh1ekhZRTN2STg3VEV3PT0iLCJtYWMiOiI5OTE0N2' +
			'VhMGNmOTM3ZDc5OTZkNzNiOWI2NzI2YWExOTRhYjBkNDlkZTJhMjk5YzVlZDc' +
			'xOTRmNGM2NThmNzM2In0%3D', 'webmshare.com')
	}
}

// WebmshareSearch is for webmshare search results
struct WebmshareSearch {
	Webmshare
}

fn (mut x WebmshareSearch) items() ! {
	query := x.group(0)
	tags := text.unquote(query)
	page := x.request('${x.root}/results?q=${query}')!.text()

	if text.strip(tags) == '' {
		x.log.warning('Empty search query')
	}

	data := v({
		'_extractor':  'WebmshareVideoExtractor'
		'search_tags': tags
	})

	base := x.root + '/'
	for video_id in text.extract_iter(page, '<a href="/', '"') {
		x.yield_queue(base + video_id, data)!
	}
}

// WebmshareVideo is for webmshare videos
struct WebmshareVideo {
	Webmshare
}

fn (mut x WebmshareVideo) items() ! {
	video_id := x.group(0)
	url := '${x.root}/${video_id}'
	mut extr := text.extract_from(x.request(url)!.text())

	mut title := extr.get('property="og:title" content="', '"')
	if title == '' {
		url_r18 := x.root + '/is_adult'
		form := value.new_dict()
		form.set('url_to_go', text.unescape(extr.get('name="url_to_go" value="', '"')))
		form.set('_token', text.unescape(extr.get('name="_token" value="', '"')))
		response := x.request(url_r18, method: 'POST', data: form)!
		extr = text.extract_from(response.text())
		title = extr.get('property="og:title" content="', '"')
	}

	title, _, _ = text.rpartition(title, ' — ')
	data := value.dict({
		'title':     v(text.unescape(title))
		'thumb':     v('https:' + extr.get('property="og:image" content="', '"'))
		'url':       v('https:' + extr.get('property="og:video" content="', '"'))
		'width':     v(text.parse_int(extr.get('property="og:video:width" content="', '"')))
		'height':    v(text.parse_int(extr.get('property="og:video:height" content="', '"')))
		'date':      v(dt.parse(extr.get('<small>Added ', '<'), '%B %d, %Y'))
		'views':     v(text.parse_int(extr.get('glyphicon-eye-open"></span>', '<')))
		'id':        v(video_id)
		'filename':  v(video_id)
		'extension': v('webm')
	})

	if data.get('title').str() == 'webmshare' {
		data.set('title', '')
	}

	x.yield_directory(data)!
	x.yield_url(data.get('url').str(), data)!
}
