// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://picazor.com/
module picazor

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { v }

pub const classes = [
	Class{
		name:          'PicazorUserExtractor'
		category:      'picazor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{user}']
		filename_fmt:  '{id}_{num:>03}.{extension}'
		archive_fmt:   '{id}_{num}'
		root:          'https://picazor.com'
		browser:       'firefox'
		pattern:       r'(?:https?://)?(?:www\.)?picazor\.(com|one)/[a-z]{2}/([^/?#]+)'
		example:       'https://picazor.com/en/USERNAME'
		new:           fn () Site {
			return &User{}
		}
	},
]

// User is for picazor users
struct User {
	extractor.Extractor
}

fn (mut x User) items() ! {
	tld, user := x.group(0), x.group(1)
	root := x.root[..x.root.len - 3] + tld
	mut first := true

	url := '${root}/api/files/${user}/sfiles'
	headers := {
		'Referer': '${root}/en/${user}'
	}
	mut page := 1

	for {
		data := x.request_json(url,
			params:  value.dict({
				'page': v(page)
			})
			headers: headers
		)!
		if !data.truthy() {
			break
		}

		for item in data.iter()! {
			path := item.get('path')
			if !path.truthy() {
				continue
			}

			if first {
				first = false
				x.kwdict.set('user', user)
				x.kwdict.set('count', item.get('order'))
				x.yield_directory(value.dict({
					'userId': item.get('userId')
					'user':   v(user)
				}))!
			}

			item.delete('blurDataURL')
			item.set('num', item.at('order')!)

			file_url := root + path.to_str()!
			text.nameext_from_url(file_url, item)
			x.yield_url(file_url, item)!
		}

		page++
	}
}
