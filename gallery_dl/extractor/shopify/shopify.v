// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Shopify instances
module shopify

import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const family = extractor.new_family('shopify', [
	Instance{
		category: 'chelseacrew'
		root:     'https://chelseacrew.com'
		pattern:  r'(?:www\.)?chelseacrew\.com'
	},
	Instance{
		category: 'fashionnova'
		root:     'https://www.fashionnova.com'
		pattern:  r'(?:www\.)?fashionnova\.com'
	},
	Instance{
		category: 'loungeunderwear'
		root:     'https://loungeunderwear.com'
		pattern:  r'(?:[a-z]+\.)?loungeunderwear\.com'
	},
	Instance{
		category: 'michaelscameras'
		root:     'https://michaels.com.au'
		pattern:  r'michaels\.com\.au'
	},
	Instance{
		category: 'modcloth'
		root:     'https://modcloth.com'
		pattern:  r'modcloth\.com'
	},
	Instance{
		category: 'ohpolly'
		root:     'https://www.ohpolly.com'
		pattern:  r'(?:www\.)?ohpolly\.com'
	},
	Instance{
		category: 'omgmiamiswimwear'
		root:     'https://www.omgmiamiswimwear.com'
		pattern:  r'(?:www\.)?omgmiamiswimwear\.com'
	},
	Instance{
		category: 'pinupgirlclothing'
		root:     'https://pinupgirlclothing.com'
		pattern:  r'pinupgirlclothing\.com'
	},
	Instance{
		category: 'raidlondon'
		root:     'https://www.raidlondon.com'
		pattern:  r'(?:www\.)?raidlondon\.com'
	},
	Instance{
		category: 'unique-vintage'
		root:     'https://www.unique-vintage.com'
		pattern:  r'(?:www\.)?unique\-vintage\.com'
	},
	Instance{
		category: 'windsorstore'
		root:     'https://www.windsorstore.com'
		pattern:  r'(?:www\.)?windsorstore\.com'
	},
])

// base_pattern is what follows the domain in the patterns of all classes.
const base_pattern = '(?:/[a-z]{2}(?:-[^/?#]+)?)?'

// site is what the classes have in common.
const site = Class{
	basecategory: 'shopify'
	filename_fmt: '{product[title]}_{num:>02}_{id}.{extension}'
	archive_fmt:  '{id}'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'ShopifyCollectionExtractor'
		subcategory:   'collection'
		directory_fmt: ['{category}', '{collection[title]}']
		pattern:       base_pattern + r'(/collections/[\w-]+)/?(?:$|[?#])'
		example:       'https://www.fashionnova.com/collections/TITLE'
		new:           fn () Site {
			return &ShopifyCollection{}
		}
	},
	Class{
		...site
		name:          'ShopifyProductExtractor'
		subcategory:   'product'
		directory_fmt: ['{category}', 'Products']
		pattern:       base_pattern + r'((?:/collections/[\w-]+)?/products/[\w-]+)'
		example:       'https://www.fashionnova.com/collections/TITLE/products/NAME'
		new:           fn () Site {
			return &ShopifyProduct{}
		}
	},
]

// Shopify is the base of the Shopify extractors.
struct Shopify {
	extractor.Extractor
}

// ShopifySite is a site whose items() is product_items().
interface ShopifySite {
	Site
mut:
	// metadata returns general metadata.
	metadata() !Value
	// products emits all relevant products.
	products(emit Emit) !
}

// product_items is ShopifyExtractor.items().
fn product_items(mut s ShopifySite) ! {
	mut x := s.base()
	data := s.metadata()!
	x.yield_directory(data)!

	s.products(fn [mut x, data] (product Value) ! {
		images := product.at('images')!
		product.delete('images')
		for i, image in images.iter()! {
			text.nameext_from_url(image.at('src')!.str(), image)
			image.update(data)
			image.set('product', product)
			image.set('num', i + 1)
			x.yield_url(image.at('src')!.str(), image)!
		}
	})!
}

fn (mut x Shopify) metadata() !Value {
	return value.new_dict()
}

// ShopifyCollection is for the collections of Shopify based sites.
struct ShopifyCollection {
	Shopify
}

fn (mut x ShopifyCollection) items() ! {
	product_items(mut x)!
}

fn (mut x ShopifyCollection) metadata() !Value {
	return x.request_json('${x.root}${x.group(-1)}.json')!
}

fn (mut x ShopifyCollection) products(emit Emit) ! {
	url := '${x.root}${x.group(-1)}/products.json'
	mut page := 1
	params := value.dict({
		'page': v(page)
	})

	for {
		data := x.request_json(url, params: params)!.at('products')!
		if !data.truthy() {
			return
		}
		for product in data.iter()! {
			emit(product)!
		}
		page++
		params.set('page', page)
	}
}

// ShopifyProduct is for the products of Shopify based sites.
struct ShopifyProduct {
	Shopify
}

fn (mut x ShopifyProduct) items() ! {
	product_items(mut x)!
}

fn (mut x ShopifyProduct) products(emit Emit) ! {
	product := x.request_json('${x.root}${x.group(-1)}.json')!.at('product')!
	product.at('image')!
	product.delete('image')
	emit(product)!
}
