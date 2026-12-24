// Copyright 2022 Ailothaen
// Copyright 2024-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Wikimedia sites
module wikimedia

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_dict, v }

const family = extractor.new_family('wikimedia', [
	Instance{
		category: 'wikimedia'
		pattern:  r'[a-z]{2,}\.wik(?:i(?:pedia|quote|books|source|news|versity|data|voyage)|tionary)\.org'
		info:     dict({
			'api-path': v('/w/api.php')
		})
	},
	Instance{
		category: 'wikispecies'
		root:     'https://species.wikimedia.org'
		pattern:  r'species\.wikimedia\.org'
		info:     dict({
			'api-path': v('/w/api.php')
		})
	},
	Instance{
		category: 'wikimediacommons'
		root:     'https://commons.wikimedia.org'
		pattern:  r'commons\.wikimedia\.org'
		info:     dict({
			'api-path': v('/w/api.php')
		})
	},
	Instance{
		category: 'mediawiki'
		root:     'https://www.mediawiki.org'
		pattern:  r'(?:www\.)?mediawiki\.org'
		info:     dict({
			'api-path': v('/w/api.php')
		})
	},
	Instance{
		category: 'fandom'
		pattern:  r'[\w-]+\.fandom\.com'
		info:     dict({
			'api-path': v('/api.php')
		})
	},
	Instance{
		category: 'wikigg'
		pattern:  r'\w+\.wiki\.gg'
		info:     dict({
			'api-path': v('/api.php')
		})
	},
	Instance{
		category: 'mariowiki'
		root:     'https://www.mariowiki.com'
		pattern:  r'(?:www\.)?mariowiki\.com'
		info:     dict({
			'api-path': v('/api.php')
		})
	},
	Instance{
		category: 'bulbapedia'
		root:     'https://bulbapedia.bulbagarden.net'
		pattern:  r'(?:bulbapedia|archives)\.bulbagarden\.net'
		info:     dict({
			'api-path': v('/w/api.php')
		})
	},
	Instance{
		category: 'pidgiwiki'
		root:     'https://www.pidgi.net'
		pattern:  r'(?:www\.)?pidgi\.net'
		info:     dict({
			'api-path': v('/wiki/api.php')
		})
	},
	Instance{
		category: 'azurlanewiki'
		root:     'https://azurlane.koumakan.jp'
		pattern:  r'azurlane\.koumakan\.jp'
		info:     dict({
			'api-path':  v('/w/api.php')
			'useragent': v('Googlebot-Image/1.0')
		})
	},
	Instance{
		category: 'mgewiki'
		root:     'https://mgewiki.moe'
		pattern:  r'(?:www\.)?mgewiki\.moe'
		info:     dict({
			'api-path': v('/api.php')
		})
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory:     'wikimedia'
	filename_fmt:     '{filename} ({sha1[:8]}).{extension}'
	archive_fmt:      '{sha1}'
	useragent:        util.useragent_gallerydl
	request_interval: '1.0-2.0'
	family:           family
}

pub const classes = [
	Class{
		...site
		name:          'WikimediaArticleExtractor'
		subcategory:   'article'
		directory_fmt: ['{category}', '{page}']
		pattern:       '/(?!static/)([^?#]+)'
		example:       'https://en.wikipedia.org/wiki/TITLE'
		new:           fn () Site {
			return &WikimediaArticle{}
		}
	},
	Class{
		...site
		name:        'WikimediaWikiExtractor'
		subcategory: 'wiki'
		pattern:     '/?\$'
		example:     'https://en.wikipedia.org/'
		new:         fn () Site {
			return &WikimediaWiki{}
		}
	},
]

// Wikimedia is the base of the wikimedia extractors.
struct Wikimedia {
	extractor.Extractor
mut:
	lang            string
	format          Value = v(false)
	api_url         string
	image_revisions Value
	per_page        Value
	subcategories   bool
}

// WikiSite is a site whose items() is file_items().
interface WikiSite {
	Site
mut:
	wikimedia() &Wikimedia
	params() Value
	// prepare_info adjusts the content of an image info object.
	prepare_info(info Value)
}

fn (mut x Wikimedia) wikimedia() &Wikimedia {
	return unsafe { &x }
}

fn (mut x Wikimedia) setup() ! {
	mut category := x.instance_category()
	if category == 'wikimedia' {
		labels := x.root.split('.')
		if labels.len < 3 {
			return value.new_error('IndexError', 'list index out of range')
		}
		x.lang = value.slice(labels[labels.len - 3], -2)
		category = labels[labels.len - 2]
	} else if category in ['fandom', 'wikigg'] {
		x.lang = 'en'
		x.format = v('original')
		x.basesubcategory = category
		category = '${category}-${x.root.all_before('.').all_after_last('/')}'
	} else {
		x.lang = ''
	}

	useragent := x.config_instance('useragent')
	if useragent.truthy() {
		x.useragent = useragent.str()
	}

	x.set_category(category, x.cls.subcategory)
}

// instance_category is the category of the instance, before the 'category-map' option.
fn (x &Wikimedia) instance_category() string {
	for i, instance in x.family.instances {
		if x.has_group(i + 1) {
			return instance.category
		}
	}
	return x.category
}

fn (mut x Wikimedia) init() ! {
	api_path := x.config_instance('api-path')
	if api_path.truthy() {
		path := api_path.str()
		x.api_url = if path[0] == `/` { x.root + path } else { path }
	} else {
		x.api_url = ''
	}

	// note: image revisions are different from page revisions
	// ref:
	// https://www.mediawiki.org/wiki/API:Revisions
	// https://www.mediawiki.org/wiki/API:Imageinfo
	x.image_revisions = x.config('image-revisions', v(1))
	x.format = x.config('format', x.format)
	x.per_page = x.config('limit', v(50))
	x.subcategories = false
}

fn (mut x Wikimedia) search_api_path(root string) !Value {
	x.log.debug('Probing possible API endpoints')
	for path in ['/api.php', '/w/api.php', '/wiki/api.php'] {
		url := root + path
		response := x.request(url, method: 'HEAD', fatal: .none_)!
		if response.status < 400 {
			return v(url)
		}
	}
	return exception.abort('Unable to find API endpoint')
}

fn (mut x Wikimedia) prepare_info(info Value) {}

// named_values is a dict of a list of names and values.
fn named_values(list Value) !Value {
	res := new_dict()
	if list.truthy() {
		for m in list.iter()! {
			res.set_key(m.at('name')!, m.at('value')!)!
		}
	}
	return res
}

// prepare_image adjusts the content of an image object.
fn (mut x Wikimedia) prepare_image(image Value) ! {
	image.set('metadata', named_values(image.at('metadata')!)!)
	image.set('commonmetadata', named_values(image.at('commonmetadata')!)!)

	_, _, name := text.partition(image.at('canonicaltitle')!.str(), ':')
	text.nameext_from_name(name, image)
	image.set('date', dt.parse_iso(image.at('timestamp')!))

	if x.format.truthy() {
		url := image.at('url')!.str()
		image.set('url', '${url}${if url.contains('?') { '&' } else { '?' }}format=${x.format}')
	}
}

// file_items is WikimediaExtractor.items().
fn file_items(mut s WikiSite) ! {
	mut x := s.wikimedia()
	params := s.params()

	x.pagination(params, fn [mut s, mut x] (info Value) ! {
		mut images := []Value{}
		if info.has('imageinfo') {
			images = info.pop('imageinfo').iter()!
		} else {
			x.log.debug("Missing 'imageinfo' for ${info}")
		}

		info.set('count', images.len)
		s.prepare_info(info)
		x.yield_directory(info)!

		mut num := 0
		for image in images {
			// https://www.mediawiki.org/wiki/Release_notes/1.34
			if image.has('filemissing') {
				_, _, name := text.partition(image.at('canonicaltitle')!.str(), ':')
				x.log.warning('File ${name} (or its revision) is missing')
				continue
			}
			num++
			image.set('num', num)
			x.prepare_image(image)!
			image.update(info)
			x.yield_url(image.at('url')!.str(), image)!
		}
	})!

	if x.subcategories {
		base := x.root + '/wiki/'
		params.set('gcmtype', 'subcat')
		x.pagination(params, fn [mut x, base] (subcat Value) ! {
			url := base + subcat.at('title')!.str().replace(' ', '_')
			subcat.set('_extractor', 'WikimediaArticleExtractor')
			x.yield_queue(url, subcat)!
		})!
	}
}

// pagination:
// https://www.mediawiki.org/wiki/API:Query
// https://opendata.stackexchange.com/questions/13381
fn (mut x Wikimedia) pagination(params Value, emit Emit) ! {
	root := x.root
	url := if x.api_url != '' {
		x.api_url
	} else {
		x.cache('wikimedia._search_api_path-${root}', fn [mut x, root] () !Value {
			return x.search_api_path(root)!
		}, mem: false)!.str()
	}

	params.set('action', 'query')
	params.set('format', 'json')
	params.set('prop', 'imageinfo')
	params.set('iiprop', 'timestamp|user|userid|comment|canonicaltitle|url|size|' +
		'sha1|mime|metadata|commonmetadata|extmetadata|bitdepth')
	params.set('iilimit', x.image_revisions)

	for {
		data := x.request_json(url, params: params)!

		// ref: https://www.mediawiki.org/wiki/API:Errors_and_warnings
		error_ := data.get('error')
		if error_.truthy() {
			x.log.error('${error_.at('code')!}: ${error_.at('info')!}')
			return
		}
		// MediaWiki will emit warnings for non-fatal mistakes such as
		// invalid parameter instead of raising an error
		warnings := data.get('warnings')
		if warnings.truthy() {
			x.log.debug('MediaWiki returned warnings: ${warnings}')
		}

		if data.has('query') && data.get('query').has('pages') {
			for page in data.at('query', 'pages')!.values() {
				emit(page)!
			}
		}

		if !data.has('continue') {
			break
		}
		params.update(data.get('continue'))
	}
}

// WikimediaArticle is for wikimedia articles.
struct WikimediaArticle {
	Wikimedia
mut:
	path   string
	prefix ?string
}

fn (mut x WikimediaArticle) setup() ! {
	x.Wikimedia.setup()!

	mut path := x.group(-1)
	if v(path).idx(2)! == v('/') {
		x.lang = value.slice(path, 0, 2)
		x.root = '${x.root}/${x.lang}'
		path = value.slice(path, 3)
	}
	if path.starts_with('wiki/') {
		path = path[5..]
	} else if path.starts_with('index.php/') {
		path = path[10..]
	}
	x.path = text.unquote(path)

	pre, sep, _ := text.partition(path, ':')
	if sep != '' {
		prefix := text.lower(pre)
		x.prefix = prefix
		x.subcategory = prefix
	}
}

fn (mut x WikimediaArticle) items() ! {
	file_items(mut x)!
}

fn (mut x WikimediaArticle) params() Value {
	prefix := x.prefix or { '' }
	if prefix == 'category' {
		if x.config('subcategories', v(true)).truthy() {
			x.subcategories = true
		}
		return dict({
			'generator': v('categorymembers')
			'gcmtitle':  v(x.path)
			'gcmtype':   v('file')
			'gcmlimit':  x.per_page
		})
	}

	if prefix == 'file' {
		return dict({
			'titles': v(x.path)
		})
	}

	return dict({
		'generator': v('images')
		'gimlimit':  x.per_page
		'titles':    v(x.path)
	})
}

fn (mut x WikimediaArticle) prepare_info(info Value) {
	info.set('page', x.path)
	info.set('lang', x.lang)
}

// WikimediaWiki is for all files on a MediaWiki instance.
struct WikimediaWiki {
	Wikimedia
}

fn (mut x WikimediaWiki) items() ! {
	file_items(mut x)!
}

fn (mut x WikimediaWiki) params() Value {
	// ref: https://www.mediawiki.org/wiki/API:Allpages
	return dict({
		'generator':    v('allpages')
		'gapnamespace': v(6) // "File" namespace
		'gaplimit':     x.per_page
	})
}
