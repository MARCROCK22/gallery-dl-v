// Copyright 2016-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Collection of extractors for various imagehosts
module imagehosts

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.http
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Value, v }

// site is what the classes have in common.
const site = Class{
	basecategory: 'imagehost'
	parent:       true
	archive_fmt:  '{token}'
}

pub const classes = [
	Class{
		...site
		name:        'ImxtoImageExtractor'
		category:    'imxto'
		subcategory: 'image'
		pattern:     r'(?:https?://)?(?:www\.)?((?:imx\.to|img\.yt)/(?:i/|img-)(\w+)(\.html)?)'
		example:     'https://imx.to/i/ID'
		new:         fn () Site {
			return &ImxtoImage{
				Imagehost: Imagehost{
					form:     .simple
					encoding: 'utf-8'
				}
			}
		}
	},
	Class{
		...site
		name:        'ImxtoGalleryExtractor'
		category:    'imxto'
		subcategory: 'gallery'
		pattern:     r'(?:https?://)?(?:www\.)?(imx\.to/g/([^/?#]+))'
		example:     'https://imx.to/g/ID'
		new:         fn () Site {
			return &ImxtoGallery{}
		}
	},
	Class{
		...site
		name:        'ImxtwImageExtractor'
		category:    'imxtw'
		subcategory: 'image'
		pattern:     r'(?:https?://)?(?:www\.)?(imx\.(?:bz|tw)/(\w+))'
		example:     'https://imx.bz/ID'
		new:         fn () Site {
			return &ImxtwImage{
				Imagehost: Imagehost{
					form: .complex
				}
			}
		}
	},
	Class{
		...site
		name:        'AcidimgImageExtractor'
		category:    'acidimg'
		subcategory: 'image'
		pattern:     r'(?:https?://)?((?:www\.)?acidimg\.cc/img-([a-z0-9]+)\.html)'
		example:     'https://acidimg.cc/img-abc123.html'
		new:         fn () Site {
			return &AcidimgImage{
				Imagehost: Imagehost{
					form:     .simple
					encoding: 'utf-8'
				}
			}
		}
	},
	Class{
		...site
		name:        'ImagevenueImageExtractor'
		category:    'imagevenue'
		subcategory: 'image'
		pattern:     r'(?:https?://)?((?:www|img\d+)\.imagevenue\.com/([A-Z0-9]{8,10}|view/.*|img\.php\?.*))'
		example:     'https://www.imagevenue.com/ME123456789'
		new:         fn () Site {
			return &ImagevenueImage{}
		}
	},
	Class{
		...site
		name:        'ImagetwistImageExtractor'
		category:    'imagetwist'
		subcategory: 'image'
		pattern:     r'(?:https?://)?((?:www\.|phun\.)?image(?:twist|haha)\.com/([a-z0-9]{12}))'
		example:     'https://imagetwist.com/123456abcdef/NAME.EXT'
		new:         fn () Site {
			return &ImagetwistImage{}
		}
	},
	Class{
		...site
		name:        'ImagetwistGalleryExtractor'
		category:    'imagetwist'
		subcategory: 'gallery'
		pattern:     r'(?:https?://)?((?:www\.|phun\.)?image(?:twist|haha)\.com/(p/[^/?#]+/(\d+)|\?[^#]*\bfld_id=\d+[^#]*&page=\d+))'
		example:     'https://imagetwist.com/p/USER/12345/TITLE'
		new:         fn () Site {
			return &ImagetwistGallery{}
		}
	},
	Class{
		...site
		name:        'ImgadultImageExtractor'
		category:    'imgadult'
		subcategory: 'image'
		pattern:     r'(?:https?://)?((?:www\.)?imgadult\.com/img-([0-9a-f]+)\.html)'
		example:     'https://imgadult.com/img-0123456789abc.html'
		new:         fn () Site {
			return &ImgadultImage{}
		}
	},
	Class{
		...site
		name:        'ImgspiceImageExtractor'
		category:    'imgspice'
		subcategory: 'image'
		pattern:     r'(?:https?://)?((?:www\.)?imgspice\.com/([^/?#]+))'
		example:     'https://imgspice.com/ID/NAME.EXT.html'
		new:         fn () Site {
			return &ImgspiceImage{}
		}
	},
	Class{
		...site
		name:        'PixhostImageExtractor'
		category:    'pixhost'
		subcategory: 'image'
		root:        'https://pixhost.cc'
		pattern:     r'(?:https?://)?(?:www\.)?pixhost\.(?:cc|to|org)(/show/\d+/(\d+)_[^/?#]+)'
		example:     'https://pixhost.cc/show/123/12345_NAME.EXT'
		new:         fn () Site {
			return &PixhostImage{}
		}
	},
	Class{
		...site
		name:        'PixhostGalleryExtractor'
		category:    'pixhost'
		subcategory: 'gallery'
		root:        'https://pixhost.cc'
		pattern:     r'(?:https?://)?(?:www\.)?pixhost\.(?:cc|to|org)(/gallery/([^/?#]+))'
		example:     'https://pixhost.cc/gallery/ID'
		new:         fn () Site {
			return &PixhostGallery{}
		}
	},
	Class{
		...site
		name:        'PostimgImageExtractor'
		category:    'postimg'
		subcategory: 'image'
		root:        'https://postimg.cc'
		pattern:     r'(?:https?://)?(?:www\.)?(?:postim(?:ages|g)|pixxxels)\.(?:cc|org)(/(?!gallery/)(?:image/)?([^/?#]+)/?)'
		example:     'https://postimg.cc/ID'
		new:         fn () Site {
			return &PostimgImage{}
		}
	},
	Class{
		...site
		name:        'PostimgGalleryExtractor'
		category:    'postimg'
		subcategory: 'gallery'
		root:        'https://postimg.cc'
		pattern:     r'(?:https?://)?(?:www\.)?(?:postim(?:ages|g)|pixxxels)\.(?:cc|org)(/gallery/([^/?#]+))'
		example:     'https://postimg.cc/gallery/ID'
		new:         fn () Site {
			return &PostimgGallery{}
		}
	},
	Class{
		...site
		name:        'TurboimagehostImageExtractor'
		category:    'turboimagehost'
		subcategory: 'image'
		pattern:     r'(?:https?://)?((?:www\.)?turboimagehost\.com/p/(\d+)/[^/?#]+\.html)'
		example:     'https://www.turboimagehost.com/p/12345/NAME.EXT.html'
		new:         fn () Site {
			return &TurboimagehostImage{}
		}
	},
	Class{
		...site
		name:        'TurboimagehostGalleryExtractor'
		category:    'turboimagehost'
		subcategory: 'gallery'
		pattern:     r'(?:https?://)?((?:www\.)?turboimagehost\.com/album/(\d+)/([^/?#]*))'
		example:     'https://www.turboimagehost.com/album/12345/GALLERY_NAME'
		new:         fn () Site {
			return &TurboimagehostGallery{}
		}
	},
	Class{
		...site
		name:        'ViprImageExtractor'
		category:    'vipr'
		subcategory: 'image'
		pattern:     r'(?:https?://)?(vipr\.im/(\w+))'
		example:     'https://vipr.im/abc123.html'
		new:         fn () Site {
			return &ViprImage{}
		}
	},
	Class{
		...site
		name:        'ImgclickImageExtractor'
		category:    'imgclick'
		subcategory: 'image'
		pattern:     r'(?:https?://)?((?:www\.)?imgclick\.net/([^/?#]+))'
		example:     'http://imgclick.net/abc123/NAME.EXT.html'
		new:         fn () Site {
			return &ImgclickImage{
				Imagehost: Imagehost{
					form: .complex
				}
			}
		}
	},
	Class{
		...site
		name:        'FappicImageExtractor'
		category:    'fappic'
		subcategory: 'image'
		pattern:     r'(?:https?://)?(?:www\.|img\d+\.)?fappic\.com/(?:i/\d+/())?(\w{10,})(?:/|\.)\w+'
		example:     'https://fappic.com/abcde12345/NAME.EXT'
		new:         fn () Site {
			return &FappicImage{}
		}
	},
	Class{
		...site
		name:        'FastpicImageExtractor'
		category:    'fastpic'
		subcategory: 'image'
		pattern:     r'(?:https?://)?((?:www\.)?fastpic\.org/view/\d+/\d+/\d+/(\w{10,})\.[\w\.]+)'
		example:     'https://fastpic.org/view/1/2000/1000/abcde12345.EXT.html'
		new:         fn () Site {
			return &FastpicImage{}
		}
	},
	Class{
		...site
		name:        'PicstateImageExtractor'
		category:    'picstate'
		subcategory: 'image'
		pattern:     r'(?:https?://)?((?:www\.)?picstate\.com/view/full/([^/?#]+))'
		example:     'https://picstate.com/view/full/123'
		new:         fn () Site {
			return &PicstateImage{}
		}
	},
	Class{
		...site
		name:        'ImgdriveImageExtractor'
		category:    'imgdrive'
		subcategory: 'image'
		pattern:     r'(?:https?://)?(?:www\.)?(img(drive|taxi|wallet)\.(?:com|net)/img-(\w+)\.html)'
		example:     'https://imgdrive.net/img-0123456789abc.html'
		new:         fn () Site {
			return &ImgdriveImage{}
		}
	},
	Class{
		...site
		name:        'SilverpicImageExtractor'
		category:    'silverpic'
		subcategory: 'image'
		root:        'https://silverpic.net'
		pattern:     r'(?:https?://)?(?:www\.)?silverpic\.(?:net|com)(/([a-z0-9]{10,})/[\S]+\.html)'
		example:     'https://silverpic.net/a1b2c3d4f5g6/NAME.EXT.html'
		new:         fn () Site {
			return &SilverpicImage{
				Imagehost: Imagehost{
					form: .complex
				}
			}
		}
	},
	Class{
		...site
		name:        'ImgpvImageExtractor'
		category:    'imgpv'
		subcategory: 'image'
		root:        'https://imgpv.com'
		pattern:     r'(?:https?://)?(?:www\.)?imgpv\.com(/([a-z0-9]{10,})/[\S]+\.html)'
		example:     'https://www.imgpv.com/a1b2c3d4f5g6/NAME.EXT.html'
		new:         fn () Site {
			return &ImgpvImage{}
		}
	},
]

// Form is what is sent to get to the page with the image: upstream's _params.
enum Form {
	none_
	simple
	complex
}

// ImagehostSite is a site whose items() is image_items().
interface ImagehostSite {
	Site
mut:
	page_url string
	token    string
	params   Value
	encoding string
	// request_cookies are the cookies of the request: upstream's _cookies.
	request_cookies() !http.CookieMap
	// get_info finds image-url and string to get filename from.
	get_info(page string) !(Value, Value)
	// metadata returns additional metadata.
	metadata(page string) !Value
	// validator is a function for '_http_validate', or None.
	validator() Value
}

// Imagehost is embedded in the structs of single-image extractors for various imagehosts.
struct Imagehost {
	extractor.Extractor
	form Form
mut:
	page_url string
	token    string
	params   Value
	encoding string
}

fn (mut x Imagehost) setup() ! {
	x.page_url = (if x.root != '' { x.root } else { 'https://' }) + x.group(0)
	x.token = x.group(1)

	x.params = match x.form {
		.none_ {
			value.none_
		}
		.simple {
			v({
				'imgContinue': 'Continue+to+image+...+'
			})
		}
		.complex {
			v({
				'op':   'view'
				'id':   x.token
				'pre':  '1'
				'adb':  '1'
				'next': 'Continue+to+image+...+'
			})
		}
	}
}

fn image_items(mut s ImagehostSite) ! {
	mut x := s.base()
	page := x.request(s.page_url,
		method:   if s.params.truthy() { 'POST' } else { 'GET' }
		data:     s.params
		cookies:  s.request_cookies()!
		encoding: s.encoding
	)!.text()

	image, filename := s.get_info(page)!
	if !image.truthy() {
		return
	}
	mut url := image.str()

	data := if filename.truthy() {
		text.nameext_from_name(filename.str())
	} else {
		text.nameext_from_url(url)
	}
	if filename.truthy() && !data.get('extension').truthy() {
		data.set('extension', text.ext_from_url(url))
	}
	data.set('token', s.token)
	data.set('post_url', s.page_url)
	data.set('_http_headers', v({
		'Referer': s.page_url
	}))

	data.update(s.metadata(page)!)

	if url.starts_with('http:') {
		url = 'https:' + url[5..]
	}
	validate := s.validator()
	if !validate.is_none() {
		data.set('_http_validate', validate)
	}

	x.yield_directory(data)!
	x.yield_url(url, data)!
}

fn (mut x Imagehost) request_cookies() !http.CookieMap {
	return map[string]string{}
}

fn (mut x Imagehost) metadata(page string) !Value {
	return value.none_
}

fn (mut x Imagehost) validator() Value {
	return value.none_
}

fn (x &Imagehost) not_found() IError {
	return exception.not_found(x.cls.subcategory)
}

// PageCookies are the cookies of a response, for the cache.
struct PageCookies {
	jar &http.CookieJar
}

pub fn (c PageCookies) str() string {
	return '<RequestsCookieJar[]>'
}

pub fn (c PageCookies) attr(name string) ?Value {
	return none
}

// page_cookies are the cookies that a first request for the page sets. All sites that need them share
// one entry of the cache, because upstream's functions have the same name.
fn (mut x Imagehost) page_cookies() !http.CookieMap {
	cached := x.cache('imagehosts._cookies', fn [mut x] () !Value {
		return value.object(PageCookies{x.request(x.page_url)!.cookies})
	}, exp: 3 * 3600)!
	if obj := cached.as_object() {
		if obj is PageCookies {
			return obj.jar
		}
	}
	return map[string]string{}
}

// extract is text.extract(), with None for a text that is not there.
fn extract(page string, begin string, end string, pos ...int) (Value, int) {
	start := pos[0] or { 0 }
	res, next := text.extract(page, begin, end, start)
	if next == start {
		return value.none_, start
	}
	return v(res), next
}

// unescape is text.unescape(), which fails for None.
fn unescape(x Value) !Value {
	if x.is_none() {
		return value.new_error('TypeError', "argument of type 'NoneType' is not iterable")
	}
	return v(text.unescape(x.str()))
}

// find is Python's page.index(sub).
fn find(page string, sub string) !int {
	return page.index(sub) or { return value.new_error('ValueError', 'substring not found') }
}

struct ImxtoImage {
	Imagehost
mut:
	file_url string
}

fn (mut x ImxtoImage) setup() ! {
	x.Imagehost.setup()!
	if x.page_url.contains('/img-') {
		x.page_url = x.page_url.replace('img.yt', 'imx.to')
	}
}

fn (mut x ImxtoImage) items() ! {
	image_items(mut x)!
}

fn (mut x ImxtoImage) get_info(page string) !(Value, Value) {
	mut img := ''
	for needle in [
		'<a class="img-photo" href="',
		'<div style="text-align:center;"><a href="',
		'class="img-center"><a href="',
		'class="centred img-full" src="',
	] {
		img = text.extr(page, needle, '>')
		if img != '' {
			break
		}
	}
	if img == '' {
		return x.not_found()
	}

	x.file_url = if end := img.index('"') { img[..end] } else { value.slice(img, 0, -1) }
	mut filename := text.extr(img, ' title="', '"')
	if filename == '' {
		filename = text.extr(img, ' alt="', '"')
	}
	return v(x.file_url), v(filename)
}

fn (mut x ImxtoImage) metadata(page string) !Value {
	mut extr := text.extract_from(page, pos: find(page, 'class="img-meta')!)
	size := extr.get('<b>', '<')
	width, _, height := text.partition(extr.get('<b>', ' px<'), '&times;')

	date := x.file_date() or {
		x.log.traceback(err)
		dt.none_
	}

	return value.dict({
		'size':   v(text.parse_bytes(value.slice(size.replace(' ', ''), 0, -1)))
		'width':  v(text.parse_int(width))
		'height': v(text.parse_int(height))
		'hash':   v(extr.get('<b>', '<'))
		'date':   v(date)
	})
}

// file_date is the date in the path of the file: https://i.imx.to/i/2020/02/09/21fc9e.jpg
fn (x &ImxtoImage) file_date() !value.DateTime {
	parts := text.rsplit(x.file_url, '/', 4)
	if parts.len != 5 {
		return value.new_error('ValueError', 'not enough values to unpack (expected 5, got ${parts.len})')
	}
	return dt.datetime(int(v(parts[1]).to_int()!.int()), int(v(parts[2]).to_int()!.int()),
		int(v(parts[3]).to_int()!.int()))!
}

struct ImxtoGallery {
	Imagehost
}

fn (mut x ImxtoGallery) items() ! {
	mut page := x.request(x.page_url)!.text()
	title, pos := extract(page, 'class="gal-title', '<')
	data := v({
		'_extractor': 'ImxtoImageExtractor'
		'title':      text.strip(text.unescape(after_tag(title.as_str('find')!)))
	})

	mut num := 1
	for {
		for url in text.extract_iter(page, '<a href=', ' ', pos) {
			if url.contains('/i/') {
				x.yield_queue(url.trim('"\''), data)!
			}
		}

		if !page.contains(' rel="next"') {
			break
		}

		num++
		page = x.request(x.page_url,
			params: v({
				'page': v(num)
			})
		)!.text()
	}
}

// after_tag is what follows the first '>', or all of it.
fn after_tag(s string) string {
	return s[(s.index('>') or { -1 }) + 1..]
}

struct ImxtwImage {
	Imagehost
}

fn (mut x ImxtwImage) items() ! {
	image_items(mut x)!
}

fn (mut x ImxtwImage) get_info(page string) !(Value, Value) {
	url, pos := extract(page, '<br><img src="', '"')
	alt, _ := extract(page, ' alt="', '"', pos)
	return url, alt
}

struct AcidimgImage {
	Imagehost
}

fn (mut x AcidimgImage) items() ! {
	image_items(mut x)!
}

fn (mut x AcidimgImage) get_info(page string) !(Value, Value) {
	mut url, mut pos := extract(page, "<img class='centred' src='", "'")
	if !url.truthy() {
		url, pos = extract(page, '<img class="centred" src="', '"')
		if !url.truthy() {
			return x.not_found()
		}
	}

	mut filename, end := extract(page, "alt='", "'", pos)
	if !filename.truthy() {
		filename, _ = extract(page, 'alt="', '"', end)
	}

	return url, filename
}

struct ImagevenueImage {
	Imagehost
}

fn (mut x ImagevenueImage) items() ! {
	image_items(mut x)!
}

fn (mut x ImagevenueImage) request_cookies() !http.CookieMap {
	return x.page_cookies()!
}

fn (mut x ImagevenueImage) get_info(page string) !(Value, Value) {
	start := page.index('class="card-body') or { return x.not_found() }

	mut url, mut pos := extract(page, '<img src="', '"', start)
	if url.as_str('endswith')!.ends_with('/loader.svg') {
		url, pos = extract(page, '<img src="', '"', pos)
	}
	filename, _ := extract(page, 'alt="', '"', pos)
	return url, unescape(filename)!
}

fn (mut x ImagevenueImage) validator() Value {
	return value.func('_validate', fn (args []Value) !Value {
		headers := args[0].get('headers')
		return v(!(headers.get('content-length') == v('14396')
			&& headers.get('content-type') == v('image/jpeg')
			&& headers.get('last-modified') == v('Mon, 04 May 2020 07:19:52 GMT')))
	})
}

struct ImagetwistImage {
	Imagehost
}

fn (mut x ImagetwistImage) items() ! {
	image_items(mut x)!
}

fn (mut x ImagetwistImage) request_cookies() !http.CookieMap {
	return x.page_cookies()!
}

fn (mut x ImagetwistImage) get_info(page string) !(Value, Value) {
	start := (page.index('</header>') or { -1 }) + 1
	url, pos := extract(page, '<img src="', '"', start)
	if url.is_none() || url.s.starts_with('/imgs/') || page.contains('class="it-missing') {
		return x.not_found()
	}
	filename, _ := extract(page, ' alt="', '"', pos)
	return url, filename
}

struct ImagetwistGallery {
	Imagehost
}

fn (mut x ImagetwistGallery) items() ! {
	root := text.root_from_url(x.page_url)
	mut page := x.request(x.page_url)!.text()

	mut extr := text.extract_from(page)
	title := extr.get('id="it-gallery-title"', '<')
	data := v({
		'_extractor':    'ImagetwistImageExtractor'
		'gallery_title': text.unescape(after_tag(title))
		'gallery_id':    if x.group(2) != '' { x.group(2) } else { extr.get('&amp;fld_id=', '&') }
	})

	for {
		for url in text.extract_iter(page, 'class="it-pg__card" href="', '"') {
			x.yield_queue(url, data)!
		}

		next := text.extr(page, 'rel="next" href="', '"')
		if next == '' {
			break
		}
		page = x.request(root + text.unescape(next))!.text()
	}
}

struct ImgadultImage {
	Imagehost
}

fn (mut x ImgadultImage) items() ! {
	image_items(mut x)!
}

fn (mut x ImgadultImage) request_cookies() !http.CookieMap {
	return {
		'img_i_d': '1'
	}
}

fn (mut x ImgadultImage) get_info(page string) !(Value, Value) {
	url, pos := extract(page, "' src='", "'")
	mut name, _ := extract(page, "alt='", "'", pos)

	if name.truthy() {
		before, _, rhs := text.rpartition(name.str(), ' image hosted at ImgAdult.com')
		name = v(text.unescape(if before != '' { before } else { rhs }))
	}

	return url, name
}

struct ImgspiceImage {
	Imagehost
}

fn (mut x ImgspiceImage) items() ! {
	image_items(mut x)!
}

fn (mut x ImgspiceImage) get_info(page string) !(Value, Value) {
	start := page.index('id="imgpreview"') or { return x.not_found() }
	url, pos := extract(page, 'src="', '"', start)
	name, _ := extract(page, 'alt="', '"', pos)
	return url, unescape(name)!
}

struct PixhostImage {
	Imagehost
}

fn (mut x PixhostImage) items() ! {
	image_items(mut x)!
}

fn (mut x PixhostImage) request_cookies() !http.CookieMap {
	return {
		'pixhostads':  '1'
		'pixhosttest': '1'
	}
}

fn (mut x PixhostImage) get_info(page string) !(Value, Value) {
	parts := x.page_url.split('/')
	x.kwdict.set('directory', parts[parts.len - 2])
	data := x.extract_jsonld(page)!
	return data.at('contentUrl')!, data.get('name')
}

struct PixhostGallery {
	Imagehost
}

fn (mut x PixhostGallery) items() ! {
	page := text.extr(x.request(x.page_url)!.text(), 'class="images"', '</div>')
	data := v({
		'_extractor': 'PixhostImageExtractor'
	})
	for url in text.extract_iter(page, '<a href="', '"') {
		x.yield_queue(url, data)!
	}
}

struct PostimgImage {
	Imagehost
}

fn (mut x PostimgImage) items() ! {
	image_items(mut x)!
}

fn (mut x PostimgImage) get_info(page string) !(Value, Value) {
	start := find(page, ' id="download"')!
	url, pos := text.rextract(page, ' href="', '"', start)
	filename, _ := extract(page, ' alt="', '"', pos)
	return v(url), if filename.truthy() { unescape(filename)! } else { value.none_ }
}

struct PostimgGallery {
	Imagehost
}

fn (mut x PostimgGallery) items() ! {
	page := x.request(x.page_url)!.text()
	title := text.unescape(text.extr(page, 'property="og:title" content="', ' — Postimages"'))

	url := x.root + '/json'
	params := value.dict({
		'action': v('list')
		'page':   v(1)
		'album':  v(x.group(1))
	})

	base := x.root + '/'
	for {
		data := x.request_json(url, params: params)!

		for image in data.at('images')!.iter()! {
			// token, t, name, ext, w, h, and five that are not used
			info := image.iter()!
			if info.len != 11 {
				return value.new_error('ValueError', 'expected 11 values, got ${info.len}')
			}
			x.yield_queue(base + info[1].str(), value.dict({
				'_extractor':    v('PostimgImageExtractor')
				'gallery_title': v(title)
				'token':         info[0]
				'filename':      info[2]
				'extension':     info[3]
				'width':         info[4]
				'height':        info[5]
				'thumbnail':     info[1]
			}))!
		}

		if !data.get('has_page_next').truthy() {
			break
		}
		params.set('page', params.at('page')!.int() + 1)
	}
}

struct TurboimagehostImage {
	Imagehost
}

fn (mut x TurboimagehostImage) items() ! {
	image_items(mut x)!
}

fn (mut x TurboimagehostImage) get_info(page string) !(Value, Value) {
	url, _ := extract(page, 'src="', '"', find(page, '<img ')!)
	return url, value.none_
}

struct TurboimagehostGallery {
	Imagehost
}

fn (mut x TurboimagehostGallery) items() ! {
	data := v({
		'_extractor': 'TurboimagehostImageExtractor'
	})
	mut num := 1

	for {
		page := x.request(x.page_url,
			params: v({
				'p': v(num)
			})
		)!.text()

		if num == 1 && page.contains('Requested gallery don`t exist on our website.') {
			return x.not_found()
		}

		thumb_urls := text.extract_iter(page, '"><a href="', '"')
		for thumb_url in thumb_urls {
			x.yield_queue(thumb_url, data)!
		}
		if thumb_urls.len == 0 {
			return
		}

		num++
	}
}

struct ViprImage {
	Imagehost
}

fn (mut x ViprImage) items() ! {
	image_items(mut x)!
}

fn (mut x ViprImage) get_info(page string) !(Value, Value) {
	url, pos := extract(page, '<img src="', '"')
	if !url.truthy() || url.str()[0] != `h` {
		return x.not_found()
	}
	alt, _ := extract(page, ' alt="', '"', pos)
	return url, if alt.truthy() { unescape(alt)! } else { alt }
}

struct ImgclickImage {
	Imagehost
}

fn (mut x ImgclickImage) items() ! {
	image_items(mut x)!
}

fn (mut x ImgclickImage) get_info(page string) !(Value, Value) {
	url, pos := extract(page, '<br><img src="', '"')
	filename, _ := extract(page, 'alt="', '"', pos)
	return url, filename
}

struct FappicImage {
	Imagehost
}

fn (mut x FappicImage) setup() ! {
	x.token = x.group(1)
	if x.has_group(0) && x.token.ends_with('_t') {
		x.token = x.token[..x.token.len - 2]
	}
	x.page_url = 'https://fappic.com/${x.token}/pic.jpg'
}

fn (mut x FappicImage) items() ! {
	image_items(mut x)!
}

fn (mut x FappicImage) get_info(page string) !(Value, Value) {
	url, pos := extract(page, '<a href="#"><img src="', '"')
	filename, _ := extract(page, 'alt="', '"', pos)
	if filename.is_none() {
		return value.new_error('TypeError', "expected string or bytes-like object, got 'NoneType'")
	}
	return url, v(re.re(r'^Porn[ -]Pic(?:s|ture)[ -]').sub('', filename.str()))
}

struct FastpicImage {
	Imagehost
}

fn (mut x FastpicImage) items() ! {
	image_items(mut x)!
}

fn (mut x FastpicImage) request_cookies() !http.CookieMap {
	return x.page_cookies()!
}

fn (mut x FastpicImage) get_info(page string) !(Value, Value) {
	url := text.extr(page, '<template><img src="', '"')
	if url == '' {
		return x.not_found()
	}
	return v(text.unescape(url)), value.none_
}

struct PicstateImage {
	Imagehost
}

fn (mut x PicstateImage) items() ! {
	image_items(mut x)!
}

fn (mut x PicstateImage) get_info(page string) !(Value, Value) {
	start := find(page, ' id="image_container"')!
	url, pos := extract(page, '<img src="', '"', start)
	filename, _ := extract(page, 'alt="', '"', pos)
	return url, filename
}

struct ImgdriveImage {
	Imagehost
}

fn (mut x ImgdriveImage) setup() ! {
	x.page_url = 'https://' + x.group(0)
	x.token = x.group(2)
	x.set_category('img' + x.group(1), x.cls.subcategory)
}

fn (mut x ImgdriveImage) items() ! {
	image_items(mut x)!
}

fn (mut x ImgdriveImage) get_info(page string) !(Value, Value) {
	title, pos := extract(page, 'property="og:title" content="', '"')
	image, _ := extract(page, 'property="og:image" content="', '"', pos)
	return v(image.as_str('replace')!.replace('/small/', '/big/')), v(text.rsplit(title.as_str('rsplit')!,
		' | ', 2)[0])
}

struct SilverpicImage {
	Imagehost
}

fn (mut x SilverpicImage) items() ! {
	image_items(mut x)!
}

fn (mut x SilverpicImage) get_info(page string) !(Value, Value) {
	url, pos := extract(page, '<img src="/img/', '"')
	alt, _ := extract(page, 'alt="', '"', pos)
	return v('${x.root}/img/${url}'), alt
}

fn (mut x SilverpicImage) metadata(page string) !Value {
	pos := page.index('<img src="/img/') or { -1 }
	width, _ := text.extract(page, 'width="', '"', pos)
	height, _ := text.extract(page, 'height="', '"', pos)

	return value.dict({
		'width':  v(text.parse_int(width))
		'height': v(text.parse_int(height))
	})
}

struct ImgpvImage {
	Imagehost
}

fn (mut x ImgpvImage) items() ! {
	image_items(mut x)!
}

fn (mut x ImgpvImage) get_info(page string) !(Value, Value) {
	url, pos := extract(page, 'id="img-preview" src="', '"')
	alt, _ := extract(page, 'alt="', '"', pos)
	return url, unescape(alt)!
}

fn (mut x ImgpvImage) metadata(page string) !Value {
	start := page.index('class="upinfo">') or { -1 }
	info, pos := extract(page, '<b>', 'by', start)
	user, _ := extract(page, '>', '<', pos)

	date := text.split_ws(info.as_str('split')!)
	if date.len < 2 {
		return value.new_error('IndexError', 'list index out of range')
	}
	return value.dict({
		'date': v(dt.parse_iso('${value.slice(date[0], 0, 10)} ${date[1]}'))
		'user': unescape(user)!
	})
}
