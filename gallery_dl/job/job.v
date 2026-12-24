// Copyright 2015-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Jobs: what is done with the messages of an extractor.
//
// The struct of every kind of job embeds Job, and has the methods that upstream's class has: it is a
// Runner. The functions that call these methods (run_job, dispatch) take the Runner.
module job

import gallery_dl.actions
import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor
import gallery_dl.formatter
import gallery_dl.http
import gallery_dl.interrupt
import gallery_dl.logging
import gallery_dl.path
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, v }
import gallery_dl.version

// Runner is a job of any kind.
pub interface Runner {
mut:
	base() &Job
	handle_url(url string, kwdict Value) !
	handle_directory(kwdict Value) !
	handle_queue(url string, kwdict Value) !
	handle_finalize() !
	// initialize makes what a job needs for downloads. `kwdict` can be None.
	initialize(kwdict Value) !
	// run executes the job. Its result is the exit status.
	run() !int
}

struct Generated {
	key string
	fmt &formatter.Formatter
}

// Job is the state that all kinds have.
@[heap]
pub struct Job {
pub mut:
	site      extractor.Site
	extractor &extractor.Extractor = unsafe { nil }
	pathfmt   &path.PathFormat     = unsafe { nil }
	status    int
	kwdict    Value = value.new_dict()
	parents   []string
mut:
	kwdict_eval   []Generated
	metadata_url  string
	metadata_http string
	logger_extra  map[string]Value
	// what log messages do besides being logged (the option 'actions')
	actions ?actions.Actions
	// ulog gets the URLs without an extractor
	ulog       &logging.Logger = unsafe { nil }
	async_mode bool
	pred_url   util.Predicate = no_predicate
	pred_post  util.Predicate = no_predicate
	pred_queue util.Predicate = no_predicate
}

fn no_predicate(url string, kwdict Value) !bool {
	return true
}

@[heap]
struct Shared {
mut:
	ulog &logging.Logger = unsafe { nil }
}

const shared_ = &Shared{}

// set_unsupported_logger sets the logger that gets the URLs without an extractor: Job.ulog.
pub fn set_unsupported_logger(log &logging.Logger) {
	mut s := unsafe { shared_ }
	s.ulog = unsafe { log }
}

// setup is Job.__init__(). `parent` is nil for the job of a URL that the user gave.
fn (mut j Job) setup(site extractor.Site, parent &Job) ! {
	j.site = site
	mut extr := j.site.base()
	j.extractor = extr
	j.build_config_path(parent)

	j.async_mode = extr.config('async', v(extr.async_mode)).truthy()

	actionspec := extr.config('actions')
	if actionspec.truthy() {
		j.actions = actions.parse_logging(actionspec)!
	}

	path_proxy := value.native(&PathfmtProxy{
		job: j
	})
	extractor_object := value.native(&ExtractorObject{
		x: extr
	})
	j.logger_extra = {
		'job':       value.native(&JobObject{
			job: j
		})
		'extractor': extractor_object
		'path':      path_proxy
		'keywords':  value.native(&KwdictProxy{
			job: j
		})
	}
	extr.log = j.wrap_logger(extr.log)
	extr.log.debug("Using ${extr.name} for '${extr.url}'")
	interrupt.check()!

	if !isnil(shared_.ulog) {
		// upstream does not use the actions for these messages
		j.ulog = shared_.ulog.adapter(j.logger_extra)
	}

	j.metadata_url = option_name(extr.config2('metadata-url', 'url-metadata', v('_url')))
	j.metadata_http = option_name(extr.config2('metadata-http', 'http-metadata'))
	metadata_path := option_name(extr.config2('metadata-path', 'path-metadata', v('_path')))
	metadata_version := option_name(extr.config2('metadata-version', 'version-metadata'))
	metadata_extractor := option_name(extr.config2('metadata-extractor', 'extractor-metadata',
		v('_extr')))

	if metadata_path != '' {
		j.kwdict.set(metadata_path, path_proxy)
	}
	if metadata_extractor != '' {
		j.kwdict.set(metadata_extractor, extractor_object)
	}
	if metadata_version != '' {
		j.kwdict.set(metadata_version, value.dict({
			'version':          v(version.version)
			'is_executable':    v(util.executable)
			'current_git_head': value.none_
		}))
	}
	// user-supplied metadata
	mut kwdict := extr.config('keywords')
	kwdict_global := extr.config('keywords-global')
	if kwdict_global.truthy() {
		kwdict = if kwdict.truthy() { kwdict_global.merge(kwdict) } else { kwdict_global }
	} else if !kwdict.truthy() {
		return
	}

	if extr.config('keywords-eval').truthy() {
		for key, val in kwdict.items() {
			if val.is_str() {
				j.kwdict_eval << Generated{
					key: key
					fmt: formatter.parse(val.s, identity: true)!
				}
			} else {
				j.kwdict.set(key, val)
			}
		}
	} else {
		j.kwdict.update(kwdict)
	}
}

fn option_name(x Value) string {
	return if x.truthy() { x.str() } else { '' }
}

fn (mut j Job) build_config_path(parent &Job) {
	mut extr := j.extractor
	mut cfgpath := [][]string{}

	if !isnil(parent) {
		pextr := parent.extractor
		j.parents = parent.parents.clone()
		if extr.category != pextr.category && extr.category !in parent.parents {
			j.parents << pextr.category
		}

		if pextr.config('category-transfer', v(pextr.categorytransfer)).truthy() {
			extr.category = pextr.category
			extr.subcategory = pextr.subcategory
			extr.cfgpath = pextr.cfgpath
			extr.cfgpaths = pextr.cfgpaths
			return
		}

		if j.parents.len > 0 {
			sub := extr.subcategory
			for category in j.parents {
				cfgpath << ['${category}>${extr.category}', sub]
				cfgpath << ['${category}>*', sub]
			}
			cfgpath << [extr.category, sub]
		}
	}

	if extr.basecategory != '' {
		if cfgpath.len == 0 {
			cfgpath << [extr.category, extr.subcategory]
		}
		if extr.basesubcategory != '' {
			cfgpath << [extr.basesubcategory, extr.subcategory]
		}
		cfgpath << [extr.basecategory, extr.subcategory]
	}

	if cfgpath.len > 0 {
		extr.cfgpaths = cfgpath
	}
}

pub fn (mut j Job) base() &Job {
	return unsafe { &j }
}

pub fn (mut j Job) handle_url(url string, kwdict Value) ! {}

pub fn (mut j Job) handle_directory(kwdict Value) ! {}

pub fn (mut j Job) handle_queue(url string, kwdict Value) ! {}

pub fn (mut j Job) handle_finalize() ! {}

pub fn (mut j Job) initialize(kwdict Value) ! {}

// run_job is Job.run(), which every kind of job has unless it has its own.
pub fn run_job(mut r Runner) !int {
	mut j := r.base()
	mut extr := j.extractor
	log := extr.log

	j.init(mut r)!

	// sleep before extractor start
	sleep := util.build_duration_func(extr.config('sleep-extractor'))!
	if sleep.set {
		extr.sleep(sleep.get(), 'extractor')
		interrupt.check()!
	}

	mut raised := ?IError(none)
	if found := dispatch(mut r) {
		if !found {
			log.info('No results for ${extr.url}')
			interrupt.check() or { raised = err }
		}
	} else {
		j.failed(err, log) or { raised = err }
	}

	if extr.status != 0 {
		j.status |= extr.status
	}
	r.handle_finalize()!
	j.site.finalize(j.status)!

	if err := raised {
		return err
	}
	return j.status
}

// failed is what is done about an error of the extractor or of the job. Its own error is one that has
// to go on to the caller.
fn (mut j Job) failed(err IError, log &logging.Logger) ! {
	extr := j.extractor
	name := exception.name(err)
	if exc := exception.get(err) {
		if exc.kind == .stop {
			if exc.depth > 1 && exc.target != extr.cls.subcategory {
				return &exception.GalleryDLError{
					...exc
					depth: exc.depth - 1
				}
			}
		} else if exc.kind == .abort {
			log.traceback(err)
			log.error(exc.message)
			interrupt.check()!
			j.status |= exc.code()
		} else if exc.kind in [.terminate, .restart] {
			return err
		} else {
			log.error('${name}: ${err.msg()}')
			interrupt.check()!
			log.traceback(err)
			j.status |= exc.code()
		}
	} else if is_os_error(err) {
		log.traceback(err)
		if name == 'JSONDecodeError' {
			log.error('Failed to parse JSON data:  ${name}: ${err.msg()}')
			interrupt.check()!
			j.status |= 1
		} else {
			// regular OSError
			log.error('Unable to download data:  ${name}: ${err.msg()}')
			interrupt.check()!
			j.status |= 128
		}
	} else if is_exit(err) {
		j.status |= 1
		return err
	} else {
		log.error('An unexpected error occurred: ${name} - ${err.msg()}. Please run gallery-dl again with the --verbose flag, copy its output and report this issue on https://github.com/MARCROCK22/gallery-dl-v/issues .')
		interrupt.check()!
		log.traceback(err)
		j.status |= 1
	}
}

// Dispatcher calls the handlers of a job for the messages of its extractor.
@[heap]
struct Dispatcher {
mut:
	job           &Job = unsafe { nil }
	runner        Runner
	found         bool
	process       bool = true
	follow        []&formatter.Formatter
	follow_urls   []string
	follow_kwdict Value
}

// dispatch calls the appropriate message handlers. Its result is false when there was no message.
fn dispatch(mut r Runner) !bool {
	mut j := r.base()
	mut d := &Dispatcher{
		job:    j
		runner: r
	}
	follow := j.extractor.config('follow')
	if follow.truthy() {
		for format in if follow.is_str() { [follow] } else { follow.iter()! } {
			d.follow << formatter.parse(format.to_str()!, identity: true)!
		}
	}

	if j.async_mode {
		// upstream gets the messages in another thread, with a few of them in advance
		j.extractor.log.debug('Starting background thread')
		interrupt.check()!
	}
	extractor.run(mut j.site, fn [mut d] (msg extractor.Message, url string, kwdict value.Value) ! {
		d.handle(msg, url, kwdict)!
	})!
	d.follow_all()!
	return d.found
}

fn (mut d Dispatcher) handle(msg extractor.Message, url_ string, kwdict Value) ! {
	mut j := d.job
	mut flags := util.flags()
	d.found = true
	interrupt.check()!

	if msg == .directory {
		d.follow_all()!

		j.update_kwdict(kwdict)!
		if j.pred_post(url_, kwdict)! {
			d.process = true
			d.runner.handle_directory(kwdict)!
			for format in d.follow {
				d.follow_urls << collect_urls(format.format_map(kwdict)!)
			}
			if d.follow_urls.len > 0 {
				d.follow_kwdict = kwdict.copy()
			}
		} else {
			d.process = false
		}
		if !flags.post.is_none() {
			flags.process('post')!
		}
	} else if !d.process {
		return
	} else if flags.post == v(false) {
		flags.post = value.none_
		d.process = false
	} else if msg == .url {
		if j.metadata_url != '' {
			kwdict.set(j.metadata_url, url_)
		}
		j.update_kwdict(kwdict)!
		if j.pred_url(url_, kwdict)! {
			if flags.file == v(false) {
				flags.file = value.none_
				return
			}
			d.runner.handle_url(url_, kwdict)!
		}
		if !flags.file.is_none() {
			flags.process('file')!
		}
	} else if msg == .queue {
		j.update_kwdict(kwdict)!
		if j.metadata_url != '' {
			kwdict.set(j.metadata_url, url_)
		}
		if j.pred_queue(url_, kwdict)! {
			if flags.child == v(false) {
				flags.child = value.none_
				return
			}
			d.runner.handle_queue(url_, kwdict)!
		}
		if !flags.child.is_none() {
			flags.process('child')!
		}
	}
}

// follow_all handles the URLs in the metadata of the last directory: the option "follow".
fn (mut d Dispatcher) follow_all() ! {
	urls := d.follow_urls
	d.follow_urls = []
	for url in urls {
		if d.job.metadata_url != '' {
			d.follow_kwdict.set(d.job.metadata_url, url)
		}
		if d.job.pred_queue(url, d.follow_kwdict)! {
			d.runner.handle_queue(url, d.follow_kwdict)!
		}
	}
}

fn collect_urls(source Value) []string {
	if source.is_list() {
		return source.strings()
	}
	return if source.is_str() { text.extract_urls(source.s) } else { [] }
}

// update_kwdict updates 'kwdict' with additional metadata.
pub fn (mut j Job) update_kwdict(kwdict Value) ! {
	extr := j.extractor
	kwdict.set('category', extr.category)
	kwdict.set('subcategory', extr.subcategory)
	if j.metadata_http != '' {
		kwdict.pop(j.metadata_http)
	}
	if extr.kwdict.truthy() {
		kwdict.update(extr.kwdict)
	}
	if j.kwdict.truthy() {
		kwdict.update(j.kwdict)
	}
	for generated in j.kwdict_eval {
		kwdict.set(generated.key, generated.fmt.format_map(kwdict)!)
	}
}

// init is Job._init().
fn (mut j Job) init(mut r Runner) ! {
	extr := j.extractor

	extractor.prepare(mut j.site)!
	j.pred_url = j.prepare_predicates('file', 'image', fn [mut j] (num int) !int {
		return j.site.skip_files(num)!
	})!
	j.pred_post = j.prepare_predicates('post', '', fn [mut j] (num int) !int {
		return j.site.skip_posts(num)!
	})!
	j.pred_queue = j.prepare_predicates('child', 'chapter', fn [mut j] (num int) !int {
		return j.site.skip_children(num)!
	})!

	init := extr.config('init', v(false))
	if init.truthy() && init != v('lazy') {
		r.initialize(value.none_)!
	}
}

fn (mut j Job) prepare_predicates(target string, alt string, skip fn (num int) !int) !util.Predicate {
	mut predicates := []util.Predicate{}
	extr := j.extractor
	option := fn [extr, target, alt] (name string) Value {
		x := extr.config('${target}-${name}')
		return if x.truthy() || alt == '' { x } else { extr.config('${alt}-${name}') }
	}

	if option('unique').truthy() {
		predicates << util.predicate_unique()
	}

	filter := option('filter')
	if filter.truthy() {
		if predicate := util.predicate_filter(filter, target) {
			predicates << predicate
		} else {
			if exception.name(err) !in ['SyntaxError', 'IndentationError', 'ValueError', 'TypeError'] {
				return err
			}
			extr.log.warning(err.msg())
			interrupt.check()!
		}
	}

	if target == 'post' {
		after := date_of(extr.config('date-after'))
		before := date_of(extr.config('date-before'))
		if !after.invalid || !before.invalid {
			predicates << util.predicate_date(before,
				after: after
				skip:  fn [mut j] (date value.DateTime) !bool {
					return j.site.skip_date(date)!
				}
			)!
		}

		whitelist := extr.config2('whitelist-tags', 'tags-whitelist')
		blacklist := extr.config2('blacklist-tags', 'tags-blacklist')
		if whitelist.truthy() || blacklist.truthy() {
			mut tags := whitelist.or_(blacklist)
			if tags == v('/import') {
				tags = j.import_blacklist(tags)!
			}
			predicates << util.predicate_tags(tags, whitelist.truthy())!
		}
	}

	range := option('range')
	if range.truthy() {
		flag := if alt == '' { '' } else { target }
		if predicate := util.predicate_range(range,
			skip: if filter.truthy() { unsafe { nil } } else { skip }
			flag: flag
		)
		{
			predicates << predicate
		} else {
			if exception.name(err) != 'ValueError' {
				return err
			}
			extr.log.warning('invalid ${target} range: ${err.msg()}')
			interrupt.check()!
		}
	}

	return util.predicate_build(predicates)
}

fn (mut j Job) import_blacklist(tags Value) !Value {
	log := j.extractor.log
	// those that can do it log 'Importing account blacklist' themselves
	imported := j.site.import_blacklist() or {
		log.error('${exception.name(err)}: ${err.msg()}')
		interrupt.check()!
		return value.new_list()
	}
	if imported.is_none() {
		log.warning('Blacklist import unsupported')
		interrupt.check()!
		return tags
	}
	return imported
}

fn date_of(x Value) value.DateTime {
	return if x.truthy() { dt.convert(x) } else { value.invalid_datetime }
}

// get_logger is the logger of a name whose records know this job.
pub fn (j &Job) get_logger(name string) &logging.Logger {
	return j.wrap_logger(logging.get_logger(name))
}

fn (j &Job) wrap_logger(logger &logging.Logger) &logging.Logger {
	if parsed := j.actions {
		return actions.adapter(logger, j.logger_extra, parsed, &j.status, j.kwdict)
	}
	return logger.adapter(j.logger_extra)
}

fn (j &Job) write_unsupported(url string) {
	if !isnil(j.ulog) {
		j.ulog.info(url)
	}
}

// child_site is the extractor for the URL of a Queue message; none if there is none.
fn child_site(url string, kwdict Value) !(extractor.Site, bool) {
	name := kwdict.get('_extractor')
	site := (if name.truthy() { extractor.from_url(name.str(), url) } else { extractor.find(url) }) or {
		if exception.is_a(err, .no_extractor) {
			return extractor.unported(), false
		}
		return err
	}
	return site, true
}

// --------------------------------------------------------------------
// errors

const os_errors = ['OSError', 'IOError', 'EnvironmentError', 'BlockingIOError', 'ChildProcessError',
	'ConnectionError', 'BrokenPipeError', 'ConnectionAbortedError', 'ConnectionRefusedError',
	'ConnectionResetError', 'FileExistsError', 'FileNotFoundError', 'InterruptedError',
	'IsADirectoryError', 'NotADirectoryError', 'PermissionError', 'ProcessLookupError', 'TimeoutError',
	'timeout', 'gaierror', 'herror', 'SSLError', 'UnsupportedOperation']

// is_os_error tells whether `except OSError` catches an error. All errors of requests are OSErrors.
pub fn is_os_error(err IError) bool {
	if exception.get(err) != none {
		return false
	}
	return http.is_request_error(err) || exception.name(err) in os_errors
}

// is_exit tells whether an error is one that `except Exception` does not catch: SystemExit or
// KeyboardInterrupt.
pub fn is_exit(err IError) bool {
	return err is exception.Exit || exception.name(err) == 'KeyboardInterrupt'
}

// --------------------------------------------------------------------
// objects in metadata and log messages

struct PathfmtProxy {
	value.Plain
	job &Job
}

fn (p PathfmtProxy) class_name() string {
	return 'PathfmtProxy'
}

fn (p PathfmtProxy) attr(name string) ?Value {
	return if isnil(p.job.pathfmt) {
		value.none_
	} else {
		p.job.pathfmt.attr(name) or { value.none_ }
	}
}

fn (p PathfmtProxy) text() ?string {
	if isnil(p.job.pathfmt) {
		return ''
	}
	return if p.job.pathfmt.path == '' { p.job.pathfmt.directory } else { p.job.pathfmt.path }
}

struct KwdictProxy {
	value.Plain
	job &Job
}

fn (p KwdictProxy) class_name() string {
	return 'KwdictProxy'
}

fn (p KwdictProxy) attr(name string) ?Value {
	return if isnil(p.job.pathfmt) { value.none_ } else { p.job.pathfmt.kwdict.get(name) }
}

struct JobObject {
	value.Plain
	job &Job
}

fn (o JobObject) class_name() string {
	return 'Job'
}

fn (o JobObject) attr(name string) ?Value {
	return match name {
		'status' { v(o.job.status) }
		'kwdict' { o.job.kwdict }
		'parents' { value.tuple(o.job.parents.map(v(it))) }
		'metadata_url' { v(o.job.metadata_url) }
		'extractor' { o.job.logger_extra['extractor'] or { value.none_ } }
		'pathfmt' { o.job.logger_extra['path'] or { value.none_ } }
		else { none }
	}
}

// ExtractorObject is an extractor in metadata: `{_extr.url}`.
struct ExtractorObject {
	value.Plain
	x &extractor.Extractor
}

fn (o ExtractorObject) class_name() string {
	return o.x.name
}

fn (o ExtractorObject) repr() string {
	return '<${o.x.name} object>'
}

fn (o ExtractorObject) text() ?string {
	return o.x.str()
}

fn (o ExtractorObject) attr(name string) ?Value {
	x := o.x
	return match name {
		'url' { v(x.url) }
		'root' { v(x.root) }
		'category' { v(x.category) }
		'subcategory' { v(x.subcategory) }
		'basecategory' { v(x.basecategory) }
		'basesubcategory' { v(x.basesubcategory) }
		'categorytransfer' { v(x.categorytransfer) }
		'parent' { v(x.parent) }
		'directory_fmt' { value.tuple(x.directory_fmt.map(v(it))) }
		'filename_fmt' { v(x.filename_fmt) }
		'archive_fmt' { v(x.archive_fmt) }
		'cookies_domain' {
			if x.no_cookies { value.none_ } else { v(x.cookies_domain) }
		}
		'example' { v(x.example) }
		'request_interval' { interval_of(x.request_interval) }
		'download_interval' { interval_of(x.download_interval) }
		'async_mode' { v(x.async_mode) }
		'kwdict' { x.kwdict }
		'status' { v(x.status) }
		'groups' {
			value.tuple([]Value{len: x.groups.len, init: if x.has_group(index) {
				v(x.group(index))
			} else {
				value.none_
			}})
		}
		'config' {
			value.func('config', fn [x] (args []Value) !Value {
				key := args[0] or { return value.new_error('TypeError', "config() missing 1 required positional argument: 'key'") }
				return x.config(key.str(), args[1] or { value.none_ })
			})
		}
		else { none }
	}
}
