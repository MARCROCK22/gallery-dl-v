// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://vanlifetrader.com/
module vanlifetrader

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?vanlifetrader\.com'

// site is what the classes have in common.
const site = Class{
	category: 'vanlifetrader'
	root:     'https://vanlifetrader.com'
}

pub const classes = [
	Class{
		...site
		name:          'VanlifetraderListingExtractor'
		subcategory:   'listing'
		directory_fmt: ['{category}', '{title}']
		filename_fmt:  '{listing_id}_{num:>02}.{extension}'
		archive_fmt:   '{listing_id}_{num}'
		pattern:       base_pattern + '/listing/([^/?#]+)'
		example:       'https://vanlifetrader.com/listing/YEAR-MAKE-MODEL-HASH/'
		new:           fn () Site {
			return &VanlifetraderListing{}
		}
	},
	Class{
		...site
		name:        'VanlifetraderExploreExtractor'
		subcategory: 'explore'
		pattern:     base_pattern + '/explore'
		example:     'https://vanlifetrader.com/explore/'
		new:         fn () Site {
			return &VanlifetraderExplore{}
		}
	},
]

// Vanlifetrader is the base of the vanlifetrader extractors.
struct Vanlifetrader {
	extractor.Extractor
}

fn api_listing_metadata(listing Value) !Value {
	head := listing.get('yoast_head_json').or_(new_dict())
	mut title := head.get_or('og_title', '').as_str('endswith')!
	if title.ends_with(' - Vanlife Trader') {
		title = title[..title.len - 17]
	}

	return value.dict({
		'listing_id': listing.at('id')!
		'slug':       listing.at('slug')!
		'title':      v(title)
		'date':       v(dt.parse_iso(listing.at('date')!))
	})
}

fn (mut x Vanlifetrader) api_listing_images(listing_id Value) !Value {
	url := x.root + '/wp-json/wp/v2/media'
	params := value.dict({
		'parent':   listing_id
		'per_page': v(100)
		'_fields':  v('id,source_url')
	})
	return x.request_json(url, params: params)!
}

fn (mut x Vanlifetrader) api_listings(emit Emit) ! {
	url := x.root + '/wp-json/wp/v2/listing'
	per_page := 100
	mut page := 1

	for {
		listings := x.request_json(url,
			params: value.dict({
				'per_page': v(per_page)
				'page':     v(page)
				'_fields':  v('id,slug,link,date,yoast_head_json')
			})
		)!
		if !listings.truthy() {
			return
		}
		for listing in listings.iter()! {
			emit(listing)!
		}
		if listings.len() < per_page {
			return
		}
		page++
	}
}

// VanlifetraderListing is for individual van listings on vanlifetrader.com
struct VanlifetraderListing {
	Vanlifetrader
}

fn (mut x VanlifetraderListing) items() ! {
	url := x.root + '/wp-json/wp/v2/listing'
	params := v({
		'slug':    x.group(0)
		'_fields': 'id,slug,link,date,yoast_head_json'
	})
	listings := x.request_json(url, params: params)!

	if !listings.truthy() {
		return exception.not_found('listing')
	}

	listing := listings.idx(0)!
	data := api_listing_metadata(listing)!
	x.yield_directory(data)!

	for i, media in x.api_listing_images(listing.at('id')!)!.iter()! {
		image_url := media.at('source_url')!.str()
		image_data := text.nameext_from_url(image_url, data.copy())
		image_data.set('num', i + 1)
		image_data.set('media_id', media.at('id')!)
		x.yield_url(image_url, image_data)!
	}
}

// VanlifetraderExplore is for explore and search pages on vanlifetrader.com
struct VanlifetraderExplore {
	Vanlifetrader
}

fn (mut x VanlifetraderExplore) items() ! {
	data := value.dict({
		'_extractor': v('VanlifetraderListingExtractor')
	})
	x.api_listings(fn [mut x, data] (listing Value) ! {
		x.yield_queue(listing.at('link')!.str(), data)!
	})!
}
