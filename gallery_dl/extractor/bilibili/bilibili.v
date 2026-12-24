// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.bilibili.com/
module bilibili

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_dict, new_list, v }

// site is what the classes have in common.
const site = Class{
	category:         'bilibili'
	root:             'https://www.bilibili.com'
	request_interval: '3.0-6.0'
}

pub const classes = [
	Class{
		...site
		name:          'BilibiliArticleExtractor'
		subcategory:   'article'
		directory_fmt: ['{category}', '{username}']
		filename_fmt:  '{id}_{num}{suffix}.{extension}'
		archive_fmt:   '{id}_{num}{suffix}'
		pattern:       r'(?:https?://)?(?:t\.bilibili\.com|(?:www\.)?bilibili.com/opus)/(\d+)'
		example:       'https://www.bilibili.com/opus/12345'
		new:           fn () Site {
			return &BilibiliArticle{}
		}
	},
	Class{
		...site
		name:        'BilibiliUserArticlesExtractor'
		subcategory: 'user-articles'
		pattern:     r'(?:https?://)?space\.bilibili\.com/(\d+)/(?:article|upload/opus|dynamic)'
		example:     'https://space.bilibili.com/12345/article'
		new:         fn () Site {
			return &BilibiliUserArticles{}
		}
	},
	Class{
		...site
		name:        'BilibiliUserArticlesFavoriteExtractor'
		subcategory: 'user-articles-favorite'
		pattern:     r'(?:https?://)?space\.bilibili\.com/(\d+)/favlist\?fid=opus'
		example:     'https://space.bilibili.com/12345/favlist?fid=opus'
		new:         fn () Site {
			return &BilibiliUserArticlesFavorite{}
		}
	},
]

// Bilibili is the base of the bilibili extractors.
struct Bilibili {
	extractor.Extractor
mut:
	api &BilibiliAPI = unsafe { nil }
}

// ArticlesSite is a site whose items() is article_items().
interface ArticlesSite {
	Site
mut:
	bilibili() &Bilibili
	articles(emit Emit) !
}

fn (mut x Bilibili) bilibili() &Bilibili {
	return unsafe { &x }
}

fn (mut x Bilibili) init() ! {
	x.api = &BilibiliAPI{
		extractor: x.base()
	}
}

// article_items is BilibiliExtractor.items().
fn article_items(mut s ArticlesSite) ! {
	mut x := s.bilibili()
	s.articles(fn [mut x] (article Value) ! {
		article.set('_extractor', 'BilibiliArticleExtractor')
		url := '${x.root}/opus/${article.at('opus_id')!}'
		x.yield_queue(url, article)!
	})!
}

// BilibiliArticle is a bilibili article.
struct BilibiliArticle {
	Bilibili
}

fn (mut x BilibiliArticle) items() ! {
	article_id := x.group(0)
	article := x.api.article(article_id)!

	// Flatten modules list
	mut pics := []Value{}
	modules := new_dict()
	txt := new_list()
	article.set('title', '')
	article.set('content', txt)
	for module_ in article.at('detail', 'modules')!.iter()! {
		mut m := module_.get('module_author')
		if m.truthy() {
			article.set('username', m.get('name'))
			article.set('user_id', m.get('mid'))
			article.set('date', dt.parse_ts(m.get('pub_ts')))
		}
		m = module_.get('module_title')
		if m.truthy() {
			article.set('title', m.get('text'))
			article.set('tags', m.get('tags'))
		}
		m = module_.get('module_topic')
		if m.truthy() {
			article.set('topic', m.get('name'))
			article.set('topic_id', m.get('id'))
			article.set('topic_url', m.get('jump_url'))
		}
		m = module_.get('module_blocked')
		if m.truthy() {
			x.log.warning('${article_id}: Blocked Article\n${m.get('hint_message')}')
		}
		m = module_.get('module_top')
		if m.truthy() {
			pics << album_pics(m) or { [] }
		}
		m = module_.get('module_content')
		if m.truthy() {
			for paragraph in m.at('paragraphs')!.iter()! {
				if paragraph.has('pic') {
					pics << paragraph_pics(paragraph) or { [] }
				}
				if paragraph.has('text') {
					paragraph_text(paragraph, txt) or {}
				}
			}
		}
		module_.at('module_type')!
		module_.delete('module_type')
		modules.update(module_)
	}

	article.at('detail')!.set('modules', modules)
	article.set('count', pics.len)
	x.yield_directory(article)!

	livephoto := x.config('livephoto', v(true)).truthy()
	article.set('suffix', '')
	for num, pic in pics {
		article.set('num', num + 1)
		url := pic.at('url')!.str()
		article.update(pic)
		x.yield_url(url, text.nameext_from_url(url, article))!

		live_url := pic.get('live_url')
		if livephoto && live_url.truthy() {
			article.set('suffix', 'l')
			x.yield_url(live_url.str(), text.nameext_from_url(live_url.str(), article))!
			article.set('suffix', '')
		}
	}
}

fn album_pics(module_top Value) ![]Value {
	return module_top.at('display', 'album', 'pics')!.iter()!
}

fn paragraph_pics(paragraph Value) ![]Value {
	return paragraph.at('pic', 'pics')!.iter()!
}

// paragraph_text adds the texts of a paragraph to `txt`, up to the first one that is not as expected.
fn paragraph_text(paragraph Value, txt Value) ! {
	for node in paragraph.at('text', 'nodes')!.iter()! {
		if !node.is_dict() {
			return value.new_error('AttributeError',
				"'${node.type_name()}' object has no attribute 'get'")
		}
		word := node.get('word')
		if word.truthy() {
			txt.push(word.at('words')!)
		}
		rich := node.get('rich')
		if rich.truthy() {
			orig := rich.get('orig_text')
			txt.push(if orig.truthy() { orig } else { rich.at('text')! })
		}
	}
}

// BilibiliUserArticles are a bilibili user's articles.
struct BilibiliUserArticles {
	Bilibili
}

fn (mut x BilibiliUserArticles) items() ! {
	article_items(mut x)!
}

fn (mut x BilibiliUserArticles) articles(emit Emit) ! {
	x.api.user_articles(x.group(0), emit)!
}

// State is what upstream keeps in the class BilibiliUserArticlesFavoriteExtractor.
@[heap]
struct State {
mut:
	warning bool = true
}

const state_ = &State{}

struct BilibiliUserArticlesFavorite {
	Bilibili
}

fn (mut x BilibiliUserArticlesFavorite) items() ! {
	article_items(mut x)!
}

fn (mut x BilibiliUserArticlesFavorite) articles(emit Emit) ! {
	mut state := unsafe { state_ }
	if state.warning {
		if !x.cookies_check(['SESSDATA']) {
			x.log.error("'SESSDATA' cookie required")
		}
		state.warning = false
	}
	x.api.user_favlist(emit)!
}

@[heap]
struct BilibiliAPI {
mut:
	extractor &extractor.Extractor
}

fn (mut a BilibiliAPI) call(endpoint string, params Value) !Value {
	url := 'https://api.bilibili.com/x/polymer/web-dynamic/v1' + endpoint
	data := a.extractor.request_json(url, params: params)!

	if data.at('code')!.truthy() {
		a.extractor.log.debug('Server response: ${data}')
		return exception.abort('API request failed')
	}

	return data
}

fn (mut a BilibiliAPI) user_articles(user_id string, emit Emit) ! {
	endpoint := '/opus/feed/space'
	params := dict({
		'host_mid': v(user_id)
	})

	for {
		data := a.call(endpoint, params)!

		for item in data.at('data', 'items')!.iter()! {
			params.set('offset', item.at('opus_id')!)
			emit(item)!
		}

		if !data.at('data', 'has_more')!.truthy() {
			break
		}
	}
}

fn (mut a BilibiliAPI) article(article_id string) !Value {
	url := 'https://www.bilibili.com/opus/' + article_id

	for {
		page := a.extractor.request(url)!.text()
		return util.json_loads(text.extr(page, 'window.__INITIAL_STATE__=', '};') + '}') or {
			if !page.contains('window._riskdata_') {
				return exception.abort(article_id + ': Unable to extract INITIAL_STATE data')
			}
			a.extractor.wait(seconds: 300)!
			continue
		}
	}
	return value.none_
}

fn (mut a BilibiliAPI) user_favlist(emit Emit) ! {
	endpoint := '/opus/feed/fav'
	mut page := 1
	params := dict({
		'page':      v(page)
		'page_size': v(20)
	})

	for {
		data := a.call(endpoint, params)!.at('data')!

		for item in data.at('items')!.iter()! {
			emit(item)!
		}

		if !data.get('has_more').truthy() {
			break
		}
		page++
		params.set('page', page)
	}
}

fn (mut a BilibiliAPI) login_user_id() !Value {
	url := 'https://api.bilibili.com/x/space/v2/myinfo'
	data := a.extractor.request_json(url)!

	if data.at('code')! != v(0) {
		a.extractor.log.debug('Server response: ${data}')
		return exception.abort('API request failed. Are you logges in?')
	}
	return data.at('data', 'profile', 'mid') or { return exception.abort('API request failed') }
}
