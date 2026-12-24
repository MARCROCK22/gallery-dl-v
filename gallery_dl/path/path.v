// Copyright 2021-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Filesystem path handling
module path

import os
import gallery_dl.exception
import gallery_dl.extractor
import gallery_dl.fs
import gallery_dl.formatter
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, new_dict, v }

pub const extension_map = {
	'jpeg': 'jpg'
	'jpe':  'jpg'
	'jfif': 'jpg'
	'jif':  'jpg'
	'jfi':  'jpg'
	'html': 'htm'
}

const restrict_windows = '\\\\|/<>:"?*'

const restrict_windows_plus = {
	'\\': '⧹'
	'|':  '｜'
	'/':  '⧸'
	'<':  '＜'
	'>':  '＞'
	':':  '：'
	'"':  '＂'
	'?':  '？'
	'*':  '＊'
}

// System is what the paths depend on. The tests of Windows' paths change it.
@[heap]
struct System {
mut:
	windows     bool                    = util.windows
	sep         string                  = os.path_separator
	altsep      string                  = if util.windows { '/' } else { '' }
	expand_user fn (path string) string = util.expand_user
}

const system = &System{}

fn mutable() &System {
	return unsafe { system }
}

// FilenameCondition is a format string for the files that match a filter.
struct FilenameCondition {
	condition util.Filter          = unsafe { nil }
	fmt       &formatter.Formatter = unsafe { nil }
}

struct DirectoryCondition {
	condition  util.Filter = unsafe { nil }
	formatters []&formatter.Formatter
}

struct BasedirectoryCondition {
	condition util.Filter = unsafe { nil }
	directory string
}

// PartCondition is a directory for the .part files of what matches a filter.
pub struct PartCondition {
pub:
	condition util.Filter = unsafe { nil }
	directory string
}

// PartDirectory is where the .part files are: in one directory, or in the first one whose condition
// matches.
pub struct PartDirectory {
pub:
	directory   string
	conditional bool
	conditions  []PartCondition
}

// V bug: https://github.com/vlang/v/issues/35888 (value.Value instead of Value)
type Clean = fn (x value.Value) !value.Value

@[heap]
pub struct PathFormat {
	filename_formatter   &formatter.Formatter = unsafe { nil }
	directory_formatters []&formatter.Formatter
	extensions           Value // the option 'extension-map'
	clean_segment        Clean = unsafe { nil }
	clean_path           Clean = unsafe { nil }
pub:
	extended                 bool // whether realdirectory is one of extended_path()
	filename_conditions      []FilenameCondition
	directory_conditions     []DirectoryCondition
	basedirectory_conditions []BasedirectoryCondition
	basedirectory            string
	strip                    string
	sub                      Value // the options 'path-sub'
	sublist                  Value // and 'path-subl': what replaces a segment as a whole
pub mut:
	kwdict        Value = new_dict()
	delete        bool
	prefix        string
	filename      string
	extension     string
	directory     string
	realdirectory string
	path          string
	realpath      string
	temppath      string
	part          bool
	// enumerate makes exists() look for a name that is still free: check_file = _enum_file
	enumerate bool
	// overwrite makes exists() never find a file: exists = lambda: False
	overwrite bool
}

// new_path_format is PathFormat(extractor).
pub fn new_path_format(x &extractor.Extractor) !&PathFormat {
	kwdefault := x.config('keywords-default').or_none(util.none_)

	mut filename_conditions := []FilenameCondition{}
	filename_formatter := filename_options(x, kwdefault, mut filename_conditions) or {
		return exception.from(.filename_format, err)
	}
	mut directory_conditions := []DirectoryCondition{}
	directory_formatters := directory_options(x, kwdefault, mut directory_conditions) or {
		return exception.from(.directory_format, err)
	}

	mut extensions := x.config('extension-map')
	if extensions.is_none() {
		extensions = v(extension_map)
	}

	mut restrict := x.config('path-restrict', v('auto'))
	if restrict.is_str() {
		restrict = match restrict.s {
			'auto' { v(if system.windows { restrict_windows } else { '/' }) }
			'unix' { v('/') }
			'windows' { v(restrict_windows) }
			'windows+' { v(restrict_windows_plus) }
			'ascii' { v('^0-9A-Za-z_.') }
			'ascii+' { v('^0-9@-[\\]-{ #-)+-.;=!}~') }
			else { restrict }
		}
	}
	clean_segment := build_cleanfunc(restrict, x.config('path-replace', v('_')).str(),
		x.config('path-convert'))!
	clean_path := build_cleanfunc(x.config('path-remove', v('\x00-\x1f\x7f')), '', value.none_)!

	strip := x.config('path-strip', v('auto'))
	mut p := &PathFormat{
		filename_formatter:   filename_formatter
		filename_conditions:  filename_conditions
		directory_formatters: directory_formatters
		directory_conditions: directory_conditions
		extensions:           extensions
		clean_segment:        clean_segment
		clean_path:           clean_path
		strip:                match true {
			!strip.truthy() { '' }
			strip.str() == 'auto' {
				if system.windows { '. ' } else { '' }
			}
			strip.str() == 'unix' { '' }
			strip.str() == 'windows' { '. ' }
			else { strip.str() }
		}
		sub:                  x.config('path-sub').or_(value.none_)
		sublist:              sublist_option(x)
		extended:             system.windows && x.config('path-extended', v(true)).truthy()
	}

	mut conditions := []BasedirectoryCondition{}
	directory := p.basedirectory_options(x, mut conditions)!
	return &PathFormat{
		...*p
		basedirectory:            directory
		basedirectory_conditions: conditions
	}
}

// sublist_option is what replaces the segments of a list: those of 'path-sub', too.
fn sublist_option(x &extractor.Extractor) Value {
	sub := x.config('path-sub').or_(value.none_)
	sublist := x.config('path-subl')
	if sublist.truthy() {
		return if sub.is_none() { sublist } else { sub.merge(sublist) }
	}
	if !sublist.is_none() {
		return sub
	}
	dots := value.dict({
		'.':  v('․')
		'..': v('․․')
	})
	return if sub.is_none() { dots } else { dots.merge(sub) }
}

fn filename_options(x &extractor.Extractor, kwdefault Value, mut conditions []FilenameCondition) !&formatter.Formatter {
	mut filename_fmt := x.config('filename')
	if filename_fmt.is_none() {
		filename_fmt = v(x.filename_fmt)
	} else if filename_fmt.is_dict() {
		for expr, fmt in filename_fmt.items() {
			if expr != '' {
				conditions << FilenameCondition{
					condition: util.compile_filter(v(expr))!
					fmt:       parse(fmt, kwdefault)!
				}
			}
		}
		filename_fmt = filename_fmt.get_or('', x.filename_fmt)
	}
	return parse(filename_fmt, kwdefault)!
}

fn directory_options(x &extractor.Extractor, kwdefault Value, mut conditions []DirectoryCondition) ![]&formatter.Formatter {
	mut directory_fmt := x.config('directory')
	if directory_fmt.is_none() {
		directory_fmt = v(x.directory_fmt)
	} else if directory_fmt.is_dict() {
		for expr, fmts in directory_fmt.items() {
			if expr != '' {
				conditions << DirectoryCondition{
					condition:  util.compile_filter(v(expr))!
					formatters: parse_all(fmts, kwdefault)!
				}
			}
		}
		directory_fmt = directory_fmt.get_or('', x.directory_fmt)
	}
	return parse_all(directory_fmt, kwdefault)!
}

fn parse(fmt Value, kwdefault Value) !&formatter.Formatter {
	if !fmt.is_str() {
		return value.new_error('TypeError', "'${fmt.type_name()}' object is not subscriptable")
	}
	return formatter.parse(fmt.s, default: kwdefault)!
}

fn parse_all(fmts Value, kwdefault Value) ![]&formatter.Formatter {
	mut res := []&formatter.Formatter{}
	for fmt in fmts.iter()! {
		res << parse(fmt, kwdefault)!
	}
	return res
}

fn (p &PathFormat) basedirectory_options(x &extractor.Extractor, mut conditions []BasedirectoryCondition) !string {
	if x.parentdir != '' {
		return x.parentdir
	}
	mut basedir := x.config('base-directory')
	if basedir.is_none() {
		return p.clean(v('.${system.sep}gallery-dl${system.sep}'))!
	}
	if !basedir.truthy() {
		return ''
	}
	if basedir.is_dict() {
		for expr, bdir in basedir.items() {
			if expr == '' {
				basedir = bdir
				continue
			}
			conditions << BasedirectoryCondition{
				condition: util.compile_filter(v(expr))!
				directory: p.prepare_basedirectory(bdir)!
			}
		}
	}
	return p.prepare_basedirectory(basedir)!
}

fn (p &PathFormat) prepare_basedirectory(directory Value) !string {
	if !directory.is_str() {
		return value.new_error('TypeError', 'expected str, bytes or os.PathLike object, not ${directory.type_name()}')
	}
	mut basedir := util.expand_path(directory.s)
	if system.altsep != '' {
		basedir = basedir.replace(system.altsep, system.sep)
	}
	if basedir == '' {
		return value.new_error('IndexError', 'string index out of range')
	}
	if !basedir.ends_with(system.sep) {
		basedir += system.sep
	}
	return p.clean(v(basedir))!
}

// clean removes the characters that no path may have.
pub fn (p &PathFormat) clean(x Value) !string {
	return string_of(p.clean_path(x)!)!
}

// clean_filename makes a name of a file or of a directory.
pub fn (p &PathFormat) clean_filename(x Value) !string {
	return p.clean(p.clean_segment(x)!)!
}

fn string_of(x Value) !string {
	if !x.is_str() {
		return value.new_error('TypeError', 'can only concatenate str (not "${x.type_name()}") to str')
	}
	return x.s
}

pub fn (p &PathFormat) str() string {
	return p.realpath
}

// attr is an attribute of the object, for format strings of log messages.
pub fn (p &PathFormat) attr(name string) ?Value {
	return match name {
		'kwdict' { p.kwdict }
		'delete' { v(p.delete) }
		'prefix' { v(p.prefix) }
		'filename' { v(p.filename) }
		'extension' { v(p.extension) }
		'directory' { v(p.directory) }
		'realdirectory' { v(p.realdirectory) }
		'path' { v(p.path) }
		'realpath' { v(p.realpath) }
		'temppath' { v(p.temppath) }
		'basedirectory' { v(p.basedirectory) }
		'strip' { v(p.strip) }
		'sub' { p.sub }
		'sublist' { p.sublist }
		'part' { v(p.part) }
		'extended' { v(p.extended) }
		else { none }
	}
}

// extension_map maps a filename extension to its usual form.
pub fn (p &PathFormat) extension_map(ext string, default string) string {
	return if p.extensions.has(ext) { p.extensions.get(ext).or_(v('')).str() } else { default }
}

// open opens the file. It returns false with a file that was not opened when a '.part' file no longer
// exists.
pub fn (p &PathFormat) open(mode string) !(os.File, bool) {
	fp := util.open_file(p.temppath, mode) or {
		if !util.is_file_not_found(err) {
			return err
		}
		if mode.contains('r') {
			// '.part' file no longer exists
			return os.File{}, false
		}
		fs.makedirs(p.realdirectory)!
		return util.open_file(p.temppath, mode)!, true
	}
	return fp, true
}

// exists returns true if the file exists on disk.
pub fn (mut p PathFormat) exists() !bool {
	if p.overwrite || p.extension == '' || !util.lexists(p.realpath) {
		return false
	}
	if p.enumerate {
		return p.enum_file()!
	}
	return true
}

fn (mut p PathFormat) enum_file() !bool {
	mut num := 1
	mut prefix := ''
	for {
		prefix = '${num}.'
		p.kwdict.set('extension', prefix + p.extension)
		p.build_path()!
		if !util.lexists(p.realpath) {
			break
		}
		num++
	}
	p.prefix = prefix
	return false
}

// set_directory builds the directory path.
pub fn (mut p PathFormat) set_directory(kwdict Value) ! {
	p.kwdict = kwdict

	mut basedir := p.basedirectory
	for c in p.basedirectory_conditions {
		if c.condition(kwdict)! {
			basedir = c.directory
			break
		}
	}

	mut directory := basedir
	segments := p.build_directory(kwdict)!
	if segments.len > 0 {
		directory += p.clean(v(segments.join(system.sep)))! + system.sep
	}
	p.directory = directory

	if p.extended {
		directory = extended_path(directory)
	}
	p.realdirectory = directory
}

// extended_path enables longer-than-260-character paths.
pub fn extended_path(path string) string {
	mut res := os.abs_path(path)
	if !res.starts_with('\\\\') {
		res = '\\\\?\\' + res
	} else if !res.starts_with('\\\\?\\') {
		res = '\\\\?\\UNC\\' + res[2..]
	}

	// abspath() removes trailing path separators (#402)
	return if res.ends_with(system.sep) { res } else { res + system.sep }
}

// set_filename sets general filename data.
pub fn (mut p PathFormat) set_filename(kwdict Value) ! {
	p.part = false
	p.kwdict = kwdict
	p.filename = ''
	p.temppath = ''
	p.prefix = ''

	ext := kwdict.at('extension')!
	if ext.is_none() {
		p.extension = ''
		return
	}
	p.extension = p.extension_map(ext.str(), ext.str())
	kwdict.set('extension', p.extension)
}

// set_extension sets the filename extension.
pub fn (mut p PathFormat) set_extension(extension string) {
	p.extension = p.extension_map(extension, extension)
	p.kwdict.set('extension', p.prefix + p.extension)
}

// fix_extension fixes filenames without a given filename extension.
pub fn (mut p PathFormat) fix_extension() !bool {
	p.fix_extension_() or {
		if exception.get(err) != none {
			return err
		}
		p.path = p.directory + '?'
		p.realpath = p.realdirectory + '?'
		p.temppath = p.realpath
	}
	return true
}

fn (mut p PathFormat) fix_extension_() ! {
	if p.extension == '' {
		p.kwdict.set('extension', p.prefix + p.extension_map('', ''))
		p.build_path()!
		if p.path.ends_with('.') {
			p.path = p.path[..p.path.len - 1]
			p.realpath = p.realpath[..p.realpath.len - 1]
			p.temppath = p.realpath
		}
	} else if p.temppath == '' {
		p.build_path()!
	}
}

// build_filename applies `kwdict` to the filename format string.
pub fn (p &PathFormat) build_filename(kwdict Value) !string {
	return p.build_filename_(kwdict) or { return exception.from(.filename_format, err) }
}

fn (p &PathFormat) build_filename_(kwdict Value) !string {
	mut fmt := p.filename_formatter
	for c in p.filename_conditions {
		if c.condition(kwdict)! {
			fmt = c.fmt
			break
		}
	}
	return p.clean_filename(fmt.format_map(kwdict)!)!
}

// build_directory applies `kwdict` to the directory format strings, or to other ones.
pub fn (p &PathFormat) build_directory(kwdict Value, segments ...string) ![]string {
	parts := p.build_segments(kwdict, segments) or {
		return exception.from(.directory_format, err)
	}
	for i, part in parts {
		if !part.is_str() {
			return value.new_error('TypeError', 'sequence item ${i}: expected str instance, ${part.type_name()} found')
		}
	}
	return parts.map(it.s)
}

fn (p &PathFormat) build_segments(kwdict Value, segments []string) ![]Value {
	mut formatters := []&formatter.Formatter{}
	if segments.len > 0 {
		for segment in segments {
			formatters << formatter.parse(segment)!
		}
	} else {
		formatters = p.directory_formatters
		for c in p.directory_conditions {
			if c.condition(kwdict)! {
				formatters = c.formatters
				break
			}
		}
	}

	mut res := []Value{}
	for fmt in formatters {
		segment := fmt.format_map(kwdict)!
		// assume list
		sub := if segment.is_str() { p.sub } else { p.sublist }
		for part in if segment.is_str() { [segment] } else { segment.iter()! } {
			if !part.is_str() {
				return value.new_error('AttributeError', "'${part.type_name()}' object has no attribute 'strip'")
			}
			mut s := text.strip(part.s)
			if p.strip != '' && s !in ['.', '..'] {
				s = rstrip(s, p.strip)
			}
			if sub.is_none() && !segment.is_str() {
				return value.new_error('TypeError', "argument of type 'NoneType' is not iterable")
			}
			replaced := if sub.has(s) { sub.get(s) } else { v(s) }
			if replaced.truthy() {
				res << p.clean_segment(replaced)!
			}
		}
	}
	return res
}

// rstrip is Python's s.rstrip(chars).
fn rstrip(s string, chars string) string {
	set := chars.runes()
	r := s.runes()
	mut end := r.len
	for end > 0 && r[end - 1] in set {
		end--
	}
	return if end == r.len { s } else { r[..end].string() }
}

// build_path combines directory and filename to full paths.
pub fn (mut p PathFormat) build_path() ! {
	p.filename = p.build_filename(p.kwdict)!
	p.path = p.directory + p.filename
	p.realpath = p.realdirectory + p.filename
	if p.temppath == '' {
		p.temppath = p.realpath
	}
}

// generate_path makes a path of format strings, which can start with ':' and the name of a directory.
pub fn (p &PathFormat) generate_path(segments []string) !string {
	if segments.len == 0 {
		return ''
	}

	mut root := segments[0]
	mut absolute := true
	if root == '' {
		return value.new_error('IndexError', 'string index out of range')
	}
	if root[0] == `:` {
		if ':basedirectory'.starts_with(root) {
			root = p.basedirectory
		} else if ':directory'.starts_with(root) {
			root = p.realdirectory
		} else if root.starts_with(':~') {
			root = system.expand_user(root[1..])
		} else if root.starts_with(':$') {
			root = os.getenv_opt(root[2..]) or {
				absolute = false
				root
			}
		}
	} else if system.windows {
		s := root.replace('/', '\\')
		absolute = (s.len > 1 && s[1] == `:`) || s.starts_with('\\\\')
	} else {
		absolute = root.starts_with('/')
	}

	if !absolute {
		return p.clean(v(p.build_directory(p.kwdict, ...segments)!.join(system.sep)))!
	}
	if root == '' {
		return value.new_error('IndexError', 'string index out of range')
	}
	if !root.ends_with(system.sep) {
		root += system.sep
	}
	if segments.len == 1 {
		return root
	}
	return root + p.clean(v(p.build_directory(p.kwdict, ...segments[1..])!.join(system.sep)))!
}

// part_enable enables .part file usage.
pub fn (mut p PathFormat) part_enable(part_directory ?PartDirectory) ! {
	if p.part {
		return
	}
	if p.extension != '' {
		p.temppath += '.part'
	} else {
		p.kwdict.set('extension', p.prefix + p.extension_map('part', 'part'))
		p.build_path()!
	}

	part := part_directory or {
		p.part = true
		return
	}
	mut directory := part.directory
	if part.conditional {
		mut found := false
		for c in part.conditions {
			if c.condition(p.kwdict)! {
				directory = c.directory
				found = true
				break
			}
		}
		if !found {
			return
		}
	}
	p.temppath = util.join_path(directory, util.basename(p.temppath))
	p.part = true
}

// part_size returns the size of the .part file.
pub fn (p &PathFormat) part_size() i64 {
	stat := os.stat(p.temppath) or { return 0 }
	return i64(stat.size)
}

// set_mtime sets the modification time of the file, or of another one, if it is known.
pub fn (p &PathFormat) set_mtime(path ...string) {
	mtime := p.kwdict.get('_mtime_meta').or_(p.kwdict.get('_mtime_http'))
	if mtime.truthy() {
		util.set_mtime(path[0] or { p.realpath }, mtime)
	}
}

// finalize moves the tempfile to its target location.
pub fn (mut p PathFormat) finalize() ! {
	p.part = false

	if p.delete {
		p.delete = false
		fs.unlink(p.temppath)!
		return
	}

	if p.temppath != p.realpath {
		// Move temp file to its actual location
		for {
			fs.replace(p.temppath, p.realpath) or {
				if util.is_file_not_found(err) {
					// delayed directory creation
					if !p.make_directory()! {
						// file at p.temppath does not exist
						return
					}
					continue
				}
				// move across different filesystems
				util.copyfile(p.temppath, p.realpath) or {
					if !util.is_file_not_found(err) {
						return err
					}
					if !p.make_directory()! {
						return
					}
					util.copyfile(p.temppath, p.realpath)!
				}
				fs.unlink(p.temppath)!
			}
			break
		}
	}

	p.set_mtime()
}

// make_directory returns false when the directory is there already.
fn (p &PathFormat) make_directory() !bool {
	fs.makedirs(p.realdirectory) or {
		if value.error_name(err) == 'FileExistsError' {
			return false
		}
		return err
	}
	return true
}

// --------------------------------------------------------------------
// functions that remove or replace characters

fn build_cleanfunc(chars Value, repl string, conv Value) !Clean {
	replace := build_replacefunc(chars, repl)!
	if !conv.truthy() {
		return replace
	}
	mut conversions := []fn (Value) !Value{}
	for c in if conv.is_str() { conv.s.runes().map(it.str()) } else { conv.iter()!.map(it.str()) } {
		conversions << formatter.conversion(c)!
	}
	return fn [replace, conversions] (x Value) !Value {
		mut res := replace(x)!
		for conversion in conversions {
			res = conversion(res)!
		}
		return res
	}
}

fn build_replacefunc(chars Value, repl string) !Clean {
	if !chars.truthy() {
		return fn (x Value) !Value {
			return x
		}
	}
	if chars.is_dict() {
		table := translate_table(chars)!
		return fn [table] (x Value) !Value {
			if x.kind == .custom_none {
				return x
			}
			return v(translate(string_with(x, 'translate')!, table)!)
		}
	}
	if !chars.is_str() {
		return value.new_error('TypeError', "object of type '${chars.type_name()}' has no len()")
	}
	if chars.s.runes().len == 1 {
		single := chars.s
		return fn [single, repl] (x Value) !Value {
			if x.kind == .custom_none {
				return x
			}
			return v(string_with(x, 'replace')!.replace(single, repl))
		}
	}
	regex := re.compile('[${chars.s}]') or { return value.new_error('error', err.msg()) }
	return fn [regex, repl] (x Value) !Value {
		if !x.is_str() {
			return value.new_error('TypeError', 'expected string or bytes-like object')
		}
		regex.check_repl(repl) or { return value.new_error('error', err.msg()) }
		return v(regex.sub(repl, x.s))
	}
}

// string_with is the string that x is, which has the method that Python calls.
fn string_with(x Value, method string) !string {
	if !x.is_str() {
		return value.new_error('AttributeError', "'${x.type_name()}' object has no attribute '${method}'")
	}
	return x.s
}

// translate_table is what a dict with characters, several of them, and ranges says about each one.
fn translate_table(chars Value) !map[rune]Value {
	mut table := map[rune]Value{}
	table[0] = value.none_
	for several in [false, true] {
		for key, repl in chars.items() {
			r := key.runes()
			if r.len == 0 {
				return value.new_error('ValueError', 'string keys in translate table must be of length 1')
			}
			if (r.len > 1) != several {
				continue
			}
			if r.len == 3 && r[1] == `-` {
				for c := r[0]; c <= r[2]; c++ {
					table[c] = repl
				}
			} else {
				for c in r {
					table[c] = repl
				}
			}
		}
	}
	return table
}

fn translate(x string, table map[rune]Value) !string {
	mut res := []u8{cap: x.len}
	for c in x.runes_iterator() {
		repl := table[c] or {
			res << c.str().bytes()
			continue
		}
		match repl.kind {
			.null {}
			.integer { res << rune(repl.int()).str().bytes() }
			.text { res << repl.s.bytes() }
			else {
				return value.new_error('TypeError', 'character mapping must return integer, None or str')
			}
		}
	}
	return res.bytestr()
}
