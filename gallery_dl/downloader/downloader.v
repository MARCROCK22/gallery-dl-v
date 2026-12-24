// Copyright 2015-2021 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Downloader modules
module downloader

import gallery_dl.hooks
import gallery_dl.path

// Downloader writes the data of a URL into the file that `pathfmt` specifies.
pub interface Downloader {
mut:
	download(url string, mut pathfmt path.PathFormat) !bool
}

// Class is a downloader for a scheme.
pub struct Class {
pub:
	scheme string // of the class: 'http' for http: and https: URLs
	new    fn (mut job hooks.Job) !Downloader = unsafe { nil }
}

@[heap]
struct Registry {
mut:
	classes map[string]Class
}

const registry = &Registry{
	classes: {
		'http': Class{
			scheme: 'http'
			new:    new_http_downloader
		}
		'text': Class{
			scheme: 'text'
			new:    new_text_downloader
		}
	}
}

// register adds the class of another module for its scheme.
pub fn register(c Class) {
	mut r := unsafe { registry }
	r.classes[c.scheme] = c
}

// find returns the downloader class that is suitable for handling the given scheme.
pub fn find(scheme string) ?Class {
	return registry.classes[if scheme == 'https' { 'http' } else { scheme }] or { none }
}
