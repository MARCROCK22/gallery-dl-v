// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://cfake.com/
module cfake

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?cfake\.com'

// site is what the classes have in common.
const site = Class{
	category:      'cfake'
	directory_fmt: ['{category}', '{type}', '{type_name} ({type_id})']
	filename_fmt:  '{category}_{type_name}_{id}.{extension}'
	archive_fmt:   '{id}'
	root:          'https://cfake.com'
}

pub const classes = [
	Class{
		...site
		name:        'CfakeCelebrityExtractor'
		subcategory: 'celebrity'
		pattern:     base_pattern + r'/images/(celebrity)/([^/?#]+)/(\d+)()(?:/p(\d+))?'
		example:     'https://cfake.com/images/celebrity/NAME/123'
		new:         fn () Site {
			return &Cfake{}
		}
	},
	Class{
		...site
		name:        'CfakeCategoryExtractor'
		subcategory: 'category'
		pattern:     base_pattern + r'/images/(categories)/([^/?#]+)/(\d+)()(?:/p(\d+))?'
		example:     'https://cfake.com/images/categories/NAME/123'
		new:         fn () Site {
			return &Cfake{}
		}
	},
	Class{
		...site
		name:        'CfakeCreatedExtractor'
		subcategory: 'created'
		pattern:     base_pattern + r'/images/(created)/([^/?#]+)/(\d+)/(\d+)(?:/p(\d+))?'
		example:     'https://cfake.com/images/created/NAME/12345/123'
		new:         fn () Site {
			return &Cfake{}
		}
	},
	Class{
		...site
		name:        'CfakeCountryExtractor'
		subcategory: 'country'
		pattern:     base_pattern + r'/images/(country)/([^/?#]+)/(\d+)/(\d+)(?:/p(\d+))?'
		example:     'https://cfake.com/images/country/NAME/12345/123'
		new:         fn () Site {
			return &Cfake{}
		}
	},
]

// Cfake is all extractors: they only differ in their pattern.
struct Cfake {
	extractor.Extractor
}

fn (mut x Cfake) items() ! {
	mut type_ := x.group(0)
	type_name, type_id, sub_id := x.group(1), x.group(2), x.group(3)

	if type_.ends_with('ies') {
		type_ = type_[..type_.len - 3] + 'y'
	}

	mut pnum := text.parse_int(x.group(4), 1)
	x.kwdict.set('type', type_)
	x.kwdict.set('type_id', text.parse_int(type_id))
	x.kwdict.set('type_name', text.unquote(type_name).replace('_', ' '))
	x.kwdict.set('sub_id', text.parse_int(sub_id))
	x.kwdict.set('page', pnum)
	x.yield_directory(new_dict())!

	mut base := '${x.root}/images/${type_}/${type_name}/${type_id}'
	if sub_id != '' {
		base = '${base}/${sub_id}'
	}

	for {
		page := x.request(if pnum < 2 { base } else { '${base}/p${pnum}' })!.text()

		// Extract and yield images
		images := x.extract_images(page)
		for i, image in images {
			image.set('num', i + 1 + (pnum - 1) * 50)
			url := image.at('url')!.str()
			x.yield_url(url, text.nameext_from_url(url, image))!
		}

		// Check for next page
		if images.len == 0 {
			return
		}
		pnum = check_pagination(page) or { return }
		x.kwdict.set('page', pnum)
	}
}

// extract_images extracts image URLs and metadata from a gallery page.
fn (x &Cfake) extract_images(page string) []Value {
	mut images := []Value{}
	for item in text.extract_iter(page, '<a href="javascript:showimage(', '</div></div>') {
		// Extract image path from showimage call
		// Format: 'big.php?show=2025/filename.jpg&id_picture=...
		show_param := text.extr(item, 'show=', '&')
		if show_param == '' {
			continue
		}

		// Extract metadata
		picture_id := text.extr(item, 'id_picture=', '&')
		name_param := text.extr(item, 'p_name=', "'")

		// Extract date
		date := text.extr(item, 'id="date_vignette">', '</div>')

		// Extract rating
		rating_text := text.extr(item, 'class="current-rating"', '</li>')
		rating := text.extr(rating_text, 'width:', 'px')

		// Convert thumbnail path to full image path
		// show_param is like "2025/filename.jpg"
		image_url := '${x.root}/medias/photos/${show_param}'

		images << value.dict({
			'url':    v(image_url)
			'id':     v(text.parse_int(picture_id))
			'name':   v(text.unescape(name_param))
			'date':   v(date)
			'rating': v(rating)
		})
	}
	return images
}

// check_pagination checks if there are more pages, and returns the next page number.
fn check_pagination(page string) ?i64 {
	// Look for current page indicator
	// Format: id="num_page_current" ><a href=".../ p1">1</a>
	current_section := text.extr(page, 'id="num_page_current"', '</div>')
	if current_section == '' {
		return none
	}

	// Extract current page number from the link text
	current_page_str := text.extr(current_section, '">', '</a>')
	if current_page_str == '' {
		return none
	}

	current_page := text.parse_int(current_page_str)
	if current_page == 0 {
		return none
	}

	next_page := current_page + 1

	// Check if next page link exists anywhere in the page
	// Look for href="/images/.../pN" pattern
	if page.contains('/p${next_page}"') || page.contains('/p${next_page} ') {
		return next_page
	}

	return none
}
