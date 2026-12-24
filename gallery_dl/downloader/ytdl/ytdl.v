// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Downloader module for URLs requiring youtube-dl support
//
// What upstream does with the objects of youtube-dl is in ytdl.py, which runs in Python, too.
module ytdl

import math
import gallery_dl.downloader { DownloaderBase }
import gallery_dl.exception
import gallery_dl.hooks
import gallery_dl.interrupt
import gallery_dl.path
import gallery_dl.python
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, new_dict, v }
// V bug: https://github.com/vlang/v/issues/35936
import gallery_dl.ytdl as youtube_dl

const source = $embed_file('ytdl.py').to_string()

pub const class = downloader.Class{
	scheme: 'ytdl'
	new:    new_ytdl_downloader
}

fn init() {
	downloader.register(class)
}

@[heap]
struct State {
mut:
	script ?python.Module
}

const state = &State{}

// call calls a function of ytdl.py.
fn call(name string, args ...Value) !Value {
	mut s := unsafe { state }
	script := s.script or {
		youtube_dl.script()! // which it imports
		module_ := python.load('_gallery_dl_downloader_ytdl', source)!
		s.script = module_
		module_
	}
	return script.call(name, args)!
}

@[heap]
pub struct YoutubeDLDownloader {
	DownloaderBase
pub mut:
	retries         Value
	ytdl_opts       Value
	forward_cookies bool
	progress        Value
	outtmpl         Value
mut:
	// unavailable is set when there is no youtube-dl.
	unavailable   bool
	ytdl_instance &youtube_dl.YoutubeDL = unsafe { nil }
	ytdl_pp       Value
	rate_dyn      ?util.Selection
	error_        ?string
	// functions for Python
	report_progress Value
	report_error    Value
}

fn new_ytdl_downloader(mut job hooks.Job) !downloader.Downloader {
	extr := job.extractor
	mut d := &YoutubeDLDownloader{
		DownloaderBase: downloader.new_base('ytdl', mut job)!
	}

	d.retries = d.config('retries', if extr.retries == max_i64 {
		v(math.inf(1))
	} else {
		v(extr.retries)
	})
	if !d.retries.is_number() {
		return value.new_error('TypeError', "'>=' not supported between instances of '${d.retries.type_name()}' and 'int'")
	}
	d.ytdl_opts = value.dict({
		'retries':            if d.retries.to_f64()! >= 0 { d.tries() } else { v(math.inf(1)) }
		'socket_timeout':     d.config('timeout', extr.timeout)
		'nocheckcertificate': v(!d.config('verify', extr.verify).truthy())
		'proxy':              if 'http' in d.proxies { v(d.proxies['http']) } else { value.none_ }
		'ignoreerrors':       v(true)
	})

	d.forward_cookies = d.config('forward-cookies', v(true)).truthy()
	d.progress = d.config('progress', v(3.0))
	d.outtmpl = d.config('outtmpl')

	d.report_progress = python.keep(value.func('progress', fn [d] (args []Value) !Value {
		total := if args[0].is_none() { i64(-1) } else { args[0].int() }
		d.out.progress(total, args[1].int(), args[2].int())!
		return value.none_
	}))
	d.report_error = python.keep(value.func('error', fn [mut d] (args []Value) !Value {
		d.error_ = args[0].str()
		return value.none_
	}))
	return d
}

// tries is self.retries+1.
fn (d &YoutubeDLDownloader) tries() Value {
	return if d.retries.is_float() { v(d.retries.f64() + 1) } else { v(d.retries.int() + 1) }
}

pub fn (mut d YoutubeDLDownloader) download(url string, mut pathfmt path.PathFormat) !bool {
	if d.unavailable {
		return false
	}
	kwdict := pathfmt.kwdict
	mut tries := 0
	mut info := &youtube_dl.InfoDict(unsafe { nil })

	kwdict.set('_mtime_http', value.none_)
	mut instance := ytdl_object[youtube_dl.YoutubeDL](kwdict.pop('_ytdl_instance'))
	from_extractor := !isnil(instance)
	defer {
		if !from_extractor && !isnil(info) {
			info.release() or {}
		}
	}
	if from_extractor {
		// 'ytdl' extractor
		d.prepare(mut instance)!
		info = ytdl_object[youtube_dl.InfoDict](kwdict.pop('_ytdl_info_dict'))
	} else {
		// other extractors
		instance = d.ytdl_instance
		if isnil(instance) {
			instance = d.construct(kwdict.get('_ytdl_params')) or {
				if d.unavailable {
					d.log.traceback(err)
					interrupt.check()!
					return false
				}
				return err
			}
		}

		if d.forward_cookies {
			module_name := instance.attr('__module__') or { value.none_ }
			d.log.debug('Forwarding cookies to ${module_name}')
			instance.set_cookies(d.session.cookies.all())!
		}

		for {
			if downloader.flagged()! {
				return true
			}

			tries++
			d.error_ = none
			mut raised := ?IError(none)
			mut info_dict := value.none_
			if x := d.extract(instance, url[5..], kwdict) {
				info_dict = x
			} else {
				raised = err
			}
			match d.outcome(raised, !info_dict.is_none(), "Empty 'info_dict' data", tries)! {
				.success {
					info = youtube_dl.new_info_dict(info_dict)!
					break
				}
				.again {}
				.failure {
					return false
				}
			}
		}
	}

	extra := kwdict.get('_ytdl_extra')
	if extra.truthy() {
		info.data.update(extra)
	}

	for {
		if downloader.flagged()! {
			return true
		}

		tries++
		d.error_ = none
		mut raised := ?IError(none)
		mut success := false
		if x := d.download_info(instance, mut pathfmt, mut info) {
			success = x
		} else {
			raised = err
		}
		match d.outcome(raised, success, 'Error', tries)! {
			.success { break }
			.again {}
			.failure { return false }
		}
	}
	return true
}

// ytdl_object is the object of V in the metadata, or nil.
fn ytdl_object[T](x Value) &T {
	if n := x.as_native() {
		if n is T {
			return n
		}
	}
	return unsafe { nil }
}

enum Outcome {
	success
	again
	failure
}

// outcome logs why a try was not successful, and tells what comes next.
fn (d &YoutubeDLDownloader) outcome(raised ?IError, success bool, otherwise string, tries int) !Outcome {
	mut msg := otherwise
	if err := raised {
		if is_base_exception(err) {
			return err
		}
		d.log.traceback(err)
		msg = '${exception.name(err)}: ${err.msg()}'
		if is_builtin(err) {
			d.log.error(msg)
			interrupt.check()!
			return .failure
		}
	} else if error_ := d.error_ {
		msg = error_
	} else if success {
		return .success
	}

	d.log.error('${msg} (${tries}/${d.tries()})')
	interrupt.check()!
	return if f64(tries) > d.retries.to_f64()! { .failure } else { .again }
}

// is_base_exception tells whether `except Exception` does not catch an error.
fn is_base_exception(err IError) bool {
	return err is exception.Exit || exception.name(err) in ['KeyboardInterrupt', 'GeneratorExit']
}

// is_builtin tells whether the class of an error is one of Python's own.
fn is_builtin(err IError) bool {
	if err is value.PyError {
		return err.package == ''
	}
	return exception.get(err) == none
}

// construct makes the instance for the files of other extractors.
fn (mut d YoutubeDLDownloader) construct(params Value) !&youtube_dl.YoutubeDL {
	log := d.log
	mut reported := false
	mut reported_ref := &reported
	module_ := python.Module{call('import_module', d.config('module'), value.func('error', fn [log, mut reported_ref] (args []Value) !Value {
		log.error(args[0].str())
		interrupt.check()!
		unsafe {
			*reported_ref = true
		}
		return value.none_
	})) or {
		d.unavailable = reported
		return err
	}}

	version := version_of(module_) or { v('') }
	d.log.debug('Using ${module_.object} version ${version}')

	base := d.DownloaderBase
	mut instance := youtube_dl.construct(module_,
		config:      fn [base] (key string) ?Value {
			return base.config_opt(key)
		}
		log:         d.log
		user_opts:   d.ytdl_opts
		system_opts: params
	)!
	d.ytdl_instance = instance
	d.ytdl_pp = module_.get('postprocessor')!
	if d.outtmpl == v('default') {
		d.outtmpl = module_.get('DEFAULT_OUTTMPL')!
	}
	d.prepare(mut instance)!
	return instance
}

fn version_of(module_ python.Module) !Value {
	return python.Module{module_.get('version')!}.get('__version__')!
}

fn (mut d YoutubeDLDownloader) prepare(mut instance youtube_dl.YoutubeDL) ! {
	if !instance.initialize {
		return
	}

	instance.initialize = false
	if rate := instance.rate {
		d.rate_dyn = rate
	}
	call('prepare', instance.object, d.progress, d.report_progress, d.report_error)!
}

// extract gets the information about a URL, or about what the metadata has of a manifest.
fn (d &YoutubeDLDownloader) extract(instance &youtube_dl.YoutubeDL, url string, kwdict Value) !Value {
	if kwdict.get('_ytdl_manifest').is_none() {
		return call('extract_url', instance.object, v(url))!
	}
	manifest := new_dict()
	for key, x in kwdict.items() {
		if key.starts_with('_ytdl_manifest') {
			manifest.set(key, x)
		}
	}
	return call('extract_manifest', instance.object, v(url), manifest, d.ytdl_pp)!
}

fn (mut d YoutubeDLDownloader) download_info(instance &youtube_dl.YoutubeDL, mut pathfmt path.PathFormat, mut info youtube_dl.InfoDict) !bool {
	if !info.data.has('entries') {
		return d.download_video(instance, mut pathfmt, mut info)!
	}
	index := pathfmt.kwdict.get('_ytdl_index')
	if index.is_none() {
		return d.download_playlist(instance, mut pathfmt, mut info)!
	}
	mut entry := youtube_dl.new_info_dict(call('entry', info.object, index)!)!
	defer {
		entry.release() or {}
	}
	return d.download_video(instance, mut pathfmt, mut entry)!
}

fn (mut d YoutubeDLDownloader) download_video(instance &youtube_dl.YoutubeDL, mut pathfmt path.PathFormat, mut info youtube_dl.InfoDict) !bool {
	info_dict := info.data
	kwdict := pathfmt.kwdict
	if info_dict.has('url') {
		x := info_dict.get('url')
		url := if x.is_str() { x.s } else { '' }
		if kwdict.has('filename') {
			kwdict.set('extension', text.ext_from_url(url))
		} else {
			text.nameext_from_url(url, kwdict)
		}
	}

	formats := info_dict.get('requested_formats')
	if formats.truthy() && !compatible_formats(formats)! {
		info_dict.set('ext', 'mkv')
	} else if !info_dict.has('ext') {
		info_dict.set('ext', first_ext(info_dict) or {
			if value.error_name(err) !in ['KeyError', 'IndexError'] {
				return err
			}
			v('mp4')
		})
	}

	if d.outtmpl.truthy() {
		call('set_outtmpl', instance.object, d.outtmpl)!
		filename := with_info('prepare_filename', instance, mut info)!.str()
		pathfmt.filename = filename
		pathfmt.extension = info_dict.at('ext')!.str()
		pathfmt.path = pathfmt.directory + filename
		pathfmt.realpath = pathfmt.realdirectory + filename
		pathfmt.temppath = pathfmt.realpath
	} else if info_dict.at('ext')! != v('ytdl') {
		pathfmt.set_extension(info_dict.at('ext')!.str())
		pathfmt.build_path()!
	}

	if pathfmt.exists()! {
		pathfmt.temppath = ''
		return true
	}

	// static ratelimits are set in youtube_dl.construct
	d.set_ratelimit(instance)!

	d.out.start(pathfmt.path)!
	mut outtmpl := ''
	if d.part {
		kwdict.set('extension', pathfmt.prefix)
		filename := pathfmt.build_filename(kwdict)!
		kwdict.set('extension', info_dict.at('ext')!)
		mut full := pathfmt.realdirectory + filename
		if partdir := d.partdir {
			if partdir.conditional {
				return value.new_error('TypeError', 'expected str, bytes or os.PathLike object, not list')
			}
			full = util.join_path(partdir.directory, filename)
		}
		outtmpl = full.replace('%', '%%') + '%(ext)s'
	} else {
		outtmpl = pathfmt.realpath.replace('%', '%%')
	}

	call('set_outtmpl', instance.object, v(outtmpl))!
	with_info('process_info', instance, mut info)!
	filepath := info_dict.get('filepath')
	pathfmt.temppath = if filepath.truthy() {
		filepath.str()
	} else {
		info_dict.at('_filename')!.str()
	}
	return true
}

fn first_ext(info_dict Value) !Value {
	return info_dict.at('formats')!.idx(0)!.at('ext')!
}

fn (mut d YoutubeDLDownloader) download_playlist(instance &youtube_dl.YoutubeDL, mut pathfmt path.PathFormat, mut info youtube_dl.InfoDict) !bool {
	pathfmt.kwdict.set('extension', pathfmt.prefix)
	filename := pathfmt.build_filename(pathfmt.kwdict)!
	pathfmt.kwdict.set('extension', if pathfmt.extension == '' {
		value.none_
	} else {
		v(pathfmt.extension)
	})
	full := pathfmt.realdirectory + filename
	call('set_outtmpl', instance.object, v(full.replace('%', '%%') +
		'%(playlist_index)s.%(ext)s'))!

	mut status := false
	entries := call('entries', info.object)!
	defer {
		python.release(entries) or {}
	}
	for {
		entry := entries.next() or {
			if value.error_name(err) == 'StopIteration' {
				break
			}
			return err
		}
		d.set_ratelimit(instance)!
		if _ := call('process_info', instance.object, entry) {
			status = true
		} else {
			if is_base_exception(err) {
				return err
			}
			d.log.traceback(err)
			d.log.error('${exception.name(err)}: ${err.msg()}')
			interrupt.check()!
		}
		python.release(entry)!
	}
	return status
}

fn (d &YoutubeDLDownloader) set_ratelimit(instance &youtube_dl.YoutubeDL) ! {
	if rate := d.rate_dyn {
		call('set_ratelimit', instance.object, v(i64(rate.get())))!
	}
}

// with_info calls a function that changes the dict of youtube-dl.
fn with_info(name string, instance &youtube_dl.YoutubeDL, mut info youtube_dl.InfoDict) !Value {
	info.push()!
	result := call(name, instance.object, info.object) or {
		failure := err
		info.pull()!
		return failure
	}
	info.pull()!
	return result
}

// compatible_formats returns true if 'formats' are compatible for merge.
fn compatible_formats(formats Value) !bool {
	video_ext := formats.idx(0)!.get('ext')
	audio_ext := formats.idx(1)!.get('ext')

	if video_ext == v('webm') && audio_ext == v('webm') {
		return true
	}

	exts := ['mp3', 'mp4', 'm4a', 'm4p', 'm4b', 'm4r', 'm4v', 'ismv', 'isma']
	return video_ext.str() in exts && audio_ext.str() in exts
}
