// Copyright 2024 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

module postprocessor

import gallery_dl.formatter
import gallery_dl.hooks
import gallery_dl.interrupt
import gallery_dl.path
import gallery_dl.util
import gallery_dl.value
import os

// RenamePP renames files.
@[heap]
struct RenamePP {
	Common
	skip bool
mut:
	// without a format string it is the usual name of the file
	old &formatter.Formatter = unsafe { nil }
	new &formatter.Formatter = unsafe { nil }
}

fn new_rename(mut job hooks.Job, options value.Value) !PostProcessor {
	mut p := &RenamePP{
		Common: new_common(job, 'rename')
		skip:   options.get_or('skip', true).truthy()
	}
	old := options.get('from')
	new := options.get('to')

	if old.truthy() {
		p.old = parse_format(old)!
		if new.truthy() {
			p.new = parse_format(new)!
		}
		job.register_hooks({
			'prepare': hooks.Callback(fn [p] (mut pathfmt path.PathFormat) ! {
				p.rename_from(pathfmt)!
			})
		}, options)!
	} else if new.truthy() {
		p.new = parse_format(new)!
		job.register_hooks({
			'skip':          hooks.Callback(fn [p] (mut pathfmt path.PathFormat) ! {
				p.rename_to_skip(mut pathfmt)!
			})
			'prepare-after': hooks.Callback(fn [p] (mut pathfmt path.PathFormat) ! {
				p.rename_to_pafter(mut pathfmt)!
			})
		}, options)!
	} else {
		return value.new_error('ValueError', "Option 'from' or 'to' is required")
	}
	return p
}

fn (p &RenamePP) rename_from(pathfmt &path.PathFormat) ! {
	name_old := name_of(p.old, pathfmt)!
	path_old := pathfmt.realdirectory + name_old

	if os.exists(path_old) {
		name_new := name_of(p.new, pathfmt)!
		path_new := pathfmt.realdirectory + name_new
		p.rename(path_old, name_old, path_new, name_new)!
	}
}

fn (p &RenamePP) rename_to_skip(mut pathfmt path.PathFormat) ! {
	name_old := name_of(p.old, pathfmt)!
	path_old := pathfmt.realdirectory + name_old

	if os.exists(path_old) {
		name_new := name_of(p.new, pathfmt)!
		pathfmt.filename = name_new
		pathfmt.path = pathfmt.directory + name_new
		path_new := pathfmt.realdirectory + name_new
		pathfmt.realpath = path_new
		p.rename(path_old, name_old, path_new, name_new)!
	}
}

fn (p &RenamePP) rename_to_pafter(mut pathfmt path.PathFormat) ! {
	name_new := name_of(p.new, pathfmt)!
	pathfmt.filename = name_new
	pathfmt.path = pathfmt.directory + name_new
	pathfmt.realpath = pathfmt.realdirectory + name_new
	pathfmt.kwdict.set('_file_recheck', true)
}

fn (p &RenamePP) rename(path_old string, name_old string, path_new string, name_new string) ! {
	if p.skip && os.exists(path_new) {
		p.log.warning("Not renaming '${name_old}' to '${name_new}' since another file with the same name exists")
		return
	}

	p.log.info("'${name_old}' -> '${name_new}'")
	interrupt.check()!
	util.replace(path_old, path_new)!
}

// name_of applies the metadata of a file to a format string, or to the one of the option 'filename'.
fn name_of(fmt &formatter.Formatter, pathfmt &path.PathFormat) !string {
	if isnil(fmt) {
		return pathfmt.build_filename(pathfmt.kwdict)!
	}
	return pathfmt.clean_filename(fmt.format_map(pathfmt.kwdict)!)!
}
