// Copyright 2024-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// The options --update, --update-to and --update-check. The releases are those of this port.
module update

import os
import gallery_dl.exception
import gallery_dl.extractor
import gallery_dl.fs
import gallery_dl.job
import gallery_dl.output
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, v }
import gallery_dl.version

const repos = {
	'stable': 'MARCROCK22/gallery-dl-v'
}

const binaries = {
	'windows': 'gallery-dl.exe'
	'linux':   'gallery-dl.bin'
	'macos':   'gallery-dl_macos'
}

// UpdateJob replaces the program with the one of a release.
@[heap]
pub struct UpdateJob {
	job.DownloadJob
mut:
	newline bool
}

// new_job makes the job for 'latest', 'check', or CHANNEL[@TAG].
pub fn new_job(target string) !&UpdateJob {
	mut j := &UpdateJob{}
	j.setup_downloads(update_extractor(target)!, unsafe { nil })!
	return j
}

fn update_extractor(target string) !extractor.Site {
	cls := &extractor.Class{
		name:     'UpdateExtractor'
		category: 'update'
		root:     'https://github.com'
		pattern:  r'update(?::(.+))?'
		new:      fn () extractor.Site {
			return &UpdateExtractor{}
		}
	}
	return cls.from_url('update:' + target)!
}

pub fn (mut j UpdateJob) run() !int {
	return job.run_job(mut j)!
}

pub fn (mut j UpdateJob) handle_url(url string, kwdict Value) ! {
	log := j.extractor.log
	tag := kwdict.at('tag_name')!.str()
	update, new := is_update(version.version, tag, kwdict.at('_exact')!.truthy())!
	if !update {
		if kwdict.at('_check')!.truthy() {
			j.status |= 1
		}
		log.info('gallery-dl is up to date (${version.version})')
		return
	}

	kwdict.set('tag_name', new)
	if kwdict.at('_check')!.truthy() {
		log.info('A new release is available: ${version.version} -> ${new}')
		return
	}

	log.info('Updating from ${version.version} to ${new}')
	j.replace_program(os.executable(), url)!
}

// replace_program downloads a program to where another one is.
fn (mut j UpdateJob) replace_program(executable string, url string) ! {
	path_old := executable + '.old'

	mut pathfmt := j.pathfmt
	pathfmt.extension = 'new'
	pathfmt.filename = os.file_name(executable)
	pathfmt.temppath = executable + '.new'
	pathfmt.realpath = executable
	pathfmt.path = executable
	pathfmt.realdirectory = os.dir(executable)
	pathfmt.directory = pathfmt.realdirectory

	j.newline = true
	if !j.download(url)! {
		j.status |= 4
		j.error('Failed to download ${url.all_after_last('/')}')
		return
	}

	mut mask := 0o755
	$if !windows {
		if stat := os.stat(executable) {
			mask = int(stat.mode & 0o7777)
		} else {
			j.warning('Unable to get file permission bits')
		}
	}

	fs.replace(executable, path_old) or {
		j.error('Unable to move current executable')
		return
	}

	pathfmt.finalize() or {
		j.error('Unable to overwrite current executable')
		fs.replace(path_old, executable)!
		return
	}

	$if windows {
		// a program that runs cannot be deleted
		mut p := os.new_process(os.getenv_opt('COMSPEC') or { 'cmd.exe' })
		p.set_args(['/c', 'ping 127.0.0.1 -n 5 -w 1000 >nul & del /F "${path_old}"'])
		p.run()
	} $else {
		fs.unlink(path_old) or { j.warning('Unable to delete old executable') }
		os.chmod(executable, mask) or { j.warning('Unable to restore file permission bits') }
	}

	j.out.success(pathfmt.path)!
}

// is_update tells whether a release is a newer version, and what its version is.
fn is_update(local string, tag string, exact bool) !(bool, string) {
	if exact {
		return true, tag
	}
	if !tag.starts_with('v') {
		return !local.ends_with(':' + tag), tag
	}

	new := tag[1..]
	ver, _, dev := text.partition(local, '-')
	mut version_local := numbers(ver)!
	version_remote := numbers(new)!
	if dev != '' {
		version_local[version_local.len - 1] -= 0.5
	}
	for i, number in version_local {
		if i >= version_remote.len || number > version_remote[i] {
			return false, new
		}
		if number < version_remote[i] {
			return true, new
		}
	}
	return version_local.len < version_remote.len, new
}

fn numbers(ver string) ![]f64 {
	mut res := []f64{}
	for part in ver.split('.') {
		res << v(part).to_f64()!
	}
	return res
}

fn (mut j UpdateJob) end_line() {
	if j.newline {
		j.newline = false
		output.stderr_write('\n') or {}
	}
}

fn (mut j UpdateJob) warning(message string) {
	j.end_line()
	j.extractor.log.warning(message)
}

fn (mut j UpdateJob) error(message string) {
	j.end_line()
	j.status |= 1
	j.extractor.log.error(message)
}

// UpdateExtractor finds a release.
struct UpdateExtractor {
	extractor.Extractor
}

fn (mut x UpdateExtractor) items() ! {
	mut tag := 'latest'
	mut check, mut exact := false, false
	mut repo, _, binary := text.partition(version.variant, '/')

	target := x.group(0)
	if target == 'check' {
		check = true
	} else if target != 'latest' {
		channel, sep, name := text.partition(target, '@')
		if sep != '' {
			repo = channel
			tag = name
			exact = true
		} else if channel in repos {
			repo = channel
		} else {
			tag = channel
			exact = true
		}
		if _ := re.re(r'\d\.\d+\.\d+').match_(tag) {
			tag = 'v' + tag
		}
	}

	path_repo := repos[if repo == '' { 'stable' } else { repo }] or {
		return exception.abort("Invalid channel '${repo}'")
	}
	path_tag := if tag == 'latest' { tag } else { 'tags/' + tag }
	mut response := x.request('https://api.github.com/repos/${path_repo}/releases/${path_tag}',
		headers:  value.dict({
			'Accept':               v('application/vnd.github+json')
			'User-Agent':           v(util.useragent_gallerydl)
			'X-GitHub-Api-Version': v('2022-11-28')
		})
		notfound: 'tag'
	)!
	data := response.json()!
	data.set('_check', check)
	data.set('_exact', exact)

	url := '${x.root}/${path_repo}/releases/download/${data.at('tag_name')!}/${binaries[binary]}'
	x.yield_directory(data)!
	x.yield_url(url, data)!
}
