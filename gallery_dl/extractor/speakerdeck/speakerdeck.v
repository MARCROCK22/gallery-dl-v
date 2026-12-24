// Copyright 2020 Leonardo Taccari
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://speakerdeck.com/
module speakerdeck

import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		name:          'SpeakerdeckPresentationExtractor'
		category:      'speakerdeck'
		subcategory:   'presentation'
		directory_fmt: ['{category}', '{user}']
		filename_fmt:  '{presentation}-{num:>02}.{extension}'
		archive_fmt:   '{presentation}_{num}'
		root:          'https://speakerdeck.com'
		pattern:       r'(?:https?://)?(?:www\.)?speakerdeck\.com/([^/?#]+)/([^/?#]+)'
		example:       'https://speakerdeck.com/USER/PRESENTATION'
		new:           fn () Site {
			return &SpeakerdeckPresentation{}
		}
	},
]

// SpeakerdeckPresentation is for images from a presentation on speakerdeck.com.
struct SpeakerdeckPresentation {
	extractor.GalleryExtractor
mut:
	presentation_id string
}

fn (mut x SpeakerdeckPresentation) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x SpeakerdeckPresentation) metadata(_ string) !Value {
	user, presentation := x.group(0), x.group(1)

	url := x.root + '/oembed.json'
	params := v({
		'url': '${x.root}/${user}/${presentation}'
	})
	data := x.request_json(url, params: params)!

	x.presentation_id = text.extr(data.at('html')!.s, 'src="//speakerdeck.com/player/', '"')

	return value.dict({
		'user':            v(user)
		'presentation':    v(presentation)
		'presentation_id': v(x.presentation_id)
		'title':           data.at('title')!
		'author':          data.at('author_name')!
	})
}

fn (mut x SpeakerdeckPresentation) images(_ string, emit Emit) ! {
	url := '${x.root}/player/${x.presentation_id}'
	page := re.re(r'\s+').sub(' ', x.request(url)!.text())
	for image in text.extract_iter(page, 'js-sd-slide" data-url="', '"') {
		emit(extractor.image(image))!
	}
}
