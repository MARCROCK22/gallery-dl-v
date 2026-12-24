// Copyright 2018-2022 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

module postprocessor

import gallery_dl.fs
import gallery_dl.hooks
import gallery_dl.interrupt
import gallery_dl.path
import gallery_dl.util
import gallery_dl.value
import gallery_dl.zipfile
import os

// ZipPP stores files in ZIP archives.
@[heap]
struct ZipPP {
	Common
	delete bool
	path   string
mut:
	files       value.Value
	filename    string
	compression int
	zfile       &zipfile.ZipFile = unsafe { nil }
}

const compression_algorithms = {
	'store': zipfile.zip_stored
	'zip':   zipfile.zip_deflated
	'bzip2': zipfile.zip_bzip2
	'lzma':  zipfile.zip_lzma
}

fn new_zip(mut job hooks.Job, options value.Value) !PostProcessor {
	directory := job.pathfmt.realdirectory
	mut p := &ZipPP{
		Common: new_common(job, 'zip')
		delete: !options.get('keep-files').truthy()
		path:   if directory == '' { '' } else { directory[..directory.len - 1] }
		files:  options.get('files')
	}
	ext := add_strings('.', options.get_or('extension', 'zip'))!
	algorithm := options.get_or('compression', 'store')
	p.compression = compression_algorithms[algorithm.str()] or {
		p.log.warning("unknown compression algorithm '${algorithm}'; falling back to 'store'")
		interrupt.check()!
		zipfile.zip_stored
	}
	p.filename = p.path + ext

	job.register_hooks({
		'file': if options.get('mode') == value.v('safe') {
			hooks.Callback(fn [mut p] (mut pathfmt path.PathFormat) ! {
				p.write_safe(mut pathfmt)!
			})
		} else {
			hooks.Callback(fn [mut p] (mut pathfmt path.PathFormat) ! {
				p.write_fast(mut pathfmt)!
			})
		}
	}, options)!
	job.hooks['finalize'] << fn [mut p] (mut _ path.PathFormat) ! {
		p.finalize()!
	}
	return p
}

fn (p &ZipPP) open() !&zipfile.ZipFile {
	return zipfile.open(p.filename, mode: 'a', compression: p.compression) or {
		if !util.is_file_not_found(err) {
			return err
		}
		fs.makedirs(util.dirname(p.path))!
		return zipfile.open(p.filename, mode: 'a', compression: p.compression)!
	}
}

fn (mut p ZipPP) write(mut pathfmt path.PathFormat, mut zfile zipfile.ZipFile) ! {
	if p.files.truthy() {
		p.write_extra(pathfmt, mut zfile, p.files)!
		p.files = value.none_
	}
	if pathfmt.filename !in zfile.name_to_info {
		zfile.write(pathfmt.temppath, pathfmt.filename)!
		pathfmt.delete = p.delete
	}
}

fn (mut p ZipPP) write_fast(mut pathfmt path.PathFormat) ! {
	if isnil(p.zfile) {
		p.zfile = p.open()!
	}
	p.write(mut pathfmt, mut p.zfile)!
}

fn (mut p ZipPP) write_safe(mut pathfmt path.PathFormat) ! {
	mut zfile := p.open()!
	p.write(mut pathfmt, mut zfile) or {
		zfile.close()!
		return err
	}
	zfile.close()!
}

fn (p &ZipPP) write_extra(pathfmt &path.PathFormat, mut zfile zipfile.ZipFile, files value.Value) ! {
	for file in files.iter()! {
		mut filename := expand_path(file)!
		if !os.is_abs_path(filename) {
			filename = util.join_path(pathfmt.realdirectory, filename)
		}
		zfile.write(filename, util.basename(filename)) or {
			if !is_os_error(err) {
				return err
			}
			p.log.warning('Unable to write ${filename} to ${zfile.filename}')
			interrupt.check()!
			p.log.debug('${err.msg()}: ${value.error_name(err)}')
			interrupt.check()!
			continue
		}
		if p.delete {
			util.remove_file(filename)
		}
	}
}

fn (mut p ZipPP) finalize() ! {
	if !isnil(p.zfile) {
		p.zfile.close()!
	}

	if p.delete {
		util.remove_directory(p.path)

		if !isnil(p.zfile) && p.zfile.name_to_info.len == 0 {
			// remove empty zip archive
			util.remove_file(p.zfile.filename)
		}
	}
}
