// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Generic information extractor
module generic

import gallery_dl.config
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, new_dict, v }

// By default, the generic extractor is disabled and the "g(eneric):" prefix in url is required. If
// the extractor is enabled, make the prefix optional.
const prefix = '(?i)(?P<generic>g(?:eneric)?:)'

// The generic extractor pattern should match (almost) any valid url
// Based on: https://tools.ietf.org/html/rfc3986#appendix-B
const url_pattern = r'(?P<scheme>https?://)?' + // optional http(s) scheme
	r'(?P<domain>[-\w\.]+)' + // required domain
	r'(?P<path>/[^?#]*)?' + // optional path
	r'(?:\?(?P<query>[^#]*))?' + // optional query
	r'(?:\#(?P<fragment>.*))?' // optional fragment

pub const classes = [
	Class{
		name:          'GenericExtractor'
		category:      'generic'
		directory_fmt: ['{category}', '{subcategory}', '{path}']
		archive_fmt:   '{imageurl}'
		pattern:       prefix + url_pattern
		pattern_fn:    fn () string {
			enabled := config.get(['extractor', 'generic'], 'enabled').truthy()
			return prefix + (if enabled { '?' } else { '' }) + url_pattern
		}
		example:       'generic:https://www.nongnu.org/lzip/'
		new:           fn () Site {
			return &Generic{}
		}
	},
]

// Generic is the extractor for images in a generic web page.
struct Generic {
	extractor.Extractor
mut:
	scheme  string
	path    Value
	baseurl string
}

fn (mut x Generic) setup() ! {
	x.set_category(x.cls.category, x.group(2))

	// match[0] without its prefix
	mut url := x.group(1) + x.group(2) + x.group(3)
	if x.has_group(4) {
		url += '?' + x.group(4)
	}
	if x.has_group(5) {
		url += '#' + x.group(5)
	}
	x.url = url

	// inform about "forced" or "fallback" mode
	if x.group(0) == '' {
		x.log.info('Falling back on generic information extractor.')
	}

	// Make sure we have a scheme, or use https
	if x.group(1) != '' {
		x.scheme = x.group(1)
	} else {
		x.scheme = 'https://'
		x.url = text.ensure_http_scheme(x.url, x.scheme)
	}

	x.path = if x.has_group(3) { v(x.group(3)) } else { value.none_ }

	// Used to resolve relative image urls
	x.root = x.scheme + x.group(2)
}

// items gets the page, extracts metadata & images, and yields them in suitable messages.
//
// Adapted from common.GalleryExtractor.items()
fn (mut x Generic) items() ! {
	page := x.request(x.url)!.text()
	data := x.metadata(page)!
	imgs := x.images(page)

	data.set('count', imgs.len)

	x.yield_directory(data)!

	for i, url in imgs {
		data.set('num', i + 1)
		data.set('imageurl', url)
		text.nameext_from_url(url, data)
		x.yield_url(url, data)!
	}
}

// metadata extracts generic webpage metadata.
fn (mut x Generic) metadata(page string) !Value {
	data := new_dict()
	for pair in [
		['title', '<title>', '</title>'],
		['description', '<meta name="description" content="', '"'],
		['keywords', '<meta name="keywords" content="', '"'],
		['language', '<meta name="language" content="', '"'],
		['name', '<meta itemprop="name" content="', '"'],
		['copyright', '<meta name="copyright" content="', '"'],
		['og_site', '<meta property="og:site" content="', '"'],
		['og_site_name', '<meta property="og:site_name" content="', '"'],
		['og_title', '<meta property="og:title" content="', '"'],
		['og_description', '<meta property="og:description" content="', '"'],
	] {
		val := text.extr(page, pair[1], pair[2])
		if val != '' {
			data.set(pair[0], text.unescape(val))
		}
	}
	data.set('path', x.path.as_str('replace')!.replace('/', ''))
	data.set('pageurl', x.url)

	return data
}

// images extracts image urls.
//
// The extractor aims at finding as many _likely_ image urls as possible, using two strategies (see
// below); since these often overlap, any duplicate urls will be removed at the end of the process.
fn (mut x Generic) images(page string) []string {
	// 1: Look in src/srcset attributes of img/video/source elements
	//
	// See:
	// https://www.w3schools.com/tags/att_src.asp
	// https://www.w3schools.com/tags/att_source_srcset.asp
	//
	// We allow both absolute and relative urls here.
	//
	// Note that srcset attributes often contain multiple space separated image urls; this pattern
	// matches only the first url; remaining urls will be matched by the "imageurl_pattern_ext"
	// pattern below.
	imageurl_pattern_src := '(?i)' + r'<(?:img|video|source)\s[^>]*' + // <img>, <video> or <source>
	 r'src(?:set)?=["\x27]?' + // src or srcset attributes
	 r'(?P<URL>[^"\x27\s>]+)' // url

	// 2: Look anywhere for urls containing common image/video extensions
	//
	// The list of allowed extensions is borrowed from the directlink.py extractor; other could be
	// added, see
	// https://en.wikipedia.org/wiki/List_of_file_formats
	//
	// Compared to the "pattern" class variable, here we must exclude also other special characters
	// (space, ", ', <, >), since we are looking for urls in html tags.
	imageurl_pattern_ext := '(?i)' + r'(?:[^?&#"\x27>\s]+)' + // anything until dot+extension
	 // dot + image/video extensions
	 r'\.(?:jpe?g|jpe|png|gif|web[mp]|mp4|mkv|og[gmv]|opus)' + r'(?:[^"\x27<>\s]*)?' // optional query and fragment

	mut imageurls := re.re(imageurl_pattern_src).findall(page)
	imageurls << re.re(imageurl_pattern_ext).findall(page)

	// Resolve relative urls
	//
	// Image urls catched so far may be relative, so we must resolve them by prepending a suitable
	// base url.
	//
	// If the page contains a <base> element, use it as base url
	if basematch := re.re(r'(?i)(?:<base\s.*?href=["\x27]?)(?P<url>[^"\x27 >]+)').search(page) {
		x.baseurl = basematch.name('url').trim_right('/')
	} else if x.url.ends_with('/') {
		// Otherwise, extract the base url from the page's
		x.baseurl = x.url.trim_right('/')
	} else {
		x.baseurl = dirname(x.url)
	}

	// Build the list of absolute image urls
	mut absimageurls := []string{cap: imageurls.len}
	for u in imageurls {
		absimageurls << if u.starts_with('http') {
			// Absolute urls are taken as-is
			u
		} else if u.starts_with('//') {
			// // relative urls are prefixed with current scheme
			x.scheme + u.trim_left('/')
		} else if u.starts_with('/') {
			// / relative urls are prefixed with current scheme+domain
			x.root + u
		} else {
			// other relative urls are prefixed with baseurl
			x.baseurl + '/' + u
		}
	}

	// Remove duplicates
	return util.unique(absimageurls)
}

// dirname is Python's os.path.dirname().
fn dirname(path string) string {
	head := path[..(path.last_index('/') or { -1 }) + 1]
	trimmed := head.trim_right('/')
	return if trimmed == '' { head } else { trimmed }
}
