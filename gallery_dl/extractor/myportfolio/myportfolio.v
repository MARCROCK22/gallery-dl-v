// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.myportfolio.com/
module myportfolio

import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, v }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:          'MyportfolioGalleryExtractor'
		category:      'myportfolio'
		directory_fmt: ['{category}', '{user}', '{title}']
		filename_fmt:  '{num:>02}.{extension}'
		archive_fmt:   '{user}_{filename}'
		pattern:       r'(?:myportfolio:(?:https?://)?([^/]+)|(?:https?://)?(?!cdn\.)([\w-]+\.myportfolio\.com))(/[^/?#]+)?'
		example:       'https://USER.myportfolio.com/TITLE'
		new:           fn () Site {
			return &MyportfolioGallery{}
		}
	},
]

struct MyportfolioGallery {
	extractor.Extractor
}

fn (mut x MyportfolioGallery) items() ! {
	path := x.group(2)
	mut domain := x.group(1)
	mut prefix := ''
	if !x.has_group(1) {
		domain = x.group(0)
		prefix = 'myportfolio:'
	}

	response := x.request('https://${domain}${path}')!
	if response.history.len > 0 && response.url.ends_with('.adobe.com/missing') {
		return exception.not_found('')
	}
	page := response.text()

	projects := text.extr(page, '<section class="project-covers', '</section>')

	if projects != '' {
		data := v({
			'_extractor': 'MyportfolioGalleryExtractor'
		})
		base := '${prefix}https://${domain}'
		for project in text.extract_iter(projects, ' href="', '"') {
			x.yield_queue(base + project, data)!
		}
	} else {
		data := metadata(page)!
		imgs := images(page)
		data.set('count', imgs.len)
		x.yield_directory(data)!
		for i, url in imgs {
			data.set('num', i + 1)
			x.yield_url(url, text.nameext_from_url(url, data))!
		}
	}
}

// metadata collects general image metadata.
fn metadata(page string) !Value {
	// og:title contains data as "<user> - <title>", but both
	// <user> and <title> can contain a "-" as well, so we get the title
	// from somewhere else and cut that amount from the og:title content

	mut extr := text.extract_from(page)
	mut user := extr.get('property="og:title" content="', '"')
	if user == '' {
		user = extr.get('property=og:title content="', '"')
	}
	mut descr := extr.get('property="og:description" content="', '"')
	if descr == '' {
		descr = extr.get('property=og:description content="', '"')
	}
	mut title := extr.get('<h1 ', '</h1>')

	if title != '' {
		_, _, title = text.partition(title, '>')
		user = value.slice(user, 0, -title.len_utf8() - 3)
	} else if user != '' {
		user, _, title = text.partition(user, ' - ')
	} else {
		return exception.not_found('')
	}

	return v({
		'user':        text.unescape(user)
		'title':       text.unescape(title)
		'description': text.unescape(descr)
	})
}

// images extracts and returns a list of all image-urls.
fn images(page string) []string {
	urls := text.extract_iter(page, 'js-lightbox" data-src="', '"')
	return if urls.len > 0 { urls } else { text.extract_iter(page, 'data-src="', '"') }
}
