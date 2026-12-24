// Copyright 2016-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.pinterest.com/
module pinterest

import gallery_dl.exception
import gallery_dl.extractor { Class, Extractor, Site }
import gallery_dl.http
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_dict, v }

const base_pattern = r'(?:https?://)?(?:\w+\.)?pinterest\.[\w.]+'

// site is what the classes have in common.
const site = Class{
	category:     'pinterest'
	filename_fmt: '{category}_{id}{media_id|page_id:?_//}.{extension}'
	archive_fmt:  '{id}{media_id|page_id}'
	root:         'https://www.pinterest.com'
}

pub const classes = [
	Class{
		...site
		name:        'PinterestUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/(?!pin/)([^/?#]+)(?:/_saved)?/?\$'
		example:     'https://www.pinterest.com/USER/'
		new:         fn () Site {
			return &PinterestUser{}
		}
	},
	Class{
		...site
		name:          'PinterestAllpinsExtractor'
		subcategory:   'allpins'
		directory_fmt: ['{category}', '{user}']
		pattern:       base_pattern + '/(?!pin/)([^/?#]+)/pins/?\$'
		example:       'https://www.pinterest.com/USER/pins/'
		new:           fn () Site {
			return &PinterestAllpins{}
		}
	},
	Class{
		...site
		name:          'PinterestCreatedExtractor'
		subcategory:   'created'
		directory_fmt: ['{category}', '{user}']
		pattern:       base_pattern + '/(?!pin/)([^/?#]+)/_created/?\$'
		example:       'https://www.pinterest.com/USER/_created/'
		new:           fn () Site {
			return &PinterestCreated{}
		}
	},
	Class{
		...site
		name:          'PinterestSectionExtractor'
		subcategory:   'section'
		directory_fmt: ['{category}', '{board[owner][username]}', '{board[name]}', '{section[title]}']
		archive_fmt:   '{board[id]}_{id}'
		pattern:       base_pattern + '/(?!pin/)([^/?#]+)/([^/?#]+)/([^/?#]+)'
		example:       'https://www.pinterest.com/USER/BOARD/SECTION'
		new:           fn () Site {
			return &PinterestSection{}
		}
	},
	Class{
		...site
		name:          'PinterestSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'Search', '{search}']
		pattern:       base_pattern + r'/search/pins/?\?q=([^&#]+)'
		example:       'https://www.pinterest.com/search/pins/?q=QUERY'
		new:           fn () Site {
			return &PinterestSearch{}
		}
	},
	Class{
		...site
		name:        'PinterestPinExtractor'
		subcategory: 'pin'
		pattern:     base_pattern + '/pin/([^/?#]+)(?!.*#related\$)'
		example:     'https://www.pinterest.com/pin/12345/'
		new:         fn () Site {
			return &PinterestPin{}
		}
	},
	Class{
		...site
		name:          'PinterestBoardExtractor'
		subcategory:   'board'
		directory_fmt: ['{category}', '{board[owner][username]}', '{board[name]}']
		archive_fmt:   '{board[id]}_{id}'
		pattern:       base_pattern + '/(?!pin/)([^/?#]+)/([^/?#]+)/?(?!.*#related\$)'
		example:       'https://www.pinterest.com/USER/BOARD/'
		new:           fn () Site {
			return &PinterestBoard{}
		}
	},
	Class{
		...site
		name:          'PinterestRelatedPinExtractor'
		subcategory:   'related-pin'
		directory_fmt: ['{category}', 'related {original_pin[id]}']
		pattern:       base_pattern + '/pin/([^/?#]+).*#related\$'
		example:       'https://www.pinterest.com/pin/12345/#related'
		new:           fn () Site {
			return &PinterestRelatedPin{}
		}
	},
	Class{
		...site
		name:          'PinterestRelatedBoardExtractor'
		subcategory:   'related-board'
		directory_fmt: ['{category}', '{board[owner][username]}', '{board[name]}', 'related']
		archive_fmt:   '{board[id]}_{id}'
		pattern:       base_pattern + '/(?!pin/)([^/?#]+)/([^/?#]+)/?#related\$'
		example:       'https://www.pinterest.com/USER/BOARD/#related'
		new:           fn () Site {
			return &PinterestRelatedBoard{}
		}
	},
	Class{
		...site
		name:        'PinterestPinitExtractor'
		subcategory: 'pinit'
		pattern:     r'(?:https?://)?pin\.it/([^/?#]+)'
		example:     'https://pin.it/abcde'
		new:         fn () Site {
			return &PinterestPinit{}
		}
	},
]

// Pinterest is the base of the pinterest extractors.
struct Pinterest {
	Extractor
mut:
	api     &PinterestAPI = unsafe { nil }
	stories bool
	videos  bool
}

// PinSite is a site whose items() is pin_items().
interface PinSite {
	Site
mut:
	pinterest() &Pinterest
	// metadata returns general metadata.
	metadata() !Value
	// pins emits all relevant pin objects, and tuples with a URL and its metadata to queue.
	pins(emit Emit) !
}

fn (mut x Pinterest) pinterest() &Pinterest {
	return unsafe { &x }
}

fn (mut x Pinterest) init() ! {
	domain := x.config('domain')
	x.root = if !domain.truthy() || domain == v('auto') {
		text.root_from_url(x.url)
	} else {
		text.ensure_http_scheme(domain.str())
	}

	x.api = new_api(mut x)
	x.stories = x.config('stories', v(true)).truthy()
	x.videos = x.config('videos', v(true)).truthy()
}

// pin_items is PinterestExtractor.items().
fn pin_items(mut s PinSite) ! {
	mut x := s.pinterest()
	data := s.metadata()!

	s.pins(fn [mut x, data] (pin Value) ! {
		if pin.is_tuple() {
			x.yield_queue(pin.idx(0)!.str(), pin.idx(1)!)!
			return
		}
		if !pin.is_dict() {
			return value.new_error('AttributeError', "'${pin.type_name()}' object has no attribute 'get'")
		}

		files := x.extract_files(pin) or {
			x.log.traceback(err)
			x.log.warning('${pin.get('id')}: Error when extracting download URLs (${exception.name(err)}: ${err.msg()})')
			return
		}

		pin.update(data)
		pin.set('count', files.len)

		for key in ['description', 'closeup_description', 'closeup_unified_description'] {
			val := pin.get(key)
			if val.truthy() {
				pin.set(key, text.strip(val.as_str('strip')!))
			}
		}

		x.yield_directory(pin)!
		for i, file in files {
			pin.set('num', i + 1)
			mut url := file.at('url')!.str()
			text.nameext_from_url(url, pin)
			pin.update(file)

			if !file.has('media_id') {
				pin.set('media_id', '')
			}
			if !file.has('page_id') {
				pin.set('page_id', '')
			}

			if pin.at('extension')! == v('m3u8') {
				url = 'ytdl:' + url
				pin.set('_ytdl_manifest', 'hls')
				pin.set('extension', 'mp4')
			}

			x.yield_url(url, pin)!
		}
	})!
}

fn (mut x Pinterest) extract_files(pin Value) ![]Value {
	story_pin_data := pin.get('story_pin_data')
	if story_pin_data.truthy() && x.stories {
		return x.extract_story(pin, story_pin_data)!
	}

	carousel_data := pin.get('carousel_data')
	if carousel_data.truthy() {
		return extract_carousel(carousel_data)!
	}

	videos := pin.get('videos')
	if videos.truthy() && x.videos {
		return [extract_video(videos)!]
	}

	return [
		pin.at('images', 'orig') or {
			x.log.debug('${pin.get('id')}: No files found')
			return []
		},
	]
}

fn (mut x Pinterest) extract_story(pin Value, story Value) ![]Value {
	mut files := []Value{}
	story_id := story.get('id')

	pages := story.at('pages')!
	for page in pages.iter()! {
		page_id := page.get('id')

		blocks := page.at('blocks')!
		for block in blocks.iter()! {
			type_ := block.get('type')
			kind := if type_.is_str() { type_.s } else { '' }
			mut media := value.none_

			if kind == 'story_pin_image_block' {
				media = if blocks.len() == 1 && pages.len() == 1 {
					pin.at('images', 'orig') or { extract_image(page, block)! }
				} else {
					extract_image(page, block)!
				}
			} else if kind == 'story_pin_video_block' || block.has('video') {
				video := block.at('video')!
				media = extract_video(video)!
				media.set('media_id', video.get('id').or_(v('')))
			} else if kind == 'story_pin_music_block' || block.has('audio') {
				media = block.at('audio')!
				media.set('url', media.at('audio_url')!)
				media.set('media_id', media.get('id').or_(v('')))
			} else if kind == 'story_pin_paragraph_block' {
				media = dict({
					'url':       v('text:' + block.at('text')!.to_str()!)
					'extension': v('txt')
					'media_id':  block.get('id')
				})
			} else if kind in ['story_pin_product_sticker_block', 'story_pin_static_sticker_block'] {
				continue
			} else {
				x.log.warning("${pin.get('id')}: Unsupported story block '${type_}'")
				media = extract_image(page, block) or { continue }
			}

			media.set('story_id', story_id)
			media.set('page_id', page_id)
			files << media
		}
	}

	return files
}

fn extract_carousel(carousel_data Value) ![]Value {
	mut files := []Value{}
	for slot in carousel_data.at('carousel_slots')!.iter()! {
		images := slot.at('images')!
		size := images.keys()[0] or { return value.new_error('StopIteration', '') }
		image := images.at(size)!
		slot.set('media_id', pop(slot, 'id')!)
		slot.set('url', image.at('url')!.as_str('replace')!.replace_once('/${size}/', '/originals/'))
		files << slot
	}
	return files
}

fn extract_image(page Value, block Value) !Value {
	mut sig := block.get('image_signature')
	if !sig.truthy() {
		sig = page.at('image_signature')!
	}
	if !sig.is_str() {
		return value.new_error('TypeError', "'${sig.type_name()}' object is not subscriptable")
	}
	url_base := 'https://i.pinimg.com/originals/${value.slice(sig.s, 0, 2)}/${value.slice(sig.s, 2, 4)}/${value.slice(sig.s, 4, 6)}/${sig}.'
	url_jpg := url_base + 'jpg'
	url_png := url_base + 'png'
	url_webp := url_base + 'webp'

	media := block.at('image', 'images', 'originals') or {
		dict({
			'url': v(url_jpg)
		})
	}

	if media.at('url')! == v(url_jpg) {
		media.set('_fallback', [url_png, url_webp])
	} else {
		media.set('_fallback', [url_jpg, url_png, url_webp])
	}
	media.set('media_id', sig)

	return media
}

fn extract_video(video Value) !Value {
	video_formats := video.at('video_list')!
	mut media := value.none_
	for format in ['V_HLSV4', 'V_HLSV3_WEB', 'V_HLSV3_MOBILE'] {
		if video_formats.has(format) {
			media = video_formats.at(format)!
			break
		}
	}
	if media.is_none() {
		media = widest(video_formats.values())!
	}
	if video_formats.has('V_720P') {
		media.set('_fallback', [video_formats.at('V_720P', 'url')!])
	}
	return media
}

// widest is Python's max(formats, key=lambda x: x.get("width", 0)).
fn widest(formats []Value) !Value {
	mut best := formats[0] or {
		return value.new_error('ValueError', 'max() arg is an empty sequence')
	}
	mut width := best.get_or('width', 0)
	for format in formats[1..] {
		w := format.get_or('width', 0)
		if w.compare(width)! > 0 {
			best, width = format, w
		}
	}
	return best
}

struct PinterestUser {
	Pinterest
mut:
	user string
}

fn (mut x PinterestUser) setup() ! {
	x.user = text.unquote(x.group(0))
}

fn (mut x PinterestUser) items() ! {
	x.api.boards(x.user, fn [mut x] (board Value) ! {
		url := board.get('url')
		if url.truthy() {
			board.set('_extractor', 'PinterestBoardExtractor')
			x.yield_queue(x.root + url.str(), board)!
		}
	})!
}

struct PinterestAllpins {
	Pinterest
mut:
	user string
}

fn (mut x PinterestAllpins) setup() ! {
	x.user = text.unquote(x.group(0))
}

fn (mut x PinterestAllpins) items() ! {
	pin_items(mut x)!
}

fn (mut x PinterestAllpins) metadata() !Value {
	return dict({
		'user': v(x.user)
	})
}

fn (mut x PinterestAllpins) pins(emit Emit) ! {
	x.api.user_pins(x.user, emit)!
}

struct PinterestCreated {
	Pinterest
mut:
	user string
}

fn (mut x PinterestCreated) setup() ! {
	x.user = text.unquote(x.group(0))
}

fn (mut x PinterestCreated) items() ! {
	pin_items(mut x)!
}

fn (mut x PinterestCreated) metadata() !Value {
	return dict({
		'user': v(x.user)
	})
}

fn (mut x PinterestCreated) pins(emit Emit) ! {
	x.api.user_activity_pins(x.user, emit)!
}

struct PinterestSection {
	Pinterest
mut:
	user         string
	board_slug   string
	section_slug string
	section      Value
}

fn (mut x PinterestSection) setup() ! {
	x.user = text.unquote(x.group(0))
	x.board_slug = text.unquote(x.group(1))
	x.section_slug = text.unquote(x.group(2))
}

fn (mut x PinterestSection) items() ! {
	pin_items(mut x)!
}

fn (mut x PinterestSection) metadata() !Value {
	x.section = if x.section_slug.starts_with('id:') {
		x.api.board_section(x.section_slug[3..])!
	} else {
		x.api.board_section_by_name(x.user, x.board_slug, x.section_slug)!
	}
	x.section.delete('preview_pins')
	return dict({
		'board':   pop(x.section, 'board')!
		'section': x.section
	})
}

fn (mut x PinterestSection) pins(emit Emit) ! {
	x.api.board_section_pins(x.section.at('id')!, emit)!
}

struct PinterestSearch {
	Pinterest
mut:
	search string
}

fn (mut x PinterestSearch) setup() ! {
	x.search = text.unquote(x.group(0))
}

fn (mut x PinterestSearch) items() ! {
	pin_items(mut x)!
}

fn (mut x PinterestSearch) metadata() !Value {
	return dict({
		'search': v(x.search)
	})
}

fn (mut x PinterestSearch) pins(emit Emit) ! {
	x.api.search(x.search, emit)!
}

struct PinterestPin {
	Pinterest
mut:
	pin_id string
	pin    Value
}

fn (mut x PinterestPin) setup() ! {
	x.pin_id = x.group(0)
}

fn (mut x PinterestPin) items() ! {
	pin_items(mut x)!
}

fn (mut x PinterestPin) metadata() !Value {
	x.pin = x.api.pin(x.pin_id)!
	return x.pin
}

fn (mut x PinterestPin) pins(emit Emit) ! {
	emit(x.pin)!
}

struct PinterestBoard {
	Pinterest
mut:
	user       string
	board_name string
	board      Value
}

fn (mut x PinterestBoard) setup() ! {
	x.user = text.unquote(x.group(0))
	x.board_name = text.unquote(x.group(1))
}

fn (mut x PinterestBoard) items() ! {
	pin_items(mut x)!
}

fn (mut x PinterestBoard) metadata() !Value {
	x.board = x.api.board(x.user, x.board_name)!
	return dict({
		'board': x.board
	})
}

fn (mut x PinterestBoard) pins(emit Emit) ! {
	board := x.board
	board_id := board.at('id')!
	mut sections := []Value{}

	// upstream has the list of sections before it asks for the first pins
	if board.at('section_count')!.truthy() && x.config('sections', v(true)).truthy() {
		base := '${x.root}${board.at('url')!}id:'
		data := dict({
			'_extractor': v('PinterestSectionExtractor')
		})
		sections = value.collect(fn [mut x, board_id, base, data] (emit Emit) ! {
			x.api.board_sections(board_id, fn [base, data, emit] (section Value) ! {
				emit(value.tuple([v(base + section.at('id')!.to_str()!), data]))!
			})!
		})!
	}

	x.api.board_pins(board_id, emit)!
	for section in sections {
		emit(section)!
	}
}

struct PinterestRelatedPin {
	PinterestPin
}

fn (mut x PinterestRelatedPin) items() ! {
	pin_items(mut x)!
}

fn (mut x PinterestRelatedPin) metadata() !Value {
	return dict({
		'original_pin': x.api.pin(x.pin_id)!
	})
}

fn (mut x PinterestRelatedPin) pins(emit Emit) ! {
	x.api.pin_related(x.pin_id, emit)!
}

struct PinterestRelatedBoard {
	PinterestBoard
}

fn (mut x PinterestRelatedBoard) items() ! {
	pin_items(mut x)!
}

fn (mut x PinterestRelatedBoard) pins(emit Emit) ! {
	x.api.board_content_recommendation(x.board.at('id')!, emit)!
}

struct PinterestPinit {
	Pinterest
}

fn (mut x PinterestPinit) items() ! {
	url := 'https://api.pinterest.com/url_shortener/${x.group(0)}/redirect/'
	location := x.request_location(url)!
	if location == '' {
		return exception.not_found('pin')
	}
	for name in ['PinterestPinExtractor', 'PinterestBoardExtractor'] {
		cls := extractor.class_named(name) or { continue }
		if _ := cls.match_(location) {
			x.yield_queue(location, dict({
				'_extractor': v(name)
			}))!
			return
		}
	}
	return exception.not_found('pin')
}

// PinterestAPI is a minimal interface for the Pinterest Web API.
//
// For a better and more complete implementation in PHP, see
// - https://github.com/seregazhuk/php-pinterest-bot
@[heap]
struct PinterestAPI {
	cookies map[string]string
	headers http.Headers
mut:
	extractor &Extractor
	root      string
}

fn new_api(mut x Pinterest) &PinterestAPI {
	csrf_token := util.generate_token()

	mut headers := http.Headers{}
	headers.set('Accept', 'application/json, text/javascript, */*, q=0.01')
	headers.set('X-Requested-With', 'XMLHttpRequest')
	headers.set('X-APP-VERSION', 'a89153f')
	headers.set('X-Pinterest-AppState', 'active')
	headers.set_none('X-Pinterest-Source-Url')
	headers.set('X-Pinterest-PWS-Handler', 'www/[username].js')
	headers.set('Alt-Used', 'www.pinterest.com')
	headers.set('Connection', 'keep-alive')
	headers.set_none('Cookie')
	headers.set('Sec-Fetch-Dest', 'empty')
	headers.set('Sec-Fetch-Mode', 'cors')
	headers.set('Sec-Fetch-Site', 'same-origin')

	return &PinterestAPI{
		extractor: x.base()
		root:      x.root
		cookies:   {
			'csrftoken': csrf_token
		}
		headers:   headers
	}
}

// pin queries information about a pin.
fn (mut a PinterestAPI) pin(pin_id string) !Value {
	return a.data('Pin', dict({
		'id':            v(pin_id)
		'field_set_key': v('detailed')
	}))!
}

// pin_related emits related pins of another pin.
fn (mut a PinterestAPI) pin_related(pin_id string, emit Emit) ! {
	a.pagination('RelatedPinFeed', dict({
		'pin':       v(pin_id)
		'add_vase':  v(true)
		'pins_only': v(true)
	}), emit)!
}

// board queries information about a board.
fn (mut a PinterestAPI) board(user string, board_name string) !Value {
	return a.data('Board', dict({
		'slug':          v(board_name)
		'username':      v(user)
		'field_set_key': v('detailed')
	}))!
}

// boards emits all boards from 'user'.
fn (mut a PinterestAPI) boards(user string, emit Emit) ! {
	a.pagination('Boards', dict({
		'sort':             v('last_pinned_to')
		'field_set_key':    v('profile_grid_item')
		'filter_stories':   v(false)
		'username':         v(user)
		'page_size':        v(25)
		'include_archived': v(true)
	}), emit)!
}

// board_pins emits all pins of a specific board.
fn (mut a PinterestAPI) board_pins(board_id Value, emit Emit) ! {
	a.pagination('BoardFeed', dict({
		'board_id':      board_id
		'field_set_key': v('react_grid_pin')
		'prepend':       v(false)
		'bookmarks':     value.none_
	}), emit)!
}

// board_section returns a specific board section.
fn (mut a PinterestAPI) board_section(section_id string) !Value {
	return a.data('BoardSection', dict({
		'section_id': v(section_id)
	}))!
}

// board_section_by_name returns a board section by name.
fn (mut a PinterestAPI) board_section_by_name(user string, board_slug string, section_slug string) !Value {
	return a.data('BoardSection', dict({
		'board_slug':   v(board_slug)
		'section_slug': v(section_slug)
		'username':     v(user)
	}))!
}

// board_sections emits all sections of a specific board.
fn (mut a PinterestAPI) board_sections(board_id Value, emit Emit) ! {
	a.pagination('BoardSections', dict({
		'board_id': board_id
	}), emit)!
}

// board_section_pins emits all pins from a board section.
fn (mut a PinterestAPI) board_section_pins(section_id Value, emit Emit) ! {
	a.pagination('BoardSectionPins', dict({
		'section_id': section_id
	}), emit)!
}

// board_content_recommendation emits related pins of a specific board.
fn (mut a PinterestAPI) board_content_recommendation(board_id Value, emit Emit) ! {
	a.pagination('BoardContentRecommendation', dict({
		'id':       board_id
		'type':     v('board')
		'add_vase': v(true)
	}), emit)!
}

// user_pins emits all pins from 'user'.
fn (mut a PinterestAPI) user_pins(user string, emit Emit) ! {
	a.pagination('UserPins', dict({
		'is_own_profile_pins': v(false)
		'username':            v(user)
		'field_set_key':       v('grid_item')
		'pin_filter':          value.none_
	}), emit)!
}

// user_activity_pins emits pins created by 'user'.
fn (mut a PinterestAPI) user_activity_pins(user string, emit Emit) ! {
	a.pagination('UserActivityPins', dict({
		'exclude_add_pin_rep': v(true)
		'field_set_key':       v('grid_item')
		'is_own_profile_pins': v(false)
		'username':            v(user)
	}), emit)!
}

// search emits pins from searches.
fn (mut a PinterestAPI) search(query string, emit Emit) ! {
	a.pagination('BaseSearch', dict({
		'query': v(query)
		'scope': v('pins')
		'rs':    v('typed')
	}), emit)!
}

fn (mut a PinterestAPI) call(resource string, options Value) !Value {
	url := '${a.root}/resource/${resource}Resource/get/'
	params := dict({
		'data':       v(util.json_dumps(dict({
			'options': options
		})))
		'source_url': v('')
	})

	response := a.extractor.request(url,
		params:  params
		headers: a.headers
		cookies: a.cookies
		fatal:   .no
	)!

	data := response.json() or { new_dict() }

	if response.history.len > 0 {
		a.root = text.root_from_url(response.url)
	}
	if response.status < 400 {
		return data
	}
	if response.status == 404 {
		return exception.not_found(a.extractor.subcategory.all_after_last('-'))
	}

	msg := if message := data.at('resource_response', 'error', 'message') {
		'"${message}"'
	} else {
		'API request failed'
	}
	a.extractor.log.debug('Server response: ${response.text()}')
	return exception.abort(msg)
}

fn (mut a PinterestAPI) data(resource string, options Value) !Value {
	return a.call(resource, options)!.at('resource_response', 'data')!
}

fn (mut a PinterestAPI) pagination(resource string, options Value, emit Emit) ! {
	for {
		data := a.call(resource, options)!
		mut results := data.at('resource_response', 'data')!
		if results.is_dict() {
			results = results.at('results')!
		}
		for result in results.iter()! {
			emit(result)!
		}

		bookmarks := data.at('resource', 'options', 'bookmarks') or {
			if value.error_name(err) == 'KeyError' {
				return
			}
			return err
		}
		if !bookmarks.truthy() {
			return
		}
		first := bookmarks.idx(0)!
		if first == v('-end-') || first.as_str('startswith')!.starts_with('Y2JOb25lO') {
			return
		}
		options.set('bookmarks', bookmarks)
	}
}

// pop is Python's `d.pop(key)`, with a KeyError when there is no such key.
fn pop(d Value, key string) !Value {
	val := d.at(key)!
	d.delete(key)
	return val
}
