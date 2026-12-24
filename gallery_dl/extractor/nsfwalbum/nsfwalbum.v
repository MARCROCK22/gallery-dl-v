// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://nsfwalbum.com/
module nsfwalbum

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		name:          'NsfwalbumAlbumExtractor'
		category:      'nsfwalbum'
		subcategory:   'album'
		directory_fmt: ['{category}', '{album_id} {title}']
		filename_fmt:  '{album_id}_{num:>03}_{id}.{extension}'
		archive_fmt:   '{id}'
		root:          'https://nsfwalbum.com'
		referer:       false
		pattern:       r'(?:https?://)?(?:www\.)?nsfwalbum\.com(/album/(\d+))'
		example:       'https://nsfwalbum.com/album/12345'
		new:           fn () Site {
			return &Album{}
		}
	},
	Class{
		name:         'NsfwalbumImageExtractor'
		category:     'nsfwalbum'
		subcategory:  'image'
		filename_fmt: '{id}.{extension}'
		archive_fmt:  '{id}'
		root:         'https://nsfwalbum.com'
		referer:      false
		pattern:      r'(?:https?://)?(?:www\.)?nsfwalbum\.com/photo/(\d+)'
		example:      'https://nsfwalbum.com/photo/12345'
		new:          fn () Site {
			return &Image{}
		}
	},
]

// Nsfwalbum is the base of the nsfwalbum extractors.
struct Nsfwalbum {
	extractor.GalleryExtractor
}

fn (mut x Nsfwalbum) setup() ! {
	x.GalleryExtractor.setup()!
	x.images_lazy = true
}

// image_files is NsfwalbumExtractor.images(), for the images with these IDs.
fn (mut x Nsfwalbum) image_files(image_ids []string, emit Emit) ! {
	for image_id in image_ids {
		mut spirit := ''
		mut tries := i64(0)
		mut data := ?Value(none)

		for tries <= x.retries {
			if spirit == '' {
				spirit = x.spirit(image_id) or {
					tries++
					continue
				}
			}
			data = x.request_json(x.root + '/backend.php',
				params: value.dict({
					'spirit': v(spirit)
					'photo':  v(image_id)
				})
			) or {
				tries++
				continue
			}
			break
		}

		image := data or {
			x.log.warning('Unable to fetch image ${image_id}')
			continue
		}

		emit(extractor.image(image.idx(0)!.str(), value.dict({
			'id':             v(text.parse_int(image_id))
			'width':          v(text.parse_int(image.idx(1)!))
			'height':         v(text.parse_int(image.idx(2)!))
			'_http_validate': value.func('_validate_response', validate_response)
			'_fallback':      v(['${x.root}/imageProxy.php?photoId=${image_id}&spirit=${spirit}'])
		})))!
	}
}

fn (mut x Nsfwalbum) spirit(image_id string) !string {
	page := x.request(x.root + '/iframe_image.php?id=' + image_id)!.text()
	return annihilate(text.extr_opt(page, 'giraffe.annihilate("', '"') or {
		return value.new_error('TypeError', "'NoneType' object is not iterable")
	})
}

fn validate_response(args []Value) !Value {
	url := args[0].get('url').str()
	return v(!url.ends_with('/no_image.jpg') && !url.ends_with('/placeholder.png')
		&& !url.ends_with('/error.jpg'))
}

fn annihilate(val string) string {
	return val.runes().map(rune(u32(it) ^ 6)).string()
}

// Album is for image albums on nsfwalbum.com
struct Album {
	Nsfwalbum
}

fn (mut x Album) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x Album) skip_files(num int) !int {
	x.enum_start += num
	return num
}

fn (mut x Album) metadata(page string) !Value {
	mut extr := text.extract_from(page)
	return value.dict({
		'album_id': v(text.parse_int(x.group(1)))
		'title':    v(text.unescape(extr.get('<h6>', '</h6>')))
		'models':   v(text.split_html(extr.get('"models"> Models:', '</div>')))
		'studio':   v(text.remove_html(extr.get('"models"> Studio:', '</div>')))
	})
}

fn (mut x Album) images(page string, emit Emit) ! {
	ids := text.extract_iter(page, 'data-img-id="', '"')
	skip := if x.enum_start - 1 < ids.len { x.enum_start - 1 } else { ids.len }
	x.image_files(ids[skip..], emit)!
}

// Image is for single nsfwalbum.com images
struct Image {
	Nsfwalbum
}

fn (mut x Image) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x Image) metadata(page string) !Value {
	return value.new_dict()
}

fn (mut x Image) images(page string, emit Emit) ! {
	x.image_files([x.group(0)], emit)!
}
