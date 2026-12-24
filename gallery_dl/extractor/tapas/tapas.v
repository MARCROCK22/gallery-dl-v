// Copyright 2021-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://tapas.io/
module tapas

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, v }

const base_pattern = r'(?:https?://)?tapas\.io'

// site is what the classes have in common.
const site = Class{
	category:       'tapas'
	directory_fmt:  ['{category}', '{series[title]}', '{id} {title}']
	filename_fmt:   '{num:>02}.{extension}'
	archive_fmt:    '{id}_{num}'
	root:           'https://tapas.io'
	cookies_domain: '.tapas.io'
}

pub const classes = [
	Class{
		...site
		name:        'TapasEpisodeExtractor'
		subcategory: 'episode'
		pattern:     base_pattern + r'/episode/(\d+)'
		example:     'https://tapas.io/episode/12345'
		new:         fn () Site {
			return &TapasEpisode{}
		}
	},
	Class{
		...site
		name:        'TapasSeriesExtractor'
		subcategory: 'series'
		pattern:     base_pattern + '/series/([^/?#]+)'
		example:     'https://tapas.io/series/TITLE'
		new:         fn () Site {
			return &TapasSeries{}
		}
	},
	Class{
		...site
		name:        'TapasCreatorExtractor'
		subcategory: 'creator'
		pattern:     base_pattern + '/(?!series|episode)([^/?#]+)'
		example:     'https://tapas.io/CREATOR'
		new:         fn () Site {
			return &TapasCreator{}
		}
	},
]

// series_cache has the series of all episodes.
const series_cache = value.new_dict()

struct Tapas {
	extractor.Extractor
}

fn (mut x Tapas) login() ! {
	if x.cookies_check(['_cpc_']) {
		return
	}

	username, password := x.get_auth_info()!
	if username != '' {
		x.cookies_update(x.cache('tapas._login_impl-${username}', fn [mut x, username, password] () !Value {
			return x.login_impl(username, password)!
		}, exp: 14 * 86400, mem: false)!)
		return
	}

	x.cookies.set('birthDate', '1981-02-03', x.cookies_domain)
	x.cookies.set('adjustedBirthDate', '1981-02-03', x.cookies_domain)
}

fn (mut x Tapas) login_impl(username string, password util.Secret) !Value {
	x.log.info('Logging in as ${username}')

	url := x.root + '/account/authenticate'
	headers := {
		'Referer': url
	}
	data := v({
		'from':     'https://tapas.io/'
		'email':    username
		'password': password.str()
	})
	response := x.request(url, method: 'POST', headers: headers, data: data)!

	if response.history.len == 0 || response.history.last().url.contains('/account/signin_fail') {
		return exception.authentication()
	}

	return value.dict({
		'_cpc_': if cookie := response.history[0].cookies.get('_cpc_') {
			v(cookie)
		} else {
			value.none_
		}
	})
}

fn (mut x Tapas) request_api(url string, params Value) !Value {
	headers := {
		'Accept': 'application/json, text/javascript, */*;'
	}
	return x.request_json(url, params: params, headers: headers)!.at('data')!
}

struct TapasEpisode {
	Tapas
}

fn (mut x TapasEpisode) items() ! {
	x.login()!

	episode_id := x.group(0)
	data := x.request_api('${x.root}/episode/${episode_id}', value.none_)!

	episode := data.at('episode')!
	if !episode.get('free').truthy() && !episode.get('unlocked').truthy() {
		return exception.authorization("${episode_id}: Episode '${episode.at('title')!}' not unlocked")
	}

	html := data.at('html')!.str()
	episode.set('series', x.extract_series(html)!)
	episode.set('date', dt.parse_iso(episode.at('publish_date')!))
	x.yield_directory(episode)!

	if episode.at('book')!.truthy() {
		content := text.extr(html, '<div class="viewer">', '<div class="viewer-bottom')
		episode.set('num', 1)
		episode.set('extension', 'html')
		x.yield_url('text:' + content, episode)!
	} else { // comic
		for i, src in text.extract_iter(html, 'data-src="', '"') {
			episode.set('num', i + 1)
			url := text.unescape(src)
			x.yield_url(url, text.nameext_from_url(url, episode))!
		}
	}
}

fn (mut x TapasEpisode) extract_series(html string) !Value {
	series_id := text.rextr(html, 'data-series-id="', '"')
	if !series_cache.has(series_id) {
		series_cache.set(series_id, x.request_api('${x.root}/series/${series_id}', value.none_)!)
	}
	return series_cache.get(series_id)
}

struct TapasSeries {
	Tapas
}

fn (mut x TapasSeries) items() ! {
	x.login()!

	page := x.request('${x.root}/series/${x.group(0)}')!.text()
	series_id, _, episode_id := text.partition(text.extr(page, 'content="tapastic://series/', '"'),
		'/episodes/')

	url := '${x.root}/series/${series_id}/episodes'
	mut num := 1
	params := value.dict({
		'eid':         v(episode_id)
		'page':        v(num)
		'sort':        v('OLDEST')
		'last_access': v('0')
		'max_limit':   v('20')
	})

	base := x.root + '/episode/'
	for {
		data := x.request_api(url, params)!
		for episode in data.at('episodes')!.iter()! {
			episode.set('_extractor', 'TapasEpisodeExtractor')
			x.yield_queue('${base}${episode.at('id')!}', episode)!
		}

		if !data.at('pagination', 'has_next')!.truthy() {
			return
		}
		num++
		params.set('page', num)
	}
}

struct TapasCreator {
	Tapas
}

fn (mut x TapasCreator) items() ! {
	x.login()!

	page := x.request('${x.root}/${x.group(0)}/series')!.text()
	list := text.extr(page, '<ul class="content-list-wrap', '</ul>')

	data := value.dict({
		'_extractor': v('TapasSeriesExtractor')
	})
	for path in text.extract_iter(list, ' href="', '"') {
		x.yield_queue(x.root + path, data)!
	}
}
