// Copyright 2022-2025 Mike Fährmann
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
		new:         extractor.unported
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

struct WebmshareVideo {
	extractor.Extractor
mut:
	video_id string
}

fn (mut x WebmshareVideo) setup() ! {
	x.video_id = x.group(0)
}

fn (mut x WebmshareVideo) items() ! {
	url := '${x.root}/${x.video_id}'
	mut extr := text.extract_from(x.request(url)!.text())

	title, _, _ := text.rpartition(extr.get('property="og:title" content="', '"'), ' — ')
	data := value.dict({
		'title':     v(text.unescape(title))
		'thumb':     v('https:' + extr.get('property="og:image" content="', '"'))
		'url':       v('https:' + extr.get('property="og:video" content="', '"'))
		'width':     v(text.parse_int(extr.get('property="og:video:width" content="', '"')))
		'height':    v(text.parse_int(extr.get('property="og:video:height" content="', '"')))
		'date':      v(dt.parse(extr.get('<small>Added ', '<'), '%B %d, %Y'))
		'views':     v(text.parse_int(extr.get('glyphicon-eye-open"></span>', '<')))
		'id':        v(x.video_id)
		'filename':  v(x.video_id)
		'extension': v('webm')
	})

	if data.get('title').str() == 'webmshare' {
		data.set('title', '')
	}

	x.yield_directory(data)!
	x.yield_url(data.get('url').str(), data)!
}
