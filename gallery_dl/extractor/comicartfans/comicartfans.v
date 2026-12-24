// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.comicartfans.com/
module comicartfans

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?i)(?:https?://)?(?:www\.)?comicartfans\.com'

// site is what the classes have in common.
const site = Class{
	category: 'comicartfans'
	parent:   true
	root:     'https://www.comicartfans.com'
	browser:  'chrome'
}

pub const classes = [
	Class{
		...site
		name:          'ComicartfansArtworkExtractor'
		subcategory:   'artwork'
		directory_fmt: ['{category}', '{owner}']
		filename_fmt:  '{id}{num:?_//} {title}.{extension}'
		archive_fmt:   '{id}_{num}'
		pattern:       base_pattern + r'/gallerypiece\.asp\?piece=(\d+)'
		example:       'https://www.comicartfans.com/gallerypiece.asp?piece=12345'
		new:           fn () Site {
			return &ComicartfansArtwork{}
		}
	},
	Class{
		...site
		name:        'ComicartfansGalleryExtractor'
		subcategory: 'gallery'
		pattern:     base_pattern + r'/gallerydetail(?:search)?\.asp\?([^#]+)'
		example:     'https://www.comicartfans.com/gallerydetail.asp?gcat=12345'
		new:         fn () Site {
			return &ComicartfansGallery{}
		}
	},
	Class{
		...site
		name:        'ComicartfansSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/searchresult\.asp\?([^#]+)'
		example:     'https://www.comicartfans.com/searchresult.asp?QUERY'
		new:         fn () Site {
			return &ComicartfansSearch{}
		}
	},
	Class{
		...site
		name:        'ComicartfansArtistExtractor'
		subcategory: 'artist'
		pattern:     base_pattern + r'/comic-artists/([^/?#]+)\.asp'
		example:     'https://www.comicartfans.com/comic-artists/ARTIST.asp'
		new:         fn () Site {
			return &ComicartfansArtist{}
		}
	},
]

// WorksSite is a site whose items() is works_items().
interface WorksSite {
	Site
mut:
	works(emit Emit) !
}

// Comicartfans is the base of the comicartfans extractors.
struct Comicartfans {
	extractor.Extractor
mut:
	page_start int = 1
	per_page   int = 54
}

fn works_items(mut s WorksSite) ! {
	mut x := s.base()
	data := value.dict({
		'_extractor': v('ComicartfansArtworkExtractor')
	})
	base := x.root + '/'

	s.works(fn [mut x, data, base] (path Value) ! {
		x.yield_queue(base + path.str(), data)!
	})!
}

fn (mut x Comicartfans) skip_children(num int) !int {
	pages := num / x.per_page
	x.page_start += pages
	return pages * x.per_page
}

fn (mut x Comicartfans) pagination(url string, params Value, emit Emit) ! {
	mut pnum := i64(x.page_start)
	if params.has('pm') {
		pnum += text.parse_int(params.get('pm'), 1) - 1
	}

	needle := '<div class="card-thumbnail">\n                    <a href="'
	for {
		params.set('pm', pnum)
		page := x.request(url, params: params)!.text()

		for path in text.extract_iter(page, needle, '"') {
			emit(v(path))!
		}

		pos := page.index('>Next &raquo;') or { break }
		if page[if pos < 2 { page.len + pos - 2 } else { pos - 2 }] in [`"`, `#`] {
			break
		}
		pnum++
	}
}

struct ComicartfansArtwork {
	Comicartfans
}

fn (mut x ComicartfansArtwork) items() ! {
	iid := x.group(0)
	url := '${x.root}/gallerypiece.asp?piece=${iid}'
	mut extr := text.extract_from(x.request(url, encoding: 'utf-8')!.text())

	work := new_dict()
	work.set('id', text.parse_int(iid))
	work.set('views', text.parse_int(extr.get('id="likecount-load">', '&')))
	work.set('comments', text.parse_int(extr.get('-&nbsp;', '&')))
	work.set('likes', text.parse_int(extr.get('-&nbsp;', '&')))
	file_url := extr.get('<img src="', '"')
	work.set('file_url', file_url)
	additional := extr.get('>Additional Images</h5>', '<div style="clear: both;"></div>')
	_, _, location := text.rpartition(extr.get('<b>Location:</b>', '</a>'), '>')
	work.set('location', text.unescape(location))
	work.set('title', text.unescape(text.strip(extr.get('<b>Title:</b>', '<'))))
	mut artists := []string{}
	for i, name in text.split_html(extr.get('<b>Artist:</b>', '<br>').replace('&nbsp;', ' ')) {
		if i % 2 == 0 {
			artists << name
		}
	}
	work.set('artist', artists)
	work.set('media_type', text.lstrip(extr.get('<b>Media Type:</b>', '<')))
	work.set('art_type', text.lstrip(extr.get('<b>Art Type:</b>', '<')))
	work.set('sale_status', text.lstrip(extr.get('<b>For Sale Status:</b>', '<')))
	work.set('date', dt.parse(text.lstrip(extr.get('<b>Added to Site:</b>', '<')), '%m/%d/%Y'))
	work.set('description', text.unescape(text.strip(extr.get('content description-box">',
		'</div>'))))
	work.set('owner_id', text.parse_int(extr.get('>\n<a href="gallerydetail.asp?gcat=', '"')))
	work.set('owner', text.strip(text.unescape(extr.get('>', '<').replace('&nbsp;', ' '))))
	work.set('owner_date', dt.parse(text.lstrip(extr.get('<b>Member Since:</b>', '<')), '%B&nbsp;%Y'))
	work.set('owner_website', extr.get("<b>Website:</b>	<a href='", "'"))
	work.set('owner_country', text.capitalize(text.extr(extr.get('<b>Country:</b>', '"'), '>', '<')))

	mut files := []string{}
	if additional != '' {
		files = additional.split('<a href="')
		work.set('count', files.len)
		files.delete(0)
	} else {
		work.set('count', 1)
	}

	x.yield_directory(work)!

	work.set('num', if files.len > 0 { 1 } else { 0 })
	// 403 Forbidden
	work.set('_http_headers', {
		'User-Agent': util.useragent_chrome
	})
	text.nameext_from_url(file_url, work)
	x.yield_url(file_url, work)!

	for i, file in files {
		work.set('num', i + 2)
		work.set('title', text.unescape(text.extr(file, 'data-caption="', '"')))
		// without a quote, this is all but the last character
		file_url2 := if end := file.index('"') { file[..end] } else { value.slice(file, 0, -1) }
		text.nameext_from_url(file_url2, work)
		x.yield_url(file_url2, work)!
	}
}

struct ComicartfansGallery {
	Comicartfans
}

fn (mut x ComicartfansGallery) items() ! {
	works_items(mut x)!
}

fn (mut x ComicartfansGallery) works(emit Emit) ! {
	url := x.root + '/gallerydetailsearch.asp'
	params := text.parse_query(x.group(0))
	if !params.has('order') {
		params.set('order', 'Date')
	}
	x.pagination(url, params, emit)!
}

struct ComicartfansSearch {
	Comicartfans
}

fn (mut x ComicartfansSearch) items() ! {
	works_items(mut x)!
}

fn (mut x ComicartfansSearch) works(emit Emit) ! {
	url := x.root + '/searchresult.asp'
	params := text.parse_query(x.group(0))
	x.kwdict.set('search_tags', params.get('txtSearch').or_(params.get_or('txtsearch', '')))
	x.pagination(url, params, emit)!
}

struct ComicartfansArtist {
	Comicartfans
}

fn (mut x ComicartfansArtist) items() ! {
	works_items(mut x)!
}

fn (mut x ComicartfansArtist) works(emit Emit) ! {
	artist := text.unquote(x.group(0)).replace('_', ' ')
	x.kwdict.set('search_tags', artist)
	url := x.root + '/searchresult.asp'
	params := v({
		'txtSearch': artist
	})
	x.pagination(url, params, emit)!
}
