// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://steamcommunity.com/
module steamcommunity

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { DateTime, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?steamcommunity.com'

// site is what the classes have in common.
const site = Class{
	category:         'steamcommunity'
	directory_fmt:    ['{category}', '{game}', '{section!c}']
	filename_fmt:     '{file_id}{title:? //}{description:? //X180/…/}.{extension}'
	archive_fmt:      '{game_appid}_{file_id}_{ugc_id}'
	root:             'https://steamcommunity.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'SteamcommunitySharedfileExtractor'
		subcategory: 'sharedfile'
		pattern:     base_pattern + r'/sharedfiles/filedetails/\?id=(\d+)'
		example:     'https://steamcommunity.com/sharedfiles/filedetails/?id=12345'
		new:         fn () Site {
			return &SteamcommunitySharedfile{}
		}
	},
	Class{
		...site
		name:        'SteamcommunityGameExtractor'
		subcategory: 'game'
		pattern:     base_pattern + r'/app/(\d+)/((?:screenshot|image)s)(?:/?\?([^#]+))?'
		example:     'https://steamcommunity.com/app/12345/screenshots/'
		new:         fn () Site {
			return &SteamcommunityGame{}
		}
	},
	Class{
		...site
		name:          'SteamcommunityUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{creator} ({creator_sid})', '{section!c}']
		pattern:       base_pattern + r'/(id/[^/?#]+|profiles/\d+)/((?:screenshot|image)s)(?:/?\?([^#]+))?'
		example:       'https://steamcommunity.com/id/USER/screenshots/'
		new:           fn () Site {
			return &SteamcommunityUser{}
		}
	},
]

const section_ids = {
	'screenshots': 2
	'artwork':     4
	'images':      4
}

const sharedfile = re.re(base_pattern + r'/sharedfiles/filedetails/\?id=(\d+)')

// page_params are the parameters that have the number of the page.
const page_params = ['p', 'workshopitemspage', 'readytouseitemspage', 'mtxitemspage', 'itemspage',
	'screenshotspage', 'videospage', 'artpage', 'allguidepage', 'webguidepage', 'integratedguidepage',
	'discussionspage']

// EmitPage takes the pages of a pagination.
type EmitPage = fn (page string) !

// Steamcommunity is the base of the steamcommunity extractors.
struct Steamcommunity {
	extractor.Extractor
mut:
	kw_key string
}

// SteamcommunitySite is a site with a list of files.
interface SteamcommunitySite {
	Site
mut:
	pagination(per_page int, emit EmitPage) !
	extract_item(item string) !Value
}

fn items_children(mut s SteamcommunitySite) ! {
	mut x := s.base()
	per_page := 10
	data := v({
		'_extractor': 'SteamcommunitySharedfileExtractor'
	})
	base := 'https://steamcommunity.com/sharedfiles/filedetails/?id='

	s.pagination(per_page, fn [mut x, per_page, data, base] (page string) ! {
		post_ids := sharedfile.findall(page)
		for pid in post_ids {
			x.yield_queue(base + pid, data)!
		}
		if post_ids.len < per_page {
			return value.stop_iteration()
		}
	}) or { value.stopped(err)! }
}

fn items_wall(mut s SteamcommunitySite, separator string, per_page int) ! {
	mut x := s.base()

	s.pagination(per_page, fn [mut s, mut x, separator, per_page] (page string) ! {
		items := page.split(separator)[1..]
		for item in items {
			data := s.extract_item(item)!

			src := without_query(text.unescape(data.pop('url').str()))
			data.set('ugc_id', ugc_id(src))

			x.yield_directory(data)!
			x.yield_url(src, data)!
		}
		if items.len < per_page {
			return value.stop_iteration()
		}
	}) or { value.stopped(err)! }
}

fn without_query(url string) string {
	return url.all_before('?')
}

// ugc_id is `src[src.find("/ugc/")+5:-1]`.
fn ugc_id(src string) string {
	if pos := src.index('/ugc/') {
		return value.slice(src[pos + 5..], 0, -1)
	}
	return value.slice(src, 4, -1)
}

// game is the name of the game with this ID: the cached result of upstream's _extract_game().
fn (mut x Steamcommunity) game(appid string) !Value {
	return x.cache('steamcommunity._extract_game-${appid}', fn [mut x, appid] () !Value {
		if appid == '767' {
			return v('Steam Artwork')
		}
		url := '${x.root}/app/${appid}/'
		page := x.request(url)!.text()
		name := text.extr(page, 'class="apphub_AppName', '<')
		return v(text.unescape(name.all_after_last('>')))
	}, mem: false)!
}

// SteamcommunitySharedfile is for steamcommunity shared files.
struct SteamcommunitySharedfile {
	Steamcommunity
}

fn (mut x SteamcommunitySharedfile) items() ! {
	fid := x.group(0)
	url := '${x.root}/sharedfiles/filedetails/?id=${fid}'
	page := x.request(url,
		cookies: {
			'wants_mature_content_item_' + fid: '1'
		}
	)!.text()

	mut section := text.lower(text.extr(page, 'class="apphub_sectionTab active "><span>', '<'))
	if section == '' && page.contains('>Steam Artwork<') {
		section = 'artwork'
	}
	if section !in section_ids {
		return exception.abort("Unsupported section '${section}'")
	}

	x.items_image(page, v({
		'section': section
		'file_id': fid
		'url':     url
	}))!
}

fn (mut x SteamcommunitySharedfile) items_image(page string, data Value) ! {
	mut extr := text.extract_from(page)

	data.set('title', text.unescape(extr.get('class="workshopItemTitle">', '<')))
	extr.get('class="screenshotAppName', '')
	data.set('game_appid', extr.get('/app/', '/'))
	data.set('game', text.unescape(extr.get('>', '<')))
	_, _, creator_id := text.rpartition(extr.get('class="friendBlockLinkOverlay" href="https://steamcommunity.com/',
		'"'), '/')
	data.set('creator_id', creator_id)
	data.set('creator', text.unescape(text.strip(extr.get('class="friendBlockContent">', '<'))))
	data.set('size', text.parse_bytes(value.slice(extr.get('class="detailsStatRight">', '<'), 0,
		-1)))
	data.set('date', parse_date(extr.get('class="detailsStatRight">', '<')))
	data.set('width', text.parse_int(extr.get('class="detailsStatRight">', ' x ')))
	data.set('height', text.parse_int(extr.get('', '<')))
	data.set('views', text.parse_int(extr.get('<td>', '<').replace(',', '')))
	data.set('likes', text.parse_int(text.remove_html(extr.get('<tr>', '</')).replace(',', '')))
	extr.get('id="description"', '')
	data.set('description', text.unescape(extr.get('>', '</textarea>')))
	data.set('extension', 'jpg') // Guess 'jpg' - Rely on extension fixing

	img := text.extr(page, '<img id="ActualMedia"', '>')
	src := without_query(text.unescape(text.extr(img, 'src="', '"')))
	data.set('ugc_id', ugc_id(src))

	x.yield_directory(data)!
	x.yield_url(src, data)!
}

// parse_date parses the date of a file, which has no year when it is from this one.
fn parse_date(date string) DateTime {
	if date.contains(',') {
		return dt.parse(date, '%d %b, %Y @ %I:%M%p')
	}
	return DateTime{
		...dt.parse(date, '%d %b @ %I:%M%p')
		year: dt.today().year
	}
}

struct SteamcommunityGame {
	Steamcommunity
}

fn (mut x SteamcommunityGame) items() ! {
	if x.config('metadata').truthy() {
		items_children(mut x)!
		return
	}
	items_wall(mut x, '<div data-panel=', 10)!
}

fn (mut x SteamcommunityGame) extract_item(item string) !Value {
	mut extr := text.extract_from(item)
	data := value.new_dict()
	data.set('post_url', extr.get('data-modal-content-url="', '"'))
	appid := extr.get('data-appid="', '"')
	data.set('game_appid', appid)
	data.set('file_id', extr.get('data-publishedfileid="', '"'))
	data.set('section', extr.get('class="apphub_CardContentType">', '<'))
	data.set('url', extr.get('src="', '"'))
	data.set('comments', extr.get('class="apphub_CardCommentCount">', '<'))
	data.set(x.kw_key, text.strip(text.unescape(extr.get('class="apphub_CardContentTitle ellipsis">',
		'<'))))
	data.set('creator_id', extr.get('data-miniprofile="', '"'))
	data.set('extension', 'jpg')

	creator := extr.get('class="apphub_CardContentAuthorName', '</')
	data.set('creator', text.unescape(creator.all_after_last('>')))
	data.set('game', x.game(appid)!)

	return data
}

fn (mut x SteamcommunityGame) pagination(per_page int, emit EmitPage) ! {
	appid, typ := x.group(0), x.group(1)
	x.kw_key = if typ == 'screenshots' { 'description' } else { 'title' }

	url := '${x.root}/app/${appid}/homecontent/'
	query := text.parse_query(x.group(2))
	mut pnum := text.parse_int(query.get('p'), 1)

	params := v({
		'userreviewsoffset': '0'
	})
	for key in page_params {
		params.set(key, value.none_)
	}
	params.update(v({
		'numperpage':            per_page.str()
		'browsefilter':          'trend'
		'appid':                 appid
		'appHubSubSection':      section_ids[typ].str()
		'l':                     'english'
		'filterLanguage':        'default'
		'searchText':            ''
		'maxInappropriateScore': '100'
		'forceanon':             '1'
	}))
	params.update(query)
	headers := {
		'Accept':              'text/javascript, text/html, application/xml, text/xml, */*'
		'X-Requested-With':    'XMLHttpRequest'
		'X-Prototype-Version': '1.7'
		'Sec-Fetch-Dest':      'empty'
		'Sec-Fetch-Mode':      'cors'
		'Sec-Fetch-Site':      'same-origin'
	}

	for {
		for key in page_params {
			params.set(key, pnum.str())
		}
		emit(x.request(url, params: params, headers: headers)!.text())!
		pnum++
	}
}

struct SteamcommunityUser {
	Steamcommunity
}

fn (mut x SteamcommunityUser) items() ! {
	if x.config('metadata').truthy() {
		items_children(mut x)!
		return
	}

	uid, typ := x.group(0), x.group(1)
	profile := x.extract_profile('${x.root}/${uid}/') or {
		x.log.warning("Failed to extract data of user '${uid}' (${exception.name(err)}: ${err.msg()})")
		value.new_dict()
	}

	kw := x.kwdict
	kw.set('section', if typ == 'images' { 'artwork' } else { typ })
	kw.set('creator', profile.get('personaname'))
	kw.set('creator_id', uid.all_after('/'))
	kw.set('creator_sid', profile.get('steamid'))

	items_wall(mut x, 'href="https://steamcommunity.com', 12)!
}

fn (mut x SteamcommunityUser) extract_profile(url string) !Value {
	page := x.request(url)!.text()
	data := text.extr(page, 'g_rgProfileData = {', '};')
	return util.json_loads('{' + data + '}')!
}

fn (mut x SteamcommunityUser) extract_item(item string) !Value {
	mut extr := text.extract_from(item)
	path := if end := item.index('"') { item[..end] } else { value.slice(item, 0, -1) }
	data := value.new_dict()
	data.set('post_url', x.root + path)
	appid := extr.get('data-appid="', '"')
	data.set('game_appid', appid)
	data.set('file_id', extr.get('data-publishedfileid="', '"'))
	url := extr.get("url('", "'")
	data.set('url', url)
	data.set(x.kw_key, text.strip(text.unescape(extr.get('<q class="ellipsis">', '<'))))
	data.set('extension', 'jpg')

	if url == '' {
		data.set('url', text.unescape(extr.get(' src="', '"')))
	}
	data.set('game', x.game(appid)!)
	return data
}

fn (mut x SteamcommunityUser) pagination(per_page int, emit EmitPage) ! {
	uid, typ := x.group(0), x.group(1)
	x.kw_key = if typ == 'screenshots' { 'description' } else { 'title' }

	url := '${x.root}/${uid}/${typ}/screenshots'
	query := text.parse_query(x.group(2))
	mut pnum := text.parse_int(query.get('p'), 1)

	data := value.dict({
		'appid':        v('0')
		'p':            value.none_
		'privacy':      v('30')
		'content':      v('1')
		'browsefilter': v('myfiles')
		'sort':         v('newestfirst')
		'view':         v('imagewall')
	})
	data.update(query)
	headers := {
		'Accept':              'text/javascript, text/html, application/xml, text/xml, */*'
		'X-Requested-With':    'XMLHttpRequest'
		'X-Prototype-Version': '1.7'
		'Origin':              x.root
		'Referer':             text.ensure_http_scheme(x.url)
		'Sec-Fetch-Dest':      'empty'
		'Sec-Fetch-Mode':      'cors'
		'Sec-Fetch-Site':      'same-origin'
	}

	for {
		data.set('p', pnum)
		emit(x.request(url, method: 'POST', headers: headers, data: data)!.text())!
		pnum++
	}
}
