// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://artfight.net/
module artfight

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?artfight\.net'

// site is what the classes have in common.
const site = Class{
	category:         'artfight'
	filename_fmt:     '{id}_{num}_{title}.{extension}'
	root:             'https://artfight.net'
	cookies_domain:   '.artfight.net'
	tls12:            false
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:           'ArtfightUserExtractor'
		subcategory:    'user'
		directory_fmt:  ['{category}', '{artist}', '{type!c}s']
		archive_fmt:    '{id}_{num}'
		cookies_domain: ''
		no_cookies:     true
		dispatch:       true
		pattern:        base_pattern + '/~([^/?#]+)\$'
		example:        'https://artfight.net/~USER'
		new:            fn () Site {
			return &User{}
		}
	},
	Class{
		...site
		name:          'ArtfightCharactersExtractor'
		subcategory:   'characters'
		directory_fmt: ['{category}', '{username}', 'Characters']
		archive_fmt:   'c{id}_{num}'
		pattern:       base_pattern + '/~([^/?#]+)/characters'
		example:       'https://artfight.net/~USER/characters'
		new:           fn () Site {
			return &Listing{}
		}
	},
	Class{
		...site
		name:          'ArtfightAttacksExtractor'
		subcategory:   'attacks'
		directory_fmt: ['{category}', '{username}', 'Attacks']
		archive_fmt:   'a{id}_{num}'
		pattern:       base_pattern + '/~([^/?#]+)/attacks'
		example:       'https://artfight.net/~USER/attacks'
		new:           fn () Site {
			return &Listing{}
		}
	},
	Class{
		...site
		name:          'ArtfightDefensesExtractor'
		subcategory:   'defenses'
		directory_fmt: ['{category}', '{username}Defenses']
		archive_fmt:   'd{id}_{num}'
		pattern:       base_pattern + '/~([^/?#]+)/defenses'
		example:       'https://artfight.net/~USER/defenses'
		new:           fn () Site {
			return &Listing{}
		}
	},
	Class{
		...site
		name:          'ArtfightPostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{artist}', '{type!c}s']
		archive_fmt:   '{id}_{num}'
		pattern:       base_pattern + r'(/(?:character|attack)/\d+(?:\.[^/?#]+)?)'
		example:       'https://artfight.net/attack/12345.SLUG'
		new:           fn () Site {
			return &Post{}
		}
	},
	Class{
		...site
		name:          'ArtfightAssetsExtractor'
		subcategory:   'assets'
		directory_fmt: ['{category}', 'Art Assets']
		filename_fmt:  '{num:>03}_{filename}.{extension}'
		archive_fmt:   'art_assets/{filename}'
		pattern:       base_pattern + '/info/art-assets'
		example:       'https://artfight.net/info/art-assets'
		new:           fn () Site {
			return &Assets{}
		}
	},
]

const find_images = re.re(r'<img [^>]*src="([^"]+)')

// Artfight is the base of the artfight extractors.
struct Artfight {
	extractor.Extractor
}

// post_items sends the files of a post: the loop of upstream's items().
fn (mut x Artfight) post_items(post_url string) ! {
	post, files := x.extract(post_url) or {
		x.log.traceback(err)
		x.log.warning("Failed to process '${post_url}' (${exception.name(err)}: ${err.msg()})")
		return
	}

	x.yield_directory(post)!
	for i, url in files {
		post.set('num', i + 1)
		text.nameext_from_url(url, post)
		x.yield_url(url, post)!
	}
}

fn (mut x Artfight) extract(url string) !(Value, []string) {
	mut extr := text.extract_from(x.request(url)!.text())
	parts := text.rsplit(url, '/', 2)
	typ, name := parts[1], parts[2]
	title, _, artist := text.rpartition(extr.get(' title="', '"'), ' by ')

	post := new_dict()
	post.set('page_url', url)
	// without a '.', upstream's name[:name.rfind(".")] leaves out the last digit
	post.set('id', if pos := name.last_index('.') { name[..pos] } else { value.slice(name, 0, -1) })
	post.set('type', typ)
	post.set('title', text.unescape(title))
	post.set('artist', text.unescape(artist))

	mut date := ''
	mut imgs := ''
	mut dscr := ''
	if typ == 'attack' {
		date = extr.get('>On: </strong>', '<')
		imgs = extr.get('<!-- Attack main image -->', '<!--')
		dscr = extr.get('description -->', '<!--')
		post.set('from', text.remove_html(extr.get('>From:</td>', '</tr>')))
		post.set('to', text.remove_html(extr.get('>To:</td>', '</tr>')))
		post.set('team', text.remove_html(extr.get('>Team:</td>', '</tr>')))
	} else {
		date = extr.get('>Created: </strong>', '<')
		imgs = extr.get('<!-- Character main image -->', '<!--')
		dscr = extr.get('description -->', '<!--')
		post.set('tags', text.split_html(extr.get('>Tags<', '</div>'))#[1..])
	}

	mut files := []string{}
	for i, file in text.extract_iter(imgs, '<a target="_blank" href="', '"') {
		if i % 2 == 0 {
			files << file
		}
	}
	post.set('description', description(dscr))
	post.set('date', dt.parse(date, '%d %B %Y %I:%M:%S %p'))
	post.set('count', files.len)
	return post, files
}

// description is dscr[dscr.find('class="fr-view">')+16:dscr.rfind("</div>\n", 0, -12)].
fn description(dscr string) string {
	body := if end := value.slice(dscr, 0, -12).last_index('</div>\n') {
		dscr[..end]
	} else {
		value.slice(dscr, 0, -1)
	}
	if pos := dscr.index('class="fr-view">') {
		return body#[pos + 16..]
	}
	return value.slice(body, 15)
}

struct User {
	Artfight
}

fn (mut x User) items() ! {
	base := '${x.root}/~${x.group(0)}/'
	x.dispatch_extractors([
		['ArtfightCharactersExtractor', base + 'characters'],
		['ArtfightAttacksExtractor', base + 'attacks'],
		['ArtfightDefensesExtractor', base + 'defenses'],
	],
		default: ['characters', 'attacks', 'defenses']
	)!
}

// Listing is for the characters, attacks, or defenses of a user.
struct Listing {
	Artfight
	per_page int = 30
mut:
	page_start int = 1
	offset     int
}

fn (mut x Listing) items() ! {
	x.posts(fn [mut x] (post_url Value) ! {
		if x.offset > 0 {
			x.offset--
			return
		}
		x.post_items(post_url.str())!
	})!
}

fn (mut x Listing) skip_posts(num int) !int {
	x.page_start += num / x.per_page
	x.offset = num % x.per_page
	return num
}

fn (mut x Listing) posts(emit Emit) ! {
	user := x.group(0)
	cat := x.cls.subcategory
	mut url := '${x.root}/~${user}/${cat}?page=${x.page_start}'
	begin := 'class="profile-${cat}-body'
	end := 'class="d-flex justify-content-center'
	x.kwdict.set('username', text.unquote(user))

	for {
		page := x.request(url)!.text()

		items := text.extr(page, begin, end)
		for post_url in text.extract_iter(items, '<a href="', '"') {
			emit(v(post_url))!
		}

		link := text.iextr(page, 'rel="next"', '<', '>')
		url = text.extr(link, 'href="', '"')
		if url == '' {
			break
		}
		url = text.unescape(url)
	}
}

struct Post {
	Artfight
}

fn (mut x Post) items() ! {
	x.kwdict.set('username', '')
	x.post_items(x.root + x.group(0))!
}

struct Assets {
	Artfight
}

fn (mut x Assets) items() ! {
	page_url := x.root + '/info/art-assets'
	page := x.request(page_url)!.text()
	mut extr := text.extract_from(page)
	urls := util.unique(find_images.findall(page))

	data := new_dict()
	data.set('id', 0)
	data.set('count', urls.len)
	data.set('title', text.unescape(extr.get('<h1>', '<')))
	data.set('date', dt.parse(extr.get('</a></strong>, ', '<'), '%d %B %Y %I:%M:%S %p'))
	data.set('page_url', page_url)

	x.yield_directory(data)!
	for i, url in urls {
		data.set('num', i + 1)
		data.set('file', url)
		text.nameext_from_url(url, data)
		x.yield_url(url, data)!
	}
}
