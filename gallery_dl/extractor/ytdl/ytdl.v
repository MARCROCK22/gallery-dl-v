// Copyright 2021-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for sites supported by youtube-dl
module ytdl

import math
import gallery_dl.config
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, dict, v }
import gallery_dl.ytdl

pub const classes = [
	Class{
		name:          'YoutubeDLExtractor'
		category:      'ytdl'
		directory_fmt: ['{category}', '{subcategory}']
		filename_fmt:  '{title}-{id}.{extension}'
		archive_fmt:   '{extractor_key} {id}'
		pattern:       'ytdl:(.*)'
		pattern_fn:    fn () string {
			// make 'ytdl:' prefix optional
			enabled := config.get(['extractor', 'ytdl'], 'enabled').truthy()
			return if enabled { '(?:ytdl:)?(.*)' } else { 'ytdl:(.*)' }
		}
		example:       'ytdl:https://www.youtube.com/watch?v=abcdefghijk'
		new:           fn () Site {
			return &YoutubeDLExtractor{}
		}
	},
]

// YoutubeDLExtractor is the generic extractor for youtube-dl supported URLs.
struct YoutubeDLExtractor {
	extractor.Extractor
mut:
	module_name             Value
	ytdl_url                string
	ie_key                  string
	force_generic_extractor bool
}

fn (mut x YoutubeDLExtractor) setup() ! {
	// import main youtube_dl module
	module_ := ytdl.import_module(config.get(['extractor', 'ytdl'], 'module'))!
	x.module_name = module_.get('__name__')!

	// find suitable youtube_dl extractor
	x.ytdl_url = x.group(0)
	url := x.ytdl_url
	generic := config.interpolate(['extractor', 'ytdl'], 'generic', v(true))
	if generic == v('force') {
		x.ie_key = 'Generic'
		x.force_generic_extractor = true
	} else {
		key := ytdl.script()!.call('suitable_extractor', [module_.object, v(url)])!
		if key.is_none() {
			return value.new_error('AttributeError', "'YoutubeDLExtractor' object has no attribute 'ytdl_ie_key'")
		}
		x.ie_key = key.str()
		if !generic.truthy() && x.ie_key == 'Generic' {
			return exception.new(.no_extractor, '')
		}
	}

	if x.ie_key == 'Generic'
		&& config.interpolate(['extractor', 'ytdl'], 'generic-category', v(true)).truthy() {
		// set subcategory to URL domain
		x.set_category('ytdl-generic', domain(url))
	} else {
		// set subcategory to youtube_dl extractor's key
		x.set_category(x.cls.category, x.ie_key)
	}
}

// domain is url[url.rfind("/", None, 8)+1:url.find("/", 8)]: without a slash after the domain, that
// is all but its last character.
fn domain(url string) string {
	chars := url.runes()
	mut start := 0
	for i in 0 .. math.min(8, chars.len) {
		if chars[i] == `/` {
			start = i + 1
		}
	}
	mut end := chars.len - 1
	for i in 8 .. chars.len {
		if chars[i] == `/` {
			end = i
			break
		}
	}
	return if start < end { chars[start..end].string() } else { '' }
}

fn (mut x YoutubeDLExtractor) init() ! {
	mut websites := x.config('websites')
	if !x.url.starts_with('ytdl:') && websites.truthy() {
		if websites.is_str() {
			websites = v(text.lower(websites.s.replace(' ', '')).split(','))
		}
		if !websites.contains(text.lower(x.subcategory)) {
			return exception.new(.no_extractor, '')
		}
	}
}

fn (mut x YoutubeDLExtractor) items() ! {
	// import subcategory module
	module_ := ytdl.import_module(config.get(['extractor', 'ytdl', x.subcategory], 'module').or_(x.module_name))!
	x.log.debug('Using ${module_.object}')

	// construct YoutubeDL object
	extr_opts := dict({
		'extract_flat':            v('in_playlist')
		'force_generic_extractor': v(x.force_generic_extractor)
	})
	user_opts := dict({
		'retries':            if x.retries == max_i64 { v(math.inf(1)) } else { v(x.retries) }
		'socket_timeout':     x.timeout
		'nocheckcertificate': v(!x.verify.truthy())
	})

	if x.proxies.len > 0 {
		user_opts.set('proxy', if 'http' in x.proxies {
			v(x.proxies['http'])
		} else {
			value.none_
		})
	}

	username, password := x.get_auth_info()!
	if username != '' {
		user_opts.set('username', username)
		user_opts.set('password', ytdl.password(password))
	}

	cfgpath := x.cfgpath
	mut instance := ytdl.construct(module_,
		config:      fn [cfgpath] (key string) ?Value {
			return config.interpolate_opt(cfgpath, key)
		}
		log:         x.log
		user_opts:   user_opts
		system_opts: extr_opts
	)!

	// transfer cookies to ytdl
	if x.cookies.len() > 0 {
		instance.set_cookies(x.cookies.all())!
	}

	results := ytdl.script()!.call('extract', [instance.object, v(x.ytdl_url), v(x.ie_key)])!

	// yield results
	for {
		result := results.next() or {
			if value.error_name(err) == 'StopIteration' {
				break
			}
			return err
		}
		mut info := ytdl.new_info_dict(result)!
		info_dict := info.data
		info_dict.set('extension', value.none_)
		info_dict.set('_ytdl_info_dict', value.native(info))
		info_dict.set('_ytdl_instance', value.native(instance))

		url := 'ytdl:' +
			info_dict.get('url').or_(info_dict.get('webpage_url')).or_(v(x.ytdl_url)).to_str()!

		x.yield_directory(info_dict)!
		x.yield_url(url, info_dict)!
		info.release()!
	}
}
