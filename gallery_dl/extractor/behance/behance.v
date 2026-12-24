// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.behance.net/
module behance

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, RequestArgs, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_dict, new_list, v }

// site is what the classes have in common.
const site = Class{
	category:         'behance'
	categorytransfer: true
	root:             'https://www.behance.net'
	tls12:            false
	browser:          'firefox'
	request_interval: '2.0-4.0'
}

pub const classes = [
	Class{
		...site
		name:             'BehanceGalleryExtractor'
		subcategory:      'gallery'
		categorytransfer: false
		directory_fmt:    ['{category}', '{owners:J, }', '{id} {name}']
		filename_fmt:     '{category}_{id}_{num:>02}.{extension}'
		archive_fmt:      '{id}_{num}'
		pattern:          r'(?:https?://)?(?:www\.)?behance\.net/gallery/(\d+)'
		example:          'https://www.behance.net/gallery/12345/TITLE'
		new:              fn () Site {
			return &BehanceGallery{}
		}
	},
	Class{
		...site
		name:        'BehanceUserExtractor'
		subcategory: 'user'
		pattern:     r'(?:https?://)?(?:www\.)?behance\.net/([^/?#]+)/?$'
		example:     'https://www.behance.net/USER'
		new:         fn () Site {
			return &BehanceUser{}
		}
	},
	Class{
		...site
		name:        'BehanceCollectionExtractor'
		subcategory: 'collection'
		pattern:     r'(?:https?://)?(?:www\.)?behance\.net/(?:moodboard|collection)/(\d+)'
		example:     'https://www.behance.net/collection/12345/TITLE'
		new:         fn () Site {
			return &BehanceCollection{}
		}
	},
]

// Behance is the base of the behance extractors.
struct Behance {
	extractor.Extractor
mut:
	bcp string
}

// GalleriesSite is a site whose items() is gallery_urls().
interface GalleriesSite {
	Site
mut:
	// galleries emits all relevant galleries.
	galleries(emit Emit) !
}

fn (mut x Behance) init() ! {
	x.bcp = x.cookies.get('bcp', 'www.behance.net') or {
		bcp := util.generate_uuid()
		x.cookies.set('bcp', bcp, 'www.behance.net')
		bcp
	}
}

// gallery_urls is BehanceExtractor.items().
fn gallery_urls(mut s GalleriesSite) ! {
	mut x := s.base()
	s.galleries(fn [mut x] (gallery Value) ! {
		gallery.set('_extractor', 'BehanceGalleryExtractor')
		url := gallery.at('url')!.str()
		update(gallery)!
		x.yield_queue(url, gallery)!
	})!
}

fn (mut x Behance) request_html(url string) !string {
	mut args := RequestArgs{
		headers: {
			'Accept':         'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8'
			'Sec-Fetch-Dest': 'document'
			'Sec-Fetch-Mode': 'navigate'
			'Sec-Fetch-Site': 'none'
			'Sec-Fetch-User': '?1'
			'Priority':       'u=0, i'
		}
		cookies: {
			'gk_suid': '50010966'
			'gki':     'feature_progressive_profile:false,'
			'gpv':     'behance.net:profile:default'
		}
	}

	response := x.request(url, args) or {
		exc := exception.get(err) or { return err }
		if !exc.kind.is_a(.http) || exc.status != 403 {
			return err
		}
		val := text.extr(exc.response.text(), 'js_challenge_value=', ';')
		if val == '' {
			return err
		}

		args.interval = false
		x.cookies.set('js_challenge_value', val, 'www.behance.net')
		return x.request(url, args)!.text()
	}
	return response.text()
}

fn (mut x Behance) request_graphql(opname string, variables Value) !Value {
	url := x.root + '/v3/graphql'
	headers := {
		'X-BCP':            x.bcp
		'X-Requested-With': 'XMLHttpRequest'
	}
	data := value.dict({
		'query':     v(graphql[opname])
		'variables': variables
	})

	return x.request_json(url, method: 'POST', headers: headers, json: data)!.at('data')!
}

fn update(data Value) ! {
	// compress data to simple lists
	fields := data.get('fields')
	if fields.truthy() && fields.idx(0)!.is_dict() {
		names := new_list()
		for field in fields.arr() {
			names.push(field.get('name').or_(field.get('label')))
		}
		data.set('fields', names)
	}

	owners := new_list()
	for owner in data.at('owners')!.iter()! {
		owners.push(owner.get('display_name').or_(owner.get('displayName')))
	}
	data.set('owners', owners)

	mut tags := data.get('tags').or_(value.tuple([]))
	if tags.truthy() && tags.idx(0)!.is_dict() {
		titles := new_list()
		for tag in tags.arr() {
			titles.push(tag.at('title')!)
		}
		tags = titles
	}
	data.set('tags', tags)

	data.set('date', dt.parse_ts(data.get('publishedOn').or_(data.get('conceived_on')).or_(v(0))))

	creator := data.get('creator')
	if creator.truthy() {
		creator.set('name', creator.at('url')!.as_str('rpartition')!.all_after_last('/'))
	}

	// backwards compatibility
	data.set('gallery_id', data.at('id')!)
	data.set('title', data.at('name')!)
	for i, owner in owners.arr() {
		if !owner.is_str() {
			return value.new_error('TypeError',
				'sequence item ${i}: expected str instance, ${owner.type_name()} found')
		}
	}
	data.set('user', owners.join(', '))
}

// BehanceGallery is for image galleries from www.behance.net.
struct BehanceGallery {
	Behance
mut:
	modules []string
}

// File is the URL of a file, and the module that it is from.
struct File {
	url     string
	module_ Value
}

fn (mut x BehanceGallery) init() ! {
	x.Behance.init()!

	modules := x.config('modules')
	x.modules = if !modules.truthy() {
		['image', 'video', 'mediacollection', 'embed']
	} else if modules.is_str() {
		modules.s.split(',')
	} else {
		modules.iter()!.map(it.str())
	}
}

fn (mut x BehanceGallery) items() ! {
	data := x.get_gallery_data()!
	imgs := x.get_images(data)!
	data.set('count', imgs.len)

	x.yield_directory(data)!
	for i, img in imgs {
		data.set('num', i + 1)
		data.set('module', img.module_)
		data.set('extension', img.module_.get('extension').or_(v(text.ext_from_url(img.url))))
		x.yield_url(img.url, data)!
	}
}

// get_gallery_data collects the gallery info dict.
fn (mut x BehanceGallery) get_gallery_data() !Value {
	url := '${x.root}/gallery/${x.group(0)}/a'
	page := x.request_html(url)!

	data := util.json_loads(text.extr(page, 'id="beconfig-store_state">', '</script>'))!
	project := data.at('project', 'project')!
	update(project)!
	return project
}

// get_images extracts image results from an API response.
fn (mut x BehanceGallery) get_images(data Value) ![]File {
	modules := data.at('modules')!
	if !modules.truthy() {
		access := data.get('matureAccess')
		if access == v('logged-out') {
			return exception.authorization('Mature content galleries require logged-in cookies')
		}
		if access == v('restricted-safe') {
			return exception.authorization('Mature content blocked in account settings')
		}
		if access.truthy() && access != v('allowed') {
			return exception.authorization()
		}
		return []
	}

	mut results := []File{}
	for module_ in modules.iter()! {
		mtype := text.lower(value.slice(module_.at('__typename')!.str(), 0, -6))

		if mtype !in x.modules {
			x.log.debug("Skipping '${mtype}' module")
			continue
		}

		match mtype {
			'image' {
				sizes := new_dict()
				for size in module_.at('imageSizes', 'allAvailable')!.iter()! {
					parts := text.rsplit(size.at('url')!.as_str('rsplit')!, '/', 2)
					if parts.len < 2 {
						return value.new_error('IndexError', 'list index out of range')
					}
					sizes.set(parts[1], size)
				}
				size := sizes.get('source').or_(sizes.get('max_3840')).or_(sizes.get('fs')).or_(sizes.get('hd')).or_(sizes.get('disp'))
				results << File{size.at('url')!.str(), module_}
			}
			'video' {
				if url := x.video_url(module_) {
					results << File{url, module_}
					continue
				} else {
					x.log.debug('${exception.name(err)}: ${err.msg()}')
				}

				renditions := module_.at('videoData', 'renditions') or {
					x.log.warning('No download URLs for video ${module_.get('id').or_(v('???'))}')
					continue
				}

				url := rendition_url(renditions) or {
					x.log.debug('${exception.name(err)}: ${err.msg()}')
					'ytdl:' + renditions.idx(-1)!.at('url')!.to_str()!
				}

				results << File{url, module_}
			}
			'mediacollection' {
				for component in module_.at('components')!.iter()! {
					sizes := component.at('imageSizes')!
					if !sizes.is_dict() {
						return value.new_error('AttributeError',
							"'${sizes.type_name()}' object has no attribute 'values'")
					}
					for size in sizes.values() {
						if size.truthy() {
							mut parts := size.at('url')!.as_str('split')!.split('/')
							if parts.len < 5 {
								return value.new_error('IndexError',
									'list assignment index out of range')
							}
							parts[4] = 'source'
							results << File{parts.join('/'), module_}
							break
						}
					}
				}
			}
			'embed' {
				embed := module_.get('originalEmbed').or_(module_.get('fluidEmbed'))
				if embed.truthy() {
					url := text.unescape(text.extr(embed.str(), 'src="', '"'))
					module_.set('extension', 'mp4')
					results << File{'ytdl:' + url, module_}
				}
			}
			'text' {
				module_.set('extension', 'txt')
				results << File{'text:' + module_.at('text')!.to_str()!, module_}
			}
			else {}
		}
	}

	return results
}

// video_url is the URL of the video in the player of a video module.
fn (mut x BehanceGallery) video_url(module_ Value) !string {
	mut url := text.extr(module_.at('embed')!.str(), 'src="', '"')
	page := x.request(text.unescape(url))!.text()

	url = text.extr(page, '<source src="', '"')
	if text.ext_from_url(url) == 'm3u8' {
		url = 'ytdl:' + url
		module_.set('_ytdl_manifest', 'hls')
		module_.set('extension', 'mp4')
	}
	return url
}

// rendition_url is the URL of the last rendition that is not a playlist.
fn rendition_url(renditions Value) !string {
	urls := new_list()
	for r in renditions.iter()! {
		url := r.at('url')!
		if text.ext_from_url(url.str()) != 'm3u8' {
			urls.push(url)
		}
	}
	return urls.idx(-1)!.str()
}

// BehanceUser is for a user's galleries from www.behance.net.
struct BehanceUser {
	Behance
}

fn (mut x BehanceUser) items() ! {
	gallery_urls(mut x)!
}

fn (mut x BehanceUser) galleries(emit Emit) ! {
	endpoint := 'GetProfileProjects'
	variables := value.dict({
		'username': v(x.group(0))
		'after':    v('MAo=') // "0" in base64
	})

	for {
		data := x.request_graphql(endpoint, variables)!
		items := data.at('user', 'profileProjects')!
		for node in items.at('nodes')!.iter()! {
			emit(node)!
		}

		info := items.at('pageInfo')!
		if !info.at('hasNextPage')!.truthy() {
			break
		}
		variables.set('after', info.at('endCursor')!)
	}
}

// BehanceCollection is for a collection's galleries from www.behance.net.
struct BehanceCollection {
	Behance
}

fn (mut x BehanceCollection) items() ! {
	gallery_urls(mut x)!
}

fn (mut x BehanceCollection) galleries(emit Emit) ! {
	endpoint := 'GetMoodboardItemsAndRecommendations'
	variables := value.dict({
		'afterItem':                v('MAo=') // "0" in base64
		'firstItem':                v(40)
		'id':                       v(x.group(0)).to_int()!
		'shouldGetItems':           v(true)
		'shouldGetMoodboardFields': v(false)
		'shouldGetRecommendations': v(false)
	})

	for {
		data := x.request_graphql(endpoint, variables)!
		items := data.at('moodboard', 'items')!

		for node in items.at('nodes')!.iter()! {
			emit(node.at('entity')!)!
		}

		info := items.at('pageInfo')!
		if !info.at('hasNextPage')!.truthy() {
			break
		}
		variables.set('afterItem', info.at('endCursor')!)
	}
}
