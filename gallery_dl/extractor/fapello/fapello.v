// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://fapello.com/
module fapello

import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?fapello\.(?:com|su)'

// site is what the classes have in common.
const site = Class{
	root:     'https://fapello.com'
	category: 'fapello'
}

pub const classes = [
	Class{
		...site
		name:          'FapelloPostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{model}']
		filename_fmt:  '{model}_{id}.{extension}'
		archive_fmt:   '{type}_{model}_{id}'
		pattern:       base_pattern + r'/(?!search/|popular_videos/)([^/?#]+)/(\d+)'
		example:       'https://fapello.com/MODEL/12345/'
		new:           fn () Site {
			return &Post{}
		}
	},
	Class{
		...site
		name:        'FapelloModelExtractor'
		subcategory: 'model'
		pattern:     base_pattern + '/(?!top-(?:likes|followers)|popular_videos|videos|trending|search/?\$)([^/?#]+)/?\$'
		example:     'https://fapello.com/MODEL/'
		new:         fn () Site {
			return &Model{}
		}
	},
	Class{
		...site
		name:        'FapelloPathExtractor'
		subcategory: 'path'
		pattern:     base_pattern + '/(?!search/?\$)(top-(?:likes|followers)|videos|trending|popular_videos/[^/?#]+)/?\$'
		example:     'https://fapello.com/trending/'
		new:         fn () Site {
			return &Path{}
		}
	},
]

struct Fapello {
	extractor.Extractor
}

fn (mut x Fapello) setup() ! {
	x.root = text.root_from_url(x.url)
}

// Post is for individual posts on fapello.com
struct Post {
	Fapello
}

fn (mut x Post) items() ! {
	model, id := x.group(0), x.group(1)
	page := text.extr_opt(x.request('${x.root}/${model}/${id}/', allow_redirects: false)!.text(),
		'class="uk-align-center"', '</div>') or { return exception.not_found('post') }

	data := new_dict()
	data.set('model', model)
	data.set('id', text.parse_int(id))
	data.set('type', if page.contains('type="video') { 'video' } else { 'photo' })
	data.set('thumbnail', text.extr(page, 'poster="', '"'))
	url := text.extr(page, 'src="', '"').replace('.md', '').replace('.th', '')
	x.yield_directory(data)!
	x.yield_url(url, text.nameext_from_url(url, data))!
}

// Model is for all posts from a fapello model
struct Model {
	Fapello
}

fn (mut x Model) items() ! {
	model := x.group(0)

	first := x.request('${x.root}/${model}/')!.text()
	name, pos := text.extract(first, '<h2', '<')
	if pos == 0 {
		return value.new_error('AttributeError', "'NoneType' object has no attribute 'rfind'")
	}
	alias, _ := text.extract(first, '<p class="flex', '<', pos)

	data := value.dict({
		'_extractor': v('FapelloPostExtractor')
		'model_name': v(text.unescape(name.all_after_last('>')))
		'aliases':    if alias != '' {
			v(text.unescape(alias.all_after_last('>')).split(', '))
		} else {
			value.tuple([])
		}
	})

	mut num := 1
	base := '${x.root}/ajax/model/${model}/page-'
	for {
		page := x.request('${base}${num}/')!.text()
		if page == '' {
			break
		}

		urls := text.extract_iter(page, '<a href="', '"')
		for url in urls {
			if url != 'javascript:void(0);' {
				x.yield_queue(url, data)!
			}
		}
		if urls.len == 0 {
			break
		}
		num++
	}
}

// Path is for models and posts from fapello.com paths
struct Path {
	Fapello
}

fn (mut x Path) items() ! {
	path := x.group(0)
	data := value.dict({
		'_extractor': v(if path in ['top-likes', 'top-followers'] {
			'FapelloModelExtractor'
		} else {
			'FapelloPostExtractor'
		})
	})

	mut num := 1
	base := '${x.root}/ajax/${path}/page-'
	for {
		page := x.request('${base}${num}/')!.text()
		if page == '' {
			return
		}

		for item in text.extract_iter(page, 'uk-transition-toggle">', '</a>') {
			x.yield_queue(text.extr(item, '<a href="', '"'), data)!
		}
		num++
	}
}
