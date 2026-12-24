// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

module postprocessor

import gallery_dl.expr
import gallery_dl.fs
import gallery_dl.formatter
import gallery_dl.hooks
import gallery_dl.output
import gallery_dl.path
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, new_dict, new_error, v }
import os

enum Run {
	file
	stdout
	modify
	delete
}

enum Write {
	nothing
	tags
	custom
	json
}

// MetadataPP writes metadata to external files.
@[heap]
struct MetadataPP {
	Common
mut:
	run   Run
	write Write

	fields            Value // of mode 'delete'
	field_formatters  map[string]&formatter.Formatter // of mode 'modify'
	content_fmt       &formatter.Formatter = unsafe { nil }
	json_options      value.JsonOptions
	json_error        string
	basedirectory     bool   // use the one of the job
	base              string // the option 'base-directory'
	metadir           string
	directory_formats ?[]string
	filename_fmt      &formatter.Formatter = unsafe { nil }
	extension_fmt     &formatter.Formatter = unsafe { nil }
	extension         Value

	include   ?[]string
	exclude   []string
	private   bool
	empty     bool // write files without content
	mtime     bool
	omode     Value
	encoding  Value
	errors    Value
	newline   Value
	skip      bool
	meta_path Value
}

fn new_metadata(mut job hooks.Job, options Value) !PostProcessor {
	mut p := &MetadataPP{
		Common: new_common(job, 'metadata')
	}

	mode := options.get('mode')
	mut cfmt := options.get('content-format').or_(options.get('format'))
	mut omode := 'w'
	mut filename := value.none_
	mut ext := ?Value(none)

	match true {
		mode == v('tags') {
			p.write = .tags
			ext = v('txt')
		}
		mode == v('modify') {
			p.run = .modify
			for name, val in items_of(options.get('fields'))! {
				p.field_formatters[name] = parse_format(val, default: value.none_, identity: true)!
			}
			ext = value.none_
		}
		mode == v('delete') {
			p.run = .delete
			p.fields = options.get('fields')
			ext = value.none_
		}
		mode == v('custom') || (!mode.truthy() && cfmt.truthy()) {
			p.write = .custom
			if cfmt.is_list() {
				cfmt = v(join_lines(cfmt)! + '\n')
			}
			p.content_fmt = parse_format(cfmt)!
			ext = v('txt')
		}
		mode == v('print') {
			if cfmt.is_list() {
				cfmt = v(join_lines(cfmt)! + '\n')
			}
			p.write = .custom
			p.content_fmt = formatter.parse(print_format(cfmt)!)!
			filename = v('-')
		}
		mode == v('jsonl') {
			p.write = .json
			p.make_encoder(options, value.none_)!
			omode = 'a'
			filename = v('data.jsonl')
		}
		else {
			p.write = .json
			p.make_encoder(options, v(4))!
			ext = v('json')
		}
	}

	base_directory := options.get('base-directory')
	if base_directory.is_bool() && base_directory.truthy() {
		p.basedirectory = true
	} else if base_directory.truthy() {
		sep := os.path_separator
		mut base := expand_path(base_directory)!
		if util.windows {
			base = base.replace('/', sep)
		}
		if base == '' {
			return new_error('IndexError', 'string index out of range')
		}
		if !base.ends_with(sep) {
			base += sep
		}
		p.base = base
	}

	directory := options.get('directory')
	if directory.is_list() {
		mut formats := []string{}
		for dirfmt in directory.arr() {
			parse_format(dirfmt)!
			formats << dirfmt.s
		}
		p.directory_formats = formats
	} else if directory.truthy() {
		sep := if util.windows { '\\/' } else { '/' }
		p.metadir = expand_path(directory)!.trim_right(sep) + os.path_separator
	}

	filename = options.get_or('filename', filename)
	extfmt := options.get('extension-format')
	if filename.truthy() {
		if filename == v('-') {
			p.run = .stdout
		} else {
			p.filename_fmt = parse_format(filename)!
		}
	} else if extfmt.truthy() {
		p.extension_fmt = parse_format(extfmt)!
	} else {
		default := ext or {
			return new_error('UnboundLocalError', "local variable 'ext' referenced before assignment")
		}
		p.extension = options.get_or('extension', default)
	}

	register_events(mut job, options, 'file', fn [mut p] (mut pathfmt path.PathFormat) ! {
		match p.run {
			.file { p.run_file(mut pathfmt)! }
			.stdout { p.run_stdout(pathfmt)! }
			.modify { p.run_modify(pathfmt)! }
			.delete { p.run_delete(pathfmt)! }
		}
	})!

	if p.archive_init(job, options, '_MD_')! {
		p.archive_register(mut job)!
	}

	p.make_filter(options)!
	p.empty = options.get('empty').truthy()
	p.mtime = options.get('mtime').truthy()
	p.omode = options.get_or('open', omode)
	p.encoding = options.get_or('encoding', 'utf-8')
	p.errors = options.get_or('errors', 'ignore')
	p.newline = options.get('newline')
	p.skip = options.get('skip').truthy()
	p.meta_path = options.get('metadata-path')
	return p
}

fn join_lines(lines Value) !string {
	for i, line in lines.arr() {
		if !line.is_str() {
			return new_error('TypeError', 'sequence item ${i}: expected str instance, ${line.type_name()} found')
		}
	}
	return lines.join('\n')
}

// print_format adds a newline to a format string that has none at its end.
fn print_format(cfmt Value) !string {
	if !cfmt.is_str() {
		return new_error('TypeError', "'${cfmt.type_name()}' object is not subscriptable")
	}
	s := cfmt.s
	if s == '' || s == '\f' {
		return new_error('IndexError', 'string index out of range')
	}
	if !s.ends_with('\n') && (s[0] != `\f` || s[1] == `F`) {
		return s + '\n'
	}
	return s
}

fn (mut p MetadataPP) run_file(mut pathfmt path.PathFormat) ! {
	mut archive := p.archive
	if !isnil(archive) && archive.check(pathfmt.kwdict)! {
		return
	}

	mut directory := p.directory(pathfmt)!
	if util.windows && pathfmt.extended {
		directory = path.extended_path(directory)
	}
	filename := directory + p.filename(mut pathfmt)!

	if !p.meta_path.is_none() {
		pathfmt.kwdict.set_key(p.meta_path, v(filename))!
	}

	if p.skip && os.exists(filename) {
		return
	}

	content := p.content(pathfmt.kwdict)!
	if content.truthy() || p.empty {
		p.write_file(filename, content) or {
			if !util.is_file_not_found(err) {
				return err
			}
			fs.makedirs_exist_ok(directory)!
			p.write_file(filename, content)!
		}
		if p.mtime {
			pathfmt.set_mtime(filename)
		}
	}

	if !isnil(archive) {
		archive.add(pathfmt.kwdict)!
	}
}

fn (p &MetadataPP) run_stdout(pathfmt &path.PathFormat) ! {
	content := p.content(pathfmt.kwdict)!
	if !content.is_str() {
		return new_error('TypeError', 'write() argument must be str, not ${content.type_name()}')
	}
	output.stdout_write(content.s)!
}

fn (p &MetadataPP) run_modify(pathfmt &path.PathFormat) ! {
	kwdict := pathfmt.kwdict
	for name, func in p.field_formatters {
		modify(kwdict, name, func) or {
			if !is_exception(err) {
				return err
			}
		}
	}
}

fn modify(kwdict Value, name string, func &formatter.Formatter) ! {
	obj, key := traverse(kwdict, name)!
	val := func.format_map(kwdict)!
	if obj.is_dict() {
		obj.set(key, val)
	}
}

fn (p &MetadataPP) run_delete(pathfmt &path.PathFormat) ! {
	kwdict := pathfmt.kwdict
	for name in p.fields.iter()! {
		if !name.is_str() {
			continue
		}
		// no errors for deleted/undefined fields
		obj, key := traverse(kwdict, name.s) or { continue }
		if obj.is_dict() {
			obj.delete(key)
		}
	}
}

fn traverse(kwdict Value, path_ string) !(Value, string) {
	if !path_.contains('[') {
		return kwdict, path_
	}
	mut name, _, mut key := text.partition(path_, '[')
	mut obj := kwdict.at(name)!

	for key.contains('[') {
		name, _, key = text.partition(key, '[')
		obj = obj.at(name.trim('"\']'))!
	}

	return obj, key.trim('"\']')
}

// --------------------------------------------------------------------
// paths

fn (p &MetadataPP) base_of(pathfmt &path.PathFormat) string {
	return if p.basedirectory {
		pathfmt.basedirectory
	} else if p.base != '' {
		p.base
	} else {
		pathfmt.realdirectory
	}
}

fn (p &MetadataPP) directory(pathfmt &path.PathFormat) !string {
	base := p.base_of(pathfmt)
	if formats := p.directory_formats {
		sep := os.path_separator
		segments := if formats.len == 0 {
			[]string{}
		} else {
			pathfmt.build_directory(pathfmt.kwdict, ...formats)!
		}
		directory := if segments.len > 0 {
			pathfmt.clean(v(segments.join(sep) + sep))!
		} else {
			'.' + sep
		}
		return util.join_path(base, directory)
	}
	return if p.metadir == '' { base } else { util.join_path(base, p.metadir) }
}

fn (p &MetadataPP) filename(mut pathfmt path.PathFormat) !string {
	if !isnil(p.filename_fmt) {
		return pathfmt.clean_filename(p.filename_fmt.format_map(pathfmt.kwdict)!)!
	}
	if !isnil(p.extension_fmt) {
		kwdict := pathfmt.kwdict
		ext := kwdict.get('extension')
		kwdict.set('extension', pathfmt.extension)
		kwdict.set('extension', add_strings(pathfmt.prefix, p.extension_fmt.format_map(kwdict)!)!)
		filename := pathfmt.build_filename(kwdict)!
		kwdict.set('extension', ext)
		return filename
	}
	name := if pathfmt.filename == '' { 'metadata' } else { pathfmt.filename }
	return add_strings(name + '.', p.extension)!
}

// --------------------------------------------------------------------
// contents

// content is what gets written: a text, unless a format string gives something else.
fn (p &MetadataPP) content(kwdict Value) !Value {
	match p.write {
		.nothing {
			return new_error('AttributeError', "'MetadataPP' object has no attribute 'write'")
		}
		.tags {
			return tags_of(kwdict)!
		}
		.custom {
			return p.content_fmt.format_map(kwdict)!
		}
		.json {
			data := p.filter(kwdict)!
			if !data.truthy() {
				return v('')
			}
			if p.json_error != '' {
				return new_error('TypeError', p.json_error)
			}
			return v(value.json_dumps(data, p.json_options) + '\n')
		}
	}
}

fn tags_of(kwdict Value) !Value {
	mut tags := kwdict.get('tags').or_(kwdict.get('tag_string'))
	if !tags.truthy() {
		return v('')
	}

	if tags.is_str() {
		mut taglist := tags.s.split(', ')
		if f64(taglist.len) < f64(tags.s.runes().len) / 16 {
			taglist = tags.s.split(' ')
		}
		tags = v(taglist)
	} else if tags.idx(0)!.is_dict() {
		// pixiv "tags": "original"
		mut names := []string{}
		for tagdict in tags.iter()! {
			for tag in tagdict.values() {
				if tag.is_str() {
					names << tag.s
				}
			}
		}
		names.sort()
		tags = v(names)
	}

	return v(if tags.truthy() { join_lines(v(tags.iter()!))! + '\n' } else { '' })
}

fn (mut p MetadataPP) make_filter(options Value) ! {
	include := options.get('include')
	if include.truthy() {
		p.include = names_of(include)!
		return
	}
	p.private = options.get('private').truthy()
	exclude := options.get('exclude')
	if exclude.truthy() {
		p.exclude = names_of(exclude)!
	}
}

fn names_of(x Value) ![]string {
	return if x.is_str() { x.s.split(',') } else { x.iter()!.map(it.str()) }
}

fn (p &MetadataPP) filter(kwdict Value) !Value {
	if include := p.include {
		res := new_dict()
		for name in include {
			if kwdict.has(name) {
				res.set(name, kwdict.get(name))
			}
		}
		return res
	}
	if !p.private && kwdict.has('') {
		return new_error('IndexError', 'string index out of range')
	}
	res := if p.private { kwdict.copy() } else { util.filter_dict(kwdict) }
	util.delete_items(res, p.exclude)
	return res
}

// make_encoder is json.JSONEncoder().
fn (mut p MetadataPP) make_encoder(options Value, default_indent Value) ! {
	indent := options.get_or('indent', default_indent)
	mut item_sep, mut key_sep := if indent.is_none() { ', ' } else { ',' }, ': '

	separators := options.get('separators')
	if !separators.is_none() {
		pair := separators.iter()!
		if pair.len != 2 {
			return new_error('ValueError', if pair.len > 2 {
				'too many values to unpack (expected 2)'
			} else {
				'not enough values to unpack (expected 2, got ${pair.len})'
			})
		}
		item_sep, key_sep = pair[0].str(), pair[1].str()
	}

	mut width, mut indent_with := -1, ' '
	if indent.is_str() {
		width, indent_with = 1, indent.s
	} else if indent.is_int() || indent.is_bool() {
		width = if indent.int() < 0 { 0 } else { int(indent.int()) }
	} else if !indent.is_none() {
		p.json_error = "can't multiply sequence by non-int of type '${indent.type_name()}'"
	}

	p.json_options = value.JsonOptions{
		indent:       width
		indent_with:  indent_with
		ensure_ascii: options.get('ascii').truthy()
		sort_keys:    options.get('sort').truthy()
		item_sep:     item_sep
		key_sep:      key_sep
		exact:        true
	}
}

// --------------------------------------------------------------------
// files

fn (p &MetadataPP) write_file(filename string, content Value) ! {
	mut fp := open_text(filename, p.omode, p.encoding, p.errors, p.newline)!
	defer {
		fp.close()
	}
	if !content.is_str() {
		return new_error('TypeError', 'write() argument must be str, not ${content.type_name()}')
	}
	fp.write(content.s)!
}

// TextFile is Python's io.TextIOWrapper, for writing.
struct TextFile {
	path     string
	readonly bool
	encoding string
	errors   string // what to do about characters that the encoding does not have
	newline  string
	bom      []u8 // what an encoding only has at the beginning of a file
mut:
	fp os.File
}

// open_text is Python's open(path, mode, encoding=encoding, errors=errors, newline=newline).
fn open_text(filename string, mode_ Value, encoding_ Value, errors_ Value, newline_ Value) !TextFile {
	for i, x in [mode_, encoding_, errors_, newline_] {
		if !x.is_str() && (i == 0 || !x.is_none()) {
			name := ['mode', 'encoding', 'errors', 'newline'][i]
			return new_error('TypeError', "open() argument '${name}' must be str${if i == 0 {
				''
			} else {
				' or None'
			}}, not ${if x.is_none() { 'None' } else { x.type_name() }}")
		}
	}

	mode := mode_.s
	mut kinds := 0
	for i, c in mode {
		if c !in [`a`, `x`, `r`, `b`, `w`, `+`, `t`, `U`] || mode[i + 1..].contains_u8(c) {
			return new_error('ValueError', "invalid mode: '${mode}'")
		}
		if c in [`a`, `x`, `r`, `w`] {
			kinds++
		}
	}
	if mode.contains('b') && mode.contains('t') {
		return new_error('ValueError', "can't have text and binary mode at once")
	}
	if kinds > 1 {
		return new_error('ValueError', 'must have exactly one of create/read/write/append mode')
	}
	if mode.contains('b') {
		return new_error('ValueError', if !encoding_.is_none() {
			"binary mode doesn't take an encoding argument"
		} else if !errors_.is_none() {
			"binary mode doesn't take an errors argument"
		} else {
			"binary mode doesn't take a newline argument"
		})
	}

	if kinds == 0 {
		return new_error('ValueError', 'Must have exactly one of create/read/write/append mode and at most one plus')
	}

	mut fp := util.open_file(filename, mode.replace('t', '').replace('U', '') + 'b')!
	newline := newline_.or_none(v(if util.windows { '\r\n' } else { '\n' })).s
	if newline !in ['', '\n', '\r', '\r\n'] {
		fp.close()
		return new_error('ValueError', 'illegal newline value: ${newline_}')
	}
	encoding := encoding_.or_none(v('utf-8')).s
	bom := expr.encode('', encoding, 'strict') or {
		fp.close()
		return err
	}
	return TextFile{
		path:     filename
		readonly: mode.contains('r') && !mode.contains('+')
		encoding: encoding
		errors:   errors_.or_none(v('strict')).s
		newline:  newline
		bom:      if mode.contains('a') && os.file_size(filename) > 0 { bom } else { []u8{} }
		fp:       fp
	}
}

fn (mut f TextFile) write(s string) ! {
	if f.readonly {
		return new_error('UnsupportedOperation', 'not writable')
	}
	text_ := if f.newline in ['', '\n'] { s } else { s.replace('\n', f.newline) }
	data := expr.encode(text_, f.encoding, f.errors)!
	f.fp.write(data[f.bom.len..]) or { return value.os_error(err.code(), f.path) }
}

fn (mut f TextFile) close() {
	f.fp.close()
}
