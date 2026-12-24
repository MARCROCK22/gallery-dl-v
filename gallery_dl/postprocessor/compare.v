// Copyright 2020-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

module postprocessor

import gallery_dl.exception
import gallery_dl.hooks
import gallery_dl.output
import gallery_dl.path
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value
import os

enum Equal {
	delete
	abort
	terminate
	exit
}

// ComparePP compares versions of the same file and replaces/enumerates them on mismatch.
@[heap]
struct ComparePP {
	Common
	shallow bool
mut:
	equal_exc Equal
	equal_max i64
	equal_cnt i64
}

fn new_compare(mut job hooks.Job, options value.Value) !PostProcessor {
	mut p := &ComparePP{
		Common:  new_common(job, 'compare')
		shallow: options.get('shallow').truthy()
	}

	equal_ := options.get('equal')
	if equal_.truthy() {
		equal, _, emax := text.partition(equal_.as_str('partition')!, ':')
		p.equal_max = text.parse_int(emax)
		p.equal_exc = match equal {
			'abort' { .abort }
			'terminate' { .terminate }
			'exit' { .exit }
			else { .delete }
		}
	}

	callback := if options.get('action') == value.v('enumerate') {
		hooks.Callback(fn [mut p] (mut pathfmt path.PathFormat) ! {
			p.enumerate(mut pathfmt)!
		})
	} else {
		hooks.Callback(fn [mut p] (mut pathfmt path.PathFormat) ! {
			p.replace(mut pathfmt)!
		})
	}
	job.register_hooks({
		'file': callback
	}, options)!
	return p
}

fn (mut p ComparePP) replace(mut pathfmt path.PathFormat) ! {
	if p.compare(pathfmt.realpath, pathfmt.temppath) or { false } {
		p.equal(mut pathfmt)!
		return
	}
	p.equal_cnt = 0
}

fn (mut p ComparePP) enumerate(mut pathfmt path.PathFormat) ! {
	mut num := 1
	for {
		equal := p.compare(pathfmt.realpath, pathfmt.temppath) or { break }
		if equal {
			p.equal(mut pathfmt)!
			return
		}
		prefix := '${num}.'
		pathfmt.prefix = prefix
		pathfmt.kwdict.set('extension', prefix + pathfmt.extension)
		pathfmt.build_path()!
		num++
	}
	p.equal_cnt = 0
}

// compare only fails if one of the files cannot be read.
fn (p &ComparePP) compare(f1 string, f2 string) !bool {
	return compare_size(f1, f2)! && (p.shallow || compare_content(f1, f2)!)
}

fn compare_size(f1 string, f2 string) !bool {
	return os.stat(f1)!.size == os.stat(f2)!.size
}

fn compare_content(f1 string, f2 string) !bool {
	size := 16384
	mut fp1 := util.open_file(f1, 'rb')!
	defer {
		fp1.close()
	}
	mut fp2 := util.open_file(f2, 'rb')!
	defer {
		fp2.close()
	}
	mut buf1, mut buf2 := []u8{len: size}, []u8{len: size}
	for {
		n1 := read_full(mut fp1, mut buf1)!
		n2 := read_full(mut fp2, mut buf2)!
		if n1 != n2 || buf1[..n1] != buf2[..n2] {
			return false
		}
		if n1 == 0 {
			return true
		}
	}
	return false
}

// read_full reads until the buffer is full, or until the end of the file.
fn read_full(mut fp os.File, mut buf []u8) !int {
	mut n := 0
	for n < buf.len {
		got := fp.read(mut buf[n..]) or {
			if err is os.Eof {
				break
			}
			return err
		}
		if got <= 0 {
			break
		}
		n += got
	}
	return n
}

fn (mut p ComparePP) equal(mut pathfmt path.PathFormat) ! {
	if p.equal_exc != .delete {
		p.equal_cnt++
		if p.equal_cnt >= p.equal_max {
			util.remove_file(pathfmt.temppath)
			output.stderr_write('\n')!
			return match p.equal_exc {
				.abort { exception.stop() }
				.terminate { exception.terminate() }
				else { exception.exit(0) }
			}
		}
	}
	pathfmt.delete = true
}
