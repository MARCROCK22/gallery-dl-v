// Copyright 2018-2024 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

module postprocessor

import gallery_dl.hooks
import gallery_dl.path
import gallery_dl.value { Value, dict, v }
import os

// ClassifyPP categorizes files by file extension.
@[heap]
struct ClassifyPP {
	Common
mut:
	mapping       map[string]string
	directory     string
	realdirectory string
}

const default_mapping = dict({
	'Pictures':  v(['jpg', 'jpeg', 'png', 'gif', 'bmp', 'svg', 'webp', 'avif', 'heic', 'heif',
		'ico', 'psd'])
	'Video':     v(['flv', 'ogv', 'avi', 'mp4', 'mpg', 'mpeg', '3gp', 'mkv', 'webm', 'vob', 'wmv',
		'm4v', 'mov'])
	'Music':     v(['mp3', 'aac', 'flac', 'ogg', 'wma', 'm4a', 'wav'])
	'Archives':  v(['zip', 'rar', '7z', 'tar', 'gz', 'bz2'])
	'Documents': v(['txt', 'pdf'])
})

fn new_classify(mut job hooks.Job, options value.Value) !PostProcessor {
	mut p := &ClassifyPP{
		Common: new_common(job, 'classify')
	}

	mapping := options.get_or('mapping', default_mapping)
	for directory, exts in items_of(mapping)! {
		for ext in exts.iter()! {
			p.mapping[ext.str()] = directory
		}
	}

	job.register_hooks({
		'post':    hooks.Callback(fn [mut p] (mut pathfmt path.PathFormat) ! {
			p.initialize(pathfmt)
		})
		'prepare': hooks.Callback(fn [mut p] (mut pathfmt path.PathFormat) ! {
			p.prepare(mut pathfmt)
		})
	}, options)!
	return p
}

fn (mut p ClassifyPP) initialize(pathfmt &path.PathFormat) {
	// store base directory paths
	p.directory = pathfmt.directory
	p.realdirectory = pathfmt.realdirectory
}

fn (p &ClassifyPP) prepare(mut pathfmt path.PathFormat) {
	// extend directory paths depending on file extension
	if directory := p.mapping[pathfmt.extension] {
		extra := directory + os.path_separator
		pathfmt.directory = p.directory + extra
		pathfmt.realdirectory = p.realdirectory + extra
	}
}
