// Copyright 2020 Leonardo Taccari
// Copyright 2021-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.webtoons.com/
module webtoons

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, RequestArgs, Site }
import gallery_dl.http
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { DateTime, Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?webtoons\.com'

// site is what the classes have in common.
const site = Class{
	category:         'webtoons'
	directory_fmt:    ['{category}', '{comic}']
	filename_fmt:     '{episode_no}-{num:>02}{type:?-//}{sortOrder:?//}.{extension}'
	archive_fmt:      '{title_no}_{episode_no}_{num}'
	root:             'https://www.webtoons.com'
	cookies_domain:   '.webtoons.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'WebtoonsEpisodeExtractor'
		subcategory: 'episode'
		pattern:     base_pattern + '/(([^/?#]+)/([^/?#]+)/([^/?#]+)/[^/?#]+)/viewer\\?([^#\'\\"]+)'
		example:     'https://www.webtoons.com/en/GENRE/TITLE/NAME/viewer?title_no=123&episode_no=12345'
		new:         fn () Site {
			return &WebtoonsEpisode{}
		}
	},
	Class{
		...site
		name:             'WebtoonsComicExtractor'
		subcategory:      'comic'
		categorytransfer: true
		filename_fmt:     '{type}.{extension}'
		archive_fmt:      '{title_no}_{type}'
		pattern:          base_pattern + r'/(([^/?#]+)/([^/?#]+)/([^/?#]+))/list\?([^#]+)'
		example:          'https://www.webtoons.com/en/GENRE/TITLE/list?title_no=123'
		new:              fn () Site {
			return &WebtoonsComic{}
		}
	},
	Class{
		...site
		name:        'WebtoonsArtistExtractor'
		subcategory: 'artist'
		pattern:     base_pattern + '/p/community/([^/?#]+)/u/([^/?#]+)'
		example:     'https://www.webtoons.com/p/community/LANG/u/ARTIST'
		new:         fn () Site {
			return &WebtoonsArtist{}
		}
	},
]

fn setup_agegate_cookies(mut x extractor.Extractor) {
	x.cookies_update(v({
		'atGDPR':      'AD_CONSENT'
		'needCCPA':    'false'
		'needCOPPA':   'false'
		'needGDPR':    'false'
		'pagGDPR':     'true'
		'ageGatePass': 'true'
	}))
}

// detect_agegate makes request() raise an error for a redirect to the age gate.
fn detect_agegate(mut x extractor.Extractor) {
	x.on_request = fn [mut x] (url string, a RequestArgs) !&http.Response {
		response := x.base_request(url, a)!
		if response.history.len > 0 && response.url.contains('/ageGate') {
			return exception.abort("HTTP redirect to age gate check ('${response.url}')")
		}
		return response
	}
}

// WebtoonsEpisode is the extractor for an episode on webtoons.com
struct WebtoonsEpisode {
	extractor.GalleryExtractor
mut:
	lang       string
	genre      string
	comic      string
	title_no   Value
	episode_no Value
	bgm        Value
	paths      map[string]int // the number of each image, by the path of its URL
}

fn (mut x WebtoonsEpisode) init() ! {
	mut x_ := x.base()
	detect_agegate(mut x_)
	setup_agegate_cookies(mut x_)

	base, query := x.group(0), x.group(4)
	x.lang, x.genre, x.comic = x.group(1), x.group(2), x.group(3)
	params := text.parse_query(query)
	x.title_no = params.get('title_no')
	x.episode_no = params.get('episode_no')
	x.page_url = '${x.root}/${base}/viewer?${query}'
	x.bgm = x.config('bgm', v(true))
}

fn (mut x WebtoonsEpisode) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x WebtoonsEpisode) metadata(page string) !Value {
	mut extr := text.extract_from(page)
	title := extr.get('<meta property="og:title" content="', '"')
	descr := extr.get('<meta property="og:description" content="', '"')

	mut comic_name, mut episode_name := '', ''
	if extr.get('<div class="subj_info"', '\n') != '' {
		comic_name = extr.get('>', '<')
		episode_name = extr.get('<h1 class="subj_episode" title="', '"')
	}

	mut episode := ''
	if extr.get('<span class="tx _btnOpenEpisodeLis', '"') != '' {
		episode = extr.get('>#', '<')
	}

	mut username, mut author_name := '', ''
	if extr.get('<span class="author"', '\n') != '' {
		username = extr.get('/u/', '"')
		author_name = extr.get('<span>', '</span>')
	}

	language := util.code_to_language(x.lang)
	return value.dict({
		'genre':        v(x.genre)
		'comic':        v(x.comic)
		'title_no':     x.title_no
		'episode_no':   x.episode_no
		'title':        v(text.unescape(title))
		'episode':      v(episode)
		'comic_name':   v(text.unescape(comic_name))
		'episode_name': v(text.unescape(episode_name))
		'username':     v(username)
		'author_name':  v(text.unescape(author_name))
		'description':  v(text.unescape(descr))
		'lang':         v(x.lang)
		'language':     if language != '' { v(language) } else { value.none_ }
	})
}

// quality_types are the values of the 'type' parameter by filename extension; False removes it.
fn (x &WebtoonsEpisode) quality_types() Value {
	quality := x.config('quality')
	if quality.is_none() || quality == v('original') {
		return value.dict({
			'jpg':  v(false)
			'jpeg': v(false)
			'webp': v(false)
		})
	}
	if !quality.truthy() {
		return value.none_
	}
	if quality.is_str() || (quality.is_int() && !quality.is_bool()) {
		type_ := if quality.is_str() { quality.s } else { 'q${quality}' }
		return v({
			'jpg':  type_
			'jpeg': type_
		})
	}
	return if quality.is_dict() { quality } else { value.none_ }
}

fn (mut x WebtoonsEpisode) images(page string, emit Emit) ! {
	quality := x.quality_types()
	bgm := x.bgm.truthy()

	for num, data_url in text.extract_iter(page, 'class="_images" data-url="', '"') {
		mut url := data_url
		path, _, _ := text.rpartition(url, '?')
		if bgm {
			x.paths[if pos := text.index(path, '/', 8) {
				path[pos..]
			} else {
				value.slice(path, -1)
			}] = num + 1
		}
		if !quality.is_none() {
			type_ := quality.get(text.lower(path.all_after_last('.')))
			if type_.is_bool() && !type_.truthy() {
				url = path
			} else if type_.truthy() {
				url = '${path}?type=${type_}'
			}
		}

		emit(extractor.image(url_(url)))!
	}
}

fn (mut x WebtoonsEpisode) assets(page string, emit Emit) ! {
	if x.config('thumbnails', v(false)).truthy() {
		active := text.extr(page, 'class="on', '</a>')
		url := url_(text.extr(active, 'data-url="', '"'))
		emit(v({
			'url':  url
			'type': 'thumbnail'
		}))!
	}

	if x.bgm.truthy() {
		bgm := text.extr(page, 'episodeBgmList:', ',\n')
		if bgm != '' {
			x.asset_bgm(util.json_loads(bgm)!, emit)!
		}
	}
}

fn (mut x WebtoonsEpisode) asset_bgm(bgm_list Value, emit Emit) ! {
	params := v({
		//  'quality':      'MIDDLE'
		'quality':      'HIGH' // no difference to 'MIDDLE'
		'acceptCodecs': 'AAC,MP3'
	})
	headers := {
		'Accept':       'application/json'
		'Content-Type': 'application/json'
	}

	mut ext, mut remux := 'mp4', v(false)
	if x.bgm.is_str() {
		ext = text.lower(x.bgm.s)
		remux = v(ext)
	}

	for bgm in bgm_list.iter()! {
		url := 'https://apis.naver.com/audiocweb/audiocplayogwweb/play/audio/${bgm.at('audioId')!}/hls/token'
		data := x.request_json(url, params: params, headers: headers, interval: false)!
		token := data.at('result', 'playToken')!.to_str()!
		info := util.json_loads(util.b64decode(token)!)!
		audio := info.at('audioInfo')!
		play := bgm.get_or('playImageUrl', '').as_str('rfind')!
		stop := bgm.get_or('stopImageUrl', '').as_str('rfind')!

		asset := bgm.merge(audio)
		asset.set('num_play', x.paths[play])
		asset.set('num_stop', x.paths[stop])
		asset.set('filename_play', stem(play))
		asset.set('filename_stop', stem(stop))
		asset.set('extension', ext)
		asset.set('type', 'bgm')
		asset.set('url', 'ytdl:' + audio.at('url')!.to_str()!)
		asset.set('_ytdl_manifest', text.lower(audio.at('type')!.as_str('lower')!))
		asset.set('_ytdl_manifest_remux', remux)
		emit(asset)!
	}
}

// stem is `path[path.rfind("/")+1:path.rfind(".")]`: without a dot, the last character is missing.
fn stem(path string) string {
	start := (path.last_index('/') or { -1 }) + 1
	end := path.last_index('.') or { return value.slice(path[start..], 0, -1) }
	return if start < end { path[start..end] } else { '' }
}

// WebtoonsComic is the extractor for an entire comic on webtoons.com
struct WebtoonsComic {
	extractor.Extractor
}

fn (mut x WebtoonsComic) init() ! {
	mut base := x.base()
	detect_agegate(mut base)
	setup_agegate_cookies(mut base)
}

fn (mut x WebtoonsComic) items() ! {
	kw := x.kwdict
	mut base := x.group(0)
	lang := x.group(1)
	kw.set('genre', x.group(2))
	kw.set('comic', x.group(3))
	query := text.parse_query(x.group(4))
	title_no := text.parse_int(query.get('title_no'))
	mut page_no := text.parse_int(query.get('page'), 1)
	kw.set('title_no', title_no)
	kw.set('page', page_no)
	kw.set('lang', lang)

	mut path := '/${base}/list?title_no=${title_no}&page=${page_no}'
	response := x.request(x.root + path)!
	if response.history.len > 0 {
		parts := response.url.split('/')
		base = parts#[3..-1].join('/')
	}
	mut page := response.text()

	if x.config('banners').truthy() {
		asset := x.asset_banner(page)!
		if asset.truthy() {
			x.yield_directory(asset)!
			x.yield_url(asset.at('url')!.str(), asset)!
		}
	}

	data := value.dict({
		'_extractor': v('WebtoonsEpisodeExtractor')
	})
	for {
		for episode in extract_episodes(page) {
			url := episode[0]
			params := text.parse_query(url.all_after_last('?'))
			data.set('episode_no', text.parse_int(params.get('episode_no')))
			data.set('date', parse_date(episode[1], lang))
			x.yield_queue(url, data)!
		}

		page_no++
		kw.set('page', page_no)
		path = '/${base}/list?title_no=${title_no}&page=${page_no}'
		if !page.contains(path) {
			return
		}
		page = x.request(x.root + path)!.text()
	}
}

// extract_episodes extracts and returns all episode urls and dates in 'page'
fn extract_episodes(page string) [][]string {
	list := text.extr(page, 'id="_listUl"', '</ul>')
	return text.extract_iter(list, ' class="_episodeItem', '</li>').map([
		text.extr(it, ' href="', '"'),
		text.extr(it, ' class="date">', '<'),
	])
}

fn (x &WebtoonsComic) asset_banner(page string) !Value {
	pos := page.index('<span class="thmb') or { return value.none_ }

	src, end := text.extract(page, 'src="', '"', pos)
	if end == pos {
		return value.new_error('AttributeError', "'NoneType' object has no attribute 'replace'")
	}
	url := url_(src)
	return text.nameext_from_url(url, v({
		'url':  url
		'type': 'banner'
	}))
}

// WebtoonsArtist is the extractor for webtoons.com artists
struct WebtoonsArtist {
	extractor.Extractor
}

fn (mut x WebtoonsArtist) init() ! {
	mut base := x.base()
	detect_agegate(mut base)
	setup_agegate_cookies(mut base)
}

fn (mut x WebtoonsArtist) items() ! {
	for comic in x.comics()!.iter()! {
		comic.set('_extractor', 'WebtoonsComicExtractor')
		comic_url := x.root + comic.at('extra', 'episodeListPath')!.to_str()!
		x.yield_queue(comic_url, comic)!
	}
}

fn (mut x WebtoonsArtist) comics() !Value {
	lang, artist := x.group(0), x.group(1)
	language := util.code_to_language(lang).to_upper()
	if language == '' {
		return value.new_error('AttributeError', "'NoneType' object has no attribute 'upper'")
	}

	page := x.request('${x.root}/p/community/${lang}/u/${artist}')!.text()
	creator_id := text.extr(page, r'\"creatorId\":\"', '\\')

	url := '${x.root}/p/community/api/v1/creator/${creator_id}/titles'
	params := v({
		'language': language
		'nextSize': '50'
	})
	headers := {
		'language': language
	}
	data := x.request_json(url, params: params, headers: headers)!

	return data.at('result', 'titles')!
}

fn url_(url string) string {
	return url.replace('://webtoon-phinf.', '://swebtoon-phinf.')
}

// parse_date parses a locale-dependent date string from the episode list
fn parse_date(date_string string, lang string) DateTime {
	return parse_date_of(text.strip(date_string), lang) or { dt.none_ }
}

fn parse_date_of(date_string string, lang string) !DateTime {
	if lang == 'en' {
		return dt.parse(date_string, '%b %d, %Y')
	}
	if lang == 'de' {
		return dt.parse(date_string, '%d.%m.%Y')
	}
	if lang == 'id' {
		return dt.parse(date_string, '%d %b %Y')
	}
	if lang == 'zh-hant' {
		parts :=
			text.split_ws(date_string.replace('年', ' ').replace('月', ' ').replace('日', ''))
		if parts.len != 3 {
			return error('not a date')
		}
		return date_of(parts[0], parts[1], parts[2])!
	}

	months := match lang {
		'fr' {
			['janv', 'févr', 'mars', 'avr', 'mai', 'juin', 'juil', 'août', 'sept', 'oct', 'nov',
				'déc']
		}
		'es' {
			['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sept', 'oct', 'nov', 'dic']
		}
		'th' {
			['มค', 'กพ', 'มีค', 'เมย', 'พค', 'มิย', 'กค', 'สค',
				'กย', 'ตค', 'พย', 'ธค']
		}
		else {
			return dt.none_
		}
	}
	parts := text.split_ws(date_string.replace('.', ''))
	if parts.len != 3 {
		return error('not a date')
	}
	month := months.index(text.lower(parts[1])) + 1
	return date_of(parts[2], month.str(), parts[0])!
}

fn date_of(year string, month string, day string) !DateTime {
	return dt.datetime(int(v(year).to_int()!.int()), int(v(month).to_int()!.int()), int(v(day).to_int()!.int()))!
}
