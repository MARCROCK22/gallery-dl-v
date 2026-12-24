// Copyright 2015-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Global configuration module
module config

import os
import toml
import yaml
import gallery_dl.exception
import gallery_dl.fs
import gallery_dl.logging
import gallery_dl.util
import gallery_dl.value { Value, new_dict }

pub const log = logging.get_logger('config')

// root are the options of all configuration files and of the command line.
pub const root = new_dict()

@[heap]
struct State {
mut:
	typ             string
	files           []string
	default_configs []string
}

const state = new_state()

fn new_state() &State {
	mut s := &State{}
	typ := os.getenv('GDL_CONFIG_TYPE').to_lower()
	s.set_type(typ) or {
		eprintln('ValueError: ${err.msg()}')
		exit(1)
	}
	return s
}

fn (mut s State) set_type(name string) ! {
	typ := if name == '' { 'json' } else { name.to_lower() }
	if typ !in ['json', 'yaml', 'toml'] {
		return value.new_error('ValueError', "Unsupported config file type '${typ}'")
	}
	s.typ = typ
	s.default_configs = if util.windows {
		[
			'%APPDATA%\\gallery-dl\\config.' + typ,
			'%USERPROFILE%\\gallery-dl\\config.' + typ,
			'%USERPROFILE%\\gallery-dl.conf',
		]
	} else {
		[
			'/etc/gallery-dl.conf',
			if os.getenv('XDG_CONFIG_HOME') != '' {
				'\${XDG_CONFIG_HOME}/gallery-dl/config.' + typ
			} else {
				'\${HOME}/.config/gallery-dl/config.' + typ
			},
			'\${HOME}/.gallery-dl.conf',
		]
	}
	if util.executable {
		// look for config file in the directory of the executable
		s.default_configs << os.join_path(os.dir(os.executable()), 'gallery-dl.conf')
	}
}

fn mutable() &State {
	return unsafe { state }
}

// default sets the type of configuration files: 'json', 'yaml' or 'toml'.
pub fn default(typ string) ! {
	mut s := mutable()
	s.set_type(typ)!
}

// files are the configuration files that were loaded.
pub fn files() []string {
	return mutable().files
}

// loads parses the text of a configuration file of the current type.
fn loads(text string) !Value {
	return match mutable().typ {
		'yaml' { loads_yaml(text)! }
		'toml' { loads_toml(text)! }
		else { util.json_loads(text)! }
	}
}

// loads_yaml parses YAML.
pub fn loads_yaml(text string) !Value {
	doc := yaml.parse_text(text) or { return value.new_error('YAMLError', err.msg()) }
	return util.json_loads(doc.to_json())!
}

// loads_toml parses TOML.
pub fn loads_toml(text string) !Value {
	doc := toml.parse_text(text) or { return value.new_error('TOMLDecodeError', err.msg()) }
	return from_toml(doc.to_any())
}

fn from_toml(x toml.Any) Value {
	return match x {
		bool {
			value.v(x)
		}
		i64 {
			value.v(x)
		}
		u64 {
			value.v(i64(x))
		}
		f64 {
			value.v(x)
		}
		string {
			value.v(x)
		}
		[]toml.Any {
			value.v(x.map(from_toml(it)))
		}
		map[string]toml.Any {
			d := new_dict()
			for key, val in x {
				d.set(key, from_toml(val))
			}
			d
		}
		else {
			value.v(x.str())
		}
	}
}

fn writable(path string) bool {
	return os.is_readable(path) && os.is_writable(path)
}

const basic_config = '{
    "extractor": {

    },
    "downloader": {

    },
    "output": {

    },
    "postprocessor": {

    }
}
'

// initialize creates a basic configuration file, and returns the exit status.
pub fn initialize() int {
	paths := mutable().default_configs.map(util.expand_path(it))
	for path in paths {
		if writable(path) {
			log.error("There is already a configuration file at '${path}'")
			return 1
		}
	}
	for path in paths {
		create(path) or {
			log.debug('${exception.name(err)}: ${err.msg()}')
			continue
		}
		log.info("Created a basic configuration file at '${path}'")
		return 0
	}
	log.error('Unable to create a new configuration file at any of the default paths')
	return 1
}

fn create(path string) ! {
	fs.makedirs_exist_ok(util.dirname(path))!
	mut fp := util.open_file(path, 'x')!
	defer {
		fp.close()
	}
	fp.write_string(basic_config)!
}

// open_extern opens a configuration file with an external program, and returns the exit status.
pub fn open_extern() int {
	mut path := ''
	for default_path in mutable().default_configs {
		p := util.expand_path(default_path)
		if writable(p) {
			path = p
			break
		}
	}
	if path == '' {
		log.warning('Unable to find any writable configuration file')
		return 1
	}

	mut openers := if util.windows { ['explorer', 'notepad'] } else { ['xdg-open', 'open'] }
	if !util.windows {
		editor := os.getenv('EDITOR')
		if editor != '' {
			openers.prepend(editor)
		}
	}
	mut opener := ''
	for name in openers {
		opener = os.find_abs_path_of_executable(name) or { continue }
		break
	}
	if opener == '' {
		log.warning("Unable to find a program to open '${path}' with")
		return 1
	}

	log.info("Running '${opener} ${path}'")
	mut proc := os.new_process(opener)
	proc.set_args([path])
	proc.run()
	proc.wait()
	status := proc.code
	proc.close()
	if status == 0 {
		read(path) or {
			log.warning("${exception.name(err)} when parsing '${path}': ${err.msg()}")
			return 2
		}
	}
	return status
}

// OpenError is an error of the system about a file: Python's OSError.
struct OpenError {
	Error
	message string
}

fn (e &OpenError) msg() string {
	return e.message
}

fn read(path string) !Value {
	text := util.read_file(path) or {
		return &OpenError{
			message: err.msg()
		}
	}
	conf := loads(text)!
	if conf.kind != .dict {
		return value.new_error('TypeError', "'${conf.type_name()}' object is not a mapping")
	}
	return conf
}

// status prints the default configuration files, and whether they can be used.
pub fn status() {
	mut paths := []string{}
	mut states := []string{}
	for default_path in mutable().default_configs {
		path := util.expand_path(default_path)
		mut state_ := 'OK'
		read(path) or {
			if err is OpenError {
				if os.exists(path) {
					log.debug('OSError: ${err.msg()}')
					state_ = 'Inaccessible'
				} else {
					state_ = ''
				}
			} else {
				log.debug('${exception.name(err)}: ${err.msg()}')
				state_ = 'Invalid ' + mutable().typ.to_upper()
			}
			value.none_
		}
		paths << path
		states << state_
	}
	mut width := 0
	for path in paths {
		width = if path.len_utf8() > width { path.len_utf8() } else { width }
	}
	for i, path in paths {
		println('${path}${' '.repeat(width - path.len_utf8())} : ${states[i]}')
	}
}

const default_map = [
	['coomerparty', 'coomer'],
	['kemonoparty', 'kemono'],
	['giantessbooru', 'sizebooru'],
	['koharu', 'schalenetwork'],
	['naver', 'naver-blog'],
	['chzzk', 'naver-chzzk'],
	['naverwebtoon', 'naver-webtoon'],
	['pixiv', 'pixiv-novel'],
	['saint', 'turbo'],
]

// remap_categories gives the options of old category names to their new ones.
pub fn remap_categories() {
	opts := root.get('extractor')
	if !opts.truthy() {
		return
	}
	mut pairs := default_map.clone()
	cmap := opts.get('config-map')
	if !cmap.is_none() {
		if !cmap.truthy() {
			return
		}
		pairs = if cmap.kind == .dict {
			mut p := [][]string{}
			for old, new in cmap.items() {
				p << [old, new.str()]
			}
			p
		} else {
			cmap.arr().map(it.strings())
		}
	}
	for pair in pairs {
		if opts.has(pair[0]) {
			old := opts.get(pair[0])
			opts.set(pair[1], if opts.has(pair[1]) { old.merge(opts.get(pair[1])) } else { old })
		}
	}
}

@[params]
pub struct LoadArgs {
pub:
	strict bool                     // an unusable file ends the program
	loads  ?fn (text string) !Value // instead of the default type
	conf   Value = root
}

// load loads configuration files: `paths`, or the default ones without any.
pub fn load(paths []string, a LoadArgs) ! {
	mut s := mutable()
	for pathfmt in if paths.len > 0 { paths } else { s.default_configs } {
		path := util.expand_path(pathfmt)
		text := util.read_file(path) or {
			if a.strict {
				log.error(err.msg())
				return exception.exit(1)
			}
			continue
		}
		conf := parse(text, a) or {
			log.error("${exception.name(err)} when loading '${path}': ${err.msg()}")
			if a.strict || os.getenv('GDL_CONFIG_STRICT') != '' {
				return exception.exit(2)
			}
			continue
		}
		util.combine_dict(a.conf, conf)
		s.files << pathfmt

		subconfigs := conf.get('subconfigs')
		if subconfigs.truthy() {
			load(if subconfigs.kind == .text {
				[subconfigs.s]
			} else {
				subconfigs.strings()
			}, a)!
		}
	}
}

fn parse(text string, a LoadArgs) !Value {
	parser := a.loads or { loads }
	conf := parser(text)!
	if conf.kind != .dict {
		return value.new_error('AttributeError', "'${conf.type_name()}' object has no attribute 'items'")
	}
	return conf
}

// clear resets the configuration to an empty state.
pub fn clear() {
	for key in root.keys() {
		root.delete(key)
	}
}

// find is the value of property 'key', if it is set.
pub fn find(path []string, key string) ?Value {
	mut conf := root
	for p in path {
		if !conf.has(p) {
			return none
		}
		conf = conf.get(p)
	}
	return if conf.has(key) { conf.get(key) } else { none }
}

// get is the value of property 'key' or a default value, which is None if it is not given.
pub fn get(path []string, key string, default ...Value) Value {
	return find(path, key) or { default[0] or { value.none_ } }
}

// interpolate is the value of 'key' in the root, or else the one of the last part of 'path' that
// has it.
pub fn interpolate(path []string, key string, default ...Value) Value {
	return interpolate_in(root, path, key) or { default[0] or { value.none_ } }
}

// interpolate_opt is interpolate(); none if the option is not set.
pub fn interpolate_opt(path []string, key string) ?Value {
	return interpolate_in(root, path, key)
}

fn interpolate_in(from Value, path []string, key string) ?Value {
	mut conf := from
	if conf.has(key) {
		return conf.get(key)
	}
	mut found := value.none_
	mut ok := false
	for p in path {
		if !conf.has(p) {
			break
		}
		conf = conf.get(p)
		if conf.has(key) {
			found = conf.get(key)
			ok = true
		}
	}
	return if ok { found } else { none }
}

// interpolate_common interpolates the value of 'key' using multiple 'paths' along a 'common'
// ancestor.
pub fn interpolate_common(common []string, paths [][]string, key string, default ...Value) Value {
	return interpolate_common_opt(common, paths, key) or { default[0] or { value.none_ } }
}

// interpolate_common_opt is interpolate_common(); none if the option is not set.
pub fn interpolate_common_opt(common []string, paths [][]string, key string) ?Value {
	mut conf := root
	if conf.has(key) {
		return conf.get(key)
	}
	mut res := ?Value(none)

	// follow the common path
	for p in common {
		if !conf.has(p) {
			return res
		}
		conf = conf.get(p)
		if conf.has(key) {
			res = conf.get(key)
		}
	}

	// try all paths until a value is found
	for path in paths {
		mut c := conf
		mut found := false
		mut val := value.none_
		for p in path {
			if !c.has(p) {
				break
			}
			c = c.get(p)
			if c.has(key) {
				val = c.get(key)
				found = true
			}
		}
		if found {
			return val
		}
	}
	return res
}

// accumulate are the values of 'key' along 'path', those of the last part first.
pub fn accumulate(path []string, key string) []Value {
	return accumulate_in(root, path, key)
}

// accumulate_in is accumulate() in another dict than the root.
pub fn accumulate_in(from Value, path []string, key string) []Value {
	mut res := []Value{}
	mut conf := from
	for i := -1; i < path.len; i++ {
		if i >= 0 {
			if !conf.has(path[i]) {
				break
			}
			conf = conf.get(path[i])
		}
		val := conf.get(key)
		if val.truthy() {
			mut items := if val.kind == .list { val.arr().clone() } else { [val] }
			items << res
			res = items.clone()
		}
	}
	return res
}

// descend is the dict at 'path', which is made if it does not exist.
fn descend(path []string) Value {
	mut conf := root
	for p in path {
		if !conf.has(p) {
			conf.set(p, new_dict())
		}
		conf = conf.get(p)
	}
	return conf
}

// set sets the value of property 'key' for this session.
pub fn set(path []string, key string, val Value) {
	descend(path).set(key, val)
}

// setdefault sets the value of property 'key' if it doesn't exist, and returns its value.
pub fn setdefault(path []string, key string, val Value) Value {
	conf := descend(path)
	if !conf.has(key) {
		conf.set(key, val)
	}
	return conf.get(key)
}

// unset removes the value of property 'key'.
pub fn unset(path []string, key string) {
	mut conf := root
	for p in path {
		if !conf.has(p) {
			return
		}
		conf = conf.get(p)
	}
	conf.delete(key)
}

// Setting is a property and its value.
pub struct Setting {
pub:
	path []string
	key  string
	val  Value
}

// apply sets options while 'func' runs: upstream's context manager.
pub fn apply(options []Setting, func fn () !) ! {
	mut original := []Setting{cap: options.len}
	mut missing := []bool{cap: options.len}
	for o in options {
		old := find(o.path, o.key)
		missing << old == none
		original << Setting{
			...o
			val: old or { value.none_ }
		}
		set(o.path, o.key, o.val)
	}
	defer {
		for i := original.len - 1; i >= 0; i-- {
			o := original[i]
			if missing[i] {
				unset(o.path, o.key)
			} else {
				set(o.path, o.key, o.val)
			}
		}
	}
	func()!
}
