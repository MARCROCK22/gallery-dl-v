// Copyright 2022-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Nitter instances
module nitter

import gallery_dl.dt
import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_list, v }

const family = extractor.new_family('nitter', [
	Instance{
		category: 'nitter.net'
		root:     'https://nitter.net'
		pattern:  r'(?:www\.)?nitter\.net'
	},
	Instance{
		category: 'nitter.space'
		root:     'https://nitter.space'
		pattern:  r'(?:www\.)?nitter\.space'
	},
	Instance{
		category: 'nitter.tiekoetter'
		root:     'https://nitter.tiekoetter'
		pattern:  r'(?:www\.)?nitter\.tiekoetter\.com'
	},
	Instance{
		category: 'xcancel'
		root:     'https://xcancel.com'
		pattern:  r'(?:www\.)?xcancel\.com'
	},
	Instance{
		category: 'lightbrd'
		root:     'https://lightbrd.com'
		pattern:  r'(?:www\.)?lightbrd\.com'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory:     'nitter'
	directory_fmt:    ['nitter', '{user[name]}']
	filename_fmt:     '{tweet_id}_{num}.{extension}'
	archive_fmt:      '{tweet_id}_{num}'
	useragent:        util.useragent_gallerydl
	request_interval: '0.5-1.5'
	family:           family
}

pub const classes = [
	Class{
		...site
		name:        'NitterTweetsExtractor'
		subcategory: 'tweets'
		pattern:     r'/(i(?:/user/|d:)(\d+)|[^/?#]+)(?:/tweets)?(?:$|\?|#)'
		example:     'https://nitter.net/USER'
		new:         fn () Site {
			return &NitterTimeline{}
		}
	},
	Class{
		...site
		name:        'NitterRepliesExtractor'
		subcategory: 'replies'
		pattern:     r'/(i(?:/user/|d:)(\d+)|[^/?#]+)/with_replies'
		example:     'https://nitter.net/USER/with_replies'
		new:         fn () Site {
			return &NitterTimeline{
				path: '/with_replies'
			}
		}
	},
	Class{
		...site
		name:        'NitterMediaExtractor'
		subcategory: 'media'
		pattern:     r'/(i(?:/user/|d:)(\d+)|[^/?#]+)/media'
		example:     'https://nitter.net/USER/media'
		new:         fn () Site {
			return &NitterTimeline{
				path: '/media'
			}
		}
	},
	Class{
		...site
		name:        'NitterSearchExtractor'
		subcategory: 'search'
		pattern:     r'/(i(?:/user/|d:)(\d+)|[^/?#]+)/search'
		example:     'https://nitter.net/USER/search'
		new:         fn () Site {
			return &NitterTimeline{
				path: '/search'
			}
		}
	},
	Class{
		...site
		name:        'NitterTweetExtractor'
		subcategory: 'tweet'
		pattern:     r'/(i/web|[^/?#]+)/status/(\d+())'
		example:     'https://nitter.net/USER/status/12345'
		new:         fn () Site {
			return &NitterTweet{}
		}
	},
]

// Nitter is the base of the nitter extractors.
struct Nitter {
	extractor.Extractor
mut:
	user     string
	user_id  string
	user_obj Value
}

// TweetSite is a site whose items() is tweet_items().
interface TweetSite {
	Site
mut:
	nitter() &Nitter
	// tweets emits the tweets.
	tweets(emit Emit) !
}

fn (mut x Nitter) nitter() &Nitter {
	return unsafe { &x }
}

// setup leaves cookies_domain empty: upstream sets it from the root before that is known.
fn (mut x Nitter) setup() ! {
	x.user = x.group(-2)
	x.user_id = x.group(-1)
}

// tweet_items is NitterExtractor.items().
fn tweet_items(mut s TweetSite) ! {
	mut x := s.nitter()
	retweets := x.config('retweets', v(false)).truthy()
	option := x.config('videos', v(true))
	videos := option.truthy()
	ytdl := option.is_str() && option.s == 'ytdl'
	if videos {
		x.cookies.set('hlsPlayback', 'on', x.cookies_domain)
	}

	s.tweets(fn [mut x, retweets, videos, ytdl] (tweet Value) ! {
		if !retweets && tweet.at('retweet')!.truthy() {
			x.log.debug('Skipping ${tweet.at('tweet_id')!} (retweet)')
			return
		}

		attachments := tweet.pop('_attach').str()
		files := new_list()
		if attachments != '' {
			for href in text.extract_iter(attachments, 'href="', '"') {
				if href.contains('/i/broadcasts/') {
					x.log.debug("Skipping unsupported broadcast '${href}'")
					continue
				}

				name := media_name(href)!
				files.push(text.nameext_from_url(name, dict({
					'url':         v(x.absolute(href)!)
					'_http_retry': value.func('_retry_on_404', retry_on_404)
				})))
			}

			if videos && files.len() == 0 {
				if ytdl {
					files.push(dict({
						'url':       v('ytdl:${x.root}/i/status/${tweet.at('tweet_id')!}')
						'extension': v('mp4')
					}))
				} else {
					for data_url in text.extract_iter(attachments, 'data-url="', '"') {
						filename, _, _ := text.rpartition(media_name(data_url)!, '.')
						files.push(dict({
							'url':       v('ytdl:' + x.absolute(data_url)!)
							'filename':  v(filename)
							'extension': v('mp4')
						}))
					}

					for src in text.extract_iter(attachments, '<source src="', '"') {
						url := x.absolute(src)!
						files.push(text.nameext_from_url(url, dict({
							'url': v(url)
						})))
					}
				}
			}
		}
		tweet.set('count', files.len())

		x.yield_directory(tweet)!
		for i, file in files.arr() {
			tweet.set('num', i + 1)
			url := file.at('url')!.str()
			file.update(tweet)
			x.yield_url(url, file)!
		}
	})!
}

// absolute is the URL with the root of the site, if it is only a path.
fn (x &Nitter) absolute(url string) !string {
	if url == '' {
		return value.new_error('IndexError', 'string index out of range')
	}
	return if url[0] == `/` { x.root + url } else { url }
}

// media_name is the name of the file that a URL of nitter's proxy is for.
fn media_name(url string) !string {
	return if url.contains('/enc/') {
		util.b64decode(url.all_after_last('/'))!.all_after_last('/')
	} else {
		text.unquote(url.all_after_last('%2F'))
	}
}

fn (x &Nitter) tweet_from_html(html string) Value {
	mut extr := text.extract_from(html)
	author := dict({
		'name': v(extr.get('class="fullname" href="/', '"'))
		'nick': v(extr.get('title="', '"'))
	})
	extr.get('<span class="tweet-date', '')
	link := extr.get('href="', '"')
	date := extr.get('title="', '"')
	content := extr.get('class="tweet-content', '</div')
	attach := extr.get('class="attachments', 'class="tweet-stats')
	comments := extr.get('class="icon-comment', '</div>')
	retweets := extr.get('class="icon-retweet', '</div>')
	quotes := extr.get('class="icon-quote', '</div>')
	likes := extr.get('class="icon-heart', '</div>')
	return dict({
		'author':   author
		'user':     x.user_obj.or_(author)
		'date':     v(dt.parse(date, date_format))
		'tweet_id': v(tweet_id(link))
		'content':  v(after(content, '>'))
		'_attach':  v(attach)
		'comments': v(text.parse_int(comments.all_after_last('>')))
		'retweets': v(text.parse_int(retweets.all_after_last('>')))
		'quotes':   v(text.parse_int(quotes.all_after_last('>')))
		'likes':    v(text.parse_int(likes.all_after_last('>')))
		'retweet':  v(html.contains('class="retweet-header'))
		'quoted':   v(false)
	})
}

const date_format = '%b %d, %Y · %I:%M %p %Z'

fn tweet_id(link string) string {
	return link.all_after_last('/').all_before('#')
}

// after is s.partition(sep)[2]: nothing when there is no `sep`.
fn after(s string, sep string) string {
	_, _, tail := text.partition(s, sep)
	return tail
}

fn (x &Nitter) tweet_from_quote(html string) Value {
	mut extr := text.extract_from(html)
	author := dict({
		'name': v(extr.get('class="fullname" href="/', '"'))
		'nick': v(extr.get('title="', '"'))
	})
	extr.get('<span class="tweet-date', '')
	link := extr.get('href="', '"')
	date := extr.get('title="', '"')
	content := extr.get('class="quote-text', '</div')
	attach := extr.get('class="attachments', '\n                </div>')
	return dict({
		'author':   author
		'user':     x.user_obj.or_(author)
		'date':     v(dt.parse(date, date_format))
		'tweet_id': v(tweet_id(link))
		'content':  v(after(content, '>'))
		'_attach':  v(attach)
		'retweet':  v(false)
		'quoted':   v(true)
	})
}

fn (x &Nitter) user_from_html(html string) !Value {
	mut extr := text.extract_from(html,
		pos: html.index('class="profile-tabs') or {
			return value.new_error('ValueError', 'substring not found')
		}
	)
	banner := extr.get('class="profile-banner"><a href="', '"')
	uid := user_id_from_banner(banner)

	avatar := extr.get('class="profile-card-avatar" href="', '"')
	nick := extr.get('title="', '"')
	name := extr.get('title="@', '"')
	description := extr.get('<p dir="auto">', '<')
	date := extr.get('class="profile-joindate"><span title="', '"')
	statuses := extr.get('class="profile-stat-num">', '<')
	friends := extr.get('class="profile-stat-num">', '<')
	followers := extr.get('class="profile-stat-num">', '<')
	favourites := extr.get('class="profile-stat-num">', '<')
	return dict({
		'id':               uid
		'profile_banner':   v(if banner != '' { x.root + banner } else { '' })
		'profile_image':    v(x.root + avatar)
		'nick':             v(nick)
		'name':             v(name)
		'description':      v(description)
		'date':             v(dt.parse(date, '%I:%M %p - %d %b %Y'))
		'statuses_count':   v(text.parse_int(statuses.replace(',', '')))
		'friends_count':    v(text.parse_int(friends.replace(',', '')))
		'followers_count':  v(text.parse_int(followers.replace(',', '')))
		'favourites_count': v(text.parse_int(favourites.replace(',', '')))
		'verified':         v(html.contains('title="Verified account"'))
	})
}

fn user_id_from_banner(banner string) Value {
	parts := if banner.contains('/enc/') {
		(util.b64decode(banner.all_after_last('/')) or { return v(0) }).split('/')
	} else {
		banner.split('%2F')
	}
	return v(parts[4] or { return v(0) })
}

// extract_quote separates a tweet from the one that it quotes.
fn extract_quote(tweet_html string) (string, string) {
	html, _, rest := text.partition(tweet_html, 'class="quote')
	if rest != '' {
		quote, _, tail := text.partition(rest, 'class="tweet-published')
		return html + tail, quote
	}
	return html, ''
}

fn (mut x Nitter) pagination(path string, emit Emit) ! {
	mut more := '' // only on the first page
	mut tries := 0
	retries := x.config('fallback-retries', v(2)).to_int()!.int() + 1
	quoted := x.config('quoted', v(false)).truthy()

	if x.user_id != '' {
		x.user = x.request_location('${x.root}/i/user/${x.user_id}', method: 'GET')!.all_after_last('/')
	}
	base_url := '${x.root}/${x.user}${path}'
	mut url := base_url

	for {
		tweets_html := x.request(url)!.text().split('<div class="timeline-item')

		if (more == '' && tweets_html.len == 1) || (more != '' && tweets_html.len <= 2
			&& tweets_html.last().contains('>No more items</h2>')) {
			tries++
			x.log.warning('Empty Tweet results (${tries}/${retries})')
			if tries >= retries {
				break
			}
			continue
		}

		if x.user_obj.is_none() {
			x.user_obj = x.user_from_html(tweets_html[0])!
		}

		for tweet_html in tweets_html[1..] {
			html, quote := extract_quote(tweet_html)
			tweet := x.tweet_from_html(html)
			if !tweet.at('date')!.truthy() {
				continue
			}
			emit(tweet)!
			if quoted && quote != '' {
				emit(x.tweet_from_quote(quote))!
			}
		}

		if tweets_html.len == 1 {
			return value.new_error('IndexError', 'list index out of range')
		}
		more = text.extr(tweets_html.last(), '<div class="show-more"><a href="?', '"')
		if more == '' {
			break
		}
		url = '${base_url}?${text.unescape(more)}'
		tries = 0
	}
}

// NitterTimeline is for the tweets, replies, media and search results of a user.
struct NitterTimeline {
	Nitter
	path string
}

fn (mut x NitterTimeline) items() ! {
	tweet_items(mut x)!
}

fn (mut x NitterTimeline) tweets(emit Emit) ! {
	x.pagination(x.path, emit)!
}

// NitterTweet is for a single tweet.
struct NitterTweet {
	Nitter
}

fn (mut x NitterTweet) items() ! {
	tweet_items(mut x)!
}

fn (mut x NitterTweet) tweets(emit Emit) ! {
	url := '${x.root}/i/status/${x.user}'
	page := x.request(url)!.text()
	html, quote := extract_quote(text.extr(page, 'class="main-tweet',
		'                </div>\n              </div></div></div>'))
	tweet := x.tweet_from_html(html)
	if quote != '' && x.config('quoted', v(false)).truthy() {
		quoted := x.tweet_from_quote(quote)
		quoted.set('user', tweet.at('user')!)
		emit(tweet)!
		emit(quoted)!
		return
	}
	emit(tweet)!
}

fn retry_on_404(args []Value) !Value {
	response := args[0] or { value.none_ }
	return v(response.get('status_code') == v(404))
}
