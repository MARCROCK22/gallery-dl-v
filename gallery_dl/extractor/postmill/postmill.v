// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Postmill instances
module postmill

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { new_dict, v }

const family = extractor.new_family('postmill', [
	Instance{
		category: 'raddle'
		pattern:  r'(?:raddle\.me|c32zjeghcp5tj3kb72pltz56piei66drc63vkhn5yixiyk4cmerrjtid\.onion)'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory:  'postmill'
	directory_fmt: ['{category}', '{instance}', '{forum}']
	filename_fmt:  '{id}_{title[:220]}.{extension}'
	archive_fmt:   '{filename}'
	family:        family
}

pub const classes = [
	Class{
		...site
		name:        'PostmillPostExtractor'
		subcategory: 'post'
		pattern:     r'/f/(\w+)/(\d+)'
		example:     'https://raddle.me/f/FORUM/123/TITLE'
		new:         fn () Site {
			return &PostmillPost{}
		}
	},
	Class{
		...site
		name:        'PostmillShortURLExtractor'
		subcategory: 'shorturl'
		pattern:     r'(/\d+)$'
		example:     'https://raddle.me/123'
		new:         fn () Site {
			return &PostmillShortURL{}
		}
	},
	Class{
		...site
		name:        'PostmillHomeExtractor'
		subcategory: 'home'
		pattern:     r'(/(?:featured|subscribed|all)?)(/(?:hot|new|active|top|controversial|most_commented))?(?:\?([^#]+))?$'
		example:     'https://raddle.me/'
		new:         fn () Site {
			return &PostmillSubmissions{}
		}
	},
	Class{
		...site
		name:        'PostmillForumExtractor'
		subcategory: 'forum'
		pattern:     r'(/f/\w+)(/(?:hot|new|active|top|controversial|most_commented))?(?:\?([^#]+))?$'
		example:     'https://raddle.me/f/FORUM'
		new:         fn () Site {
			return &PostmillSubmissions{}
		}
	},
	Class{
		...site
		name:        'PostmillUserSubmissionsExtractor'
		subcategory: 'usersubmissions'
		pattern:     r'(/user/\w+/submissions)()(?:\?([^#]+))?$'
		example:     'https://raddle.me/user/USER/submissions'
		new:         fn () Site {
			return &PostmillSubmissions{}
		}
	},
	Class{
		...site
		name:        'PostmillTagExtractor'
		subcategory: 'tag'
		pattern:     r'(/tag/\w+)(/(?:hot|new|active|top|controversial|most_commented))?(?:\?([^#]+))?$'
		example:     'https://raddle.me/tag/TAG'
		new:         fn () Site {
			return &PostmillSubmissions{}
		}
	},
	Class{
		...site
		name:        'PostmillSearchExtractor'
		subcategory: 'search'
		pattern:     r'(/search)()\?(q=[^#]+)$'
		example:     'https://raddle.me/search?q=QUERY'
		new:         fn () Site {
			return &PostmillSubmissions{ whitelisted_parameters: ['q'] }
		}
	},
]

const canonical_url = re.re(r'/f/([\w\d_]+)/(\d+)/')
const image_tag = re.re(r'<a href="[^"]+"\n +class="submission__image-link"')

struct Postmill {
	extractor.Extractor
mut:
	instance            string
	save_link_post_body bool
}

fn (mut x Postmill) init() ! {
	x.instance = x.root.all_after('://')
	x.save_link_post_body = x.config('save-link-post-body', v(false)).truthy()
}

struct PostmillPost {
	Postmill
mut:
	forum   string
	post_id string
}

fn (mut x PostmillPost) setup() ! {
	x.forum, x.post_id = x.group(2), x.group(3)
}

fn (x &PostmillPost) post_urls() []string {
	return ['${x.root}/f/${x.forum}/${x.post_id}']
}

// File is a file of a post, or a link to something else.
struct File {
	url   string
	queue bool
}

fn (mut x PostmillPost) items() ! {
	for post_url in x.post_urls() {
		page := x.request(post_url)!.text()
		mut extr := text.extract_from(page)

		title := text.unescape(extr.get('<meta property="og:title" content="', '">'))
		date := dt.parse_iso(extr.get('<meta property="og:article:published_time" content="', '">'))
		username := extr.get('<meta property="og:article:author" content="', '">')
		post_canonical_url := text.unescape(extr.get('<link rel="canonical" href="', '">'))

		url := text.unescape(extr.get('<h1 class="submission__title unheaderize inline"><a href="',
			'"'))
		body := extr.get('<div class="submission__body break-text text-flow">', '</div>')

		match_ := canonical_url.search(post_canonical_url) or {
			return value.new_error('TypeError', "'NoneType' object is not subscriptable")
		}
		forum := match_.group(1)
		id := v(match_.group(2)).to_int()!

		if url == '' {
			return value.new_error('IndexError', 'string index out of range')
		}
		is_text_post := url[0] == `/`
		is_image_post := image_tag.search(page) != none
		data := value.dict({
			'title':    v(title)
			'date':     v(date)
			'username': v(username)
			'forum':    v(forum)
			'id':       id
			'flair':    v(text.extract_iter(page, '<span class="flair__label">', '</span>').map(text.unescape(it)))
			'instance': v(x.instance)
		})

		mut files := []File{}
		if is_text_post || x.save_link_post_body {
			files << File{
				url: 'text:' + body
			}
		}

		if is_image_post {
			files << File{
				url: url
			}
		} else if !is_text_post {
			files << File{
				url:   url
				queue: true
			}
		}

		data.set('count', files.len)
		x.yield_directory(data)!
		for i, file in files {
			data.set('num', i + 1)
			if file.url.starts_with('text:') {
				data.set('filename', '')
				data.set('extension', 'htm')
			} else {
				text.nameext_from_url(file.url, data)
			}

			if file.queue {
				x.yield_queue(file.url, data)!
			} else {
				x.yield_url(file.url, data)!
			}
		}
	}
}

struct PostmillShortURL {
	Postmill
}

fn (mut x PostmillShortURL) items() ! {
	url := x.root + x.group(2)
	location := x.request_location(url)!
	full_url := text.urljoin(url, location)
	x.yield_queue(full_url, value.dict({
		'_extractor': v('PostmillPostExtractor')
	}))!
}

// PostmillSubmissions has the submissions of the home page, a forum, a user, a tag, or a search.
struct PostmillSubmissions {
	Postmill
	whitelisted_parameters []string
mut:
	base_path    string
	sorting_path string
	query        value.Value
}

fn (mut x PostmillSubmissions) setup() ! {
	x.base_path = x.group(-3)
	x.sorting_path = x.group(-2)
	x.query = new_dict()
	for key, val in text.parse_query(x.group(-1)).items() {
		if x.acceptable_query(key) {
			x.query.set(key, val)
		}
	}
}

fn (mut x PostmillSubmissions) items() ! {
	mut url := x.root + x.base_path + x.sorting_path

	for url != '' {
		response := x.request(url, params: x.query)!
		if response.history.len > 0 {
			redirect_url := response.url
			if redirect_url == x.root + '/login' {
				return exception.abort('HTTP redirect to login page (${redirect_url})')
			}
		}
		page := response.text()

		for nav in text.extract_iter(page, '<nav class="submission__nav">', '</nav>') {
			post_url := text.unescape(text.extr(nav, '<a href="', '"'))
			x.yield_queue(text.urljoin(url, post_url), value.dict({
				'_extractor': v('PostmillPostExtractor')
			}))!
		}

		url = text.unescape(text.extr(page, '<link rel="next" href="', '">'))
	}
}

fn (x &PostmillSubmissions) acceptable_query(key string) bool {
	return key in x.whitelisted_parameters || key == 't'
		|| (key.starts_with('next[') && key.ends_with(']'))
}
