// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://leakgallery.com
module leakgallery

import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?leakgallery\.com'

// site is what the classes have in common.
const site = Class{
	root:          'https://leakgallery.com'
	category:      'leakgallery'
	directory_fmt: ['{category}', '{creator}']
	filename_fmt:  '{id}_{filename}.{extension}'
	archive_fmt:   '{creator}_{id}'
}

pub const classes = [
	Class{
		...site
		name:        'LeakgalleryUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/(?!trending-medias|most-liked|random/medias)([^/?#]+)(?:/(Photos|Videos|All))?(?:/(MostRecent|MostViewed|MostLiked))?/?\$'
		example:     'https://leakgallery.com/creator'
		new:         fn () Site {
			return &LeakgalleryUser{}
		}
	},
	Class{
		...site
		name:        'LeakgalleryTrendingExtractor'
		subcategory: 'trending'
		pattern:     base_pattern + r'/trending-medias(?:/([\w-]+))?'
		example:     'https://leakgallery.com/trending-medias/Week'
		new:         fn () Site {
			return &LeakgalleryTrending{}
		}
	},
	Class{
		...site
		name:        'LeakgalleryMostlikedExtractor'
		subcategory: 'mostliked'
		pattern:     base_pattern + '/most-liked'
		example:     'https://leakgallery.com/most-liked'
		new:         fn () Site {
			return &LeakgalleryMostliked{}
		}
	},
	Class{
		...site
		name:        'LeakgalleryPostExtractor'
		browser:     'firefox'
		subcategory: 'post'
		pattern:     base_pattern + r'/([^/?#]+)/((?:[\w-]+-)?\d+)'
		example:     'https://leakgallery.com/CREATOR/SLUG-12345'
		new:         fn () Site {
			return &LeakgalleryPost{}
		}
	},
]

struct Leakgallery {
	extractor.Extractor
}

// prepare_media sets the metadata of a file and returns its URL, or '' if its path has been seen.
fn prepare_media(media Value, creator ?string, mut seen map[string]bool) !string {
	path := media.at('file_path')!
	key := path.hash_key()!
	if key in seen {
		return ''
	}
	seen[key] = true

	if name := creator {
		media.set('creator', name)
	} else {
		username := media.at('profile', 'username') or { value.none_ }
		media.set('creator', username.or_(v('unknown')))
	}

	url := 'https://cdn.leakgallery.com/' + path.to_str()!
	media.set('url', url)
	text.nameext_from_url(url, media)
	return url
}

// medias are the media items of a page, and nothing after the last one.
fn (mut x Leakgallery) medias(url string, params Value) ![]Value {
	data := x.request_json(url, params: params)!

	if !data.truthy() {
		return []
	}
	if data.contains('medias') {
		// nothing if it is not a list
		return data.at('medias')!.arr()
	}
	return data.iter()!
}

fn (mut x Leakgallery) pagination(typ string, base string, params Value, creator ?string) ! {
	mut pnum := 1
	for {
		medias := x.medias(base + pnum.str(), params) or {
			x.log.error('Failed to retrieve ${typ} page ${pnum}: ${err.msg()}')
			return
		}
		if medias.len == 0 {
			return
		}

		mut seen := map[string]bool{}
		for media in medias {
			url := prepare_media(media, creator, mut seen) or {
				x.log.error('Failed to retrieve ${typ} page ${pnum}: ${err.msg()}')
				return
			}
			if url == '' {
				continue
			}
			x.yield_directory(media)!
			x.yield_url(url, media)!
		}
		pnum++
	}
}

// LeakgalleryUser is for profile posts on leakgallery.com
struct LeakgalleryUser {
	Leakgallery
}

fn (mut x LeakgalleryUser) items() ! {
	creator, mtype, msort := x.group(0), x.group(1), x.group(2)
	base := 'https://api.leakgallery.com/profile/${creator}/'
	params := v({
		'type': if mtype != '' { mtype } else { 'All' }
		'sort': if msort != '' { msort } else { 'MostRecent' }
	})
	x.pagination(creator, base, params, creator)!
}

// LeakgalleryTrending is for trending posts on leakgallery.com
struct LeakgalleryTrending {
	Leakgallery
}

fn (mut x LeakgalleryTrending) items() ! {
	period := if x.group(0) != '' { x.group(0) } else { 'Last-Hour' }
	base := 'https://api.leakgallery.com/popular/media/${period}/'
	x.pagination('trending', base, value.none_, none)!
}

// LeakgalleryMostliked is for most liked posts on leakgallery.com
struct LeakgalleryMostliked {
	Leakgallery
}

fn (mut x LeakgalleryMostliked) items() ! {
	base := 'https://api.leakgallery.com/most-liked/'
	x.pagination('most-liked', base, value.none_, none)!
}

// LeakgalleryPost is for individual posts on leakgallery.com
struct LeakgalleryPost {
	Leakgallery
}

fn (mut x LeakgalleryPost) items() ! {
	creator, post_id := x.group(0), x.group(1)

	response := x.request('https://leakgallery.com/${creator}/${post_id}') or {
		x.log.error('Failed to extract post page ${creator}/${post_id}: ${err.msg()}')
		return
	}
	page := response.text()
	video_pattern := r'https://cdn\.leakgallery\.com/content[^/?#]*/(?:compressed_)?watermark_[^"]+\.(?:mp4|mov|m4a|webm)'
	image_pattern := r'https://cdn\.leakgallery\.com/content[^/?#]*/watermark_[^"]+\.(?:jpe?g|png)'
	mut urls := re.re(video_pattern).findall(page)
	urls << re.re(image_pattern).findall(page)

	mut seen := map[string]bool{}
	for url in urls {
		if url in seen {
			continue
		}
		seen[url] = true
		data := v({
			'id':      post_id
			'creator': creator
			'url':     url
		})
		text.nameext_from_url(url, data)
		x.yield_directory(data)!
		x.yield_url(url, data)!
	}
}
