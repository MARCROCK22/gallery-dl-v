// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://filester.me/
module filester

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.random
import gallery_dl.text
import gallery_dl.value { new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?filester\.(?:me|s[hi]|gg)'

// site is what the classes have in common.
const site = Class{
	category:    'filester'
	archive_fmt: '{id}'
	root:        'https://filester.me'
}

pub const classes = [
	Class{
		...site
		name:         'FilesterFileExtractor'
		subcategory:  'file'
		filename_fmt: '{id} {filename}.{extension}'
		pattern:      base_pattern + '/d/([^/?#]+)'
		example:      'https://filester.me/d/ID'
		new:          fn () Site {
			return &FilesterFile{}
		}
	},
	Class{
		...site
		name:          'FilesterFolderExtractor'
		subcategory:   'folder'
		directory_fmt: ['{category}', '{folder_name} ({folder_id})']
		filename_fmt:  '{num:>03} {id} {filename}.{extension}'
		pattern:       base_pattern + '/f/([^/?#]+)'
		example:       'https://filester.me/f/ID'
		new:           fn () Site {
			return &FilesterFolder{}
		}
	},
]

struct Filester {
	extractor.Extractor
}

fn (mut x Filester) download_url(slug string) !string {
	url := x.root + '/api/public/download'
	data := x.request_json(url,
		method: 'POST'
		json:   v({
			'file_slug': slug
		})
	)!
	return 'https://cache${random.choice([1, 6])}.filester.me${data.at('download_url')!}?download=true'
}

struct FilesterFile {
	Filester
}

fn (mut x FilesterFile) items() ! {
	file_slug := x.group(0)

	page := x.request('${x.root}/d/${file_slug}')!.text()
	mut extr := text.extract_from(page)

	name := text.unquote(text.unescape(extr.get('property="og:title" content="', '"')))
	file := text.nameext_from_name(name, value.dict({
		'id':   v(file_slug)
		'uuid': v(extr.get('>UUID</span', '</span').all_after_last('>'))
		'mime': v(extr.get('>Type</span', '</span').all_after_last('>'))
		'date': v(dt.parse_iso(extr.get('>Uploaded</span', '</span').all_after_last('>')))
		'size': v(extr.get('>Size</span', '</span').all_after_last('>'))
		'hash': v(extr.get('>SHA-256</span', '</span').all_after_last('>'))
	}))

	x.yield_directory(file)!
	x.yield_url(x.download_url(file_slug)!, file)!
}

struct FilesterFolder {
	Filester
}

fn (mut x FilesterFolder) items() ! {
	folder_slug := x.group(0)
	mut num := i64(0)

	url := '${x.root}/f/${folder_slug}'
	params := value.dict({
		'page': v(1)
	})
	for first := true; true; first = false {
		page := x.request(url, params: params)!.text()

		if first {
			mut extr := text.extract_from(page)
			kw := x.kwdict
			kw.set('folder_id', folder_slug)
			kw.set('folder_name', text.unescape(extr.get('property="og:title" content="',
				'"')))
			kw.set('folder_uuid', extr.get('/t/', '"'))
			kw.set('folder_date', dt.parse(extr.get('<span>Created ', '<'), '%b %d, %Y'))
			num = text.parse_int(extr.get('<span>', ' '))
			kw.set('count', num)
			kw.set('folder_size', text.parse_bytes(extr.get('<span>', 'B<')))
			x.yield_directory(new_dict())!
		}

		for html in text.extract_iter(page, 'class="file-item"', '</button>') {
			mut extr := text.extract_from(html)
			name := text.unescape(extr.get('data-name="', '"'))
			size := extr.get('data-size="', '"')
			date := dt.parse_iso(extr.get('data-date="', '"'))
			id := extr.get("href='/d/", "'")
			file := text.nameext_from_name(name, value.dict({
				'size': v(size)
				'date': v(date)
				'id':   v(id)
				'uuid': v(extr.get('src="/t/', '"'))
				'num':  v(num)
			}))
			num--
			x.yield_url(x.download_url(id)!, file)!
		}

		if !page.contains('>→</a>') {
			break
		}
		params.set('page', params.get('page').int() + 1)
	}
}
