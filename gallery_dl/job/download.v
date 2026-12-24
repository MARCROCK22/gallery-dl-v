module job

import gallery_dl.archive
import gallery_dl.config
import gallery_dl.downloader
import gallery_dl.exception
import gallery_dl.extractor
import gallery_dl.hooks
import gallery_dl.interrupt
import gallery_dl.logging
import gallery_dl.output
import gallery_dl.path
import gallery_dl.postprocessor
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, v }

@[heap]
struct Visited {
mut:
	urls map[string]bool
}

// DownloadJob downloads images into appropriate directory/filename locations.
@[heap]
pub struct DownloadJob {
	Job
pub mut:
	log     &logging.Logger  = unsafe { nil }
	out     &output.Output   = unsafe { nil }
	archive &archive.Archive = unsafe { nil }
	// ctx is what the downloaders and postprocessors see of this job.
	ctx &hooks.Job = unsafe { nil }
mut:
	fallback            bool
	skip_download       bool
	sleep               util.Selection
	sleep_skip          util.Selection
	downloaders         map[string]downloader.Downloader
	unavailable         map[string]bool // the schemes without a downloader
	visited             &Visited = unsafe { nil }
	extractor_filter    ?util.ExtractorFilter
	children            bool = true
	archive_write_file  bool
	archive_write_skip  bool
	archive_write_after bool
	skipcnt             int
	skipmax             int
	skipexc             ?IError
	skipftr             ?util.Filter
	// child makes a job of the same kind for a URL that this job found.
	child fn (site extractor.Site, parent &DownloadJob) !Downloading = child_job
}

// Downloading is a DownloadJob, or a job of a kind that is based on it.
interface Downloading {
	Runner
mut:
	downloads() &DownloadJob
}

// new_download_job makes the job for a URL.
pub fn new_download_job(url string) !&DownloadJob {
	return download_job(extractor.find(url)!, unsafe { nil })!
}

fn child_job(site extractor.Site, parent &DownloadJob) !Downloading {
	return download_job(site, parent)!
}

// download_job makes the job for an extractor. `parent` is nil for one that has none.
pub fn download_job(site extractor.Site, parent &DownloadJob) !&DownloadJob {
	mut j := &DownloadJob{}
	j.setup_downloads(site, parent)!
	return j
}

pub fn (mut j DownloadJob) setup_downloads(site extractor.Site, parent &DownloadJob) ! {
	j.setup(site, if isnil(parent) { unsafe { nil } } else { &parent.Job })!
	j.log = j.get_logger('download')
	j.out = output.select_()!
	j.visited = if isnil(parent) { &Visited{} } else { parent.visited }
	j.ctx = &hooks.Job{
		extractor:  j.extractor
		out:        j.out
		get_logger: fn [j] (name string) &logging.Logger {
			return j.get_logger(name)
		}
		status:     &j.status
		kwdict:     j.kwdict
	}
}

fn (mut j DownloadJob) downloads() &DownloadJob {
	return unsafe { &j }
}

pub fn (mut j DownloadJob) run() !int {
	return run_job(mut j)!
}

// handle_url downloads the resource specified in 'url'.
pub fn (mut j DownloadJob) handle_url(url string, kwdict Value) ! {
	mut pathfmt := j.pathfmt

	// prepare download
	pathfmt.set_filename(kwdict)!

	j.ctx.run('prepare')!

	if j.archived(kwdict)! {
		pathfmt.fix_extension()!
		j.handle_skip()!
		return
	}

	if pathfmt.extension != '' && j.metadata_http == '' {
		pathfmt.build_path()!

		if pathfmt.exists()! {
			j.archive_add(j.archive_write_skip, kwdict)!
			j.handle_skip()!
			return
		}
	}

	if 'prepare-after' in j.ctx.hooks {
		j.ctx.run('prepare-after')!

		if kwdict.pop('_file_recheck').truthy() && pathfmt.exists()! {
			j.archive_add(j.archive_write_skip, kwdict)!
			j.handle_skip()!
			return
		}
	}

	if j.sleep.set {
		j.extractor.sleep(j.sleep.get(), 'download')
	}

	// download from URL
	last_url, success := j.download_any(url, kwdict)!
	if !success {
		j.download_failed(last_url)!
		return
	}

	if pathfmt.temppath == '' {
		j.archive_add(j.archive_write_skip, kwdict)!
		j.handle_skip()!
		return
	}

	// run postprocessors
	j.ctx.run('file')!

	// process download flag
	mut flags := util.flags()
	if !flags.download.is_none() {
		flags.download = value.none_
		j.download_failed(last_url)!
		return
	}

	// download succeeded
	pathfmt.finalize()!
	j.out.success(pathfmt.path)!
	j.skipcnt = 0
	j.archive_add(j.archive_write_file, kwdict)!
	j.ctx.run('after')!
	j.archive_add(j.archive_write_after, kwdict)!
}

fn (mut j DownloadJob) archived(kwdict Value) !bool {
	return !isnil(j.archive) && j.archive.check(kwdict)!
}

fn (mut j DownloadJob) archive_add(enabled bool, kwdict Value) ! {
	if !isnil(j.archive) && enabled {
		j.archive.add(kwdict)!
	}
}

fn (mut j DownloadJob) download_failed(url string) ! {
	j.status |= 4
	j.log.error('Failed to download ${if j.pathfmt.filename == '' {
		url
	} else {
		j.pathfmt.filename
	}}')
	j.ctx.run('error')!
}

// download_any downloads a URL, or one of its fallback URLs. It returns the last one that it tried.
fn (mut j DownloadJob) download_any(url string, kwdict Value) !(string, bool) {
	mut last := url
	ok := j.download_or_fallback(url, kwdict, mut &last) or {
		if exception.is_a(err, .stop_download) {
			return last, false
		}
		return err
	}
	return last, ok
}

fn (mut j DownloadJob) download_or_fallback(url string, kwdict Value, mut last &string) !bool {
	if j.download(url)! {
		return true
	}
	if !j.fallback {
		return false
	}
	// use fallback URLs if available/enabled
	next := fallback_urls(kwdict.get('_fallback'))!
	for num := 1; true; num++ {
		fallback_url := next() or {
			value.stopped(err)!
			return false
		}
		unsafe {
			*last = fallback_url
		}
		util.remove_file(j.pathfmt.temppath)
		j.log.info('Trying fallback URL #${num}')
		interrupt.check()!
		if j.download(fallback_url)! {
			return true
		}
	}
	return false
}

// fallback_urls are the URLs of '_fallback', one after the other: a list, a generator, or a function
// that makes one of them when the first URL is needed.
fn fallback_urls(x Value) !fn () !string {
	mut source := x
	if source.is_func() {
		source = source.call()!
	}
	if !source.truthy() {
		return fn () !string {
			return value.stop_iteration()
		}
	}
	if source.kind == .iterator {
		return fn [source] () !string {
			return source.next()!.str()
		}
	}
	urls := source.iter()!
	mut pos := 0
	return fn [urls, mut pos] () !string {
		url := urls[pos] or { return value.stop_iteration() }
		pos++
		return url.str()
	}
}

// handle_directory sets and creates the target directory for downloads.
pub fn (mut j DownloadJob) handle_directory(kwdict Value) ! {
	if isnil(j.pathfmt) {
		j.initialize(kwdict)!
	} else {
		j.ctx.run('post-after')!
		mut flags := util.flags()
		if !flags.post.is_none() {
			flags.process('post')!
		}
		j.pathfmt.set_directory(kwdict)!
	}
	j.ctx.run('post')!
}

pub fn (mut j DownloadJob) handle_queue(url string, kwdict Value) ! {
	if url in j.visited.urls {
		return
	}
	j.visited.urls[url] = true

	if 'child' in j.ctx.hooks {
		j.pathfmt.kwdict = kwdict
		j.ctx.run('child')!
	}

	site, mut found := child_site(url, kwdict)!
	if found && !kwdict.get('_extractor').truthy() {
		found = j.allows(site)
	}
	if !found {
		j.write_unsupported(url)
	} else if j.children {
		j.run_child(site, url, kwdict)!
	}

	if 'child-after' in j.ctx.hooks {
		j.pathfmt.kwdict = kwdict
		j.ctx.run('child-after')!
	}
}

// allows tells whether the options "whitelist" and "blacklist" allow a child extractor.
fn (mut j DownloadJob) allows(site_ extractor.Site) bool {
	mut site := site_
	filter := j.extractor_filter or {
		made := j.build_extractor_filter()
		j.extractor_filter = made
		made
	}
	return filter(site.base().names())
}

fn (mut j DownloadJob) run_child(site_ extractor.Site, url string, kwdict Value) ! {
	mut site := site_
	mut extr := site.base()
	pextr := j.extractor
	mut job := j.child(site, j)!
	mut child := job.downloads()
	parent := pextr.config('parent', v(pextr.parent))

	if !isnil(j.pathfmt) && pextr.config('parent-directory', parent).truthy() {
		extr.parentdir = j.pathfmt.directory
	} else {
		extr.parentdir = pextr.parentdir
	}

	metadata := pextr.config2('parent-metadata', 'metadata-parent', parent.or_(v('_parent')))
	if metadata.truthy() {
		if metadata.is_str() {
			data := j.kwdict.copy()
			if kwdict.truthy() {
				data.update(kwdict)
			}
			child.kwdict.set(metadata.s, data)
		} else {
			if j.kwdict.truthy() {
				child.kwdict.update(j.kwdict)
			}
			if kwdict.truthy() {
				child.kwdict.update(kwdict)
				if kwdict.has('_extractor') {
					child.kwdict.delete('_extractor')
				}
			}
		}
	}

	if pextr.config('parent-session', parent).truthy() {
		extr.session = pextr.session
	}

	share_skips := pextr.config('parent-skip', parent).truthy()
	for {
		if share_skips {
			child.skipcnt = j.skipcnt
		}
		status := job.run() or {
			if exception.is_a(err, .restart) {
				continue
			}
			return err
		}
		if share_skips {
			j.skipcnt = child.skipcnt
		}
		if status != 0 {
			j.status |= status
			// not FormatError or OSError
			if status & 95 != 0 && kwdict.has('_fallback') && j.fallback {
				j.download_instead(kwdict)!
			}
		}
		return
	}
}

// download_instead downloads the first fallback URL of a child extractor that failed.
fn (mut j DownloadJob) download_instead(kwdict Value) ! {
	next := fallback_urls(kwdict.get('_fallback'))!
	kwdict.set('_fallback', value.iterator('generator', fn [next] () !Value {
		return v(next()!)
	}))
	url := next() or {
		value.stopped(err)!
		return
	}
	j.extractor.log.info('Downloading fallback URL')
	interrupt.check()!
	text.nameext_from_url(url, kwdict)
	filename := kwdict.get('filename').str()
	if filename.starts_with('HLS') || filename.starts_with('DASH') {
		parts := url.split('/')
		kwdict.set('filename', parts[parts.len - 2] or { '' })
	}
	if url.starts_with('ytdl:') {
		kwdict.set('extension', 'mp4')
	}
	j.handle_url(url, kwdict)!
}

pub fn (mut j DownloadJob) handle_finalize() ! {
	if !isnil(j.archive) {
		if j.status == 0 {
			j.archive.finalize()!
		}
		j.archive.close()
	}

	if !isnil(j.pathfmt) {
		j.ctx.run('post-after')!
		j.extractor.cookies_store()
		j.ctx.run(if j.status != 0 { 'finalize-error' } else { 'finalize-success' })!
		j.ctx.run('finalize')!
	}
}

fn (mut j DownloadJob) handle_skip() ! {
	j.ctx.run('skip')!
	j.out.skip(j.pathfmt.path)!

	if exc := j.skipexc {
		mut counts := true
		if filter := j.skipftr {
			counts = filter(j.pathfmt.kwdict)!
		}
		if counts {
			j.skipcnt++
			if j.skipcnt >= j.skipmax {
				return exc
			}
		}
	}

	if j.sleep_skip.set {
		j.extractor.sleep(j.sleep_skip.get(), 'skip')
	}
}

// download downloads 'url'.
pub fn (mut j DownloadJob) download(url string) !bool {
	if j.skip_download {
		return j.pathfmt.fix_extension()!
	}
	i := url.index(':') or { url.len - 1 }
	scheme := if i > 0 { url[..i] } else { '' }
	mut loader, found := j.get_downloader(scheme)!
	if !found {
		j.write_unsupported(url)
		return false
	}
	return loader.download(url, mut j.pathfmt) or {
		if !is_os_error(err) || is_no_space(err) {
			return err
		}
		j.log.warning('${exception.name(err)}: ${err.msg()}')
		interrupt.check()!
		return false
	}
}

// get_downloader returns a downloader suitable for 'scheme'.
fn (mut j DownloadJob) get_downloader(scheme string) !(downloader.Downloader, bool) {
	if known := j.downloaders[scheme] {
		return known, true
	}
	if scheme in j.unavailable {
		return NoDownloader{}, false
	}

	mut schemes := [scheme]
	if cls := downloader.find(scheme) {
		if cls.scheme == 'http' {
			schemes = ['http', 'https']
		}
		if config.get(['downloader', cls.scheme], 'enabled', v(true)).truthy() {
			instance := cls.new(mut j.ctx)!
			for name in schemes {
				j.downloaders[name] = instance
			}
			return instance, true
		}
	}
	j.log.error("'${scheme}:' URLs are not supported/enabled")
	interrupt.check()!
	for name in schemes {
		j.unavailable[name] = true
	}
	return NoDownloader{}, false
}

struct NoDownloader {}

fn (mut n NoDownloader) download(url string, mut pathfmt path.PathFormat) !bool {
	return false
}

// initialize initializes PathFormat, postprocessors, archive, options, etc.
pub fn (mut j DownloadJob) initialize(kwdict Value) ! {
	mut extr := j.extractor

	mut pathfmt := path.new_path_format(extr)!
	j.pathfmt = pathfmt
	j.ctx.pathfmt = pathfmt
	if !kwdict.is_none() {
		pathfmt.set_directory(kwdict)!
	}

	j.sleep = util.build_duration_func(extr.config('sleep', v(extr.download_interval)))!
	j.sleep_skip = util.build_duration_func(extr.config('sleep-skip'))!
	j.fallback = extr.config('fallback', v(true)).truthy()
	// do nothing and always return true
	j.skip_download = !extr.config('download', v(true)).truthy()
	j.children = extr.config('children', v(true)).truthy()

	archive_path := extr.config('archive')
	if archive_path.truthy() {
		j.open_archive(archive_path)!
	}

	skip := extr.config('skip', v(true))
	if skip.truthy() {
		j.skipexc = none
		if skip == v('enumerate') {
			pathfmt.enumerate = true
		} else if skip.is_str() {
			kind, _, rest := text.partition(skip.s, ':')
			mut smax := rest
			if kind == 'abort' {
				max, _, target := text.partition(rest, ':')
				smax = max
				j.skipexc = exception.stop(target)
			} else if kind == 'terminate' {
				j.skipexc = exception.terminate()
			} else if kind == 'exit' {
				j.skipexc = exception.exit(0)
			}
			j.skipmax = int(text.parse_int(v(smax)))

			skip_filter := extr.config('skip-filter')
			if skip_filter.truthy() {
				j.skipftr = util.compile_filter(skip_filter)!
			}
		}
	} else {
		pathfmt.overwrite = true
		if !isnil(j.archive) {
			j.archive.ignore = true
		}
	}

	if extr.config('postprocess', v(true)).truthy() {
		j.init_postprocessors(extr.config_accumulate('postprocessors'))!
	}
}

fn (mut j DownloadJob) open_archive(location Value) ! {
	extr := j.extractor
	table := extr.config('archive-table')
	prefix := extr.config('archive-prefix').or_none(v(if table.is_none() {
		extr.category
	} else {
		''
	}))
	format := extr.config('archive-format').or_none(v(extr.archive_fmt))

	j.archive = archive.connect(location, prefix, format,
		table:   table
		mode:    extr.config('archive-mode')
		reuse:   extr.config('archive-reuse').truthy()
		pragma:  extr.config('archive-pragma')
		pathfmt: j.pathfmt
	) or {
		extr.log.warning("Failed to open download archive at '${location}' (${exception.name(err)}: ${err.msg()})")
		interrupt.check()!
		return
	}
	extr.log.debug("Using download archive '${location}'")
	interrupt.check()!

	mut events := extr.config('archive-event')
	if events.is_none() {
		j.archive_write_file = true
	} else {
		if events.is_str() {
			events = v(events.s.split(','))
		}
		j.archive_write_file = events.contains('file')
		j.archive_write_skip = events.contains('skip')
		j.archive_write_after = events.contains('after')
	}
}

fn (mut j DownloadJob) init_postprocessors(postprocessors []Value) ! {
	if postprocessors.len == 0 {
		return
	}
	extr := j.extractor
	log := j.get_logger('postprocessor')
	conf := config.get([]string{}, 'postprocessor').or_(value.new_dict())
	opts := extr.config('postprocessor-options')
	mut active := []string{}

	for entry in postprocessors {
		mut options := entry
		if options.is_str() {
			options = conf.get(entry.s).or_(value.dict({
				'name': entry
			}))
		} else if options.has('type') {
			typ := options.get('type').str()
			if conf.has(typ) {
				merged := conf.get(typ).copy()
				merged.update(options)
				options = merged
			}
			if !options.has('name') {
				options.set('name', typ)
			}
		}
		if opts.truthy() {
			options = options.copy()
			options.update(opts)
		}

		whitelist := options.get('whitelist')
		categories := whitelist.or_none(options.get('blacklist'))
		if categories.truthy()
			&& !util.build_extractor_filter(categories, whitelist: !whitelist.is_none())(extr.names()) {
			continue
		}

		mut name := options.get_or('name', '').str()
		if !options.has('__init__') {
			name = split_name(options, name, '@', 'event')
			name = split_name(options, name, '/', 'mode')
			options.set('__init__', value.none_)
		}

		new_postprocessor := postprocessor.find(name) or {
			log.warning("module '${name}' not found")
			interrupt.check()!
			continue
		}
		pp := new_postprocessor(mut j.ctx, options) or {
			log.traceback(err)
			log.error("'${name}' initialization failed:  ${exception.name(err)}: ${err.msg()}")
			interrupt.check()!
			continue
		}
		active << pp.repr()
	}

	if active.len > 0 {
		extr.log.debug('Active postprocessor modules: [${active.join(', ')}]')
		j.ctx.run('init')!
	}
}

// split_name takes the event or the mode from the end of a postprocessor's name: 'zip/safe@post'.
fn split_name(options Value, full string, sep string, option string) string {
	name, found, val := text.rpartition(full, sep)
	if found == '' {
		return full
	}
	options.set('name', name)
	if !options.has(option) {
		options.set(option, val)
	}
	return name
}

fn (j &DownloadJob) build_extractor_filter() util.ExtractorFilter {
	whitelist := j.extractor.config('whitelist')
	if !whitelist.is_none() {
		return util.build_extractor_filter(whitelist, whitelist: true)
	}
	blacklist := j.extractor.config('blacklist').or_none(v([j.extractor.category]))
	return util.build_extractor_filter(blacklist, special: util.special_extractors)
}

// --------------------------------------------------------------------

// SimulationJob simulates the extraction process without downloading anything.
@[heap]
pub struct SimulationJob {
	DownloadJob
}

pub fn new_simulation_job(url string) !&SimulationJob {
	return simulation_job(extractor.find(url)!, unsafe { nil })!
}

pub fn simulation_job(site extractor.Site, parent &DownloadJob) !&SimulationJob {
	mut j := &SimulationJob{}
	j.setup_downloads(site, parent)!
	j.child = fn (site extractor.Site, parent &DownloadJob) !Downloading {
		return simulation_job(site, parent)!
	}
	return j
}

pub fn (mut j SimulationJob) run() !int {
	return run_job(mut j)!
}

pub fn (mut j SimulationJob) handle_url(url string, kwdict Value) ! {
	ext := kwdict.at('extension')!.or_(v('jpg')).str()
	kwdict.set('extension', j.pathfmt.extension_map(ext, ext))
	if j.sleep.set {
		j.extractor.sleep(j.sleep.get(), 'download')
	}
	j.out.skip(j.pathfmt.build_filename(kwdict)!)!
}

pub fn (mut j SimulationJob) handle_directory(kwdict Value) ! {
	if isnil(j.pathfmt) {
		j.initialize(value.none_)!
	}
}

// is_no_space tells whether the disk is full: errno.ENOSPC.
fn is_no_space(err IError) bool {
	return err.code() == 28 || err.msg().starts_with('[Errno 28]')
}
