module extractor

import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

// Defaults of the classes for galleries, chapters and manga: `Class{ ...extractor.gallery_class`.
pub const gallery_class = Class{
	subcategory:   'gallery'
	filename_fmt:  '{category}_{gallery_id}_{num:>03}.{extension}'
	directory_fmt: ['{category}', '{gallery_id} {title}']
	archive_fmt:   '{gallery_id}_{num}'
}

pub const chapter_class = Class{
	subcategory:   'chapter'
	directory_fmt: ['{category}', '{manga}',
		'{volume:?v/ />02}c{chapter:>03}{chapter_minor:?//}{title:?: //}']
	filename_fmt:  '{manga}_c{chapter:>03}{chapter_minor:?//}_{page:>03}.{extension}'
	archive_fmt:   '{manga}_{chapter}{chapter_minor}_{page}'
	enum_key:      'page'
}

pub const manga_class = Class{
	subcategory:      'manga'
	categorytransfer: true
}

// image is an element of images(): the URL of a file, and its metadata.
pub fn image(url string, data ...Value) Value {
	return v([v(url), data[0] or { value.none_ }])
}

// GallerySite is a site whose items() is gallery_items().
pub interface GallerySite {
	Site
mut:
	page_url    string
	images_lazy bool
	// metadata returns a dict with general metadata.
	metadata(page string) !Value
	// images emits image(url, metadata) for every file.
	images(page string, emit Emit) !
	// assets emits additional gallery assets: dicts with at least 'url' and 'type'. All of them are
	// made before the first message, as upstream's assets() returns a list.
	assets(page string, emit Emit) !
}

// GalleryExtractor is embedded in the struct of a gallery or chapter.
pub struct GalleryExtractor {
	Extractor
pub mut:
	// page_url is the page that metadata() and images() get, or '' for none. setup() makes it of the
	// first group, if that is a path.
	page_url string
	// images_lazy tells that upstream's images() is a generator. Otherwise it returns a list, whose
	// length becomes the 'count' of the metadata.
	images_lazy bool
}

pub fn (mut x GalleryExtractor) setup() ! {
	x.page_url = x.path_url()
}

// path_url is the URL of the page when the first group is its path.
fn (x &Extractor) path_url() string {
	path := x.group(0)
	return if path.starts_with('/') { x.root + path } else { '' }
}

pub fn (mut x GalleryExtractor) assets(page string, emit Emit) ! {}

// gallery_items is GalleryExtractor.items().
pub fn gallery_items(mut s GallerySite) ! {
	mut x := s.base()
	s.login()!

	mut page := ''
	if s.page_url != '' {
		page = x.request(s.page_url, notfound: x.subcategory)!.text()
	}

	data := s.metadata(page)!
	has_count := data.has('count')
	mut imgs := []Value{}
	if !s.images_lazy {
		imgs = value.collect(fn [mut s, page] (emit Emit) ! {
			s.images(page, emit)!
		})!
		if !has_count {
			data.set('count', imgs.len)
		}
	}
	assets := value.collect(fn [mut s, page] (emit Emit) ! {
		s.assets(page, emit)!
	})!
	reverse := (has_count || !s.images_lazy) && x.config('page-reverse').truthy()
	limit := if has_count { data.at('count')!.to_int()!.int() } else { i64(-1) }

	if s.images_lazy && reverse && limit > 0 {
		// upstream has to make a list of the generator to reverse it, before it yields anything
		seen := value.new_list()
		s.images(page, fn [seen, limit] (img Value) ! {
			seen.push(img)
			if i64(seen.len()) == limit {
				return value.stop_iteration()
			}
		}) or { value.stopped(err)! }
		imgs = seen.arr()
	}

	x.yield_directory(data)!

	enum_key := x.enum_key
	first := i64(x.enum_start)
	for asset in assets {
		url := asset.at('url')!.str()
		asset.update(data)
		asset.set(enum_key, 0)
		if !asset.has('extension') {
			text.nameext_from_url(url, asset)
		}
		x.yield_url(url, asset)!
	}

	send := fn [mut x, data, enum_key] (num i64, img Value) ! {
		url := img.idx(0)!.str()
		imgdata := img.idx(1)!
		data.set(enum_key, num)
		if imgdata.truthy() {
			data.update(imgdata)
			if !imgdata.has('extension') {
				text.nameext_from_url(url, data)
			}
		} else {
			text.nameext_from_url(url, data)
		}
		x.yield_url(url, data)!
	}

	if s.images_lazy {
		if reverse {
			for i := imgs.len - 1; i >= 0; i-- {
				send(i + first, imgs[i])!
			}
			return
		}
		// upstream's range(start, count + 1)
		last := limit + 1 - first
		if has_count && last <= 0 {
			return
		}
		seen := value.new_list()
		s.images(page, fn [seen, has_count, last, first, send] (img Value) ! {
			seen.push(value.none_)
			num := i64(seen.len())
			send(num - 1 + first, img)!
			if has_count && num == last {
				return value.stop_iteration()
			}
		}) or { value.stopped(err)! }
		return
	}

	count := if has_count { limit } else { i64(imgs.len) }
	last := if has_count && !reverse { limit + 1 - first } else { count }
	for i in 0 .. imgs.len {
		if i64(i) >= last {
			break
		}
		if reverse {
			send(count - 1 + first - i, imgs[imgs.len - 1 - i])!
		} else {
			send(i + first, imgs[i])!
		}
	}
}

// MangaSite is a site whose items() is manga_items().
pub interface MangaSite {
	Site
mut:
	page_url string
	// chapters returns a list of all chapter(url, metadata).
	chapters(page string) ![]Value
}

// MangaExtractor is embedded in the struct of a manga.
pub struct MangaExtractor {
	Extractor
pub mut:
	page_url string // as in GalleryExtractor
}

pub fn (mut x MangaExtractor) setup() ! {
	x.page_url = x.path_url()
	if x.config('chapter-reverse').truthy() {
		x.reverse = !x.reverse
	}
}

// chapter is an element of chapters(): the URL of a chapter, and its metadata.
pub fn chapter(url string, data Value) Value {
	return v([v(url), data])
}

// manga_items is MangaExtractor.items().
pub fn manga_items(mut s MangaSite) ! {
	mut x := s.base()
	s.login()!

	mut page := ''
	if s.page_url != '' {
		page = x.request(s.page_url, notfound: x.subcategory)!.text()
	}

	mut chapters := s.chapters(page)!
	if x.reverse {
		chapters = chapters.reverse()
	}

	for ch in chapters {
		data := ch.idx(1)!
		data.set('_extractor', if x.chapterclass == '' {
			value.none_
		} else {
			v(x.chapterclass)
		})
		x.yield_queue(ch.idx(0)!.str(), data)!
	}
}

@[params]
pub struct DispatchArgs {
pub:
	default []string
	// alt has [subcategory, other name for it, URL]; '' for the URL is that of the subcategory.
	alt [][]string
}

// dispatch_extractors sends the URLs of those subcategories that the 'include' option chooses to
// their extractors: `data` has [class name, URL], and maybe a name instead of the subcategory.
pub fn (mut x Extractor) dispatch_extractors(data [][]string, a DispatchArgs) ! {
	mut extractors := map[string][]string{}
	for entry in data {
		cls := class_named(entry[0]) or {
			return value.new_error('NameError', "name '${entry[0]}' is not defined")
		}
		extractors[entry[2] or { cls.subcategory }] = entry
	}

	option := x.config('include')
	mut include := []string{}
	if option.is_str() && option.s == 'all' {
		include = extractors.keys()
	} else {
		if option.is_none() {
			include = a.default.clone()
		} else if option.is_str() {
			if option.s != '' {
				include = option.s.replace(' ', '').split(',')
			}
		} else if option.truthy() {
			include = option.strings()
		}
		for entry in a.alt {
			target := extractors[entry[0]] or {
				return value.new_error('KeyError', value.str_repr(entry[0]))
			}
			extractors[entry[1]] = [target[0], if entry[2] == '' { target[1] } else { entry[2] }]
		}
	}

	mut results := [][]string{}
	for category in include {
		entry := extractors[category] or {
			x.log.warning("Invalid include '${category}'")
			continue
		}
		results << entry
	}
	for entry in results {
		x.yield_queue(entry[1], value.dict({
			'_extractor': v(entry[0])
		}))!
	}
}
