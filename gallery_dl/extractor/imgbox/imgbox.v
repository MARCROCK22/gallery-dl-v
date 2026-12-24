// Copyright 2014-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://imgbox.com/
module imgbox

import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Value, new_dict, v }

// site is what the classes have in common.
const site = Class{
	category: 'imgbox'
	root:     'https://imgbox.com'
}

pub const classes = [
	Class{
		...site
		name:          'ImgboxGalleryExtractor'
		async_mode:    true
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{title} - {gallery_key}']
		filename_fmt:  '{num:>03}-{filename}.{extension}'
		archive_fmt:   '{gallery_key}_{image_key}'
		pattern:       r'(?:https?://)?(?:www\.)?imgbox\.com/g/([A-Za-z0-9]{10})'
		example:       'https://imgbox.com/g/12345abcde'
		new:           fn () Site {
			return &ImgboxGallery{}
		}
	},
	Class{
		...site
		name:        'ImgboxImageExtractor'
		subcategory: 'image'
		archive_fmt: '{image_key}'
		pattern:     r'(?:https?://)?(?:(?:www\.|i\.)?imgbox\.com|images\d+\.imgbox\.com/[0-9a-f]{2}/[0-9a-f]{2})/([A-Za-z0-9]{8})'
		example:     'https://imgbox.com/1234abcd'
		new:         fn () Site {
			return &ImgboxImage{}
		}
	},
]

// Imgbox is the base of the imgbox extractors.
struct Imgbox {
	extractor.Extractor
}

// ImgboxSite is a site whose items() is image_items().
interface ImgboxSite {
	Site
mut:
	// get_job_metadata collects metadata for extractor-job.
	get_job_metadata() !Value
	// get_image_keys returns all image-keys.
	get_image_keys() []string
	// get_image_metadata collects metadata for a downloadable file.
	get_image_metadata(page string) !Value
}

// image_items is upstream's ImgboxExtractor.items().
fn image_items(mut s ImgboxSite) ! {
	mut x := s.base()
	data := s.get_job_metadata()!
	x.yield_directory(data)!

	for image_key in s.get_image_keys() {
		imgpage := x.request(x.root + '/' + image_key)!.text()
		imgdata := s.get_image_metadata(imgpage)!
		if imgdata.get('filename').truthy() {
			imgdata.update(data)
			imgdata.set('image_key', image_key)
			text.nameext_from_url(imgdata.get('filename').str(), imgdata)
			x.yield_url(get_image_url(imgpage), imgdata)!
		}
	}
}

fn (mut x Imgbox) get_job_metadata() !Value {
	return new_dict()
}

fn (mut x Imgbox) get_image_metadata(page string) !Value {
	data, _ := text.extract_all(page, [
		['num', '</a> &nbsp; ', ' of '],
		['', 'class="image-container"', ''],
		['filename', ' title="', '"'],
	])
	return data
}

// get_image_url extracts the download-url.
fn get_image_url(page string) string {
	return text.extr(page, 'property="og:image" content="', '"')
}

// Upstream's class is an AsynchronousMixin: it runs in a thread that is up to 5 messages ahead of the
// downloads. The messages are the same without.
struct ImgboxGallery {
	Imgbox
mut:
	gallery_key string
	image_keys  []string
}

fn (mut x ImgboxGallery) setup() ! {
	x.gallery_key = x.group(0)
}

fn (mut x ImgboxGallery) items() ! {
	image_items(mut x)!
}

fn (mut x ImgboxGallery) get_job_metadata() !Value {
	page := x.request(x.root + '/g/' + x.gallery_key)!.text()
	if page.contains('The specified gallery could not be found.') {
		return exception.not_found('gallery')
	}
	x.image_keys = re.re(r'<a href="/([^"]+)"><img alt="').findall(page)

	title, _, count := text.rpartition(text.extr(page, '<h1>', '</h1>'), ' - ')
	return v({
		'gallery_key': x.gallery_key
		'title':       text.unescape(title)
		'count':       value.slice(count, 0, -7)
	})
}

fn (mut x ImgboxGallery) get_image_keys() []string {
	return x.image_keys
}

struct ImgboxImage {
	Imgbox
mut:
	image_key string
}

fn (mut x ImgboxImage) setup() ! {
	x.image_key = x.group(0)
}

fn (mut x ImgboxImage) items() ! {
	image_items(mut x)!
}

fn (mut x ImgboxImage) get_image_keys() []string {
	return [x.image_key]
}

fn (mut x ImgboxImage) get_image_metadata(page string) !Value {
	data := x.Imgbox.get_image_metadata(page)!
	if !data.get('filename').truthy() {
		return exception.not_found('image')
	}
	return data
}
