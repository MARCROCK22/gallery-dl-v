// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://girlsreleased.com/
module girlsreleased

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?girlsreleased\.com'

// site is what the classes have in common.
const site = Class{
	category:             'girlsreleased'
	root:                 'https://girlsreleased.com'
	request_interval:     '0.5'
	request_interval_min: 0.2
}

pub const classes = [
	Class{
		...site
		name:        'GirlsreleasedSetExtractor'
		subcategory: 'set'
		pattern:     base_pattern + r'/set/(\d+)'
		example:     'https://girlsreleased.com/set/12345'
		new:         fn () Site {
			return &Set{}
		}
	},
	Class{
		...site
		name:        'GirlsreleasedModelExtractor'
		subcategory: 'model'
		pattern:     base_pattern + r'/model/(\d+(?:/.+)?)'
		example:     'https://girlsreleased.com/model/12345/MODEL'
		new:         fn () Site {
			return &Listing{
				path: 'model'
			}
		}
	},
	Class{
		...site
		name:        'GirlsreleasedSiteExtractor'
		subcategory: 'site'
		pattern:     base_pattern + r'/site/([^/?#]+(?:/model/\d+/?.*)?)'
		example:     'https://girlsreleased.com/site/SITE'
		new:         fn () Site {
			return &Listing{
				path: 'site'
			}
		}
	},
]

// Listing is for girlsreleased models and sites
struct Listing {
	extractor.Extractor
	path string
}

fn (mut x Listing) items() ! {
	data := value.dict({
		'_extractor': v('GirlsreleasedSetExtractor')
	})
	base := '${x.root}/api/0.2/sets/${x.path}/${x.group(0)}/page/'

	for pnum := 0; true; pnum++ {
		sets := x.request_json(base + pnum.str())!.at('sets')!.arr()
		if sets.len == 0 {
			return
		}

		for set in if pnum != 0 { sets[1..] } else { sets } {
			x.yield_queue(x.root + '/set/' + set.idx(0)!.to_str()!, data)!
		}
		if sets.len < 80 {
			return
		}
	}
}

// Set is for girlsreleased galleries
struct Set {
	extractor.Extractor
}

fn (mut x Set) items() ! {
	url := '${x.root}/api/0.2/set/${x.group(0)}'
	json := x.request_json(url)!.at('set')!
	images := json.at('images')!.iter()!

	mut models := []Value{}
	data := new_dict()
	data.set('title', json.at('name')!.or_(json.at('id')!))
	data.set('id', json.at('id')!)
	data.set('site', json.at('site')!)
	for model in json.at('models')!.iter()! {
		models << model.idx(1)!
	}
	data.set('model', models)
	data.set('date', dt.parse_ts(json.at('date')!))
	data.set('count', images.len)
	data.set('url', 'https://girlsreleased.com/set/' + json.at('id')!.to_str()!)
	x.yield_directory(data)!
	for i, image in images {
		data.set('num', i + 1)
		text.nameext_from_url(image.idx(5)!.str(), data)
		x.yield_queue(image.idx(3)!.str(), data)!
	}
}
