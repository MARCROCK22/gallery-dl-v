// Copyright 2015-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for *booru sites
module booru

import gallery_dl.extractor { Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

// BooruSite is a site whose items() is booru.items(). BooruExtractor has all of its methods but
// base(): a site defines those that its upstream class does.
pub interface BooruSite {
	Site
mut:
	// metadata returns a dict with general metadata, or None.
	metadata() !Value
	// posts emits the post objects.
	posts(emit Emit) !
	// file_url returns the URL of the file of a post.
	file_url(post Value) !Value
	// prepare prepares the metadata of a post.
	prepare(post Value) !
	// html returns the HTML content of a post.
	html(post Value) !string
	// tags extracts extended tag metadata.
	tags(post Value, page string) !
	// notes extracts notes metadata.
	notes(post Value, page string) !
}

// BooruExtractor is embedded in the struct of a *booru site.
pub struct BooruExtractor {
	extractor.Extractor
pub mut:
	page_start int
	per_page   int = 100
}

// items is BooruExtractor.items().
pub fn items(mut s BooruSite) ! {
	mut x := s.base()
	s.login()!
	data := s.metadata()!
	tags := x.config('tags', v(false)).truthy()
	notes := x.config('notes', v(false)).truthy()
	fetch_html := tags || notes
	url_key := x.config('url')

	s.posts(fn [mut s, mut x, data, tags, notes, fetch_html, url_key] (post Value) ! {
		url := file_url_of(mut s, post, url_key) or {
			x.log.debug('${value.error_name(err)}: ${err.msg()}')
			if !post.is_dict() {
				return value.new_error('AttributeError', "'${post.type_name()}' object has no attribute 'get'")
			}
			x.log.warning('Unable to fetch download URL for post ${post.get('id')} (md5: ${post.get('md5')})')
			return
		}

		if fetch_html {
			html := s.html(post)!
			if tags {
				s.tags(post, html)!
			}
			if notes {
				s.notes(post, html)!
			}
		}

		if !post.has('extension') {
			text.nameext_from_url(url, post)
		}
		if data.truthy() {
			post.update(data)
		}
		s.prepare(post)!

		x.yield_directory(post)!
		x.yield_url(url, post)!
	})!
}

fn file_url_of(mut s BooruSite, post Value, url_key Value) !string {
	url := if !url_key.truthy() || url_key == v('file_url') {
		s.file_url(post)!
	} else if url_key.is_list() {
		file_url_list(post, url_key.strings())!
	} else {
		post.at(url_key.str())!
	}
	if !url.is_str() {
		return value.new_error('TypeError', "'${url.type_name()}' object is not subscriptable")
	}
	if url.s == '' {
		return value.new_error('IndexError', 'string index out of range')
	}
	return if url.s[0] == `/` { s.base().root + url.s } else { url.s }
}

fn file_url_list(post Value, keys []string) !Value {
	urls := keys.filter(post.get(it).truthy()).map(post.get(it))
	if urls.len == 0 {
		post.set('_fallback', value.new_list())
		return value.stop_iteration()
	}
	post.set('_fallback', v(urls[1..]))
	return urls[0]
}

pub fn (mut x BooruExtractor) skip_files(num int) !int {
	pages := num / x.per_page
	x.page_start += pages
	return pages * x.per_page
}

pub fn (mut x BooruExtractor) skip_posts(num int) !int {
	return x.skip_files(num)!
}

pub fn (mut x BooruExtractor) metadata() !Value {
	return value.none_
}

pub fn (mut x BooruExtractor) posts(emit Emit) ! {}

pub fn (mut x BooruExtractor) file_url(post Value) !Value {
	return post.at('file_url')!
}

pub fn (mut x BooruExtractor) prepare(post Value) ! {}

pub fn (mut x BooruExtractor) html(post Value) !string {
	return ''
}

pub fn (mut x BooruExtractor) tags(post Value, page string) ! {}

pub fn (mut x BooruExtractor) notes(post Value, page string) ! {}
