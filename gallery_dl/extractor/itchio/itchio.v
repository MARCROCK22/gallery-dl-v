// Copyright 2023 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://itch.io/
module itchio

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { v }

pub const classes = [
	Class{
		name:          'ItchioGameExtractor'
		category:      'itchio'
		subcategory:   'game'
		directory_fmt: ['{category}', '{user[name]}']
		filename_fmt:  '{game[title]} ({id}).{extension}'
		archive_fmt:   '{id}'
		root:          'https://itch.io'
		pattern:       r'(?:https?://)?(\w+)\.itch\.io/([\w-]+)'
		example:       'https://USER.itch.io/GAME'
		new:           fn () Site {
			return &ItchioGame{}
		}
	},
]

struct ItchioGame {
	extractor.Extractor
mut:
	user string
	slug string
}

fn (mut x ItchioGame) setup() ! {
	x.user, x.slug = x.group(0), x.group(1)
}

fn (mut x ItchioGame) items() ! {
	game_url := 'https://${x.user}.itch.io/${x.slug}'
	page := x.request(game_url)!.text()

	params := v({
		'source':                  'view_game'
		'as_props':                '1'
		'after_download_lightbox': 'true'
	})
	headers := {
		'Referer':          game_url
		'X-Requested-With': 'XMLHttpRequest'
		'Origin':           'https://${x.user}.itch.io'
	}
	token := x.cookies.get('itchio_token') or {
		return value.new_error('KeyError', "name='itchio_token', domain=None, path=None")
	}
	data := v({
		'csrf_token': text.unquote(token)
	})

	for upload_id in text.extract_iter(page, 'data-upload_id="', '"') {
		file_url := '${game_url}/file/${upload_id}'
		info := x.request_json(file_url,
			method:  'POST'
			params:  params
			headers: headers
			data:    data
		)!

		mut game := info.at('lightbox', 'game')!
		user := info.at('lightbox', 'user')!
		game.set('url', game_url)
		user.delete('follow_button')
		game = value.dict({
			'game': game
			'user': user
			'id':   v(upload_id)
		})

		url := info.at('url')!.str()
		x.yield_directory(game)!
		x.yield_url(url, text.nameext_from_url(url, game))!
	}
}
