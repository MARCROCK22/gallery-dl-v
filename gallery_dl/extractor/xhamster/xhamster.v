// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://xhamster.com/
module xhamster

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?((?:[\w-]+\.)?xhamster(?:\d?\.(?:com|one|desi)|\.porncache\.net))'

// site is what the classes have in common.
const site = Class{
	category: 'xhamster'
}

pub const classes = [
	Class{
		...site
		name:          'XhamsterGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{user[name]}', '{gallery[id]} {gallery[title]}']
		filename_fmt:  '{num:>03}_{id}.{extension}'
		archive_fmt:   '{id}'
		pattern:       base_pattern + '(/photos/gallery/[^/?#]+)'
		example:       'https://xhamster.com/photos/gallery/12345'
		new:           fn () Site {
			return &XhamsterGallery{}
		}
	},
	Class{
		...site
		name:        'XhamsterUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/users/([^/?#]+)(?:/photos)?/?(?:\$|[?#])'
		example:     'https://xhamster.com/users/USER/photos'
		new:         fn () Site {
			return &XhamsterUser{}
		}
	},
]

// Xhamster is the base of the xhamster extractors.
struct Xhamster {
	extractor.Extractor
}

fn (mut x Xhamster) setup() ! {
	x.root = 'https://' + x.group(0)
}

// XhamsterGallery is for image galleries on xhamster.com.
struct XhamsterGallery {
	Xhamster
mut:
	data Value
	num  int
}

fn (mut x XhamsterGallery) items() ! {
	data := x.metadata()!
	x.yield_directory(data)!
	x.images(fn [mut x, data] (image Value) ! {
		x.num++
		url := image.at('imageURL')!.str()
		image.update(data)
		text.nameext_from_url(url, image)
		image.set('num', x.num)
		image.set('extension', 'webp')
		x.yield_url(url, image)!
	})!
}

fn (mut x XhamsterGallery) metadata() !Value {
	x.data = x.extract_data(x.root + x.group(1))!

	gallery := x.data.at('galleryPage')!
	info := gallery.at('infoProps')!
	author := info.at('authorInfoProps')!
	button := info.at('subscribeButtonProps')!
	crumbs := gallery.at('breadCrumbsProps', 'breadCrumbs')!
	photos := gallery.at('photoItems')!

	user := value.dict({
		'id':          v(text.parse_int(button.at('id')!))
		'url':         author.at('authorLink')!
		'name':        author.at('authorName')!
		'verified':    v(author.get('verified').truthy())
		'subscribers': button.at('subscribers')!
	})
	id := text.parse_int(gallery.at('id')!)
	tags := value.new_list()
	for tag in info.at('categoriesTags')!.iter()! {
		tags.push(tag.at('label')!)
	}
	return value.dict({
		'user':    user
		'gallery': value.dict({
			'id':          v(id)
			'tags':        tags
			'date':        v(dt.parse_ts(author.at('createdDate')!))
			'views':       v(text.parse_int(info.at('viewsInfoProps', 'views')!))
			'title':       if crumbs.truthy() { crumbs.idx(-1)!.at('name')! } else { v('') }
			'description': info.at('description')!
			'thumbnail':   if photos.truthy() { photos.idx(0)!.at('imgSrcset')! } else { v('') }
		})
		'count':   v(text.parse_int(gallery.at('photosCount')!))
	})
}

fn (mut x XhamsterGallery) images(emit Emit) ! {
	mut data := x.data
	x.data = value.none_

	for {
		for photo in data.at('galleryPage', 'photoItems')!.iter()! {
			emit(value.dict({
				'id':       photo.at('id')!
				'imageURL': photo.at('imgSrc')!
				'thumbURL': photo.at('imgSrcset')!
				'pageURL':  photo.at('link')!
				'comments': photo.at('commentsCount')!
				'width':    photo.at('originWidth')!
				'height':   photo.at('originHeight')!
			}))!
		}

		pagination := data.at('galleryPage', 'paginationProps')!
		current := pagination.at('currentPageNumber')!
		if current.compare(pagination.at('lastPageNumber')!)! >= 0 {
			return
		}
		template := pagination.at('pageLinkTemplate')!.str()
		url := value.slice(template, 0, -3) + (current.int() + 1).str()

		data = x.extract_data(url)!
	}
}

fn (mut x XhamsterGallery) extract_data(url string) !Value {
	page := x.request(url)!.text()
	return util.json_loads(text.extr(page, 'window.initials=', '</script>').trim_right('\n\r;'))!
}

// XhamsterUser is for all galleries of an xhamster user.
struct XhamsterUser {
	Xhamster
}

fn (mut x XhamsterUser) items() ! {
	mut url := '${x.root}/users/${x.group(1)}/photos'
	data := value.dict({
		'_extractor': v('XhamsterGalleryExtractor')
	})

	for url != '' {
		mut extr := text.extract_from(x.request(url)!.text())
		for {
			url = extr.get(' role-pop" href="', '"')
			if url == '' {
				break
			}
			x.yield_queue(url, data)!
		}
		url = extr.get('data-page="next" href="', '"')
	}
}
