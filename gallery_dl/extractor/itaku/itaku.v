// Copyright 2022-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://itaku.ee/
module itaku

import gallery_dl.dt
import gallery_dl.extractor { Class, Extractor, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_list, v }

const base_pattern = r'(?:https?://)?itaku\.ee'

// site is what the classes have in common.
const site = Class{
	category:         'itaku'
	directory_fmt:    ['{category}', '{owner_username}']
	filename_fmt:     '{id}{title:? //}.{extension}'
	archive_fmt:      '{id}'
	root:             'https://itaku.ee'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'ItakuGalleryExtractor'
		subcategory: 'gallery'
		pattern:     base_pattern + r'/profile/([^/?#]+)/gallery(?:/(\d+))?'
		example:     'https://itaku.ee/profile/USER/gallery'
		new:         fn () Site {
			return &ItakuGallery{}
		}
	},
	Class{
		...site
		name:          'ItakuPostsExtractor'
		subcategory:   'posts'
		directory_fmt: ['{category}', '{owner_username}', 'Posts', '{id}{title:? //}']
		filename_fmt:  '{file[id]}{file[title]:? //}.{extension}'
		archive_fmt:   '{id}_{file[id]}'
		pattern:       base_pattern + r'/profile/([^/?#]+)/posts(?:/(\d+))?'
		example:       'https://itaku.ee/profile/USER/posts'
		new:           fn () Site {
			return &ItakuPosts{}
		}
	},
	Class{
		...site
		name:        'ItakuStarsExtractor'
		subcategory: 'stars'
		pattern:     base_pattern + r'/profile/([^/?#]+)/stars(?:/(\d+))?'
		example:     'https://itaku.ee/profile/USER/stars'
		new:         fn () Site {
			return &ItakuStars{}
		}
	},
	Class{
		...site
		name:        'ItakuFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/profile/([^/?#]+)/following'
		example:     'https://itaku.ee/profile/USER/following'
		new:         fn () Site {
			return &ItakuFollowing{}
		}
	},
	Class{
		...site
		name:        'ItakuFollowersExtractor'
		subcategory: 'followers'
		pattern:     base_pattern + '/profile/([^/?#]+)/followers'
		example:     'https://itaku.ee/profile/USER/followers'
		new:         fn () Site {
			return &ItakuFollowers{}
		}
	},
	Class{
		...site
		name:        'ItakuBookmarksExtractor'
		subcategory: 'bookmarks'
		pattern:     base_pattern + r'/profile/([^/?#]+)/bookmarks/(image|user)/(\d+)'
		example:     'https://itaku.ee/profile/USER/bookmarks/image/12345'
		new:         fn () Site {
			return &ItakuBookmarks{}
		}
	},
	Class{
		...site
		name:        'ItakuUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     base_pattern + r'/profile/([^/?#]+)/?(?:$|\?|#)'
		example:     'https://itaku.ee/profile/USER'
		new:         fn () Site {
			return &ItakuUser{}
		}
	},
	Class{
		...site
		name:        'ItakuImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'/images/(\d+)'
		example:     'https://itaku.ee/images/12345'
		new:         fn () Site {
			return &ItakuImage{}
		}
	},
	Class{
		...site
		name:          'ItakuPostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{owner_username}', 'Posts', '{id}{title:? //}']
		filename_fmt:  '{file[id]}{file[title]:? //}.{extension}'
		archive_fmt:   '{id}_{file[id]}'
		pattern:       base_pattern + r'/posts/(\d+)'
		example:       'https://itaku.ee/posts/12345'
		new:           fn () Site {
			return &ItakuPost{}
		}
	},
	Class{
		...site
		name:        'ItakuSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/home/images/?\?([^#]+)'
		example:     'https://itaku.ee/home/images?tags=SEARCH'
		new:         fn () Site {
			return &ItakuSearch{}
		}
	},
]

struct Itaku {
	Extractor
mut:
	api    &ItakuAPI = unsafe { nil }
	videos bool
}

// ImageSite is a site whose items() is image_items().
interface ImageSite {
	Site
mut:
	itaku() &Itaku
	images(emit Emit) !
}

// PostSite is a site whose items() is post_items().
interface PostSite {
	Site
mut:
	itaku() &Itaku
	posts(emit Emit) !
}

// UserSite is a site whose items() is user_items().
interface UserSite {
	Site
mut:
	itaku() &Itaku
	users(emit Emit) !
}

fn (mut x Itaku) itaku() &Itaku {
	return unsafe { &x }
}

fn (mut x Itaku) init() ! {
	x.api = &ItakuAPI{
		extractor: x.base()
		root:      x.root + '/api'
	}
	x.videos = x.config('videos', v(true)).truthy()
}

// optional_group is self.groups[i], which can be None.
fn (x &Itaku) optional_group(i int) Value {
	return if x.has_group(i) { v(x.group(i)) } else { value.none_ }
}

// image_items is ItakuExtractor.items() for images().
fn image_items(mut s ImageSite) ! {
	mut x := s.itaku()
	s.images(fn [mut x] (image Value) ! {
		image.set('date', dt.parse_iso(image.at('date_added')!))
		categorized := image.at('categorized_tags')!
		image.delete('categorized_tags')
		if !categorized.is_dict() {
			return value.new_error('AttributeError', "'${categorized.type_name()}' object has no attribute 'items'")
		}
		for category, tags in categorized.items() {
			image.set('tags_' + text.lower(category), names(tags)!)
		}
		image.set('tags', names(image.at('tags')!)!)

		sections := new_list()
		for s in image.at('sections')!.iter()! {
			group := s.at('group')!
			if group.truthy() {
				sections.push('${group.at('title')!}/${s.at('title')!}')
			} else {
				sections.push(s.at('title')!)
			}
		}
		image.set('sections', sections)

		url := if x.videos && image.at('video')!.truthy() {
			image.at('video', 'video')!.str()
		} else {
			image.at('image')!.str()
		}

		x.yield_directory(image)!
		x.yield_url(url, text.nameext_from_url(url, image))!
	})!
}

// post_items is ItakuExtractor.items() for posts().
fn post_items(mut s PostSite) ! {
	mut x := s.itaku()
	s.posts(fn [mut x] (post Value) ! {
		gallery_images := post.at('gallery_images')!
		post.delete('gallery_images')
		images := if gallery_images.truthy() { gallery_images.iter()! } else { []Value{} }
		post.set('count', images.len)
		post.set('date', dt.parse_iso(post.at('date_added')!))
		post.set('tags', names(post.at('tags')!)!)

		x.yield_directory(post)!
		for i, image in images {
			post.set('num', i + 1)
			post.set('file', image)
			image.set('date', dt.parse_iso(image.at('date_added')!))

			url := image.at('image')!.str()
			x.yield_url(url, text.nameext_from_url(url, post))!
		}
	})!
}

// user_items is ItakuExtractor.items() for users().
fn user_items(mut s UserSite) ! {
	mut x := s.itaku()
	base := x.root + '/profile/'
	s.users(fn [mut x, base] (user Value) ! {
		url := base + user.at('owner_username')!.to_str()!
		user.set('_extractor', 'ItakuUserExtractor')
		x.yield_queue(url, user)!
	})!
}

// names are the names of tags.
fn names(tags Value) !Value {
	res := new_list()
	for t in tags.iter()! {
		res.push(t.at('name')!)
	}
	return res
}

// ItakuGallery is for an itaku user's gallery.
struct ItakuGallery {
	Itaku
}

fn (mut x ItakuGallery) items() ! {
	image_items(mut x)!
}

fn (mut x ItakuGallery) images(emit Emit) ! {
	x.api.galleries_images(value.dict({
		'owner':    x.api.user_id(x.group(0))!
		'sections': x.optional_group(1)
	}), '', emit)!
}

// ItakuPosts is for an itaku user's posts.
struct ItakuPosts {
	Itaku
}

fn (mut x ItakuPosts) items() ! {
	post_items(mut x)!
}

fn (mut x ItakuPosts) posts(emit Emit) ! {
	x.api.posts(value.dict({
		'owner':   x.api.user_id(x.group(0))!
		'folders': x.optional_group(1)
	}), emit)!
}

// ItakuStars is for an itaku user's starred images.
struct ItakuStars {
	Itaku
}

fn (mut x ItakuStars) items() ! {
	image_items(mut x)!
}

fn (mut x ItakuStars) images(emit Emit) ! {
	x.api.galleries_images(value.dict({
		'stars_of': x.api.user_id(x.group(0))!
		'sections': x.optional_group(1)
		'ordering': v('-like_date')
	}), '/user_starred_imgs', emit)!
}

struct ItakuFollowing {
	Itaku
}

fn (mut x ItakuFollowing) items() ! {
	user_items(mut x)!
}

fn (mut x ItakuFollowing) users(emit Emit) ! {
	x.api.user_profiles(value.dict({
		'followed_by': x.api.user_id(x.group(0))!
	}), emit)!
}

struct ItakuFollowers {
	Itaku
}

fn (mut x ItakuFollowers) items() ! {
	user_items(mut x)!
}

fn (mut x ItakuFollowers) users(emit Emit) ! {
	x.api.user_profiles(value.dict({
		'followers_of': x.api.user_id(x.group(0))!
	}), emit)!
}

// ItakuBookmarks is for an itaku bookmarks folder.
struct ItakuBookmarks {
	Itaku
}

fn (mut x ItakuBookmarks) items() ! {
	if x.group(1) == 'user' {
		user_items(mut x)!
	} else {
		image_items(mut x)!
	}
}

fn (mut x ItakuBookmarks) images(emit Emit) ! {
	x.api.galleries_images(value.dict({
		'bookmark_folder': v(x.group(2))
	}), '', emit)!
}

fn (mut x ItakuBookmarks) users(emit Emit) ! {
	x.api.user_profiles(value.dict({
		'bookmark_folder': v(x.group(2))
	}), emit)!
}

// ItakuUser is for itaku user profiles.
struct ItakuUser {
	Itaku
}

fn (mut x ItakuUser) items() ! {
	base := '${x.root}/profile/${x.group(0)}/'
	x.dispatch_extractors([
		['ItakuGalleryExtractor', base + 'gallery'],
		['ItakuPostsExtractor', base + 'posts'],
		['ItakuFollowersExtractor', base + 'followers'],
		['ItakuFollowingExtractor', base + 'following'],
		['ItakuStarsExtractor', base + 'stars'],
	], default: ['gallery'])!
}

struct ItakuImage {
	Itaku
}

fn (mut x ItakuImage) items() ! {
	image_items(mut x)!
}

fn (mut x ItakuImage) images(emit Emit) ! {
	emit(x.api.image(v(x.group(0)))!)!
}

struct ItakuPost {
	Itaku
}

fn (mut x ItakuPost) items() ! {
	post_items(mut x)!
}

fn (mut x ItakuPost) posts(emit Emit) ! {
	emit(x.api.post(x.group(0))!)!
}

struct ItakuSearch {
	Itaku
}

fn (mut x ItakuSearch) items() ! {
	image_items(mut x)!
}

fn (mut x ItakuSearch) images(emit Emit) ! {
	mut required_tags := []string{}
	mut negative_tags := []string{}
	mut optional_tags := []string{}

	params := text.parse_query_list(x.group(0), ['tags', 'maturity_rating'])
	for tag in params.get('tags').strings() {
		if tag == '' {
			continue
		} else if tag[0] == `-` {
			negative_tags << tag[1..]
		} else if tag[0] == `~` {
			optional_tags << tag[1..]
		} else {
			required_tags << tag
		}
	}

	x.api.galleries_images(value.dict({
		'required_tags': v(required_tags)
		'negative_tags': v(negative_tags)
		'optional_tags': v(optional_tags)
	}), '', emit)!
}

@[heap]
struct ItakuAPI {
	root    string
	headers map[string]string = {
		'Accept': 'application/json, text/plain, */*'
	}
mut:
	extractor &Extractor
}

fn (mut a ItakuAPI) galleries_images(params Value, path string, emit Emit) ! {
	endpoint := '/galleries/images${path}/'
	defaults := value.dict({
		'cursor':          value.none_
		'date_range':      v('')
		'maturity_rating': v(['SFW', 'Questionable', 'NSFW'])
		'ordering':        a.order()
		'page':            v('1')
		'page_size':       v('30')
		'visibility':      v(['PUBLIC', 'PROFILE_ONLY'])
	})
	a.pagination(endpoint, defaults.merge(params), fn [mut a, emit] (result Value) ! {
		emit(a.image(result.at('id')!)!)!
	})!
}

fn (mut a ItakuAPI) posts(params Value, emit Emit) ! {
	endpoint := '/posts/'
	defaults := value.dict({
		'cursor':          value.none_
		'date_range':      v('')
		'maturity_rating': v(['SFW', 'Questionable', 'NSFW'])
		'ordering':        a.order()
		'page':            v('1')
		'page_size':       v('30')
	})
	a.pagination(endpoint, defaults.merge(params), emit)!
}

fn (mut a ItakuAPI) user_profiles(params Value, emit Emit) ! {
	endpoint := '/user_profiles/'
	defaults := value.dict({
		'cursor':    value.none_
		'ordering':  a.order()
		'page':      v('1')
		'page_size': v('50')
		'sfw_only':  v('false')
	})
	a.pagination(endpoint, defaults.merge(params), emit)!
}

fn (mut a ItakuAPI) image(image_id Value) !Value {
	return a.call('/galleries/images/${image_id}/', value.none_)!
}

fn (mut a ItakuAPI) post(post_id string) !Value {
	return a.call('/posts/${post_id}/', value.none_)!
}

fn (mut a ItakuAPI) user(username string) !Value {
	return a.call('/user_profiles/${username}/', value.none_)!
}

fn (mut a ItakuAPI) user_id(username string) !Value {
	if username.starts_with('id:') {
		return v(username[3..]).to_int()!
	}
	return a.extractor.cache('itaku.user-${username}', fn [mut a, username] () !Value {
		return a.user(username)!
	})!.at('owner')!
}

fn (mut a ItakuAPI) call(endpoint string, params Value) !Value {
	url := if endpoint.starts_with('http') { endpoint } else { a.root + endpoint }
	return a.extractor.request_json(url, params: params, headers: a.headers)!
}

fn (mut a ItakuAPI) pagination(endpoint string, params Value, emit Emit) ! {
	mut data := a.call(endpoint, params)!

	for {
		for result in data.at('results')!.iter()! {
			emit(result)!
		}

		links := data.at('links')!
		if !links.is_dict() {
			return value.new_error('AttributeError', "'${links.type_name()}' object has no attribute 'get'")
		}
		url_next := links.get('next')
		if !url_next.truthy() {
			return
		}

		data = a.call(url_next.str(), value.none_)!
	}
}

fn (mut a ItakuAPI) order() Value {
	order := a.extractor.config('order')
	if order.truthy() {
		if order.str() in ['a', 'asc', 'r', 'reverse'] {
			return v('date_added')
		}
		if order.str() !in ['d', 'desc'] {
			return order
		}
	}
	return v('-date_added')
}
