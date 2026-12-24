// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractor for https://are.na/
module arena

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		name:             'ArenaChannelExtractor'
		request_interval: '0.5-1.5'
		useragent:        util.useragent_gallerydl
		referer:          false
		category:         'arena'
		subcategory:      'channel'
		directory_fmt:    ['{category}', '{user[full_name]} ({user[id]})',
			'{channel[title]} ({channel[id]})']
		filename_fmt:     '{num:>03}{block[id]:? //}.{extension}'
		archive_fmt:      '{channel[id]}/{block[id]}'
		root:             'https://are.na'
		pattern:          r'(?:https?://)?(?:www\.)?are\.na/[^/?#]+/([^/?#]+)'
		example:          'https://are.na/evan-collins-1522646491/cassette-futurism'
		new:              fn () Site {
			return &Channel{
				images_lazy: true
			}
		}
	},
]

// Channel is for are.na channels
struct Channel {
	extractor.GalleryExtractor
}

fn (mut x Channel) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x Channel) metadata(page string) !Value {
	url := 'https://api.are.na/v2/channels/' + x.group(0)
	channel := x.request_json(url, headers: map[string]string{})!

	channel.set('date', dt.parse_iso(channel.at('created_at')!))
	channel.set('date_updated', dt.parse_iso(channel.at('updated_at')!))
	channel.delete('contents')

	return value.dict({
		'count':   channel.get('length')
		'user':    channel.pop('user')
		'owner':   channel.pop('owner')
		'channel': channel
	})
}

fn (mut x Channel) images(page string, emit Emit) ! {
	api := 'https://api.are.na/v2/channels/${x.group(0)}/contents'
	limit := 100
	params := value.dict({
		'page': v(1)
		'per':  v(limit)
	})

	for {
		data := x.request_json(api, params: params, headers: map[string]string{})!

		contents := data.get('contents')
		if !contents.truthy() {
			return
		}

		for block in contents.arr() {
			mut url := value.none_
			attachment := block.get('attachment')
			image := block.get('image')

			if attachment.truthy() {
				// Attachments (e.g., PDFs, files)
				url = attachment.get('url')
			} else if image.truthy() {
				// Images
				original := image.get('original')
				display := image.get('display')
				large := image.get('large')
				if original.truthy() {
					// Prefer original image
					url = original.get('url')
				} else if display.truthy() {
					// Fallback to display/large image if present
					url = display.get('url')
				} else if large.truthy() {
					url = large.get('url')
				}
			}

			// Some Links/Channels may not have downloadable media
			if !url.truthy() {
				continue
			}

			block.set('date', dt.parse_iso(block.at('created_at')!))
			block.set('date_updated', dt.parse_iso(block.at('updated_at')!))

			emit(extractor.image(url.str(), value.dict({
				'block':  block
				'source': block.pop('source')
			})))!
		}

		if contents.len() < limit {
			return
		}
		params.set('page', params.get('page').int() + 1)
	}
}
