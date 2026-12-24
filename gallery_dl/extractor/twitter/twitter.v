// Copyright 2016-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://x.com/
module twitter

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.expr
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.|mobile\.)?(?:(?:[fv]x)?twitter|(?:fix(?:up|v))?x)\.com'

// site is what the classes have in common.
const site = Class{
	category:       'twitter'
	directory_fmt:  ['{category}', '{user[name]}']
	filename_fmt:   '{tweet_id}_{num}.{extension}'
	archive_fmt:    '{tweet_id}_{retweet_id}_{num}'
	root:           'https://x.com'
	cookies_domain: '.x.com'
	browser:        'firefox'
}

pub const classes = [
	Class{
		...site
		name:        'TwitterHomeExtractor'
		subcategory: 'home'
		pattern:     base_pattern + '/home(?:/fo(?:llowing|r[-_ ]?you()))?/?\$'
		example:     'https://x.com/home'
		new:         fn () Site {
			return &TwitterFeed{ source: .home }
		}
	},
	Class{
		...site
		name:        'TwitterNotificationsExtractor'
		subcategory: 'notifications'
		pattern:     base_pattern + '/(?:notifications|i/timeline())'
		example:     'https://x.com/i/timeline'
		new:         fn () Site {
			return &TwitterFeed{ source: .notifications }
		}
	},
	Class{
		...site
		name:        'TwitterSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search/?\?([^#]+)'
		example:     'https://x.com/search?q=QUERY'
		new:         fn () Site {
			return &TwitterSearch{}
		}
	},
	Class{
		...site
		name:        'TwitterHashtagExtractor'
		subcategory: 'hashtag'
		pattern:     base_pattern + '/hashtag/([^/?#]+)'
		example:     'https://x.com/hashtag/NAME'
		new:         fn () Site {
			return &TwitterSearchLink{ query: '%23' }
		}
	},
	Class{
		...site
		name:           'TwitterUserExtractor'
		subcategory:    'user'
		cookies_domain: ''
		no_cookies:     true
		dispatch:       true
		pattern:        base_pattern + r'/(?:([^/?#]+)/?(?:$|\?|#)|i(?:/user/|ntent/user\?user_id=)(\d+))'
		example:        'https://x.com/USER'
		new:            fn () Site {
			return &TwitterUser{}
		}
	},
	Class{
		...site
		name:        'TwitterTimelineExtractor'
		subcategory: 'timeline'
		pattern:     base_pattern + r'/([^/?#]+)/timeline(?!\w)'
		example:     'https://x.com/USER/timeline'
		new:         fn () Site {
			return &TwitterTimeline{}
		}
	},
	Class{
		...site
		name:        'TwitterTweetsExtractor'
		subcategory: 'tweets'
		pattern:     base_pattern + r'/([^/?#]+)/(all|tweets|posts)(?!\w)'
		example:     'https://x.com/USER/all'
		new:         fn () Site {
			return &TwitterFeed{ source: .tweets }
		}
	},
	Class{
		...site
		name:        'TwitterWithRepliesExtractor'
		subcategory: 'with-replies'
		pattern:     base_pattern + r'/([^/?#]+)/(?:with_)?replies(?!\w)'
		example:     'https://x.com/USER/with_replies'
		new:         fn () Site {
			return &TwitterFeed{ source: .with_replies }
		}
	},
	Class{
		...site
		name:        'TwitterRepostsExtractor'
		subcategory: 'reposts'
		pattern:     base_pattern + r'/([^/?#]+)/reposts(?!\w)'
		example:     'https://x.com/USER/reposts'
		new:         fn () Site {
			return &TwitterFeed{ source: .reposts }
		}
	},
	Class{
		...site
		name:        'TwitterHighlightsExtractor'
		subcategory: 'highlights'
		pattern:     base_pattern + r'/([^/?#]+)/highlights(?!\w)'
		example:     'https://x.com/USER/highlights'
		new:         fn () Site {
			return &TwitterFeed{ source: .highlights }
		}
	},
	Class{
		...site
		name:        'TwitterArticlesExtractor'
		subcategory: 'articles'
		pattern:     base_pattern + r'/([^/?#]+)/articles(?!\w)'
		example:     'https://x.com/USER/articles'
		new:         fn () Site {
			return &TwitterFeed{ source: .articles }
		}
	},
	Class{
		...site
		name:        'TwitterMediaExtractor'
		subcategory: 'media'
		pattern:     base_pattern + r'/([^/?#]+)/media(?:/?\?filter=([^&#]+))?(?!\w)'
		example:     'https://x.com/USER/media'
		new:         fn () Site {
			return &TwitterFeed{ source: .media }
		}
	},
	Class{
		...site
		name:        'TwitterLikesExtractor'
		subcategory: 'likes'
		pattern:     base_pattern + r'/(i/history|[^/?#]+)/likes(?!\w)'
		example:     'https://x.com/i/history/likes'
		new:         fn () Site {
			return &TwitterLikes{}
		}
	},
	Class{
		...site
		name:        'TwitterBookmarkExtractor'
		subcategory: 'bookmark'
		pattern:     base_pattern + r'/i/(?:history(?:/bookmarks(?:/(\d+))?)?|bookmarks)/?$'
		example:     'https://x.com/i/history'
		new:         fn () Site {
			return &TwitterBookmark{}
		}
	},
	Class{
		...site
		name:        'TwitterListExtractor'
		subcategory: 'list'
		pattern:     base_pattern + r'/i/lists/(\d+)/?$'
		example:     'https://x.com/i/lists/12345'
		new:         fn () Site {
			return &TwitterFeed{ source: .list }
		}
	},
	Class{
		...site
		name:        'TwitterListMembersExtractor'
		subcategory: 'list-members'
		pattern:     base_pattern + r'/i/lists/(\d+)/members'
		example:     'https://x.com/i/lists/12345/members'
		new:         fn () Site {
			return &TwitterUsers{ source: .list_members }
		}
	},
	Class{
		...site
		name:        'TwitterFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + r'/([^/?#]+)/following(?!\w)'
		example:     'https://x.com/USER/following'
		new:         fn () Site {
			return &TwitterUsers{ source: .following }
		}
	},
	Class{
		...site
		name:        'TwitterFollowersExtractor'
		subcategory: 'followers'
		pattern:     base_pattern + r'/([^/?#]+)/(verified_)?followers(_you_follow)?(?!\w)'
		example:     'https://x.com/USER/followers'
		new:         fn () Site {
			return &TwitterUsers{ source: .followers }
		}
	},
	Class{
		...site
		name:          'TwitterCommunityExtractor'
		subcategory:   'community'
		directory_fmt: ['{category}', 'Communities', '{community[name]} ({community[id]})']
		archive_fmt:   'C_{community[id]}_{tweet_id}_{num}'
		pattern:       base_pattern + r'/i/communities/(\d+)'
		example:       'https://x.com/i/communities/12345'
		new:           fn () Site {
			return &TwitterFeed{ source: .community }
		}
	},
	Class{
		...site
		name:          'TwitterCommunitiesExtractor'
		subcategory:   'communities'
		directory_fmt: ['{category}', 'Communities', '{community[name]} ({community[id]})']
		archive_fmt:   'C_{community[id]}_{tweet_id}_{num}'
		pattern:       base_pattern + '/([^/?#]+)/communities/?\$'
		example:       'https://x.com/i/communities'
		new:           fn () Site {
			return &TwitterFeed{ source: .communities }
		}
	},
	Class{
		...site
		name:          'TwitterEventExtractor'
		subcategory:   'event'
		directory_fmt: ['{category}', 'Events', '{event[id]} {event[short_title]}']
		pattern:       base_pattern + r'/i/events/(\d+)'
		example:       'https://x.com/i/events/12345'
		new:           fn () Site {
			return &TwitterEvent{}
		}
	},
	Class{
		...site
		name:        'TwitterTweetExtractor'
		subcategory: 'tweet'
		pattern:     base_pattern + r'/([^/?#]+|i/web)/status/(\d+)/?(?:$|\?|#|photo/|video/)'
		example:     'https://x.com/USER/status/12345'
		new:         fn () Site {
			return &TwitterTweet{}
		}
	},
	Class{
		...site
		name:        'TwitterQuotesExtractor'
		subcategory: 'quotes'
		pattern:     base_pattern + r'/(?:[^/?#]+|i/web)/status/(\d+)/quotes'
		example:     'https://x.com/USER/status/12345/quotes'
		new:         fn () Site {
			return &TwitterSearchLink{ query: 'quoted_tweet_id:' }
		}
	},
	Class{
		...site
		name:          'TwitterInfoExtractor'
		subcategory:   'info'
		directory_fmt: ['{category}', '{name}']
		pattern:       base_pattern + '/([^/?#]+)/info'
		example:       'https://x.com/USER/info'
		new:           fn () Site {
			return &TwitterInfo{}
		}
	},
	Class{
		...site
		name:         'TwitterAvatarExtractor'
		subcategory:  'avatar'
		filename_fmt: 'avatar {date}.{extension}'
		archive_fmt:  'AV_{user[id]}_{date}'
		pattern:      base_pattern + '/([^/?#]+)/photo'
		example:      'https://x.com/USER/photo'
		new:          fn () Site {
			return &TwitterAvatar{}
		}
	},
	Class{
		...site
		name:         'TwitterBackgroundExtractor'
		subcategory:  'background'
		filename_fmt: 'background {date}.{extension}'
		archive_fmt:  'BG_{user[id]}_{date}'
		pattern:      base_pattern + '/([^/?#]+)/header_photo'
		example:      'https://x.com/USER/header_photo'
		new:          fn () Site {
			return &TwitterBackground{}
		}
	},
	Class{
		name:        'TwitterImageExtractor'
		category:    'twitter'
		subcategory: 'image'
		pattern:     r'https?://pbs\.twimg\.com/media/([\w-]+)(?:\?format=|\.)(\w+)'
		example:     'https://pbs.twimg.com/media/ABCDE?format=jpg&name=orig'
		new:         fn () Site {
			return &TwitterImage{}
		}
	},
]

// Twitter is the base of the twitter extractors.
struct Twitter {
	extractor.Extractor
mut:
	api             &TwitterAPI = unsafe { nil }
	metadata_user   bool
	showreplies     bool
	unavailable     bool
	showmore        bool
	textonly        bool
	retweets        Value
	replies         Value
	twitpic         bool
	pinned          bool
	quoted          bool
	quoted_expand   bool
	ads             bool
	cards           Value
	cards_blacklist Value
	videos_files    Value
	videos_previews bool
	transform       bool
	articles        []string
	sizes           Sizes

	cursor        Value
	cursor_prefix string // of a timeline
	user          Value
	user_obj      Value
	user_cache    map[string]Value
	// on_init_cursor and on_update_cursor replace init_cursor() and update_cursor().
	on_init_cursor   ?fn () Value
	on_update_cursor ?fn (cursor Value) Value
}

// TwitterSite is a site whose items() is tweet_items().
interface TwitterSite {
	Site
mut:
	twitter() &Twitter
	// tweets emits all relevant tweet objects.
	tweets(emit Emit) !
	transform_tweet(tweet Value) !Value
}

fn (mut x Twitter) twitter() &Twitter {
	return unsafe { &x }
}

fn (mut x Twitter) init() ! {
	x.metadata_user = x.config('metadata-user', v(false)).truthy()
	x.showreplies = x.config('showreplies', v(true)).truthy()
	x.unavailable = x.config('unavailable', v(false)).truthy()
	x.showmore = x.config('showmore', v(true)).truthy()
	x.textonly = x.config('text-tweets', v(false)).truthy()
	x.retweets = x.config('retweets', v(false))
	x.replies = x.config('replies', v(true))
	x.twitpic = x.config('twitpic', v(false)).truthy()
	x.pinned = x.config('pinned', v(false)).truthy()
	x.quoted = x.config('quoted', v(false)).truthy()
	x.quoted_expand = x.quoted && x.config('quoted-expand', v(true)).truthy()
	x.ads = x.config('ads', v(false)).truthy()
	x.cards = x.config('cards', v(false))
	x.cards_blacklist = x.config('cards-blacklist')
	x.videos_files = x.config('videos', v(true))
	x.videos_previews = x.config('previews', v(false)).truthy()
	x.transform = x.config('transform', v(true)).truthy()

	articles := x.config('articles', v(true))
	if articles.truthy() {
		x.articles = if articles.is_str() {
			articles.s.split(',')
		} else if articles.is_list() {
			articles.strings()
		} else {
			['meta', 'cover', 'media']
		}
	}

	x.api = new_api(mut x)
	x.sizes = read_sizes(x.config('size'))!
}

// Sizes are the names of the image versions to download.
struct Sizes {
	image    string   = 'orig'
	fallback []string = ['4096x4096', 'large', 'medium', 'small']
}

fn read_sizes(option Value) !Sizes {
	if option.is_none() {
		return Sizes{}
	}
	size := if option.is_str() { v(option.s.split(',')) } else { option }
	first := size.idx(0)!
	return Sizes{
		image:    first.str()
		fallback: size.strings()[1..]
	}
}

// image_fallback are the URLs of the other versions.
fn (s Sizes) image_fallback(base string) []string {
	return s.fallback.map(base + it)
}

fn is_key_error(err IError) bool {
	return value.error_name(err) == 'KeyError'
}

// first_of is `d.get(a) or d[b]`.
fn first_of(d Value, a string, b string) !Value {
	val := d.get(a)
	return if val.truthy() { val } else { d.at(b)! }
}

// in_seconds is x / 1000.
fn in_seconds(x Value) !f64 {
	if !x.is_number() {
		return value.new_error('TypeError', "unsupported operand type(s) for /: '${x.full_type_name()}' and 'int'")
	}
	return x.f64() / 1000
}

// tweet_items is TwitterExtractor.items().
fn tweet_items(mut s TwitterSite) ! {
	mut x := s.twitter()
	s.login()!
	seen_tweets := if x.config('unique', v(true)).truthy() { new_dict() } else { value.none_ }

	emit := fn [mut s, seen_tweets] (tweet Value) ! {
		tweet_files(mut s, tweet, seen_tweets)!
	}
	if x.config('expand').truthy() {
		x.expand_tweets(fn [mut s] (emit Emit) ! {
			s.tweets(emit)!
		}, emit)!
	} else {
		s.tweets(emit)!
	}
}

fn tweet_files(mut s TwitterSite, tweet Value, seen_tweets Value) ! {
	mut x := s.twitter()
	data := if tweet.has('legacy') { tweet.at('legacy')! } else { tweet }

	if !x.retweets.truthy() && data.has('retweeted_status_id_str') {
		x.log.debug('Skipping ${data.at('id_str')!} (retweet)')
		return
	}
	if !x.quoted && data.has('quoted_by_id_str') {
		x.log.debug('Skipping ${data.at('id_str')!} (quoted tweet)')
		return
	}
	if data.has('in_reply_to_user_id_str') && (!x.replies.truthy()
		|| (x.replies == v('self') && x.replies_to_other(data)!)) {
		x.log.debug('Skipping ${data.at('id_str')!} (reply)')
		return
	}

	if !seen_tweets.is_none() {
		id_str := data.at('id_str')!.str()
		if seen_tweets.has(id_str) {
			x.log.debug('Skipping ${id_str} (previously seen)')
			return
		}
		seen_tweets.set(id_str, true)
	}

	if data.has('withheld_scope') {
		txt := data.get('full_text').or_(data.get('text')).or_(v(''))
		x.log.warning("'${txt}' (${data.at('id_str')!})")
	}

	files := x.extract_files(data, tweet)!
	if files.len() == 0 && !x.textonly {
		return
	}

	tdata := if x.transform { s.transform_tweet(tweet)! } else { tweet }
	tdata.set('count', files.len())
	x.yield_directory(tdata)!

	tdata.delete('source_id')
	tdata.delete('source_user')
	tdata.delete('sensitive_flags')

	for i, file in files.arr() {
		tdata.set('num', i + 1)
		file.update(tdata)
		url := file.pop('url').str()
		if !file.has('extension') {
			text.nameext_from_url(url, file)
		}
		x.yield_url(url, file)!
	}
}

// replies_to_other tells whether a reply is one to another user.
fn (x &Twitter) replies_to_other(data Value) !bool {
	user_id := data.at('user_id_str')!
	return user_id != if x.user.truthy() {
		x.user_obj.at('rest_id')!
	} else {
		data.at('in_reply_to_user_id_str')!
	}
}

fn (mut x Twitter) extract_files(data Value, tweet Value) !Value {
	files := new_list()

	if data.has('extended_entities') {
		x.extract_entities(data, files) or {
			x.failed_files(data, 'Error while extracting media files', err)!
		}
	}

	if x.cards.truthy() && tweet.has('card') {
		tweet.set('id_str', data.at('id_str')!)
		x.extract_card(tweet, files) or {
			x.failed_files(data, 'Error while extracting Card files', err)!
		}
	}

	if x.articles.len > 0 && tweet.has('article') {
		x.extract_article(tweet, files) or {
			x.failed_files(data, 'Error while processing article data', err)!
		}
	}

	if x.twitpic {
		x.extract_twitpic(data, files) or {
			x.failed_files(data, 'Error while extracting TwitPic files', err)!
		}
	}

	return files
}

fn (mut x Twitter) failed_files(data Value, message string, err IError) ! {
	x.log.traceback(err)
	x.log.warning('${data.at('id_str')!}: ${message} (${exception.name(err)}: ${err.msg()})')
}

fn (mut x Twitter) extract_entities(data Value, files Value) ! {
	x.extract_media(data, data.at('extended_entities', 'media')!.iter()!, files)!
}

fn (mut x Twitter) extract_media(tweet Value, entities []Value, files Value) ! {
	mut flags_tweet := []string{}
	mut num_ytdl := 0

	for media in entities {
		mut flags_media := []string{}
		if media.has('sensitive_media_warning') {
			warning := media.at('sensitive_media_warning')!
			if warning.contains('adult_content') {
				flags_media << 'Nudity'
			}
			if warning.contains('other') {
				flags_media << 'Sensitive'
			}
			if warning.contains('graphic_violence') {
				flags_media << 'Violence'
			}
			for flag in flags_media {
				if flag !in flags_tweet {
					flags_tweet << flag
				}
			}
		}

		if media.has('ext_media_availability') {
			ext := media.at('ext_media_availability')!
			if ext.get('status') == v('Unavailable') {
				x.log.warning("Media unavailable (${tweet.at('id_str')!} - '${ext.get('reason')}')")
				if !x.unavailable {
					continue
				}
			}
		}

		if media.has('video_info') {
			if x.videos_files.truthy() {
				mut file := value.none_
				if x.videos_files == v('ytdl') {
					file = dict({
						'url':         v('ytdl:${x.root}/i/web/status/${first_of(tweet, 'id_str', 'rest_id')!}')
						'extension':   v('mp4')
						'_ytdl_index': v(num_ytdl)
					})
					num_ytdl++
				} else {
					file = video_file(media.at('video_info')!)!
				}
				x.add_media(file, media, flags_media, files)!
			}

			if !x.videos_previews {
				continue
			}
			media.set('type', 'preview')
		}

		if media.has('media_url_https') {
			url := media.at('media_url_https')!
			base := image_base(url)!
			file := text.nameext_from_url(url.str(), dict({
				'url':       v(base + x.sizes.image)
				'_fallback': v(x.sizes.image_fallback(base))
			}))
			x.add_media(file, media, flags_media, files)!
		} else {
			files.push(dict({
				'url': media.at('media_url')!
			}))
		}
	}

	flags_tweet.sort()
	tweet.set('sensitive_flags', flags_tweet)
}

fn (mut x Twitter) add_media(file Value, media Value, flags_media []string, files Value) ! {
	file.set('type', media.get('type'))
	original_info := media.at('original_info')!
	file.set('width', original_info.get_or('width', 0))
	file.set('height', original_info.get_or('height', 0))
	file.set('description', media.get('ext_alt_text'))
	file.set('sensitive_flags', flags_media)
	x.extract_media_source(file, media)
	files.push(file)
}

// best_variant is the variant with the highest bitrate, which is under `key`.
fn best_variant(list Value, key string) !Value {
	variants := list.iter()!
	mut variant := variants[0] or {
		return value.new_error('ValueError', 'max() arg is an empty sequence')
	}
	for other in variants[1..] {
		if other.get_or(key, 0).compare(variant.get_or(key, 0))! > 0 {
			variant = other
		}
	}
	return variant
}

fn video_file(video_info Value) !Value {
	variant := best_variant(video_info.at('variants')!, 'bitrate')!
	return dict({
		'url':      variant.at('url')!
		'bitrate':  variant.get_or('bitrate', 0)
		'duration': v(in_seconds(video_info.get_or('duration_millis', 0))!)
	})
}

// image_base is the URL of an image, up to the name of its size.
fn image_base(url Value) !string {
	if url.idx(-4)! == v('.') {
		base, _, fmt := text.rpartition(url.str(), '.')
		return '${base}?format=${fmt}&name='
	}
	base, _, _ := text.rpartition(url.str(), '=')
	return base + '='
}

fn (mut x Twitter) extract_media_source(dest Value, media Value) {
	dest.set('source_id', 0)

	if media.has('source_status_id_str') {
		dest.set('source_id', text.parse_int(media.get('source_status_id_str')))
		dest.set('source_user', x.media_source_user(media) or { return })
	}
}

fn (mut x Twitter) media_source_user(media Value) !Value {
	return x.transform_user(media.at('additional_media_info', 'source_user', 'user_results',
		'result')!)!
}

fn (mut x Twitter) extract_components(data Value, files Value) ! {
	for component_id in data.at('components')!.iter()! {
		com := data.at('component_objects', component_id.str())!
		for conv in com.at('data')!.get('conversation_preview').or_(new_list()).iter()! {
			for url in conv.get('mediaUrls').or_(new_list()).iter()! {
				files.push(dict({
					'url': url
				}))
			}
		}
	}
}

fn (mut x Twitter) extract_card(tweet Value, files Value) ! {
	mut card := tweet.at('card')!
	if card.has('legacy') {
		card = card.at('legacy')!
	}

	name, mut bvals := card_data(card) or {
		x.log.debug('${tweet.at('id_str')!}: Ignoring external card (${card.get('rest_id')})')
		return
	}

	if bvals.is_list() {
		pairs := bvals.arr()
		bvals = new_dict()
		for bval in pairs {
			bvals.set(bval.at('key')!.str(), bval.at('value')!)
		}
	}

	cbl := x.cards_blacklist
	if cbl.truthy() {
		if cbl.contains(name) {
			return
		}
		if bvals.has('vanity_url') {
			domain := bvals.at('vanity_url', 'string_value')!.str()
			if cbl.contains(domain) || cbl.contains(name + ':' + domain) {
				return
			}
		}
	}

	if name in ['summary', 'summary_large_image'] {
		for prefix in ['photo_image_full_size_', 'summary_photo_image_', 'thumbnail_image_'] {
			for size in ['original', 'x_large', 'large', 'small'] {
				val := bvals.get(prefix + size).get('image_value')
				if val.truthy() && val.has('url') {
					x.set_image_size(val)!
					files.push(val)
					return
				}
			}
		}
	} else if name == 'unified_card' {
		data := util.json_loads(bvals.at('unified_card', 'string_value')!.str())!
		if data.has('media_entities') {
			x.extract_media(tweet, data.at('media_entities')!.values(), files)!
		}
		if data.has('component_objects') {
			x.extract_components(data, files)!
		}
		return
	} else if name == 'poll_choice_images' {
		for i in 1 .. 100 {
			key := 'choice${i}_image_original'
			if !bvals.has(key) {
				break
			}
			val := bvals.at(key)!.get('image_value')
			if val.truthy() && val.has('url') {
				x.set_image_size(val)!
				files.push(val)
			}
		}
		return
	}

	if x.cards == v('ytdl') {
		tweet_id := first_of(tweet, 'rest_id', 'id_str')!
		files.push(dict({
			'url': v('ytdl:${x.root}/i/web/status/${tweet_id}')
		}))
	}
}

fn card_data(card Value) !(string, Value) {
	name := card.at('name')!.as_str('rpartition')!.all_after_last(':')
	return name, card.at('binding_values')!
}

// set_image_size changes the size in the URL of an image of a card.
fn (x &Twitter) set_image_size(image Value) ! {
	base, sep, _ := text.rpartition(image.at('url')!.str(), '&name=')
	if sep != '' {
		image.set('url', base + sep + x.sizes.image)
		image.set('_fallback', x.sizes.image_fallback(base + sep))
	}
}

fn (mut x Twitter) extract_article(tweet_ Value, files Value) ! {
	mut tweet := tweet_
	mut article := tweet.at('article', 'article_results', 'result')!

	if (!article.has('media_entities') && 'media' in x.articles) || (!article.has('content_state')
		&& ('html' in x.articles || 'doc' in x.articles || 'document' in x.articles)) {
		tid := tweet.at('legacy', 'conversation_id_str')!.str()
		// what is set in this tweet below is not in the metadata, as upstream
		tweet = x.first_tweet(tid)!
		article = tweet.at('article', 'article_results', 'result')!
	}

	if 'meta' in x.articles || 'metadata' in x.articles {
		tweet.set('article', dict({
			'id':           article.get('rest_id')
			'title':        article.get('title')
			'date':         v(dt.parse_ts(article.get('metadata').get('first_published_at_secs')))
			'date_updated': v(dt.parse_ts(article.get('lifecycle_state').get('modified_at_secs')))
		}))
	}
	mut html := ''
	if 'html' in x.articles {
		html = article_to_html(article)!
		tweet.at('article')!.set('html', html)
	}
	if 'doc' in x.articles || 'document' in x.articles {
		files.push(dict({
			'url':       v('text:' + article_to_document(article, html)!)
			'type':      v('article:html')
			'extension': v('htm')
		}))
	}
	if 'cover' in x.articles {
		media := article.get('cover_media')
		if media.truthy() {
			files.push(x.article_media(media, 'cover')!)
		}
	}
	if 'media' in x.articles {
		for media in article.at('media_entities')!.iter()! {
			files.push(x.article_media(media, 'image')!)
		}
	}
}

// first_tweet is the first one of a conversation.
fn (mut x Twitter) first_tweet(tweet_id string) !Value {
	tweets := new_list()
	x.api.tweet_detail(tweet_id, fn [tweets] (tweet Value) ! {
		tweets.push(tweet)
		return value.stop_iteration()
	}) or { value.stopped(err)! }
	return tweets.idx(0) or { return value.new_error('StopIteration', '') }
}

fn (x &Twitter) article_media(media Value, typ string) !Value {
	info := media.at('media_info')!

	if info.has('duration_millis') {
		preview := info.at('preview_image')!
		variant := best_variant(info.at('variants')!, 'bit_rate')!
		return dict({
			'url':       variant.at('url')!
			'bitrate':   variant.get('bit_rate')
			'duration':  v(in_seconds(info.at('duration_millis')!)!)
			'width':     preview.at('original_img_width')!
			'height':    preview.at('original_img_height')!
			'media_id':  media.at('media_id')!
			'media_key': media.at('media_key')!
			'type':      v('article:video')
		})
	}

	base := image_base(info.at('original_img_url')!)!

	return dict({
		'url':       v(base + x.sizes.image)
		'_fallback': v(x.sizes.image_fallback(base))
		'width':     info.at('original_img_width')!
		'height':    info.at('original_img_height')!
		'media_id':  media.at('media_id')!
		'media_key': media.at('media_key')!
		'type':      v('article:' + typ)
	})
}

const twitpic_pattern = re.re(r'https?(://twitpic\.com/(?!photos/)\w+)')

fn (mut x Twitter) extract_twitpic(tweet Value, files Value) ! {
	mut urls := []string{}

	// collect URLs from entities
	for entry in tweet.at('entities')!.get('urls').or_(new_list()).iter()! {
		mut url := entry.get('expanded_url').or_(entry.get('url')).or_(v('')).str()
		if url == '' || !url.contains('//twitpic.com/') || url.contains('/photos/') {
			continue
		}
		if url.starts_with('http:') {
			url = 'https' + url[4..]
		}
		urls << url
	}

	// collect URLs from text
	for url in twitpic_pattern.findall(tweet.get('full_text').or_(tweet.get('text')).or_(v('')).str()) {
		urls << 'https' + url
	}

	// extract actual URLs
	for page_url in util.unique(urls) {
		response := x.request(page_url, fatal: .no)!
		if response.status >= 400 {
			continue
		}
		url := text.extr(response.text(), 'name="twitter:image" value="', '"')
		if url != '' {
			files.push(dict({
				'url': v(url)
			}))
		}
	}
}

const date_format = '%a %b %d %H:%M:%S %z %Y'

fn (mut x Twitter) transform_tweet(tweet Value) !Value {
	legacy := if tweet.has('legacy') { tweet.at('legacy')! } else { tweet }
	tweet_id := legacy.at('id_str')!.to_int()!

	mut author := value.none_
	if tweet.has('author') {
		author = tweet.at('author')!
	} else if tweet.has('core') {
		author = tweet.at('core', 'user_results', 'result') or {
			if !is_key_error(err) {
				return err
			}
			x.log.warning("${tweet_id}: Missing 'author' data")
			util.none_
		}
	} else {
		author = tweet.at('user')!
	}
	author = x.transform_user(author)!
	user := if x.user.truthy() {
		x.user
	} else if tweet.has('user') {
		x.transform_user(tweet.at('user')!)!
	} else {
		author
	}

	date := if tweet_id.int() >= 300_000_000_000_000 {
		tweetid_to_datetime(tweet_id.int())
	} else {
		dt.parse(legacy.get('created_at'), date_format)
	}
	source := tweet.get('source')

	tdata := dict({
		'tweet_id':        tweet_id
		'retweet_id':      v(text.parse_int(legacy.get('retweeted_status_id_str')))
		'quote_id':        v(text.parse_int(legacy.get('quoted_by_id_str')))
		'quoted_id':       v(text.parse_int(legacy.get('quoted_status_id_str')))
		'reply_id':        v(text.parse_int(legacy.get('in_reply_to_status_id_str')))
		'conversation_id': v(text.parse_int(legacy.get('conversation_id_str')))
		'source_id':       v(0)
		'date':            v(date)
		'author':          author
		'user':            user
		'lang':            legacy.at('lang')!
		'source':          v(if source.truthy() { text.extr(source.str(), '>', '<') } else { '' })
		'sensitive':       legacy.get('possibly_sensitive')
		'sensitive_flags': legacy.get('sensitive_flags')
		'favorite_count':  legacy.get('favorite_count')
		'quote_count':     legacy.get('quote_count')
		'reply_count':     legacy.get('reply_count')
		'retweet_count':   legacy.get('retweet_count')
		'bookmark_count':  legacy.get('bookmark_count')
		'ai_generated':    value.none_
		'view_count':      view_count(tweet) or { v(0) }
	})

	mut content := ''
	mut entities := value.none_
	if tweet.has('note_tweet') {
		note := tweet.at('note_tweet', 'note_tweet_results', 'result')!
		content = note.at('text')!.str()
		entities = note.at('entity_set')!
	} else {
		content = legacy.get('full_text').or_(legacy.get('text')).or_(v('')).str()
		entities = legacy.at('entities')!
	}

	if tweet.has('author_community_relationship') {
		tdata.set('community', x.transform_community(tweet.at('author_community_relationship',
			'community_results', 'result')!)!)
	}

	hashtags := entities.get('hashtags')
	if hashtags.truthy() {
		tags := new_list()
		for t in hashtags.iter()! {
			tags.push(t.at('text')!)
		}
		tdata.set('hashtags', tags)
	}

	user_mentions := entities.get('user_mentions')
	if user_mentions.truthy() {
		mentions := new_list()
		for u in user_mentions.iter()! {
			mentions.push(dict({
				'id':   v(text.parse_int(u.at('id_str')!))
				'name': u.get('screen_name')
				'nick': u.get('name')
			}))
		}
		tdata.set('mentions', mentions)
	}

	content = expand_urls(text.unescape(content), entities.get('urls'))!
	txt, _, tco := text.rpartition(content, ' ')
	tdata.set('content', if tco.starts_with('https://t.co/') { txt } else { content })

	if tweet.has('pinned') {
		tdata.set('pinned', true)
	}
	if tweet.has('birdwatch_pivot') {
		if birdwatch := tweet.at('birdwatch_pivot', 'subtitle', 'text') {
			tdata.set('birdwatch', birdwatch)
		} else {
			if !is_key_error(err) {
				return err
			}
			x.log.debug("Unable to extract 'birdwatch' note from ${tweet.at('birdwatch_pivot')!}")
		}
	}
	if tweet.has('content_disclosure') {
		if ai_generated := tweet.at('content_disclosure', 'ai_generated_disclosure',
			'has_ai_generated_media')
		{
			tdata.set('ai_generated', ai_generated)
		} else {
			if !is_key_error(err) {
				return err
			}
		}
	}
	if tweet.has('article') {
		tdata.set('article', tweet.at('article')!)
	}
	if legacy.has('in_reply_to_screen_name') {
		tdata.set('reply_to', legacy.at('in_reply_to_screen_name')!)
	}
	if legacy.has('quoted_by') {
		tdata.set('quote_by', legacy.at('quoted_by')!)
	}
	if legacy.has('extended_entities') {
		media := legacy.at('extended_entities')!.get('media')
		if media.truthy() {
			x.extract_media_source(tdata, media.idx(0)!)
		}
	}
	retweet_id := tdata.get('retweet_id').int()
	if retweet_id != 0 {
		tdata.set('content', 'RT @${author.get('name')}: ${tdata.get('content')}')
		tdata.set('date_original', tweetid_to_datetime(retweet_id))
	}

	return tdata
}

fn view_count(tweet Value) !Value {
	return tweet.at('views', 'count')!.to_int()!
}

// expand_urls replaces the short URLs in a text.
fn expand_urls(txt string, urls Value) !string {
	mut res := txt
	if urls.truthy() {
		for url in urls.iter()! {
			if !url.has('url') || !url.has('expanded_url') {
				continue
			}
			expanded_url := url.at('expanded_url')!
			if !expanded_url.is_str() {
				return value.new_error('TypeError', 'replace() argument 2 must be str, not ${expanded_url.full_type_name()}')
			}
			res = res.replace(url.at('url')!.str(), expanded_url.s)
		}
	}
	return res
}

fn (mut x Twitter) transform_community(com Value) !Value {
	cid := first_of(com, 'id_str', 'rest_id') or {
		if !is_key_error(err) {
			return err
		}
		return new_dict()
	}

	if known := x.user_cache['C#${cid}'] {
		return known
	}

	rules := new_list()
	date := dt.parse_ts(in_seconds(com.get_or('created_at', 0))!)
	for rule in com.get_or('rules', []Value{}).iter()! {
		rules.push(rule.at('name')!)
	}

	cdata := dict({
		'id':           v(text.parse_int(cid))
		'name':         com.get('name')
		'description':  com.get('description')
		'date':         v(date)
		'nsfw':         com.get('is_nsfw')
		'role':         com.get('role')
		'member_count': com.get('member_count')
		'rules':        rules
		'admin':        com.at('admin_results', 'result', 'core', 'screen_name') or { value.none_ }
		'creator':      com.at('creator_results', 'result', 'core', 'screen_name') or { value.none_ }
		'banner':       com.at('custom_banner_media', 'media_info', 'original_img_url') or { value.none_ }
	})
	x.user_cache['C#${cid}'] = cdata

	return cdata
}

fn (mut x Twitter) transform_user(user Value) !Value {
	if !x.transform {
		return user
	}

	uid := first_of(user, 'rest_id', 'id_str') or {
		if !is_key_error(err) {
			return err
		}
		// private/invalid user (#4349)
		return new_dict()
	}

	if known := x.user_cache[uid.str()] {
		return known
	}

	mut udata := value.none_
	if user.has('relationship_counts') {
		core := user.at('core')!
		rels := user.at('relationship_counts')!
		twts := user.at('tweet_counts')!
		avatar := user.get('avatar')
		banner := user.get('banner')
		action_counts := user.get('action_counts')

		udata = dict({
			'id':               v(text.parse_int(uid))
			'name':             core.get('screen_name')
			'nick':             core.get('name')
			'date':             v(dt.parse(core.get('created_at'), date_format))
			'location':         user.at('location')!.get('location')
			'verified':         user.at('verification')!.get('verified')
			'protected':        user.at('privacy')!.get('protected')
			'profile_image':    if avatar.truthy() {
				full_image(avatar.get_or('image_url', ''))!
			} else {
				avatar
			}
			'profile_banner':   if banner.truthy() {
				banner.get_or('image_url', '')
			} else {
				banner
			}
			'favourites_count': if action_counts.truthy() {
				action_counts.get('favorites_count')
			} else {
				action_counts
			}
			'followers_count':  rels.get('followers')
			'following_count':  rels.get('following')
			'media_count':      twts.get('media_tweets')
			'statuses_count':   twts.get('tweets')
		})
		x.user_cache[uid.str()] = udata

		url := user.get('websites').get('url')
		if url.truthy() {
			udata.set('url', url)
		}

		bio := user.at('profile_bio')!
		udata.set('description', description(bio.get_or('description', ''), bio.get('entities'))!)
	} else {
		// legacy user profile
		if user.has('core') {
			user.update(user.at('core')!)
			user.update(user.at('legacy')!)
			user.update(user.at('privacy')!)
			user.update(user.at('location')!)
			user.update(user.at('verification')!)
			avatar := user.get('avatar')
			if avatar.truthy() {
				user.set('profile_image_url_https', avatar.get('image_url'))
			}
		}

		udata = dict({
			'id':               v(text.parse_int(uid))
			'name':             user.get('screen_name')
			'nick':             user.get('name')
			'date':             v(dt.parse(user.get('created_at'), date_format))
			'location':         user.get('location')
			'verified':         user.get('verified')
			'protected':        user.get('protected')
			'profile_image':    full_image(user.get_or('profile_image_url_https', ''))!
			'profile_banner':   user.get_or('profile_banner_url', '')
			'favourites_count': user.get('favourites_count')
			'followers_count':  user.get('followers_count')
			'friends_count':    user.get('friends_count')
			'statuses_count':   user.get('statuses_count')
			'url':              user.get('url')
		})
		x.user_cache[uid.str()] = udata

		udata.set('description', description(user.get_or('description', ''), user.get('entities'))!)
	}

	if x.metadata_user {
		x.extended_metadata(udata, uid.str()) or {
			x.log.traceback(err)
			x.log.warning('u${uid}: Failed to extract extended user metadata (${exception.name(err)}: ${err.msg()})')
		}
	}

	return udata
}

// description is that of a user, with the full URLs.
fn description(descr Value, entities Value) !Value {
	if entities.truthy() {
		urls := entities.at('description')!.get('urls')
		if urls.truthy() {
			return v(expand_urls(descr.as_str('replace')!, urls)!)
		}
	}
	return descr
}

// full_image is the URL of a profile image in its original size.
fn full_image(url Value) !Value {
	if url.kind == .custom_none {
		return url
	}
	return v(url.as_str('replace')!.replace('_normal.', '.'))
}

fn (mut x Twitter) extended_metadata(udata Value, uid string) ! {
	name := udata.at('name')!.str()
	about := x.cache('twitter.user_about_account-${name}', fn [mut x, name] () !Value {
		return x.api.user_about_account(name)!
	})!.get('about_profile')
	if about.truthy() {
		udata.set('source', about.get('source'))
		udata.set('based_in', about.get('account_based_in'))
		udata.set('location_accurate', about.get('location_accurate'))
		udata.set('name_changes', about.get('username_changes').get('count').or_(v(0)))
	}
	udata.set('friends_mutual', x.api.friends_following_list(uid)!.get('total_count'))
}

fn (mut x Twitter) assign_user(user Value) ! {
	x.user_obj = user
	x.user = x.transform_user(user)!
}

fn (mut x Twitter) users_result(users fn (Emit) !) ! {
	userfmt := x.config('users')
	mut cls := value.none_
	mut fmt := ''
	if !userfmt.truthy() || userfmt == v('user') {
		cls = v('TwitterUserExtractor')
		fmt = x.root + '/i/user/{rest_id}'
	} else if userfmt == v('timeline') {
		cls = v('TwitterTimelineExtractor')
		fmt = x.root + '/id:{rest_id}/timeline'
	} else if userfmt == v('media') {
		cls = v('TwitterMediaExtractor')
		fmt = x.root + '/id:{rest_id}/media'
	} else if userfmt == v('tweets') || userfmt == v('all') {
		cls = v('TwitterTweetsExtractor')
		fmt = x.root + '/id:{rest_id}/tweets'
	} else {
		fmt = userfmt.as_str('format_map')!
	}

	users(fn [mut x, cls, fmt] (user Value) ! {
		user.set('_extractor', cls)
		x.yield_queue(expr.str_format_map(fmt, user)!, user)!
	})!
}

// Outcome tells the errors of what an Emit does from those of the generator that calls it.
@[heap]
struct Outcome {
mut:
	failed bool
}

fn (mut x Twitter) expand_tweets(tweets fn (Emit) !, emit Emit) ! {
	seen := new_dict()
	tweets(fn [mut x, seen, emit] (tweet Value) ! {
		obj := if tweet.has('legacy') { tweet.at('legacy')! } else { tweet }
		cid := obj.get('conversation_id_str')
		if !cid.truthy() {
			if cid.is_bool() {
				emit(tweet)!
			} else {
				tid := obj.at('id_str')!
				x.log.warning("Unable to expand ${tid} (no 'conversation_id')")
			}
			return
		}
		if seen.has(cid.str()) {
			x.log.debug('Skipping expansion of ${cid} (previously seen)')
			return
		}
		seen.set(cid.str(), true)

		mut outcome := &Outcome{}
		x.api.tweet_detail(cid.str(), fn [mut outcome, emit] (t Value) ! {
			emit(t) or {
				outcome.failed = true
				return err
			}
		}) or {
			if outcome.failed {
				return err
			}
			emit(tweet)!
		}
	})!
}

fn make_tweet(user Value, url string, id_str string) Value {
	return dict({
		'id_str':              v(id_str)
		'conversation_id_str': v(false)
		'lang':                value.none_
		'user':                user
		'source':              v('><')
		'entities':            new_dict()
		'extended_entities':   dict({
			'media': v([
				dict({
					'original_info': new_dict()
					'media_url':     v(url)
				}),
			])
		})
	})
}

fn identity(x Value) Value {
	return x
}

// init_cursor is the cursor to start with, or None.
fn (mut x Twitter) init_cursor() Value {
	if replacement := x.on_init_cursor {
		return replacement()
	}
	cursor := x.config('cursor', v(true))
	if !cursor.truthy() {
		x.on_update_cursor = identity
	} else if cursor.is_str() {
		return cursor
	}
	return value.none_
}

fn (mut x Twitter) update_cursor(cursor Value) Value {
	if replacement := x.on_update_cursor {
		return replacement(cursor)
	}
	x.log.debug('Cursor: ${cursor}')
	x.cursor = cursor
	return cursor
}

fn (mut x Twitter) tweets(emit Emit) ! {}

fn (mut x Twitter) finalize(status int) ! {
	if status != 0 && x.cursor.truthy() {
		x.log.info("Use '-o cursor=${x.cursor}' to continue downloading from the current position")
	}
}

fn (mut x Twitter) login() ! {
	if x.cookies_check(['auth_token']) {
		return
	}

	username, _ := x.get_auth_info()!
	if username != '' {
		x.cookies_update(x.cache('twitter._login_impl-${username}', fn [mut x] () !Value {
			return x.login_impl()
		}, mem: false)!)
	}
}

fn (mut x Twitter) login_impl() Value {
	x.log.error('Login with username & password is no longer supported. Use browser cookies instead.')
	return new_dict()
}

enum Feed {
	home
	notifications
	tweets
	with_replies
	reposts
	highlights
	articles
	media
	list
	community
	communities
}

// TwitterFeed is for all tweets of one timeline.
struct TwitterFeed {
	Twitter
	source Feed
}

fn (mut x TwitterFeed) items() ! {
	tweet_items(mut x)!
}

fn (mut x TwitterFeed) tweets(emit Emit) ! {
	target := x.group(0)
	match x.source {
		.home {
			if x.has_group(0) {
				x.api.home_timeline(emit)!
			} else {
				x.api.home_latest_timeline(emit)!
			}
		}
		.notifications {
			x.api.notifications_devicefollow(emit)!
		}
		.tweets {
			if x.group(1) == 'posts' {
				x.api.user_original_timeline(target, emit)!
			} else {
				x.api.user_tweets_and_replies(target, emit)!
			}
		}
		.with_replies {
			x.replies = v(true)
			x.api.user_replies(target, emit)!
		}
		.reposts {
			if !x.retweets.truthy() {
				x.retweets = v(true)
			}
			x.api.user_reposts(target, emit)!
		}
		.highlights {
			x.api.user_highlights(target, emit)!
		}
		.articles {
			x.api.user_articles(target, emit)!
		}
		.media {
			filter := x.group(1)
			if filter == '' {
				x.api.user_media(target, emit)!
			} else if filter.starts_with('photo') {
				x.api.user_media_photos(target, emit)!
			} else if filter.starts_with('video') {
				x.api.user_media_videos(target, emit)!
			} else {
				return exception.abort("Invalid media filter '${filter}'")
			}
		}
		.list {
			x.api.list_latest_tweets_timeline(target, emit)!
		}
		.community {
			if x.textonly {
				x.api.community_tweets_timeline(target, emit)!
			} else {
				x.api.community_media_timeline(target, emit)!
			}
		}
		.communities {
			x.api.communities_main_page_timeline(emit)!
		}
	}
}

struct TwitterSearch {
	Twitter
}

fn (mut x TwitterSearch) items() ! {
	tweet_items(mut x)!
}

fn (mut x TwitterSearch) tweets(emit Emit) ! {
	params := text.parse_query(x.group(0))
	search := params.get('q')
	x.kwdict.set('search', search)
	query := search.as_str('split')!

	mut user := ''
	mut found := false
	for word in text.split_ws(query) {
		item := word.trim('()')
		if item.starts_with('from:') {
			if user != '' {
				found = false
				break
			}
			user = item[5..]
			found = true
		}
	}

	if found {
		x.assign_user_named(user) or {
			if !is_key_error(err) {
				return err
			}
		}
	}

	x.api.search_timeline(query, params.get('f'), emit)!
}

fn (mut x TwitterSearch) assign_user_named(screen_name string) ! {
	x.assign_user(x.api.user_by_screen_name(screen_name)!)!
}

// TwitterSearchLink is for hashtags and quotes, which are searches.
struct TwitterSearchLink {
	Twitter
	query string
}

fn (mut x TwitterSearchLink) items() ! {
	x.yield_queue('${x.root}/search?q=${x.query}${x.group(0)}', dict({
		'_extractor': v('TwitterSearchExtractor')
	}))!
}

struct TwitterUser {
	Twitter
}

fn (mut x TwitterUser) items() ! {
	user := if x.has_group(1) { 'id:' + x.group(1) } else { x.group(0) }

	base := '${x.root}/${user}/'
	x.dispatch_extractors([
		['TwitterInfoExtractor', base + 'info'],
		['TwitterAvatarExtractor', base + 'photo'],
		['TwitterBackgroundExtractor', base + 'header_photo'],
		['TwitterTimelineExtractor', base + 'timeline'],
		['TwitterTweetsExtractor', base + 'all'],
		['TwitterMediaExtractor', base + 'media'],
		['TwitterWithRepliesExtractor', base + 'with_replies'],
		['TwitterRepostsExtractor', base + 'reposts'],
		['TwitterHighlightsExtractor', base + 'highlights'],
		['TwitterArticlesExtractor', base + 'articles'],
	],
		default: ['timeline']
		alt:     [
			['with-replies', 'replies', ''],
			['tweets', 'all', base + 'all'],
			['tweets', 'posts', base + 'posts'],
			['media', 'photos', base + 'media?filter=photo'],
			['media', 'videos', base + 'media?filter=video'],
		]
	)!
}

struct TwitterTimeline {
	Twitter
mut:
	last_tweet Value
}

fn (mut x TwitterTimeline) init() ! {
	x.Twitter.init()!
	x.on_init_cursor = fn [mut x] () Value {
		if x.cursor.truthy() {
			_, _, cursor := text.partition(x.cursor.str(), '/')
			if cursor != '' {
				return v(cursor)
			}
		}
		return value.none_
	}
	x.on_update_cursor = fn [mut x] (cursor Value) Value {
		if cursor.truthy() {
			x.cursor = v(x.cursor_prefix + cursor.str())
			x.log.debug('Cursor: ${x.cursor}')
		} else {
			x.cursor = value.none_
		}
		return cursor
	}
}

fn (mut x TwitterTimeline) items() ! {
	tweet_items(mut x)!
}

fn (mut x TwitterTimeline) tweets(emit Emit) ! {
	mut reset := false

	mut cursor := x.config('cursor', v(true))
	if !cursor.truthy() {
		x.on_update_cursor = identity
	} else if cursor.is_str() {
		x.cursor = cursor
	} else {
		cursor = value.none_
	}

	mut state := i64(1)
	mut tweet_id := ''
	if cursor.truthy() {
		start, _, _ := text.partition(cursor.str(), '/')
		num, _, id := text.partition(start, '_')
		tweet_id = id
		state = text.parse_int(num, 1)
	}

	if state <= 1 {
		x.cursor_prefix = '1/'

		// yield initial batch of (media) tweets
		x.last_tweet = value.none_
		x.tweet_source(x.remember(emit))!
		if x.last_tweet.is_none() && !cursor.truthy() {
			return
		}
		tweet_id = x.last_tweet.at('rest_id')!.str()

		state = 2
		reset = true
	} else {
		x.api.user_id(x.group(0))!
	}

	// build search query
	user := x.user
	name := if user.has('name') { user.at('name')! } else { user.at('core', 'screen_name')! }

	mut query := 'from:${name} max_id:${tweet_id}'
	if x.retweets.truthy() {
		query += ' include:retweets include:nativeretweets'
	}

	if state <= 2 {
		x.cursor_prefix = '2_${tweet_id}/'
		if reset {
			x.cursor = v(x.cursor_prefix)
		}

		if !x.textonly {
			// check search threshold
			threshold := x.config('search-threshold', v(700))
			if threshold.truthy() {
				mc := user.get('tweet_counts').or_(user).get('media_count')
				if mc.truthy() && mc.compare(threshold)! < 0 {
					x.log.debug('${name}: Skipping media search (${mc} < ${threshold})')
					return
				}
			}

			// try to search for media-only tweets
			x.last_tweet = value.none_
			x.api.search_timeline(query + ' filter:media', value.none_, x.remember(emit))!
			if !x.last_tweet.is_none() {
				x.update_cursor(value.none_)
				return
			}
		}

		state = 3
		reset = true
	}

	if state <= 3 {
		// yield unfiltered search results
		x.cursor_prefix = '3_${tweet_id}/'
		if reset {
			x.cursor = v(x.cursor_prefix)
		}

		x.api.search_timeline(query, value.none_, emit)!
		x.update_cursor(value.none_)
	}
}

// remember keeps the last tweet that it emits.
fn (mut x TwitterTimeline) remember(emit Emit) Emit {
	return fn [mut x, emit] (tweet Value) ! {
		x.last_tweet = tweet
		emit(tweet)!
	}
}

// tweet_source emits the tweets of the timeline that the 'strategy' option selects.
fn (mut x TwitterTimeline) tweet_source(emit Emit) ! {
	user := x.group(0)
	strategy := x.config('strategy')
	if strategy.is_none() || strategy == v('auto') {
		if x.retweets.truthy() {
			x.api.user_tweets_and_replies(user, emit)!
		} else if x.textonly {
			x.api.user_original_timeline(user, emit)!
		} else {
			x.api.user_media(user, emit)!
		}
	} else if strategy == v('media') {
		x.api.user_media(user, emit)!
	} else if strategy == v('posts') {
		x.api.user_original_timeline(user, emit)!
	} else if strategy == v('all') || strategy == v('tweets') || strategy == v('with_replies') {
		x.api.user_tweets_and_replies(user, emit)!
	} else {
		return exception.abort("Invalid strategy '${strategy}'")
	}
}

struct TwitterLikes {
	Twitter
}

fn (mut x TwitterLikes) items() ! {
	tweet_items(mut x)!
}

fn (mut x TwitterLikes) tweets(emit Emit) ! {
	mut user := x.group(0)
	if user == 'i/history' {
		twid := x.cookies.get_or('twid', '', x.cookies_domain)
		if twid == '' {
			return exception.auth_required(["'twid' cookie"])
		}
		user = 'id:' + twid.all_after_last('%3D')
	}
	x.replies = v(x.replies.truthy())
	x.api.user_likes(user, emit)!
}

struct TwitterBookmark {
	Twitter
}

fn (mut x TwitterBookmark) items() ! {
	tweet_items(mut x)!
}

fn (mut x TwitterBookmark) tweets(emit Emit) ! {
	x.replies = v(x.replies.truthy())
	folder := x.group(0)
	if folder != '' {
		x.kwdict.set('bookmark_folder', folder)
		x.api.bookmark_folder_timeline(folder, emit)!
	} else {
		x.api.bookmarks(emit)!
	}
}

fn (mut x TwitterBookmark) transform_tweet(tweet Value) !Value {
	tdata := x.Twitter.transform_tweet(tweet)!
	sort_index := tweet.at('sortIndex')!.or_(v(0)).to_int()!.int()
	tdata.set('date_bookmarked', dt.parse_ts(f64(sort_index >> 20) / 1000))
	return tdata
}

enum UserList {
	list_members
	following
	followers
}

// TwitterUsers is for the members of a list, and for the users that follow or are followed.
struct TwitterUsers {
	Twitter
	source UserList
}

fn (mut x TwitterUsers) items() ! {
	x.login()!
	x.users_result(fn [mut x] (emit Emit) ! {
		match x.source {
			.list_members { x.api.list_members(x.group(0), emit)! }
			.following { x.api.user_following(x.group(0), emit)! }
			.followers {
				if x.has_group(1) {
					x.api.user_followers_verified(x.group(0), emit)!
				} else if x.has_group(2) {
					x.api.user_followers_known(x.group(0), emit)!
				} else {
					x.api.user_followers(x.group(0), emit)!
				}
			}
		}
	})!
}

struct TwitterEvent {
	Twitter
}

fn (mut x TwitterEvent) items() ! {
	tweet_items(mut x)!
}

fn (mut x TwitterEvent) tweets(emit Emit) ! {
	x.kwdict.set('event', x.api.live_event(x.group(0))!)
	x.api.live_event_timeline(x.group(0), emit)!
}

struct TwitterTweet {
	Twitter
mut:
	tweet_id Value // the one that is looked for in a conversation; None when that is over
}

fn (mut x TwitterTweet) items() ! {
	tweet_items(mut x)!
}

fn (mut x TwitterTweet) tweets(emit Emit) ! {
	tweet_id := x.group(1)
	conversations := x.config('conversations')
	if conversations.truthy() {
		x.tweets_conversation(tweet_id, conversations == v('accessible'), emit)!
		return
	}

	endpoint := x.config('tweet-endpoint')
	if endpoint == v('detail')
		|| ((endpoint.is_none() || endpoint == v('auto')) && x.api.authenticated()) {
		x.tweets_detail(tweet_id, emit)!
		return
	}

	x.tweets_single(tweet_id, emit)!
}

fn (mut x TwitterTweet) tweets_single(id string, emit Emit) ! {
	mut tweet := x.api.tweet_result_by_rest_id(id)!

	x.assign_author(tweet) or {
		if !is_key_error(err) {
			return err
		}
		x.log.traceback(err)
		return exception.abort("'${tweet.get('reason').or_(v('Unavailable'))}'")
	}

	for key in ['legacy', 'counts', 'details'] {
		val := tweet.pop(key)
		if val.truthy() {
			tweet.update(val)
		}
	}
	set_result_media(tweet)!
	emit(tweet)!

	if !x.quoted {
		return
	}

	for {
		parent_id := tweet.at('rest_id')!
		quoted := tweet.get('quoted_tweet_results')
		if !quoted.truthy() {
			break
		}

		tweet = quoted.get('result')
		tweet_id := quoted.get('rest_id')
		if tweet.truthy() && tweet.len() < 8 && tweet_id.truthy() {
			tweet = x.api.tweet_result_by_rest_id(tweet_id.str())!
		}
		if !tweet.is_dict() {
			return value.new_error('AttributeError', "'${tweet.full_type_name()}' object has no attribute 'pop'")
		}
		legacy := tweet.pop('legacy')
		if !legacy.truthy() {
			x.log.debug('${tweet_id}: ${tweet}')
			break
		}
		tweet.update(legacy)

		set_result_media(tweet)!
		tweet.set('quoted_by_id_str', parent_id)
		emit(tweet)!
	}
}

// set_result_media gives a tweet of tweet_result_by_rest_id() the form of the others.
fn set_result_media(tweet Value) ! {
	tweet.set('id_str', tweet.at('rest_id')!)
	media := if tweet.has('media_entities2') { tweet.pop('media_entities2') } else { v('') }
	tweet.set('extended_entities', dict({
		'media': media
	}))
}

fn (mut x TwitterTweet) assign_author(tweet Value) ! {
	x.assign_user(tweet.at('core', 'user_results', 'result')!)!
}

// is_wanted tells whether a tweet is the one that is looked for.
fn (x &TwitterTweet) is_wanted(tweet Value) !bool {
	return tweet.at('rest_id')! == x.tweet_id || tweet.get('_retweet_id_str') == x.tweet_id
}

fn (mut x TwitterTweet) tweets_detail(tweet_id string, emit Emit) ! {
	x.tweet_id = v(tweet_id)
	tweets := new_list()

	x.api.tweet_detail(tweet_id, fn [mut x, tweets] (tweet Value) ! {
		if x.is_wanted(tweet)! {
			if x.user_obj.is_none() {
				x.assign_author(tweet)!
			}
			tweets.push(tweet)

			x.tweet_id = tweet.at('legacy')!.get('quoted_status_id_str')
			if !x.tweet_id.truthy() {
				return value.stop_iteration()
			}
		}
	}) or { value.stopped(err)! }

	for tweet in tweets.arr() {
		emit(tweet)!
	}
}

fn (mut x TwitterTweet) tweets_conversation(tweet_id string, accessible bool, emit Emit) ! {
	x.tweet_id = v(tweet_id)
	buffer := new_list()

	x.api.tweet_detail(tweet_id, fn [mut x, buffer, emit] (tweet Value) ! {
		if x.tweet_id.is_none() {
			emit(tweet)!
			return
		}
		buffer.push(tweet)
		if x.is_wanted(tweet)! {
			x.assign_author(tweet)!
			x.tweet_id = value.none_
			for t in buffer.arr() {
				emit(t)!
			}
		}
	})!

	// initial Tweet not accessible
	if !x.tweet_id.is_none() && !accessible {
		for t in buffer.arr() {
			emit(t)!
		}
	}
}

struct TwitterInfo {
	Twitter
}

fn (mut x TwitterInfo) items() ! {
	user := x.api.cached_user(x.group(0))!
	x.yield_directory(x.transform_user(user)!.copy())!
}

struct TwitterAvatar {
	Twitter
}

fn (mut x TwitterAvatar) items() ! {
	tweet_items(mut x)!
}

fn (mut x TwitterAvatar) tweets(emit Emit) ! {
	x.api.user_id(x.group(0))!
	user := x.user_obj
	mut url := user.at('avatar', 'image_url')!.str()

	if url == 'https://abs.twimg.com/sticky/default_profile_images/default_profile_normal.png' {
		return
	}

	url = url.replace('_normal.', '.')
	id_str := text.rsplit(url, '/', 2)[1] or {
		return value.new_error('IndexError', 'list index out of range')
	}

	emit(make_tweet(user, url, id_str))!
}

struct TwitterBackground {
	Twitter
}

fn (mut x TwitterBackground) items() ! {
	tweet_items(mut x)!
}

fn (mut x TwitterBackground) tweets(emit Emit) ! {
	x.api.user_id(x.group(0))!
	user := x.user_obj

	tweet := background_tweet(user) or {
		if value.error_name(err) !in ['KeyError', 'ValueError'] {
			return err
		}
		x.log.traceback(err)
		return
	}
	if !tweet.is_none() {
		emit(tweet)!
	}
}

fn background_tweet(user Value) !Value {
	banner := user.at('banner', 'image_url')!
	if !banner.truthy() {
		return value.none_
	}
	url := banner.str()
	timestamp := v(url.all_after_last('/')).to_int()!.int()
	// the reverse of tweetid_to_datetime()
	id := (timestamp * 1000 - 1288834974657) * (1 << 22)
	return make_tweet(user, url, id.str())
}

struct TwitterImage {
	extractor.Extractor
mut:
	sizes Sizes
}

fn (mut x TwitterImage) setup() ! {
	x.sizes = read_sizes(x.config('size'))!
}

fn (mut x TwitterImage) items() ! {
	id, fmt := x.group(0), x.group(1)
	base := 'https://pbs.twimg.com/media/${id}?format=${fmt}&name='

	data := dict({
		'filename':  v(id)
		'extension': v(fmt)
		'_fallback': v(x.sizes.image_fallback(base))
	})

	x.yield_directory(data)!
	x.yield_url(base + x.sizes.image, data)!
}
