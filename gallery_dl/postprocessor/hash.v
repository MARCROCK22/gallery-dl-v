// Copyright 2024-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

module postprocessor

import gallery_dl.hooks
import gallery_dl.path
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, new_error, v }
import os

// HashPP computes file hash digests.
@[heap]
struct HashPP {
	Common
	chunk_size Value
	filename   bool
mut:
	hashes [][]Value // [key, name]
}

fn new_hash(mut job hooks.Job, options Value) !PostProcessor {
	mut p := &HashPP{
		Common:     new_common(job, 'hash')
		chunk_size: options.get_or('chunk-size', 32768)
		filename:   options.get('filename').truthy()
	}

	hashes := options.get('mode').or_(options.get('hashes'))
	if hashes.is_dict() {
		for key, name in hashes.items() {
			p.hashes << [v(key), name]
		}
	} else if hashes.is_str() && hashes.s != '' {
		for h in hashes.s.split(',') {
			name, sep, key := text.partition(h, ':')
			p.hashes << [v(if sep == '' { name } else { key }), v(name)]
		}
	} else if hashes.truthy() {
		for pair in hashes.iter()! {
			p.hashes << pair.iter()!
		}
	} else {
		p.hashes = [[v('md5'), v('md5')], [v('sha1'), v('sha1')]]
	}

	register_events(mut job, options, 'file', fn [p] (mut pathfmt path.PathFormat) ! {
		p.run(mut pathfmt)!
	})!
	return p
}

fn (p &HashPP) run(mut pathfmt path.PathFormat) ! {
	mut hashes := []&Hash{}
	for pair in p.hashes {
		if pair.len != 2 {
			return new_error('ValueError', if pair.len > 2 {
				'too many values to unpack (expected 2)'
			} else {
				'not enough values to unpack (expected 2, got ${pair.len})'
			})
		}
		name := pair[1]
		if !name.is_str() {
			return new_error('TypeError', 'name must be a string')
		}
		hashes << hashlib_new(name.s)!
	}

	mut fp := open_file_of(pathfmt)!
	p.update(mut fp, mut hashes) or {
		fp.close()
		return err
	}
	fp.close()

	for i, pair in p.hashes {
		pathfmt.kwdict.set_key(pair[0], v(hashes[i].digest()!.hex()))!
	}

	if p.filename {
		pathfmt.build_path()!
	}
}

fn (p &HashPP) update(mut fp os.File, mut hashes []&Hash) ! {
	if !p.chunk_size.is_int() && !p.chunk_size.is_none() && !p.chunk_size.is_bool() {
		return new_error('TypeError', "argument should be integer or None, not '${p.chunk_size.type_name()}'")
	}
	// the whole file at once makes no difference
	size := if p.chunk_size.is_none() || p.chunk_size.int() < 0 {
		32768
	} else {
		int(p.chunk_size.int())
	}
	if size == 0 {
		return
	}
	mut buf := []u8{len: size}
	for {
		n := read_full(mut fp, mut buf)!
		if n == 0 {
			break
		}
		for mut h in hashes {
			h.update(buf[..n])!
		}
	}
}

fn open_file_of(pathfmt &path.PathFormat) !os.File {
	return util.open_file(pathfmt.temppath, 'rb') or { util.open_file(pathfmt.realpath, 'rb')! }
}
