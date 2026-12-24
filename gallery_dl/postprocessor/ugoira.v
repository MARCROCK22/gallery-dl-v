// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

module postprocessor

import gallery_dl.exception
import gallery_dl.expr
import gallery_dl.hooks
import gallery_dl.interrupt
import gallery_dl.output
import gallery_dl.path
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, dict, new_error, new_list, v }
import gallery_dl.zipfile
import math
import os
import rand

enum Demuxer {
	concat
	image2
	mkvmerge
	archive
}

// UgoiraPP converts Pixiv Ugoira to WebM.
@[heap]
struct UgoiraPP {
	Common
	args          Value
	twopass       bool
	output        Value
	repeat        bool
	metadata      Value
	mtime         bool
	mkvm_args     Value
	mkvm_mtime    bool
	mkvm_output   bool
	mkvm_metadata bool
	skip          bool
	ffmpeg        string
	mkvmerge      string
mut:
	delete        bool
	uniform       bool
	convert_zip   bool
	convert_files bool
	demuxer       Demuxer
	extension     string
	rate          ?Value // the option 'framerate', unless it is 'auto' or 'uniform'
	prevent_odd   bool
	args_pp       []Value
	frames        Value
	files         Value
	zip_source    bool
	zip_ext       string
	realpath      string
}

fn new_ugoira(mut job hooks.Job, options Value) !PostProcessor {
	ffmpeg := options.get('ffmpeg-location')
	mkvmerge := options.get('mkvmerge-location')
	mut p := &UgoiraPP{
		Common:        new_common(job, 'ugoira')
		args:          options.get('ffmpeg-args').or_(new_list())
		twopass:       options.get('ffmpeg-twopass').truthy()
		output:        options.get_or('ffmpeg-output', 'error')
		delete:        !options.get('keep-files').truthy()
		repeat:        options.get_or('repeat-last-frame', true).truthy()
		metadata:      options.get_or('metadata', true)
		mtime:         options.get_or('mtime', true).truthy()
		mkvm_args:     options.get('mkvmerge-args').or_(new_list())
		mkvm_mtime:    options.get('mkvmerge-mtime').truthy()
		mkvm_output:   options.get('mkvmerge-output').truthy()
		mkvm_metadata: options.get_or('mkvmerge-metadata', true).truthy()
		skip:          options.get_or('skip', true).truthy()
		ffmpeg:        if ffmpeg.truthy() { expand_path(ffmpeg)! } else { 'ffmpeg' }
		mkvmerge:      if mkvmerge.truthy() {
			expand_path(mkvmerge)!
		} else {
			'mkvmerge'
		}
	}

	ext := options.get('extension')
	mut mode := options.get('mode').or_(options.get('ffmpeg-demuxer'))
	if mode.is_none() || mode == v('auto') {
		mode = if (ext.is_none() || ext == v('webm') || ext == v('mkv'))
			&& (mkvmerge.truthy() || is_installed('mkvmerge')) {
			v('mkvmerge')
		} else {
			v('concat')
		}
	}

	p.extension = if ext.is_none() { 'webm' } else { ext.str() }
	match true {
		mode == v('mkvmerge') {
			p.demuxer = .mkvmerge
		}
		mode == v('image2') {
			p.demuxer = .image2
		}
		mode == v('archive') {
			p.demuxer = .archive
			if ext.is_none() {
				p.extension = 'zip'
			}
		}
		else {
			p.demuxer = .concat
		}
	}
	p.log.debug('using ${mode} demuxer')
	interrupt.check()!

	rate := options.get_or('framerate', 'auto')
	if rate == v('uniform') {
		p.uniform = true
	} else if rate != v('auto') {
		p.rate = rate
	}

	if options.get_or('libx264-prevent-odd', true).truthy() {
		// get last video-codec argument
		mut vcodec := value.none_
		ffmpeg_args := p.args.iter()!
		for index, x in ffmpeg_args {
			arg, _, stream := text.partition(x.as_str('partition')!, ':')
			if arg == '-vcodec' || (arg in ['-c', '-codec']
				&& (stream == '' || stream.all_before(':') in ['v', 'V'])) {
				if index + 1 >= ffmpeg_args.len {
					return new_error('IndexError', 'list index out of range')
				}
				vcodec = ffmpeg_args[index + 1]
			}
		}
		// use filter when using libx264/5
		p.prevent_odd = vcodec == v('libx264') || vcodec == v('libx265')
			|| (!vcodec.truthy() && p.extension.to_lower() in ['mp4', 'mkv'])
	}

	if p.output.is_str() {
		p.args_pp << [v('-hide_banner'), v('-loglevel'), p.output]
	}
	if p.prevent_odd {
		p.args_pp << [v('-vf'), v('crop=iw-mod(iw\\,2):ih-mod(ih\\,2)')]
	}

	job.register_hooks({
		'prepare': hooks.Callback(fn [mut p] (mut pathfmt path.PathFormat) ! {
			p.prepare(mut pathfmt)!
		})
		'file':    hooks.Callback(fn [mut p] (mut pathfmt path.PathFormat) ! {
			p.convert_from_zip(mut pathfmt)!
		})
		'after':   hooks.Callback(fn [mut p] (mut pathfmt path.PathFormat) ! {
			p.convert_from_files(mut pathfmt)!
		})
	}, options)!
	return p
}

// is_installed is shutil.which(name).
fn is_installed(name string) bool {
	os.find_abs_path_of_executable(name) or { return false }
	return true
}

fn (mut p UgoiraPP) prepare(mut pathfmt path.PathFormat) ! {
	p.convert_zip = false
	p.convert_files = false
	if !pathfmt.kwdict.has('_ugoira_frame_data') {
		p.frames = value.none_
		return
	}

	p.frames = pathfmt.kwdict.get('_ugoira_frame_data')
	index := pathfmt.kwdict.get('_ugoira_frame_index')
	if index.is_none() {
		p.convert_zip = true
		if p.delete {
			pathfmt.set_extension(p.extension)
			pathfmt.build_path()!
		}
	} else {
		pathfmt.build_path()!
		frame := p.frames.idx(int(index.int()))!.copy()
		frame.set('index', index)
		frame.set('path', pathfmt.realpath)
		frame.set('ext', pathfmt.extension)

		if !index.truthy() {
			p.files = value.list([frame])
		} else {
			if p.files.is_none() {
				return new_error('AttributeError', "'UgoiraPP' object has no attribute '_files'")
			}
			p.files.push(frame)
			if p.files.len() >= p.frames.len() {
				p.convert_files = true
			}
		}
	}
}

fn (mut p UgoiraPP) convert_from_zip(mut pathfmt path.PathFormat) ! {
	if !p.convert_zip {
		return
	}
	p.zip_source = true
	ext := pathfmt.extension
	p.zip_ext = ext

	mut tempdir := ''
	if p.demuxer != .archive {
		tempdir = temporary_directory()!
	}
	defer {
		if tempdir != '' {
			os.rmdir_all(tempdir) or {}
		}
	}

	if tempdir != '' {
		extract(pathfmt.temppath, tempdir) or {
			if !is_exception(err) {
				return err
			}
			pathfmt.realpath = pathfmt.temppath
			if util.is_file_not_found(err) {
				return
			}
			p.log.error('${pathfmt.kwdict.get('id')}: Unable to extract frames from ${pathfmt.filename} (${exception.name(err)}: ${err.msg()})')
			interrupt.check()!
			p.log.traceback(err)
			return
		}
	}

	if p.convert(mut pathfmt, tempdir)! {
		if p.delete {
			pathfmt.delete = true
		} else if pathfmt.extension != ext {
			p.log.info(pathfmt.filename)
			interrupt.check()!
			pathfmt.set_extension(ext)
			pathfmt.build_path()!
		}
	}
}

fn extract(filename string, directory string) ! {
	mut zfile := zipfile.open(filename)!
	zfile.extractall(directory) or {
		zfile.close()!
		return err
	}
	zfile.close()!
}

fn (mut p UgoiraPP) convert_from_files(mut pathfmt path.PathFormat) ! {
	if !p.convert_files {
		return
	}
	p.zip_source = false

	tempdir := temporary_directory()!
	defer {
		os.rmdir_all(tempdir) or {}
	}
	for frame in p.files.arr() {
		// update frame filename extension
		name := frame.at('file')!.as_str('partition')!.all_before('.') + '.${frame.at('ext')!}'
		frame.set('file', name)

		// move frame into tempdir
		util.copyfile(frame.at('path')!.str(), tempdir + '/' + name) or {
			p.log.debug('Unable to copy frame ${name} (${exception.name(err)}: ${err.msg()})')
			return
		}
	}

	pathfmt.kwdict.set('num', 0)
	p.frames = p.files
	if p.convert(mut pathfmt, tempdir)! {
		p.log.info(pathfmt.filename)
		interrupt.check()!
		if p.delete {
			p.log.debug('Deleting frames')
			interrupt.check()!
			for frame in p.files.arr() {
				util.remove_file(frame.get('path').str())
			}
		}
	}
}

fn (mut p UgoiraPP) convert(mut pathfmt path.PathFormat, tempdir string) !bool {
	pathfmt.set_extension(p.extension)
	pathfmt.build_path()!
	if p.skip && pathfmt.exists()! {
		return true
	}

	return if p.demuxer == .archive {
		p.convert_to_archive(pathfmt)!
	} else {
		p.convert_to_animation(mut pathfmt, tempdir)!
	}
}

fn (mut p UgoiraPP) convert_to_animation(mut pathfmt path.PathFormat, tempdir string) !bool {
	// process frames and collect command-line arguments
	mut args := match p.demuxer {
		.mkvmerge { p.process_mkvmerge(mut pathfmt, tempdir)! }
		.image2 { p.process_image2(tempdir)! }
		else { p.process_concat(tempdir)! }
	}
	args << p.args_pp
	args << p.args.iter()!

	// ensure target directory exists
	util.makedirs_exist_ok(pathfmt.realdirectory)!

	// invoke ffmpeg
	p.run_programs(mut pathfmt, mut args, tempdir) or {
		if !is_exception(err) {
			return err
		}
		output.stderr_write('\n')!
		text_ := '${exception.name(err)}: ${err.msg()}'
		p.log.error(if is_os_error(err) { 'Unable to invoke FFmpeg (${text_})' } else { text_ })
		interrupt.check()!
		p.log.traceback(err)
		pathfmt.realpath = pathfmt.temppath
		return false
	}
	if p.mtime {
		pathfmt.set_mtime()
	}
	return true
}

fn (mut p UgoiraPP) run_programs(mut pathfmt path.PathFormat, mut args []Value, tempdir string) ! {
	if p.twopass {
		if !p.args.contains('-f') {
			args << [v('-f'), v(p.extension)]
		}
		args << [v('-passlogfile'), v(tempdir + '/ffmpeg2pass'), v('-pass')]
		mut first := args.clone()
		first << [v('1'), v('-y'), v(os.path_devnull)]
		p.exec(first)!
		args << [v('2'), v(pathfmt.realpath)]
		p.exec(args)!
	} else {
		args << v(pathfmt.realpath)
		p.exec(args)!
	}
	if p.demuxer == .mkvmerge {
		p.finalize_mkvmerge(mut pathfmt, tempdir)!
	}
}

fn (mut p UgoiraPP) convert_to_archive(pathfmt &path.PathFormat) !bool {
	frames := p.frames

	mut metaname := ''
	mut framedata := []u8{}
	if p.metadata.truthy() {
		metaname = if p.metadata.is_str() { p.metadata.s } else { 'animation.json' }
		list := new_list()
		for frame in frames.iter()! {
			list.push(dict({
				'file':  frame.at('file')!
				'delay': frame.at('delay')!
			}))
		}
		framedata = util.json_dumps(list).bytes()
	}

	if p.zip_source {
		mut zpath := pathfmt.temppath
		if p.delete {
			p.delete = false
		} else if p.zip_ext != p.extension {
			util.copyfile(zpath, pathfmt.realpath)!
			zpath = pathfmt.realpath
		}

		if p.metadata.truthy() {
			mut zfile := zipfile.open(zpath, mode: 'a')!
			p.add_metadata(mut zfile, metaname, framedata) or {
				zfile.close()!
				return err
			}
			zfile.close()!
		}
	} else {
		mut mtime := []int{}
		if p.mtime {
			mut date := pathfmt.kwdict.at('date_url')!
			if !date.truthy() {
				date = pathfmt.kwdict.at('date')!
			}
			if !date.is_datetime() {
				return new_error('AttributeError', "'${date.type_name()}' object has no attribute 'year'")
			}
			d := date.datetime()
			mtime = [d.year, d.month, d.day, d.hour, d.minute, d.second]
		}
		mut zfile := zipfile.open(pathfmt.realpath, mode: 'w')!
		p.add_files(mut zfile, metaname, framedata, mtime) or {
			zfile.close()!
			return err
		}
		zfile.close()!
	}

	return true
}

fn (p &UgoiraPP) add_metadata(mut zfile zipfile.ZipFile, metaname string, framedata []u8) ! {
	mut zinfo := zipfile.new_info(metaname)!
	if p.mtime {
		first := zfile.infolist()[0] or { return new_error('IndexError', 'list index out of range') }
		zinfo.date_time = first.date_time
	}
	mut fp := zfile.create(zinfo)!
	fp.write(framedata)!
	fp.close()!
}

fn (p &UgoiraPP) add_files(mut zfile zipfile.ZipFile, metaname string, framedata []u8, mtime []int) ! {
	for frame in p.frames.arr() {
		mut zinfo := zipfile.from_file(frame.at('path')!.str(), frame.at('file')!.str())!
		if p.mtime {
			zinfo.date_time = mtime
		}
		add_file(mut zfile, zinfo, frame.get('path').str())!
	}
	if p.metadata.truthy() {
		mut zinfo := zipfile.new_info(metaname)!
		if p.mtime {
			zinfo.date_time = mtime
		}
		mut fp := zfile.create(zinfo)!
		fp.write(framedata)!
		fp.close()!
	}
}

fn add_file(mut zfile zipfile.ZipFile, zinfo &zipfile.ZipInfo, filename string) ! {
	mut src := util.open_file(filename, 'rb')!
	defer {
		src.close()
	}
	mut dst := zfile.create(zinfo)!
	zipfile.copyfileobj(mut src, mut dst)!
	dst.close()!
}

fn (p &UgoiraPP) exec(args []Value) ! {
	p.log.debug(v(args).str())
	interrupt.check()!
	mut child := util.popen(args: arguments(args)!, devnull: !p.output.truthy())!
	retcode := child.wait()!
	if retcode != 0 {
		output.stderr_write('\n')!
		p.log.error('Non-zero exit status when running ${v(args)} (${retcode})')
		interrupt.check()!
		return new_error('ValueError', '')
	}
}

fn (mut p UgoiraPP) process_concat(tempdir string) ![]Value {
	rate_in, rate_out := p.calculate_framerate(p.frames)!
	mut args := [v(p.ffmpeg), v('-f'), v('concat')]
	if rate_in != '' {
		args << [v('-r'), v(rate_in)]
	}
	args << [v('-i'), v(p.write_ffmpeg_concat(tempdir, true)!)]
	if rate_out != '' {
		args << [v('-r'), v(rate_out)]
	}
	return args
}

fn (mut p UgoiraPP) process_image2(tempdir_ string) ![]Value {
	tempdir := tempdir_ + '/'
	frames := p.frames

	// add extra frame if necessary
	if p.repeat && !delay_is_uniform(frames)! {
		last := frames.idx(-1)!
		gcd := delay_gcd(frames)!
		if delay_of(last)! - gcd > 0 {
			last.set('delay', delay_of(last)! - gcd)

			p.log.debug('non-uniform delays; inserting extra frame')
			interrupt.check()!
			last_copy := last.copy()
			frames.push(last_copy)
			name, _, ext := text.rpartition(last_copy.at('file')!.str(), '.')
			last_copy.set('file', '${v(name).to_int()!.int() + 1:06}.${ext}')
			util.copyfile(tempdir + last.get('file').str(), tempdir + last_copy.get('file').str())!
		}
	}

	// adjust frame mtime values
	mut ts := i64(0)
	mut file := ''
	for frame in frames.arr() {
		file = frame.at('file')!.str()
		utime_ns(tempdir + file, ts)!
		ts += delay_of(frame)! * 1000000
	}
	_, _, ext := text.rpartition(file, '.')

	return [
		v(p.ffmpeg),
		v('-f'),
		v('image2'),
		v('-ts_from_file'),
		v('2'),
		v('-pattern_type'),
		v('sequence'),
		v('-i'),
		v(tempdir.replace('%', '%%') + '%06d.' + ext),
	]
}

fn (mut p UgoiraPP) process_mkvmerge(mut pathfmt path.PathFormat, tempdir string) ![]Value {
	p.realpath = pathfmt.realpath
	pathfmt.realpath = '${tempdir}/temp.${p.extension}'

	return [
		v(p.ffmpeg),
		v('-r'),
		v('25'),
		v('-f'),
		v('concat'),
		v('-i'),
		v(p.write_ffmpeg_concat(tempdir, false)!),
	]
}

fn (mut p UgoiraPP) finalize_mkvmerge(mut pathfmt path.PathFormat, tempdir string) ! {
	mut args := [
		v(p.mkvmerge),
		v('-o'),
		v(pathfmt.path), // mkvmerge does not support "raw" paths
		v('--timecodes'),
		v('0:' + p.write_mkvmerge_timecodes(tempdir)!),
	]
	if p.mkvm_mtime {
		date := pathfmt.kwdict.get('date_url').or_(pathfmt.kwdict.get('date'))
		if date.truthy() {
			args << [v('--date'), v(date.str())]
		}
	}
	if !p.mkvm_metadata {
		args << v('--disable-track-statistics-tags')
	}
	if !p.mkvm_output {
		args << v('--quiet')
	}
	if p.extension == 'webm' {
		args << v('--webm')
	}
	args << p.mkvm_args.iter()!
	args << [v('='), v(pathfmt.realpath)]

	pathfmt.realpath = p.realpath
	p.exec(args)!
}

fn (p &UgoiraPP) write_ffmpeg_concat(tempdir string, duration bool) !string {
	mut content := ['ffconcat version 1.0']

	mut last := ''
	for frame in p.frames.iter()! {
		last = "file '${frame.at('file')!}'"
		content << last
		if duration {
			seconds := expr.binary('/', frame.at('delay')!, v(1000))!
			content << 'duration ${seconds}'
		}
	}
	if p.repeat {
		if last == '' {
			return new_error('UnboundLocalError', "local variable 'frame' referenced before assignment")
		}
		content << last
	}
	content << ''

	ffconcat := tempdir + '/ffconcat.txt'
	write_lines(ffconcat, content)!
	return ffconcat
}

fn (p &UgoiraPP) write_mkvmerge_timecodes(tempdir string) !string {
	mut content := ['# timecode format v2']

	mut delay_sum := v(0)
	for frame in p.frames.iter()! {
		content << delay_sum.str()
		delay_sum = expr.binary('+', delay_sum, frame.at('delay')!)!
	}
	content << delay_sum.str()
	content << ''

	timecodes := tempdir + '/timecodes.tc'
	write_lines(timecodes, content)!
	return timecodes
}

fn write_lines(filename string, content []string) ! {
	mut fp := open_text(filename, v('w'), v('utf-8'), value.none_)!
	defer {
		fp.close()
	}
	fp.write(content.join('\n'))!
}

// calculate_framerate returns the rates of the input and of the output, '' for those that ffmpeg
// chooses.
fn (p &UgoiraPP) calculate_framerate(frames Value) !(string, string) {
	if rate := p.rate {
		return '', if rate.truthy() { rate.str() } else { '' }
	}
	if delay_is_uniform(frames)! {
		return '1000/${frames.idx(0)!.at('delay')!}', ''
	}

	if !p.uniform {
		gcd := delay_gcd(frames)!
		if gcd >= 10 {
			return '', '1000/${gcd}'
		}
	}

	return '', ''
}

fn delay_of(frame Value) !i64 {
	delay := frame.at('delay')!
	if !delay.is_int() {
		return new_error('TypeError', "'${delay.type_name()}' object cannot be interpreted as an integer")
	}
	return delay.int()
}

fn delay_gcd(frames Value) !i64 {
	mut result := delay_of(frames.idx(0)!)!
	for f in frames.arr() {
		result = math.gcd(result, delay_of(f)!)
	}
	return result
}

fn delay_is_uniform(frames Value) !bool {
	delay := frames.idx(0)!.at('delay')!
	for f in frames.arr() {
		if f.at('delay')! != delay {
			return false
		}
	}
	return true
}

// utime_error is an OSError without the path, which Python does not have there.
fn utime_error(errno int) IError {
	err := value.os_error(errno, '')
	return new_error(value.error_name(err), err.msg().all_before_last(': '))
}

// temporary_directory is tempfile.mkdtemp().
fn temporary_directory() !string {
	for {
		directory := util.join_path(os.temp_dir(), 'tmp' + rand.string_from_set('abcdefghijklmnopqrstuvwxyz0123456789_', 8))
		os.mkdir(directory, mode: 0o700) or {
			if os.exists(directory) {
				continue
			}
			return value.os_error(err.code(), directory)
		}
		return directory
	}
	return ''
}
