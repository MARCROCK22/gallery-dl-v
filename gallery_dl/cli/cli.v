// Copyright 2014-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// The program: upstream's main().
module cli

import os
import gallery_dl.actions
import gallery_dl.archive
import gallery_dl.cache
import gallery_dl.config
import gallery_dl.exception
import gallery_dl.extractor
import gallery_dl.fs
import gallery_dl.formatter
import gallery_dl.http
import gallery_dl.interrupt
import gallery_dl.job
import gallery_dl.logging
import gallery_dl.option
import gallery_dl.output
import gallery_dl.python
import gallery_dl.server
import gallery_dl.text
import gallery_dl.update
import gallery_dl.util
import gallery_dl.value { Value, new_dict, v }
import gallery_dl.version

@[params]
pub struct RunArgs {
pub:
	// docs describes the extractors: upstream's docstrings.
	docs map[string]string
}

// run is the whole program with these arguments. Its result is the exit status.
pub fn run(args []string, a RunArgs) int {
	interrupt.install()
	interrupt.ignore_pipe()
	defer {
		archive.close_cached()
	}

	return main_(args, a) or {
		if err is exception.Exit {
			if message := err.message {
				output.stderr_write(message + '\n') or {}
			}
			return err.code()
		}
		name := exception.name(err)
		if name == 'KeyboardInterrupt' {
			output.stderr_write('\nKeyboardInterrupt\n') or {}
		} else if name != 'BrokenPipeError' {
			output.stderr_write(if err.msg() == '' {
				'${name}\n'
			} else {
				'${name}: ${err.msg()}\n'
			}) or {}
		}
		return 1
	}
}

fn main_(argv []string, a RunArgs) !int {
	parser := option.build_parser()
	mut args := parser.parse_args(argv)!
	log := output.initialize_logging(args.loglevel)

	configure(args, log)!

	if args.cache_status {
		return cache_status()!
	}
	if args.cache_show != '' {
		return cache_show(args.cache_show)!
	}
	if args.cache_clear != '' {
		count := cache.clear(args.cache_clear) or { return cache.error() }
		cache.log.info("Deleted ${count} entr${if count == 1 { 'y' } else { 'ies' }} from '${cache.path()}'")
		return 0
	}
	if args.cache_vacuum {
		return cache_vacuum()!
	}

	if args.config != '' {
		match args.config {
			'init' {
				return config.initialize()
			}
			'status' {
				config.status()
				return 0
			}
			else {
				return config.open_extern()
			}
		}
	}

	connect_http(args.print_traffic)

	if args.update != '' {
		mut j := update.new_job(args.update)!
		return j.run()!
	}

	// category renaming
	config.remap_categories()

	// extractor modules
	modules := config.get(['extractor'], 'modules')
	if !modules.is_none() {
		extractor.set_modules(if modules.is_str() {
			modules.s.split(',')
		} else {
			modules.strings()
		})!
	}
	load_sources(args.extractor_sources, log)!

	if args.list_modules {
		mut names := extractor.modules()
		names << ''
		output.stdout_write(names.join('\n'))!
		return 0
	}
	if categories := args.list_extractors {
		list_extractors(categories, a.docs)!
		return 0
	}
	return process_urls(mut args, parser, log)!
}

// --------------------------------------------------------------------
// options

fn configure(args option.Args, log &logging.Logger) ! {
	// configuration
	if args.config_type != '' {
		config.default(args.config_type) or { config.log.error(err.msg()) }
	}
	if args.config_load {
		if args.config_strict {
			os.setenv('GDL_CONFIG_STRICT', '1', true)
		}
		config.load([])!
	}
	if args.configs_extra.len > 0 {
		config.load(args.configs_extra, strict: true)!
	}
	if args.configs_json.len > 0 {
		config.load(args.configs_json, strict: true, loads: util.json_loads)!
	}
	if args.configs_yaml.len > 0 {
		config.load(args.configs_yaml, strict: true, loads: config.loads_yaml)!
	}
	if args.configs_toml.len > 0 {
		config.load(args.configs_toml, strict: true, loads: config.loads_toml)!
	}
	mut streams := output.streams()
	if !args.colors {
		streams.ansi = false
		config.set([], 'colors', v(false))
		if util.windows {
			config.set(['output'], 'ansi', v(false))
		}
	}
	if args.filename != '' {
		filename := if args.filename == '/O' {
			'{filename}.{extension}'
		} else if args.filename.starts_with('\\f') {
			'\f' + args.filename[2..]
		} else {
			args.filename
		}
		config.set([], 'filename', v(filename))
	}
	if directory := args.directory {
		config.set([], 'base-directory', v(directory))
		config.set([], 'directory', value.tuple([]))
	}
	if args.postprocessors.truthy() {
		config.set([], 'postprocessors', args.postprocessors)
	}
	if args.abort != '' {
		config.set([], 'skip', v('abort:' + args.abort))
	}
	if args.terminate != '' {
		config.set([], 'skip', v('terminate:' + args.terminate))
	}
	if args.cookies_from_browser != '' {
		config.set([], 'cookies', browser_cookies(args.cookies_from_browser))
		config.set([], 'cookies-select', value.none_)
	}
	if args.options_pp.truthy() {
		config.set([], 'postprocessor-options', args.options_pp)
	}
	for opt in args.options {
		config.set(opt.path, opt.key, opt.val)
	}

	set_environment()!

	output.configure_standard_streams()
	output.configure_units()

	// signals
	mut signals := config.get([], 'signals-ignore')
	if signals.truthy() {
		for name in if signals.is_str() { signals.s.split(',') } else { signals.strings() } {
			if signal := interrupt.signal_number(name) {
				interrupt.ignore(signal)!
			} else {
				log.warning("signal '${name}' is not defined")
			}
		}
	}
	signals = config.get([], 'signals-actions')
	if signals.truthy() {
		actions.parse_signals(signals)!
	}

	// enable ANSI escape sequences on Windows
	if util.windows && config.get(['output'], 'ansi', v(output.colors)).truthy() {
		enable_ansi()
		streams.ansi = true
	}

	// filter environment
	filterenv := config.get([], 'filters-environment', v(true))
	if !filterenv.truthy() || filterenv == v('raw') {
		util.set_environment(.raw)
	} else if filterenv.is_str() && filterenv.s.starts_with('default') {
		util.set_environment(.defaultdict)
	}

	// format string options
	mut format_options := formatter.options()
	if !config.get([], 'format-operator-dot', v(true)).truthy() {
		format_options.attributes_only = true
	}
	separator := config.get([], 'format-separator')
	if separator.truthy() {
		format_options.separator = separator.str()
	}

	// eval globals
	globals := config.get([], 'globals')
	if globals.truthy() {
		util.update_globals(python.import_file(globals.str())!.names()!)
	}

	// symlinks
	if config.get([], 'follow-symlinks').truthy() {
		util.follow_symlinks()
	}

	// loglevels
	output.configure_logging(args.loglevel)!
	if args.loglevel >= logging.warning {
		config.set(['output'], 'mode', v('null'))
		config.set(['downloader'], 'progress', value.none_)
	} else if args.loglevel <= logging.debug {
		uname := os.uname()
		log.debug('Version ${version.version} - Executable (${version.variant})')
		log.debug('V ${@VHASH} - ${uname.sysname}-${uname.release}-${uname.machine}')
		log.debug('Configuration Files ${v(config.files())}')
	}

	if file := args.cache_file {
		config.set(['cache'], 'file', v(file))
	}
}

// set_environment sets the environment variables of the option "environment".
fn set_environment() ! {
	env := config.get([], 'environment')
	if !env.truthy() {
		return
	}
	expand := config.get([], 'environment-expand', v(true)).truthy()
	// upstream fails with a dict: AttributeError: 'dict' object has no attribute 'dicts'
	mut pairs := []Value{}
	if env.is_dict() {
		for name, val in env.items() {
			pairs << v([v(name), val])
		}
	} else {
		pairs = env.iter()!
	}
	for pair in pairs {
		val := pair.idx(1)!.to_str()!
		os.setenv(pair.idx(0)!.to_str()!, if expand { util.expand_path(val) } else { val }, true)
	}
}

// browser_cookies parses the argument of --cookies-from-browser:
// BROWSER[/DOMAIN][+KEYRING][:PROFILE][::CONTAINER].
fn browser_cookies(arg string) Value {
	mut browser, _, mut profile := text.partition(arg, ':')
	mut keyring, mut domain := '', ''
	browser, _, keyring = text.partition(browser, '+')
	browser, _, domain = text.partition(browser, '/')
	mut container := ''
	mut profile_ := value.none_
	if profile != '' && profile[0] == `:` {
		container = profile[1..]
	} else {
		profile, _, container = text.partition(profile, '::')
		profile_ = v(profile)
	}
	return v([v(browser), profile_, v(keyring), v(container), v(domain)])
}

// connect_http gives the module http what it needs of the logging and the options.
fn connect_http(print_traffic bool) {
	mut hooks := http.hooks()
	if print_traffic {
		hooks.debuglevel = 1
	}
	hooks.log = fn (message string) {
		logging.get_logger('urllib3.connectionpool').debug(message)
	}
	hooks.warn = warn
}

// warn is what Python's module `warnings` does with a warning of urllib3 ("warnings").
fn warn(name string, message string) {
	action := config.get([], 'warnings', v('default'))
	if action == v('ignore') {
		return
	}
	line := '${name}: ${message}\n'
	mut shown := unsafe { warnings }
	if action in [v('default'), v('module'), v('once')] && line in shown.lines {
		return
	}
	shown.lines[line] = true
	output.stderr_write(line) or {}
}

@[heap]
struct Warnings {
mut:
	lines map[string]bool
}

const warnings = &Warnings{}

// load_sources is what the option "module-sources" and the argument --extractors do. There are only
// the extractors of the program itself (None): the others are Python modules.
fn load_sources(paths []string, log &logging.Logger) ! {
	mut sources := paths.map(v(it))
	if sources.len > 0 {
		sources << value.none_
	} else {
		option_ := config.get(['extractor'], 'module-sources')
		if !option_.truthy() {
			return
		}
		sources = option_.iter()!
	}

	mut internal := false
	for source in sources {
		if source.is_str() {
			path := util.expand_path(source.s)
			names := fs.listdir(path) or {
				log.warning('Unable to load modules from ${path} (${exception.name(err)}: ${err.msg()})')
				continue
			}
			if names.any(it.ends_with('.py')) {
				log.warning('Unable to load modules from ${path} (ImportError: extractors in Python are not supported)')
			}
		} else if source.is_dict() {
			path := util.expand_path(source.at('from')!.str())
			log.warning('Unable to load modules [${source.at('import')!}] from ${path} (ImportError: extractors in Python are not supported)')
		} else {
			internal = true
		}
	}
	if !internal {
		extractor.set_modules([])!
	}
}

// --------------------------------------------------------------------
// cache

fn cache_status() !int {
	path := cache.path()
	rows := cache.get('ALL') or { return cache.error() }
	size := if os.exists(path) { i64(os.file_size(path)) } else { i64(0) }

	mut counts := map[string]int{}
	for row in rows {
		parts := row.key.split('.')
		third := parts[2] or { return value.new_error('IndexError', 'list index out of range') }
		key := if third == 'utils' {
			(parts[3] or { return value.new_error('IndexError', 'list index out of range') }).all_before('_')
		} else if parts[1] == 'oauth' {
			text.extr(third, "'", "'")
		} else {
			third
		}
		counts[key]++
		counts['Total']++
	}

	mut key_max := 0
	count_max := counts['Total'].str().len
	mut keys := counts.keys()
	for key in keys {
		length := key.runes().len
		if key_max < length {
			key_max = length
		}
	}
	if key_max > 24 {
		key_max = 24
	}

	output.stdout_write('File:\n  ${path}\nSize:\n  ${output.format_bytes(size)}\nEntries:\n')!
	keys.sort_with_compare(fn [counts] (a &string, b &string) int {
		x, y := counts[*a], counts[*b]
		return if x != y { y - x } else { compare_strings(a, b) }
	})
	for key in keys {
		count := counts[key].str()
		output.stdout_write('  ${key}${spaces(key_max - key.runes().len)}: ${spaces(count_max - count.len)}${count}\n')!
	}
	return 0
}

fn spaces(count int) string {
	return if count > 0 { ' '.repeat(count) } else { '' }
}

fn cache_show(name string) !int {
	rows := cache.get(name) or { return cache.error() }
	cut := if name in ['ALL', 'EXP', 'VAL'] { 2 } else { 3 }
	for row in rows {
		val := if x := value.json_loads(row.value) { util.json_dumps(x) } else { '<Invalid Value>' }
		expires := if row.expires != 0 { ' (${row.expires})' } else { '' }
		parts := row.key.split('.')
		key := if parts.len > cut { parts[cut..].join('.') } else { '' }
		output.stdout_write('${key}${expires}:\n  ${val}\n\n')!
	}
	return 0
}

fn cache_vacuum() !int {
	db := cache.database() or { return cache.error() }
	path := cache.path()
	before := i64(os.file_size(path))
	cache.log.info("Running 'VACUUM'")
	db.exec('VACUUM') or { return value.new_error('OperationalError', err.msg()) }
	after := i64(os.file_size(path))
	if before != after {
		cache.log.info('Reduced database size by ${output.format_bytes(before - after)} bytes')
	}
	return 0
}

// --------------------------------------------------------------------

fn list_extractors(categories []string, docs map[string]string) ! {
	mut extractors := extractor.extractors()
	if categories.len > 0 {
		filter := util.build_extractor_filter(v(categories), whitelist: true)
		extractors = extractors.filter(filter(it.names()))
	}
	for cls in extractors {
		doc := docs[cls.name]
		output.stdout_write('${cls.name}${if doc == '' { '' } else { '\n' + doc }}\nCategory: ${cls.category} - Subcategory: ${cls.subcategory}\nExample : ${cls.example}\n\n')!
	}
}

// --------------------------------------------------------------------
// URLs

// JobType makes the jobs for the URLs.
struct JobType {
	name string
	new  fn (url string) !job.Runner = unsafe { nil }
}

fn job_type(args option.Args) JobType {
	if args.list_urls != 0 {
		maxdepth := args.list_urls
		fallback := config.get(['output'], 'fallback', v(true)).truthy()
		return JobType{'UrlJob', fn [maxdepth, fallback] (url string) !job.Runner {
			return job.new_url_job(url, maxdepth: maxdepth, fallback: fallback)!
		}}
	}
	if args.dump_json != 0 {
		levels := args.dump_json - 1
		return JobType{'DataJob', fn [levels] (url string) !job.Runner {
			return job.new_data_job(url, resolve: levels, resolve_again: levels)!
		}}
	}
	return match args.jobtype {
		.download {
			JobType{'DownloadJob', fn (url string) !job.Runner {
				return job.new_download_job(url)!
			}}
		}
		.simulation {
			JobType{'SimulationJob', fn (url string) !job.Runner {
				return job.new_simulation_job(url)!
			}}
		}
		.info {
			JobType{'InfoJob', fn (url string) !job.Runner {
				return job.new_info_job(url)!
			}}
		}
		.keyword {
			JobType{'KeywordJob', fn (url string) !job.Runner {
				return job.new_keyword_job(url)!
			}}
		}
	}
}

fn process_urls(mut args option.Args, parser &option.Parser, log &logging.Logger) !int {
	input_files := config.get([], 'input-files')
	if input_files.truthy() {
		for file in input_files.iter()! {
			args.input_files << if file.is_str() {
				option.InputFile{
					path: file.s
				}
			} else {
				option.InputFile{
					path:   file.idx(0)!.str()
					action: file.idx(1)!.or_(v('')).str()
				}
			}
		}
	}

	nourls := args.urls.len == 0 && args.input_files.len == 0
	if args.server {
	} else if !nourls {
		args.server = config.get(['server'], 'enabled', v(false)).truthy()
	} else {
		if args.cookies_from_browser != ''
			|| config.interpolate(['extractor'], 'cookies').truthy() {
			args.urls << 'noop'
		} else {
			return parser.error("The following arguments are required: URL\nUse 'gallery-dl --help' to get a list of all options.")
		}
	}

	jobtype := job_type(args)
	mut input := InputManager{}
	if args.server && nourls {
		input.server = server.start()!
	}

	// unsupported file logging handler
	if handler, found := setup_file('unsupportedfile', 'w') {
		if found {
			job.set_unsupported_logger(file_logger('unsupported', handler))
		}
	} else {
		return err
	}

	// error file logging handler
	if handler, found := setup_file('errorfile', 'a') {
		if found {
			input.err = file_logger('errorfile', handler)
		}
	} else {
		return err
	}

	// collect input URLs
	input.add_list(args.urls)

	for file in args.input_files {
		input.add_file(util.expand_path(file.path), file.action) or {
			if job.is_exit(err) {
				return err
			}
			input.log.error(err.msg())
			return if exc := exception.get(err) { exc.code() } else { 128 }
		}
	}

	if args.server && input.urls.len > 0 {
		// upstream's exit status is the bool that send() returns: 1 if it has worked
		return int(server.send(input.urls.map(it.value))!)
	}

	pformat := config.get(['output'], 'progress', v(true))
	if pformat.truthy() && args.loglevel < logging.error && (args.server || input.urls.len > 1) {
		input.progress(pformat)
	}

	catmap := config.interpolate(['extractor'], 'category-map')
	if catmap.truthy() {
		extractor.set_category_map(category_map(catmap)!)
	}

	// process input URLs
	mut retval := 0
	for {
		url, found := input.current()!
		if !found {
			break
		}
		log.debug("Starting ${jobtype.name} for '${url.value}'")

		status := run_url(jobtype, url) or {
			if exception.is_a(err, .restart) {
				log.debug("Restarting '${url.value}'")
				continue
			}
			if exception.is_a(err, .no_extractor) {
				log.error("Unsupported URL '${url.value}'")
				retval |= 64
				input.error()
			} else if !exception.is_a(err, .control) {
				return err
			}
			input.next()
			continue
		}
		if status != 0 {
			retval |= status
			input.error()
		} else {
			input.success()
		}
		input.next()
	}
	return retval
}

fn run_url(jobtype JobType, url InputUrl) !int {
	for opt in url.gconfig {
		config.set(opt.path, opt.key, opt.val)
	}
	if url.lconfig.len == 0 {
		mut j := jobtype.new(url.value)!
		return j.run()!
	}
	mut result := &Result{}
	config.apply(url.lconfig, fn [jobtype, url, mut result] () ! {
		mut j := jobtype.new(url.value)!
		result.status = j.run()!
	})!
	return result.status
}

@[heap]
struct Result {
mut:
	status int
}

fn setup_file(key string, mode string) !(&logging.Handler, bool) {
	return output.setup_logging_handler(key, fmt: '{message}', mode: mode, defer_: true)!
}

fn file_logger(name string, handler &logging.Handler) &logging.Logger {
	mut logger := logging.get_logger(name)
	logger.handlers << handler
	logger.propagate = false
	return logger
}

// category_map is the option "category-map" for set_category_map().
fn category_map(option_ Value) !map[string][]string {
	if option_ == v('compat') {
		return {
			'coomer':               ['coomerparty']
			'kemono':               ['kemonoparty']
			'turbo':                ['saint']
			'schalenetwork':        ['koharu']
			'naver-blog':           ['naver']
			'naver-chzzk':          ['chzzk']
			'naver-webtoon':        ['naverwebtoon']
			'pixiv-novel':          ['pixiv']
			'pixiv-novel:novel':    ['pixiv', 'novel']
			'pixiv-novel:user':     ['pixiv', 'novel-user']
			'pixiv-novel:series':   ['pixiv', 'novel-series']
			'pixiv-novel:bookmark': ['pixiv', 'novel-bookmark']
		}
	}
	mut res := map[string][]string{}
	for key, val in option_.items() {
		res[key] = if val.is_str() { [val.s] } else { val.strings() }
	}
	return res
}
