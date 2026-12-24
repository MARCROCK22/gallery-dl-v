// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

module postprocessor

import gallery_dl.dt
import gallery_dl.formatter
import gallery_dl.hooks
import gallery_dl.path
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, v }

// MtimePP uses metadata as file modification time.
@[heap]
struct MtimePP {
	Common
	directory bool // set the time of the directory instead of the file's
	key       string
	formatter &formatter.Formatter = unsafe { nil }
}

fn new_mtime(mut job hooks.Job, options value.Value) !PostProcessor {
	val := options.get('value')
	directory := options.get('target').or_(options.get('mode')).str() in ['dir', 'directory']
	p := &MtimePP{
		Common:    new_common(job, 'mtime')
		directory: directory
		key:       options.get_or('key', 'date').str()
		formatter: if val.truthy() {
			parse_format(val, default: value.none_, identity: true)!
		} else {
			unsafe { nil }
		}
	}
	register_events(mut job, options, if directory { 'post-after' } else { 'file' }, fn [p] (mut pathfmt path.PathFormat) ! {
		p.run(mut pathfmt)!
	})!
	return p
}

fn (p &MtimePP) get(kwdict Value) !Value {
	return if isnil(p.formatter) { kwdict.get(p.key) } else { p.formatter.format_map(kwdict)! }
}

fn (p &MtimePP) run(mut pathfmt path.PathFormat) ! {
	mut mtime := p.get(pathfmt.kwdict)!
	if mtime.truthy() {
		mtime = if mtime.is_datetime() {
			v(dt.to_ts(mtime.datetime()))
		} else {
			v(text.parse_int(mtime))
		}
	} else {
		mtime = value.none_
	}
	if !p.directory {
		pathfmt.kwdict.set('_mtime_meta', mtime)
	} else if mtime.truthy() {
		util.set_mtime(pathfmt.realdirectory, mtime)
	}
}
