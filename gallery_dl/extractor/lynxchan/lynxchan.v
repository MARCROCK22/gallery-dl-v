// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for LynxChan Imageboards
module lynxchan

import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.text
import gallery_dl.value { Value, v }

const family = extractor.new_family('lynxchan', [
	Instance{
		category: 'bbw-chan'
		root:     'https://bbw-chan.link'
		pattern:  r'bbw-chan\.(?:link|nl)'
	},
	Instance{
		category: 'kohlchan'
		root:     'https://kohlchan.net'
		pattern:  r'kohlchan\.net'
	},
	Instance{
		category: 'endchan'
		pattern:  r'endchan\.(?:org|net|gg)'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'lynxchan'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'LynxchanThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{boardUri}', '{threadId} {subject|message[:50]}']
		filename_fmt:  '{postId}{num:?-//} {filename}.{extension}'
		archive_fmt:   '{boardUri}_{postId}_{num}'
		pattern:       r'/([^/?#]+)/res/(\d+)'
		example:       'https://endchan.org/a/res/12345.html'
		new:           fn () Site {
			return &LynxchanThread{}
		}
	},
	Class{
		...site
		name:        'LynxchanBoardExtractor'
		subcategory: 'board'
		pattern:     r'/([^/?#]+)(?:/index|/catalog|/\d+|/?$)'
		example:     'https://endchan.org/a/'
		new:         fn () Site {
			return &LynxchanBoard{}
		}
	},
]

struct LynxchanThread {
	extractor.Extractor
}

fn (mut x LynxchanThread) items() ! {
	thread_ := x.request_json('${x.root}/${x.group(-2)}/res/${x.group(-1)}.json')!
	thread_.set('postId', thread_.at('threadId')!)
	posts := if thread_.has('posts') { thread_.pop('posts') } else { value.new_list() }

	x.yield_directory(thread_)!
	x.files(thread_, thread_)!
	for post in posts.iter()! {
		x.files(thread_, post)!
	}
}

// files sends the files of a post.
fn (mut x LynxchanThread) files(thread_ Value, post Value) ! {
	files := post.pop('files')
	if !files.truthy() {
		return
	}
	thread_.update(post)
	for num, file in files.iter()! {
		file.update(thread_)
		file.set('num', num)
		url := x.root + file.at('path')!.to_str()!
		text.nameext_from_url(file.at('originalName')!.or_(v('')).str(), file)
		x.yield_url(url, file)!
	}
}

struct LynxchanBoard {
	extractor.Extractor
}

fn (mut x LynxchanBoard) items() ! {
	board := x.group(-1)
	for thread_ in x.request_json('${x.root}/${board}/catalog.json')!.iter()! {
		url := '${x.root}/${board}/res/${thread_.at('threadId')!}.html'
		thread_.set('_extractor', 'LynxchanThreadExtractor')
		x.yield_queue(url, thread_)!
	}
}
