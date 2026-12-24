module util

import gallery_dl.logging
import gallery_dl.text
import gallery_dl.value { Value, new_dict }

// Names are what an extractor class is called.
pub struct Names {
pub:
	category     string
	subcategory  string
	basecategory string
}

pub type ExtractorFilter = fn (n Names) bool

@[params]
pub struct ExtractorFilterArgs {
pub:
	whitelist bool // upstream's negate=False
	special   []string
}

// build_extractor_filter builds a function that tells whether an extractor is allowed by
// 'categories': 'category', 'category:subcategory' or '*:subcategory', separated by commas or as a
// list.
pub fn build_extractor_filter(categories Value, a ExtractorFilterArgs) ExtractorFilter {
	items := if categories.kind == .text { categories.s.split(',') } else { categories.strings() }
	mut catset := []string{} // categories and basecategories
	mut subset := []string{}
	mut catsub := [][]string{}
	for item in items {
		category, _, subcategory := text.partition(item, ':')
		if category != '' && category != '*' {
			if subcategory != '' && subcategory != '*' {
				catsub << [category, subcategory]
			} else {
				catset << category
			}
		} else if subcategory != '' && subcategory != '*' {
			subset << subcategory
		}
	}
	negate := !a.whitelist
	if a.special.len > 0 {
		catset << a.special
	} else if catset.len == 0 && subset.len == 0 && catsub.len == 0 {
		return fn [negate] (n Names) bool {
			return negate
		}
	}
	return fn [catset, subset, catsub, negate] (n Names) bool {
		if n.category in catset || (n.basecategory != '' && n.basecategory in catset)
			|| n.subcategory in subset {
			return !negate
		}
		for pair in catsub {
			if pair[1] == n.subcategory && pair[0] in [n.category, n.basecategory] {
				return !negate
			}
		}
		return negate
	}
}

// build_proxy_map generates a map of schemes and their proxies out of one proxy or a dict; None
// for anything else.
pub fn build_proxy_map(proxies Value, log ...&logging.Logger) Value {
	if !proxies.truthy() {
		return value.none_
	}
	mut res := value.none_
	if proxies.kind == .text {
		proxy := with_scheme(proxies.s)
		res = new_dict()
		res.set('http', proxy)
		res.set('https', proxy)
	} else if proxies.kind == .dict {
		res = proxies
		for scheme, proxy in proxies.items() {
			res.set(scheme, with_scheme(proxy.str()))
		}
	}
	if log.len > 0 {
		if res.is_none() {
			log[0].warning('Invalid proxy specifier: ${proxies.repr()}')
		} else {
			log[0].debug('Proxy Map: ${res.repr()}')
		}
	}
	return res
}

fn with_scheme(proxy string) string {
	return if proxy.contains('://') { proxy } else { 'http://' + proxy.trim_left('/') }
}
