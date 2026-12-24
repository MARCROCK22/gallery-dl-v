// Copyright 2017-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Direct link handling
module directlink

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:         'DirectlinkExtractor'
		category:     'directlink'
		filename_fmt: '{domain}/{path}/{filename}.{extension}'
		archive_fmt:  '{domain}/{path}/{filename}.{extension}'
		pattern:      r'(?i)https?://(?P<domain>[^/?#]+)/(?P<path>[^?#]+\.(?:jpe?g|jpe|png|gif|bmp|svg|web[mp]|avif|heic|psd|mp4|m4v|mov|mkv|og[gmv]|wav|mp3|opus|zip|rar|7z|pdf|swf))(?:\?(?P<query>[^#]*))?(?:#(?P<fragment>.*))?$'
		example:      'https://en.wikipedia.org/static/images/project-logos/enwiki.png'
		new:          extractor.unported
	},
]
