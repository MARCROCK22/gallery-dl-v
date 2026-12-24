// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.steamgriddb.com
module steamgriddb

import gallery_dl.exception
import gallery_dl.extractor { Class, RequestArgs, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?steamgriddb\.com'

// site is what the classes have in common.
const site = Class{
	category:      'steamgriddb'
	directory_fmt: ['{category}', '{subcategory}', '{game[id]}']
	filename_fmt:  '{game[id]}_{id}_{num:>02}.{extension}'
	archive_fmt:   '{filename}'
	root:          'https://www.steamgriddb.com'
}

pub const classes = [
	Class{
		...site
		name:        'SteamgriddbAssetExtractor'
		subcategory: 'asset'
		pattern:     base_pattern + r'/(grid|hero|logo|icon)/(\d+)'
		example:     'https://www.steamgriddb.com/grid/1234'
		new:         fn () Site {
			return &SteamgriddbAsset{}
		}
	},
	Class{
		...site
		name:        'SteamgriddbGridsExtractor'
		subcategory: 'grids'
		pattern:     base_pattern + r'/(game|collection)/(\d+)/grids(?:/(\d+))?'
		example:     'https://www.steamgriddb.com/game/1234/grids'
		new:         fn () Site {
			return &SteamgriddbAssets{
				asset_type:       'grid'
				valid_dimensions: ['460x215', '920x430', '600x900', '342x482', '660x930', '512x512',
					'1024x1024']
				valid_styles:     ['alternate', 'blurred', 'no_logo', 'material', 'white_logo']
				valid_file_types: ['png', 'jpeg', 'jpg', 'webp']
			}
		}
	},
	Class{
		...site
		name:        'SteamgriddbHeroesExtractor'
		subcategory: 'heroes'
		pattern:     base_pattern + r'/(game|collection)/(\d+)/heroes(?:/(\d+))?'
		example:     'https://www.steamgriddb.com/game/1234/heroes'
		new:         fn () Site {
			return &SteamgriddbAssets{
				asset_type:       'hero'
				valid_dimensions: ['1920x620', '3840x1240', '1600x650']
				valid_styles:     ['alternate', 'blurred', 'material']
				valid_file_types: ['png', 'jpeg', 'jpg', 'webp']
			}
		}
	},
	Class{
		...site
		name:        'SteamgriddbLogosExtractor'
		subcategory: 'logos'
		pattern:     base_pattern + r'/(game|collection)/(\d+)/logos(?:/(\d+))?'
		example:     'https://www.steamgriddb.com/game/1234/logos'
		new:         fn () Site {
			return &SteamgriddbAssets{
				asset_type:       'logo'
				valid_styles:     ['official', 'white', 'black', 'custom']
				valid_file_types: ['png', 'webp']
			}
		}
	},
	Class{
		...site
		name:        'SteamgriddbIconsExtractor'
		subcategory: 'icons'
		pattern:     base_pattern + r'/(game|collection)/(\d+)/icons(?:/(\d+))?'
		example:     'https://www.steamgriddb.com/game/1234/icons'
		new:         fn () Site {
			return &SteamgriddbAssets{
				asset_type:       'icon'
				valid_dimensions: icon_dimensions
				valid_styles:     ['official', 'custom']
				valid_file_types: ['png', 'ico']
			}
		}
	},
]

const language_codes = [
	'aa',
	'ab',
	'ae',
	'af',
	'ak',
	'am',
	'an',
	'ar',
	'as',
	'av',
	'ay',
	'az',
	'ba',
	'be',
	'bg',
	'bh',
	'bi',
	'bm',
	'bn',
	'bo',
	'br',
	'bs',
	'ca',
	'ce',
	'ch',
	'co',
	'cr',
	'cs',
	'cu',
	'cv',
	'cy',
	'da',
	'de',
	'dv',
	'dz',
	'ee',
	'el',
	'en',
	'eo',
	'es',
	'et',
	'eu',
	'fa',
	'ff',
	'fi',
	'fj',
	'fo',
	'fr',
	'fy',
	'ga',
	'gd',
	'gl',
	'gn',
	'gu',
	'gv',
	'ha',
	'he',
	'hi',
	'ho',
	'hr',
	'ht',
	'hu',
	'hy',
	'hz',
	'ia',
	'id',
	'ie',
	'ig',
	'ii',
	'ik',
	'io',
	'is',
	'it',
	'iu',
	'ja',
	'jv',
	'ka',
	'kg',
	'ki',
	'kj',
	'kk',
	'kl',
	'km',
	'kn',
	'ko',
	'kr',
	'ks',
	'ku',
	'kv',
	'kw',
	'ky',
	'la',
	'lb',
	'lg',
	'li',
	'ln',
	'lo',
	'lt',
	'lu',
	'lv',
	'mg',
	'mh',
	'mi',
	'mk',
	'ml',
	'mn',
	'mr',
	'ms',
	'mt',
	'my',
	'na',
	'nb',
	'nd',
	'ne',
	'ng',
	'nl',
	'nn',
	'no',
	'nr',
	'nv',
	'ny',
	'oc',
	'oj',
	'om',
	'or',
	'os',
	'pa',
	'pi',
	'pl',
	'ps',
	'pt',
	'qu',
	'rm',
	'rn',
	'ro',
	'ru',
	'rw',
	'sa',
	'sc',
	'sd',
	'se',
	'sg',
	'si',
	'sk',
	'sl',
	'sm',
	'sn',
	'so',
	'sq',
	'sr',
	'ss',
	'st',
	'su',
	'sv',
	'sw',
	'ta',
	'te',
	'tg',
	'th',
	'ti',
	'tk',
	'tl',
	'tn',
	'to',
	'tr',
	'ts',
	'tt',
	'tw',
	'ty',
	'ug',
	'uk',
	'ur',
	'uz',
	've',
	'vi',
	'vo',
	'wa',
	'wo',
	'xh',
	'yi',
	'yo',
	'za',
	'zh',
	'zu',
]

const file_ext_to_mime = {
	'png':  'image/png'
	'jpeg': 'image/jpeg'
	'jpg':  'image/jpeg'
	'webp': 'image/webp'
	'ico':  'image/vnd.microsoft.icon'
	'all':  'all'
}

const icon_dimensions = [
	'8x8',
	'10x10',
	'14x14',
	'16x16',
	'20x20',
	'24x24',
	'28x28',
	'32x32',
	'35x35',
	'40x40',
	'48x48',
	'54x54',
	'56x56',
	'57x57',
	'60x60',
	'64x64',
	'72x72',
	'76x76',
	'80x80',
	'90x90',
	'96x96',
	'100x100',
	'114x114',
	'120x120',
	'128x128',
	'144x144',
	'150x150',
	'152x152',
	'160x160',
	'180x180',
	'192x192',
	'194x194',
	'256x256',
	'310x310',
	'512x512',
	'768x768',
	'1024x1024',
]

// Steamgriddb is the base of the SteamGridDB extractors.
struct Steamgriddb {
	extractor.Extractor
}

// AssetSite is a site whose items() is asset_items().
interface AssetSite {
	Site
mut:
	assets(emit Emit) !
}

fn (mut x Steamgriddb) init() ! {
	x.cookies_update(v({
		'userprefs': '%7B%22adult%22%3Afalse%7D'
	}))
}

// asset_items is SteamgriddbExtractor.items().
fn asset_items(mut s AssetSite) ! {
	mut x := s.base()
	download_fake_png := x.config('download-fake-png', v(true)).truthy()

	s.assets(fn [mut x, download_fake_png] (asset Value) ! {
		fake_png := if download_fake_png { asset.get('fake_png') } else { value.none_ }

		asset.set('count', if fake_png.truthy() { 2 } else { 1 })
		x.yield_directory(asset)!

		asset.set('num', 1)
		url := asset.at('url')!.str()
		x.yield_url(url, text.nameext_from_url(url, asset))!

		if fake_png.truthy() {
			asset.set('num', 2)
			asset.set('_http_adjust_extension', false)
			x.yield_url(fake_png.str(), text.nameext_from_url(fake_png.str(), asset))!
		}
	})!
}

fn (mut x Steamgriddb) call(endpoint string, a RequestArgs) !Value {
	data := x.request_json(x.root + endpoint, a)!
	if !data.at('success')!.truthy() {
		return exception.abort(data.at('error')!.str())
	}
	return data.at('data')!
}

// SteamgriddbAssets is for a list of assets.
struct SteamgriddbAssets {
	Steamgriddb
	asset_type       string
	valid_dimensions []string
	valid_styles     []string
	valid_file_types []string
mut:
	game_id       Value
	collection_id Value
	page          i64
}

fn (mut x SteamgriddbAssets) setup() ! {
	list_type := x.group(0)
	id := v(x.group(1)).to_int()!
	if list_type == 'game' {
		x.game_id = id
	}
	if list_type == 'collection' {
		x.collection_id = id
	}
	x.page = if x.group(2) != '' { v(x.group(2)).to_int()!.int() } else { i64(1) }
}

fn (mut x SteamgriddbAssets) items() ! {
	asset_items(mut x)!
}

fn (mut x SteamgriddbAssets) assets(emit Emit) ! {
	limit := i64(48)
	mut page := if x.page - 1 < 0 { x.page - 1 } else { i64(0) }

	sort := x.config('sort', v('score_desc'))
	if !sort.is_str() || sort.s !in ['score_desc', 'score_asc', 'score_old_desc', 'score_old_asc',
		'age_desc', 'age_asc'] {
		return exception.abort("Invalid sort '${sort}'")
	}

	json := value.dict({
		'static':     x.config('static', v(true))
		'animated':   x.config('animated', v(true))
		'humor':      x.config('humor', v(true))
		'nsfw':       x.config('nsfw', v(true))
		'epilepsy':   x.config('epilepsy', v(true))
		'untagged':   x.config('untagged', v(true))
		'asset_type': v(x.asset_type)
		'limit':      v(limit)
		'order':      sort
	})
	if x.valid_dimensions.len > 0 {
		json.set('dimensions', x.config_list('dimensions', 'dimension', x.valid_dimensions)!)
	}
	json.set('styles', x.config_list('styles', 'style', x.valid_styles)!)
	json.set('languages', x.config_list('languages', 'language', language_codes)!)
	file_types := x.config_list('file-types', 'file type', x.valid_file_types)!
	json.set('mime', file_types.strings().map(file_ext_to_mime[it]))

	if x.game_id.truthy() {
		json.set('game_id', [x.game_id])
	} else {
		json.set('collection_id', x.collection_id)
	}

	for {
		json.set('page', page)

		data := x.call('/api/public/search/assets', method: 'POST', json: json)!
		for asset in data.at('assets')!.iter()! {
			if !asset.get('game').truthy() {
				asset.set('game', data.at('game')!)
			}
			emit(asset)!
		}

		if data.at('total')!.compare(v(limit * page))! <= 0 {
			break
		}
		page++
	}
}

fn (mut x SteamgriddbAssets) config_list(key string, type_name string, valid_values []string) !Value {
	mut val := x.config(key)
	if val.is_str() {
		val = v(val.s.split(','))
	}

	if val.is_none() || val.contains('all') {
		return v(['all'])
	}

	for i in val.iter()! {
		if !i.is_str() || i.s !in valid_values {
			return exception.abort("Invalid ${type_name} '${i}'")
		}
	}

	return val
}

// SteamgriddbAsset is for a single asset.
struct SteamgriddbAsset {
	Steamgriddb
mut:
	asset_type string
	asset_id   string
}

fn (mut x SteamgriddbAsset) setup() ! {
	x.asset_type = x.group(0)
	x.asset_id = x.group(1)
}

fn (mut x SteamgriddbAsset) items() ! {
	asset_items(mut x)!
}

fn (mut x SteamgriddbAsset) assets(emit Emit) ! {
	endpoint := '/api/public/asset/' + x.asset_type + '/' + x.asset_id
	asset := x.call(endpoint)!.at('asset')!
	if asset.is_none() {
		return exception.not_found('asset (${x.asset_type}:${x.asset_id})')
	}
	emit(asset)!
}
