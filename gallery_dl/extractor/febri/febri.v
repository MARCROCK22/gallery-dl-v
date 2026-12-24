// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://febri.jp/
module febri

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?febri\.jp'

// site is what the classes have in common.
const site = Class{
	category:      'febri'
	directory_fmt: ['{category}', '{date:%Y.%m.%d} {title}']
	filename_fmt:  '{num:>02}{caption:? //}.{extension}'
	archive_fmt:   '{slug}-{num}'
	root:          'https://febri.jp'
}

pub const classes = [
	Class{
		...site
		name:        'FebriArticleExtractor'
		subcategory: 'article'
		pattern:     base_pattern + '/topics/([^/?#]+)'
		example:     'https://febri.jp/topics/TITLE/'
		new:         fn () Site {
			return &FebriArticle{}
		}
	},
	Class{
		...site
		name:        'FebriTopicsExtractor'
		subcategory: 'topics'
		pattern:     base_pattern + r'/topics(?:/page/(\d+))?/?'
		example:     'https://febri.jp/topics/'
		new:         fn () Site {
			return &FebriTopics{}
		}
	},
]

struct FebriArticle {
	extractor.Extractor
}

fn (mut x FebriArticle) items() ! {
	slug := x.group(0)
	page := x.request('${x.root}/topics/${slug}/')!.text()
	mut extr := text.extract_from(page)

	og_title := extr.get('property="og:title" content="', ' | Febri"')
	og_description := extr.get('property="og:description" content="', '"')
	og_url := extr.get('property="og:url" content="', '"')

	mut files := []Value{}
	files << value.dict({
		'url':    v(extr.get('property="og:image" content="', '"'))
		'width':  v(text.parse_int(extr.get('property="og:image:width" content="', '"')))
		'height': v(text.parse_int(extr.get('property="og:image:height" content="', '"')))
		'type':   v('banner')
	})

	article := value.dict({
		'title':       v(text.unescape(og_title))
		'description': v(text.unescape(og_description))
		'url':         v(text.unescape(og_url))
		'slug':        v(text.unquote(slug))
		'date':        v(dt.parse_iso(extr.get('property="article:published_time" content="',
			'"')))
		'summary':     v(extr.get('<div class="des"><p>', '</p>\n</div>'))
		'tags':        v(text.split_html(extr.get('<ul class="list-tag">', '</ul>')))
	})

	for {
		img := extr.get('<div class="blocks_general image_info', '</div>')
		if img == '' {
			break
		}
		caption := text.extr(img, '<blockquote', '</blockquote>')
		files << v({
			'type':    'image'
			'url':     text.extr(img, 'src="', '"')
			'caption': text.strip(text.unescape(caption.all_after('>')))
		})
	}

	article.set('count', files.len)
	x.yield_directory(article)!
	for i, file in files {
		url := file.get('url').str()
		file.update(article)
		file.set('num', i + 1)
		x.yield_url(url, text.nameext_from_url(url, file))!
	}
}

struct FebriTopics {
	extractor.Extractor
}

fn (mut x FebriTopics) items() ! {
	base := x.root + '/topics/'
	mut pnum := text.parse_int(x.group(0), 1)
	data := v({
		'_extractor': 'FebriArticleExtractor'
	})

	for {
		page := x.request(if pnum > 1 { '${base}page/${pnum}/' } else { base })!.text()

		for box in text.extract_iter(page, 'class="box-article', '</div>') {
			href := text.unescape(text.extr(box, 'href="', '"'))
			x.yield_queue(href, data)!
		}

		if !page.contains('rel="next"') {
			break
		}
		pnum++
	}
}
