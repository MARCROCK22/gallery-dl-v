// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.postype.com/
module postype

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?postype\.com(?:/[a-z]{2})?'

// site is what the classes have in common.
const site = Class{
	category:         'postype'
	directory_fmt:    ['{category}', '{channel[name]}']
	filename_fmt:     '{post_id}_{num:>03}.{extension}'
	archive_fmt:      '{post_id}_{num}'
	root:             'https://www.postype.com'
	request_interval: '1.0-2.0'
}

pub const classes = [
	Class{
		...site
		name:        'PostypePostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/@[^/?#]+/post/(\d+)'
		example:     'https://www.postype.com/@USER/post/12345'
		new:         fn () Site {
			return &PostypePost{}
		}
	},
	Class{
		...site
		name:        'PostypeChannelExtractor'
		subcategory: 'channel'
		pattern:     base_pattern + '/@([^/?#]+)/?\$'
		example:     'https://www.postype.com/@USER'
		new:         fn () Site {
			return &PostypeChannel{}
		}
	},
]

const root_api = 'https://api.postype.com/api'

fn request_api(mut x extractor.Extractor, endpoint string, params Value) !Value {
	return x.request_json(root_api + endpoint, params: params)!
}

// yield_post yields the files of a post.
fn yield_post(mut x extractor.Extractor, data Value) ! {
	post := prepare(data)!
	files := extract_files(mut x, post)!
	post.set('count', files.len)

	x.yield_directory(post)!
	for num, file in files {
		post.set('num', num + 1)
		post.update(file)
		url := file.at('url')!.str()
		x.yield_url(url, text.nameext_from_url(url, post))!
	}
}

fn prepare(post Value) !Value {
	post.set('date', dt.parse_ts(post.at('publishedAt')!))
	// upstream takes this one twice, and gets None
	post.pop('viewCount')
	post.set('views', value.none_)
	post.set('likes', post.pop('likeCount'))
	post.set('post_id', if post.has('postId') { post.pop('postId') } else { v(0) })
	post.set('comments', post.pop('commentCount'))
	post.pop('likeProfileAvatars')
	post.pop('prevPost')
	post.pop('nextPost')

	channel := post.at('channel')!
	if channel.has('channelName') {
		channel.set('name', channel.pop('channelName'))
	}

	return post
}

// extract_files collects the URLs of the files in the HTML of a post.
fn extract_files(mut x extractor.Extractor, post Value) ![]Value {
	data := request_api(mut x, '/v1/post/content/' + post.at('post_id')!.str(), value.none_)!
	html := data.at('data', 'html')!.str()

	mut files := []Value{}
	mut seen := map[string]bool{}

	for m in re.re(r'<([^>]+(?:data-full-path=|class="inner file-downloa(d))[^>]+)>').finditer(html) {
		ele := m.group(1)
		if m.group(2) != '' {
			url := text.unescape(text.extr(ele, 'href="', '"'))
			base, _, query := text.partition(url, '?')
			if base in seen {
				continue
			}
			seen[base] = true

			file := value.dict({
				'url': v(url)
			})
			name := text.parse_query(query).get('filename')
			files << if name.truthy() {
				text.nameext_from_name(name.str(), file)
			} else {
				text.nameext_from_url(url, file)
			}
		} else {
			path, _, _ := text.partition(text.extr(ele, 'data-full-path="', '"'), '?')
			url := text.unescape(path)
			if url in seen {
				continue
			}
			seen[url] = true

			files << text.nameext_from_url(url, value.dict({
				'url':    v(url)
				'width':  v(text.parse_int(text.extr(ele, 'data-width="', '"')))
				'height': v(text.parse_int(text.extr(ele, 'data-height="', '"')))
			}))
		}
	}

	return files
}

struct PostypePost {
	extractor.Extractor
}

fn (mut x PostypePost) items() ! {
	mut base := x.base()
	yield_post(mut base, request_api(mut base, '/v1/posts/' + x.group(0), value.none_)!)!
}

struct PostypeChannel {
	extractor.Extractor
}

fn (mut x PostypeChannel) items() ! {
	mut base := x.base()
	channel := request_api(mut base, '/v1/channels/by/channel-name/' + x.group(0), value.none_)!

	endpoint := '/v2/channel/${channel.at('channelId')!}/activity/all'
	params := value.dict({
		'page': v(0)
	})

	for {
		data := request_api(mut base, endpoint, params)!

		for item in data.at('content')!.iter()! {
			if item.at('type')!.s == 'POST' {
				yield_post(mut base, item.at('feedItem')!)!
			}
		}

		if data.get_or('last', true).truthy() {
			break
		}
		params.set('page', params.at('page')!.int() + 1)
	}
}
