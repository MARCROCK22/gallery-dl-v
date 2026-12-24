// Copyright 2021-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Helpers for interacting with youtube-dl
//
// youtube-dl is a module of Python. What upstream does with its objects is in ytdl.py, which runs
// there, too.
module ytdl

import gallery_dl.expr
import gallery_dl.http
import gallery_dl.logging
import gallery_dl.python
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, new_dict, v }

const source = $embed_file('ytdl.py').to_string()

@[heap]
struct State {
mut:
	script ?python.Module
}

const state = &State{}

// script is the module ytdl.py.
pub fn script() !python.Module {
	mut s := unsafe { state }
	return s.script or {
		module_ := python.load('_gallery_dl_ytdl', source)!
		s.script = module_
		module_
	}
}

// import_module imports youtube-dl: a module with a name or path, or yt_dlp or youtube_dl for None.
pub fn import_module(name Value) !python.Module {
	if name.is_none() {
		return python.Module{script()!.call('import_default', [])!}
	}
	return python.import_file(name.to_str()!)!
}

// YoutubeDL is an instance of youtube-dl's class.
@[heap]
pub struct YoutubeDL {
	value.Plain
pub:
	object Value // the one of Python
pub mut:
	// initialize is set until the downloader has prepared the instance.
	initialize bool = true
	// rate is a limit that is another one for every file.
	rate ?util.Selection
}

pub fn (y YoutubeDL) repr() string {
	return y.object.repr()
}

pub fn (y YoutubeDL) text() ?string {
	return y.object.str()
}

pub fn (y YoutubeDL) attr(name string) ?Value {
	n := y.object.as_native() or { return none }
	return n.attr(name)
}

@[params]
pub struct ConstructArgs {
pub:
	config      fn (key string) ?Value = unsafe { nil } // the options of `obj`
	log         &logging.Logger        = unsafe { nil }
	user_opts   Value
	system_opts Value
}

const option_names = ['deprecations', 'config-file', 'cmdline-args', 'format', 'part', 'mtime',
	'filesize-min', 'filesize-max', 'skip', 'rate', 'raw-options', 'logging']

// construct makes an instance of youtube-dl's class with the options of an extractor or downloader.
pub fn construct(module_ python.Module, a ConstructArgs) !&YoutubeDL {
	config := a.config
	options := new_dict()
	for name in option_names {
		if x := config(name) {
			options.set(name, if name.starts_with('filesize-') { parse_bytes(x) } else { x })
		}
	}

	log := a.log
	mut dynamic := &Rate{}
	ratelimit := value.func('ratelimit', fn [options, mut dynamic] (_ []Value) !Value {
		rate := util.build_selection_func(options.get('rate'), bytes: true)!
		if rate.upper != none {
			dynamic.rate = rate
			return value.none_
		}
		return v(i64(rate.get())).or_(value.none_)
	})
	object := script()!.call('construct_YoutubeDL', [
		module_.object,
		options,
		python.keep(value.func('log', fn [log] (args []Value) !Value {
			log.log(int(args[0].int()), args[1].str(), '')
			return value.none_
		})),
		ratelimit,
		a.user_opts,
		a.system_opts,
	])!
	return &YoutubeDL{
		Plain:  value.Plain{
			type_: 'YoutubeDL'
		}
		object: object
		rate:   dynamic.rate
	}
}

@[heap]
struct Rate {
mut:
	rate ?util.Selection
}

// parse_bytes is text.parse_bytes(x, None).
fn parse_bytes(x Value) Value {
	n := text.parse_bytes(x, min_i64)
	return if n == min_i64 { value.none_ } else { v(n) }
}

// set_cookies adds cookies to those of the instance.
pub fn (y &YoutubeDL) set_cookies(cookies []http.Cookie) ! {
	mut args := []Value{cap: cookies.len}
	for c in cookies {
		port := c.port or { '' }
		args << v([
			v(c.version),
			v(c.name),
			if c.no_value { value.none_ } else { v(c.value) },
			if c.port == none { value.none_ } else { v(port) },
			v(c.port_specified),
			v(c.domain),
			v(c.domain_specified),
			v(c.domain_initial_dot),
			v(c.path),
			v(c.path_specified),
			v(c.secure),
			if expires := c.expires { v(expires) } else { value.none_ },
			v(c.discard),
		])
	}
	script()!.call('set_cookies', [y.object, v(args)])!
}

// password is what youtube-dl gets as a password: one that the user is asked for when it is needed.
pub fn password(secret util.Secret) Value {
	if !secret.is_lazy() {
		return v(secret.str())
	}
	return python.keep(value.func('getpass', fn [secret] (_ []Value) !Value {
		return v(secret.str())
	}))
}

// InfoDict is a dict of youtube-dl's about a video or playlist.
//
// Upstream, the metadata of a file is the dict that youtube-dl works with, when it is from the ytdl
// extractor. Here `data` is a copy, and push() and pull() tell the other side what has changed.
@[heap]
pub struct InfoDict {
	value.Plain
pub:
	object Value // of class InfoDict in ytdl.py
	data   Value
mut:
	// seen is what both sides have.
	seen map[string]string
}

pub fn new_info_dict(object Value) !&InfoDict {
	mut info := &InfoDict{
		Plain:  value.Plain{
			type_: 'dict'
		}
		object: object
		data:   new_dict()
	}
	info.pull()!
	return info
}

pub fn (i InfoDict) truthy() bool {
	return i.data.truthy()
}

pub fn (i InfoDict) len() !int {
	return i.data.len()
}

pub fn (i InfoDict) item(key Value) !Value {
	return expr.getitem(i.data, key)!
}

pub fn (i InfoDict) contains(key Value) !bool {
	return i.data.contains(key)
}

// These keys are not for youtube-dl: their objects are this program's.
const own_keys = ['_ytdl_instance', '_ytdl_info_dict']

// push tells youtube-dl what has changed in `data`.
pub fn (mut i InfoDict) push() ! {
	changed := new_dict()
	mut seen := map[string]string{}
	for key, x in i.data.items() {
		if key in own_keys {
			continue
		}
		seen[key] = python.dump(x)
		if key !in i.seen || i.seen[key] != seen[key] {
			changed.set(key, x)
		}
	}
	removed := i.seen.keys().filter(it !in seen)
	if changed.len() > 0 || removed.len > 0 {
		script()!.call('update_info', [i.object, changed, v(removed)])!
	}
	i.seen = seen.move()
}

// pull changes `data` to what youtube-dl has now.
pub fn (mut i InfoDict) pull() ! {
	mut seen := map[string]string{}
	for key, x in script()!.call('copy_info', [i.object])!.items() {
		seen[key] = python.dump(x)
		if key !in i.seen || i.seen[key] != seen[key] {
			i.data.set(key, x)
		}
	}
	for key in i.seen.keys() {
		if key !in seen {
			i.data.delete(key)
		}
	}
	i.seen = seen.move()
}

// release is for a dict that nothing needs anymore.
pub fn (i &InfoDict) release() ! {
	python.release(i.object)!
}
