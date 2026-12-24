// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for jschan Imageboards
module jschan

import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.text
import gallery_dl.value { Value, v }

const family = extractor.new_family('jschan', [
	Instance{
		category: '94chan'
		root:     'https://94chan.org'
		pattern:  r'94chan\.org'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'jschan'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'JschanThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board}', '{threadId} {subject|nomarkup[:50]}']
		filename_fmt:  '{postId}{num:?-//} {filename}.{extension}'
		archive_fmt:   '{board}_{postId}_{num}'
		pattern:       r'/([^/?#]+)/thread/(\d+)\.html'
		example:       'https://94chan.org/a/thread/12345.html'
		new:           fn () Site {
			return &JschanThread{}
		}
	},
	Class{
		...site
		name:        'JschanBoardExtractor'
		subcategory: 'board'
		pattern:     r'/([^/?#]+)(?:/index\.html|/catalog\.html|/\d+\.html|/?$)'
		example:     'https://94chan.org/a/'
		new:         fn () Site {
			return &JschanBoard{}
		}
	},
]

struct JschanThread {
	extractor.Extractor
}

fn (mut x JschanThread) items() ! {
	thread_ := x.request_json('${x.root}/${x.group(-2)}/thread/${x.group(-1)}.json')!
	thread_.set('threadId', thread_.at('postId')!)
	posts := if thread_.has('replies') { thread_.pop('replies') } else { value.new_list() }

	x.yield_directory(thread_)!
	x.files(thread_, thread_)!
	for post in posts.iter()! {
		x.files(thread_, post)!
	}
}

// files sends the files of a post.
fn (mut x JschanThread) files(thread_ Value, post Value) ! {
	files := post.pop('files')
	if !files.truthy() {
		return
	}
	thread_.update(post)
	thread_.set('count', files.len())
	for num, file in files.iter()! {
		url := '${x.root}/file/${file.at('filename')!}'
		file.update(thread_)
		file.set('num', num)
		file.set('siteFilename', file.at('filename')!)
		text.nameext_from_url(file.at('originalFilename')!.or_(v('')).str(), file)
		x.yield_url(url, file)!
	}
}

struct JschanBoard {
	extractor.Extractor
}

fn (mut x JschanBoard) items() ! {
	board := x.group(-1)
	for thread_ in x.request_json('${x.root}/${board}/catalog.json')!.iter()! {
		url := '${x.root}/${board}/thread/${thread_.at('postId')!}.html'
		thread_.set('_extractor', 'JschanThreadExtractor')
		x.yield_queue(url, thread_)!
	}
}
