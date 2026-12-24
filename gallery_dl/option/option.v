// Copyright 2017-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Command line option parsing
module option

import gallery_dl.argparse
import gallery_dl.config
import gallery_dl.logging
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, dict, list, new_dict, new_list, v }
import gallery_dl.version

// JobType is what to do with the URLs: a class of upstream's module `job`.
pub enum JobType {
	download
	simulation
	info
	keyword
}

// InputFile is a file with URLs.
pub struct InputFile {
pub:
	path   string
	action string // what to do with a URL after its download: 'c' comments it out, 'd' deletes it
}

// Args are the values of the arguments. What is None in Python without the argument is '', 0 or
// empty here, except where that is a value too.
pub struct Args {
pub mut:
	// General Options
	filename          string
	directory         ?string
	extractor_sources []string
	server            bool
	// Update Options
	update string // 'latest', 'check', or CHANNEL[@TAG]
	// Input Options
	urls        []string
	input_files []InputFile
	// Output Options
	loglevel        int
	list_urls       int // how deep to go
	dump_json       int
	jobtype         JobType
	postprocessors  Value // a list of names and dicts
	list_modules    bool
	list_extractors ?[]string // categories
	print_traffic   bool
	colors          bool
	// Configuration Options
	options       []config.Setting // of all kinds of arguments, in their order
	configs_extra []string
	configs_json  []string
	configs_yaml  []string
	configs_toml  []string
	config_type   string
	config_load   bool
	config_strict bool
	config        string // 'init', 'status' or 'open'
	// Cache Options
	cache_file   ?string
	cache_status bool
	cache_show   string
	cache_clear  string
	cache_vacuum bool
	// Cookie Options
	cookies_from_browser string
	// Selection Options
	abort     string
	terminate string
	// Post-processing Options
	options_pp Value // a dict
}

// new_args makes the Args of a namespace.
fn new_args(ns Value) Args {
	directory := ns.get('directory')
	extractors := ns.get('list_extractors')
	return Args{
		filename:             ns.get('filename').s
		directory:            if directory.is_none() { none } else { ?string(directory.s) }
		extractor_sources:    ns.get('extractor_sources').strings()
		update:               ns.get('update').s
		urls:                 ns.get('urls').strings()
		input_files:          ns.get('input_files').arr().map(InputFile{
			path:   it.arr()[0].s
			action: it.arr()[1].s
		})
		loglevel:             int(ns.get('loglevel').int())
		list_urls:            int(ns.get('list_urls').int())
		dump_json:            int(ns.get('dump_json').int())
		jobtype:              match ns.get('jobtype').s {
			'SimulationJob' { JobType.simulation }
			'InfoJob' { JobType.info }
			'KeywordJob' { JobType.keyword }
			else { JobType.download }
		}
		postprocessors:       ns.get('postprocessors')
		list_modules:         ns.get('list_modules').truthy()
		list_extractors:      if extractors.is_none() {
			none
		} else {
			?[]string(extractors.strings())
		}
		print_traffic:        ns.get('print_traffic').truthy()
		colors:               ns.get('colors').truthy()
		options:              ns.get('options').arr().map(config.Setting{
			path: it.arr()[0].strings()
			key:  it.arr()[1].s
			val:  it.arr()[2]
		})
		configs_extra:        ns.get('configs_extra').strings()
		configs_json:         ns.get('configs_json').strings()
		configs_yaml:         ns.get('configs_yaml').strings()
		configs_toml:         ns.get('configs_toml').strings()
		config_type:          ns.get('config_type').s
		config_load:          ns.get('config_load').truthy()
		config_strict:        ns.get('config_strict').truthy()
		server:               ns.get('server').truthy()
		config:               ns.get('config').s
		cache_file:           if ns.get('cache_file').is_none() {
			none
		} else {
			ns.get('cache_file').s
		}
		cache_status:         ns.get('cache_status').truthy()
		cache_show:           ns.get('cache_show').s
		cache_clear:          ns.get('cache_clear').s
		cache_vacuum:         ns.get('cache_vacuum').truthy()
		cookies_from_browser: ns.get('cookies_from_browser').s
		abort:                ns.get('abort').s
		terminate:            ns.get('terminate').s
		options_pp:           ns.get('options_pp')
	}
}

// set_option adds a config value to those of the namespace.
fn set_option(ns Value, path []string, key string, val Value) {
	ns.get('options').push(list([v(path), v(key), val]))
}

// config_action sets argparse results as config values.
fn config_action(_ &argparse.Parser, ns Value, a &argparse.Action, values Value) ! {
	set_option(ns, [], a.dest, values)
}

// config_const_action sets argparse const values as config values.
fn config_const_action(_ &argparse.Parser, ns Value, a &argparse.Action, _ Value) ! {
	set_option(ns, [], a.dest, a.const_)
}

fn append_command_action(_ &argparse.Parser, ns Value, a &argparse.Action, values Value) ! {
	items := ns.get(a.dest).or_(new_list())
	val := a.const_.copy()
	val.set('command', values)
	items.push(val)
	ns.set(a.dest, items)
}

// deprecated_config_const_action sets argparse const values as config values, with a deprecation
// warning.
fn deprecated_config_const_action(p &argparse.Parser, ns Value, a &argparse.Action, _ Value) ! {
	p.stderr('Warning: ${a.option_strings.join('/')} is deprecated. ' +
		'Use ${a.choices} instead.\n')
	set_option(ns, [], a.dest, a.const_)
}

// config_parse_action parses KEY=VALUE config options.
fn config_parse_action(_ &argparse.Parser, ns Value, _ &argparse.Action, values Value) ! {
	key, val := parse_option(values.s)
	path := key.split('.') // splitting an empty string becomes ['']
	set_option(ns, path[..path.len - 1], path.last(), val)
}

// pp_parse_action parses KEY=VALUE post processor options.
fn pp_parse_action(_ &argparse.Parser, ns Value, _ &argparse.Action, values Value) ! {
	key, val := parse_option(values.s)
	ns.get('options_pp').set(key, val)
}

// inputfile_action collects input files.
fn inputfile_action(_ &argparse.Parser, ns Value, a &argparse.Action, val Value) ! {
	ns.get('input_files').push(list([val, a.const_]))
}

// mtime_action configures mtime post processors.
fn mtime_action(_ &argparse.Parser, ns Value, a &argparse.Action, val Value) ! {
	ns.get('postprocessors').push(dict({
		'name':  v('mtime')
		'value': v('{' + a.const_.or_(val).s + '}')
	}))
}

// rename_action configures rename post processors.
fn rename_action(_ &argparse.Parser, ns Value, a &argparse.Action, val Value) ! {
	key := if a.const_.truthy() { 'to' } else { 'from' }
	ns.get('postprocessors').push(dict({
		'name': v('rename')
		key:    val
	}))
}

// ugoira_action configures ugoira post processors.
fn ugoira_action(p &argparse.Parser, ns Value, a &argparse.Action, val Value) ! {
	format := if a.const_.truthy() { a.const_.s } else { text.lower(text.strip(val.s)) }

	pp := match format {
		'webm', 'vp9' {
			dict({
				'extension':   v('webm')
				'ffmpeg-args': v(['-c:v', 'libvpx-vp9', '-crf', '12', '-b:v', '0', '-pix_fmt',
					'yuv420p', '-an'])
			})
		}
		'vp9-lossless' {
			dict({
				'extension':   v('webm')
				'ffmpeg-args': v(['-c:v', 'libvpx-vp9', '-lossless', '1', '-pix_fmt', 'yuv420p',
					'-an'])
			})
		}
		'vp8' {
			dict({
				'extension':   v('webm')
				'ffmpeg-args': v(['-c:v', 'libvpx', '-crf', '4', '-b:v', '5M', '-pix_fmt', 'yuv420p',
					'-an'])
			})
		}
		'mp4' {
			dict({
				'extension':           v('mp4')
				'ffmpeg-args':         v(['-c:v', 'libx264', '-b:v', '5M', '-pix_fmt', 'yuv420p',
					'-an'])
				'libx264-prevent-odd': v(true)
			})
		}
		'gif' {
			dict({
				'extension':         v('gif')
				'ffmpeg-args':       v(['-filter_complex',
					'[0:v] split [a][b];[a] palettegen [p];[b][p] paletteuse'])
				'repeat-last-frame': v(false)
			})
		}
		'mkv', 'copy' {
			dict({
				'extension':         v('mkv')
				'ffmpeg-args':       v(['-c:v', 'copy'])
				'repeat-last-frame': v(false)
			})
		}
		'zip', 'archive' {
			dict({
				'mode': v('archive')
			})
		}
		else {
			return p.error("Unsupported Ugoira format '${format}'")
		}
	}

	pp.set('name', 'ugoira')
	pp.set('whitelist', ['pixiv', 'danbooru'])

	set_option(ns, ['extractor'], 'ugoira', v('original'))
	ns.get('postprocessors').push(pp)
}

const events = ['init', 'file', 'after', 'skip', 'error', 'prepare', 'prepare-after', 'post',
	'post-after', 'finalize', 'finalize-success', 'finalize-error', 'child', 'child-after']

fn print_action(_ &argparse.Parser, ns Value, a &argparse.Action, val Value) ! {
	mut format := val.s
	mut base := ''
	mut filename := '-'
	mut mode := 'w'
	if a.const_.truthy() {
		if a.const_.s == '-' {
			set_option(ns, [], 'skip', v(false))
			set_option(ns, [], 'download', v(false))
			set_option(ns, ['output'], 'mode', v(false))
		}
	} else {
		if a.const_.is_none() {
			set_option(ns, [], 'skip', v(false))
			set_option(ns, [], 'download', v(false))
		}
		format = val.arr()[0].s
		base, filename = split_path(val.arr()[1].s)
		mode = 'a'
	}

	mut event := v(['prepare'])
	name, sep, rest := text.partition(format, ':')
	if sep != '' {
		event_name := text.lower(text.strip(name))
		if event_name in events {
			event = v(event_name)
			format = rest
		}
	}

	if format == '' {
		return
	}

	if format.starts_with('\\f') {
		format = '\f' + format[2..]
	}

	if format[0] == `\f` {
		if format.len == 1 {
			return value.new_error('IndexError', 'string index out of range')
		}
		if format[1] == `F` && !format.ends_with('\n') {
			format += '\n'
		}
	} else if !format.contains('{') && !format.contains(' ') {
		format = '{' + format + '}\n'
	} else if !format.ends_with('\n') {
		format += '\n'
	}

	ns.get('postprocessors').push(dict({
		'name':           v('metadata')
		'event':          event
		'filename':       v(filename)
		'base-directory': v(if base == '' { '.' } else { base })
		'content-format': v(format)
		'open':           v(mode)
	}))
}

// split_path is Python's os.path.split(): the directory and the name of a file.
fn split_path(path string) (string, string) {
	seps := if util.windows { '/\\' } else { '/' }
	drive := if util.windows && path.len > 1 && path[1] == `:` { 2 } else { 0 }
	mut start := path.len
	for start > drive && !seps.contains_u8(path[start - 1]) {
		start--
	}
	mut end := start
	for end > drive && seps.contains_u8(path[end - 1]) {
		end--
	}
	// only the root directory keeps its separators
	return path[..if end > drive { end } else { start }], path[start..]
}

// new_formatter customizes the help output.
fn new_formatter(prog string) argparse.Formatter {
	return argparse.Formatter{
		prog:              prog
		max_help_position: 30
		usage:             fn (prog string) string {
			return 'Usage: ${prog} [OPTIONS] URL [URL...]\n'
		}
		invocation:        fn (a &argparse.Action) string {
			opts := a.option_strings.join(', ')
			return if a.metavar == '' { opts } else { '${opts} ${a.metavar}' }
		}
	}
}

fn parse_option(opt string) (string, Value) {
	key, _, val := text.partition(opt, '=')
	return key, util.json_loads(val) or { v(val) }
}

// Parser is an argument parser with the options of gallery-dl.
pub struct Parser {
	argparse.Parser
}

// parse_args parses the arguments of the command line. The error is an exception.Exit when they
// end the program: --help and --version do, and wrong arguments.
pub fn (p &Parser) parse_args(args []string) !Args {
	return new_args(p.Parser.parse_args(args)!)
}

// build_parser builds and configures a Parser.
pub fn build_parser() &Parser {
	mut parser := &Parser{
		Parser: argparse.Parser{
			formatter: new_formatter
		}
	}

	mut general := parser.add_argument_group('General Options')
	general.add_argument(['-h', '--help'],
		action: .help
		help:   'Print this help message and exit'
	)
	general.add_argument(['--version'],
		action:  .version
		version: version.version
		help:    'Print program version and exit'
	)
	general.add_argument(['-f', '--filename'],
		dest:    'filename'
		metavar: 'FORMAT'
		help:    'Filename format string for downloaded files (\'/O\' for "original" filenames)'
	)
	general.add_argument(['-d', '--destination'],
		dest:    'base-directory'
		metavar: 'PATH'
		call:    config_action
		help:    'Target location for file downloads'
	)
	general.add_argument(['-D', '--directory'],
		dest:    'directory'
		metavar: 'PATH'
		help:    'Exact location for file downloads'
	)
	general.add_argument(['--restrict-filenames'],
		dest:    'path-restrict'
		metavar: 'VALUE'
		call:    config_action
		help:    "Replace restricted filename characters with underscores. One of 'windows', " +
			"'windows+', 'unix', 'ascii', 'ascii+', or a custom set of characters"
	)
	general.add_argument(['--windows-filenames'],
		dest:   'path-restrict'
		nargs:  0
		call:   config_const_action
		const_: v('windows')
		help:   'Force filenames to be Windows-compatible'
	)
	general.add_argument(['-X', '--extractors'],
		dest:    'extractor_sources'
		metavar: 'PATH'
		action:  .append
		help:    'Load external extractors from PATH'
	)
	general.add_argument(['--compat'],
		dest:   'category-map'
		nargs:  0
		call:   config_const_action
		const_: v('compat')
		help:   "Restore legacy 'category' names"
	)
	general.add_argument(['-S', '--server'],
		dest:   'server'
		action: .store_true
		help:   'Enable server mode. Send input URLs to a gallery-dl server or create an IPC server when no input URLs are given'
	)

	mut update := parser.add_argument_group('Update Options')
	if util.executable {
		update.add_argument(['-U', '--update'],
			dest:   'update'
			action: .store_const
			const_: v('latest')
			help:   'Update to the latest version'
		)
		update.add_argument(['--update-to'],
			dest:    'update'
			metavar: 'CHANNEL[@TAG]'
			help:    'Switch to a dfferent release channel (stable or dev) or upgrade/downgrade to a ' +
				'specific version'
		)
		update.add_argument(['--update-check'],
			dest:   'update'
			action: .store_const
			const_: v('check')
			help:   'Check if a newer version is available'
		)
	} else {
		update.add_argument(['-U', '--update-check'],
			dest:   'update'
			action: .store_const
			const_: v('check')
			help:   'Check if a newer version is available'
		)
	}

	mut input := parser.add_argument_group('Input Options')
	input.add_argument(['urls'],
		metavar: 'URL'
		nargs:   argparse.zero_or_more
		help:    argparse.suppress
	)
	input.add_argument(['-i', '--input-file'],
		dest:    'input_files'
		metavar: 'FILE'
		call:    inputfile_action
		default: new_list()
		help:    "Download URLs found in FILE ('-' for stdin). More than one --input-file can be " +
			'specified'
	)
	input.add_argument(['-I', '--input-file-comment'],
		dest:    'input_files'
		metavar: 'FILE'
		call:    inputfile_action
		const_:  v('c')
		help:    'Download URLs found in FILE. Comment them out after they were downloaded ' +
			'successfully.'
	)
	input.add_argument(['-x', '--input-file-delete'],
		dest:    'input_files'
		metavar: 'FILE'
		call:    inputfile_action
		const_:  v('d')
		help:    'Download URLs found in FILE. Delete them after they were downloaded ' +
			'successfully.'
	)
	input.add_argument(['--no-input'],
		dest:   'input'
		nargs:  0
		call:   config_const_action
		const_: v(false)
		help:   'Do not prompt for passwords/tokens'
	)

	mut output := parser.add_argument_group('Output Options')
	output.add_argument(['-q', '--quiet'],
		dest:    'loglevel'
		default: v(logging.info)
		action:  .store_const
		const_:  v(logging.error)
		help:    'Activate quiet mode'
	)
	output.add_argument(['-w', '--warning'],
		dest:   'loglevel'
		action: .store_const
		const_: v(logging.warning)
		help:   'Print only warnings and errors'
	)
	output.add_argument(['-v', '--verbose'],
		dest:   'loglevel'
		action: .store_const
		const_: v(logging.debug)
		help:   'Print various debugging information'
	)
	output.add_argument(['-g', '--get-urls'],
		dest:   'list_urls'
		action: .count
		help:   'Print URLs instead of downloading'
	)
	output.add_argument(['-G', '--resolve-urls'],
		dest:   'list_urls'
		action: .store_const
		const_: v(128)
		help:   'Print URLs instead of downloading; resolve intermediary URLs'
	)
	output.add_argument(['-j', '--dump-json'],
		dest:   'dump_json'
		action: .count
		help:   'Print JSON information'
	)
	output.add_argument(['-J', '--resolve-json'],
		dest:   'dump_json'
		action: .store_const
		const_: v(128)
		help:   'Print JSON information; resolve intermediary URLs'
	)
	output.add_argument(['-s', '--simulate'],
		dest:   'jobtype'
		action: .store_const
		const_: v('SimulationJob')
		help:   'Simulate data extraction; do not download anything'
	)
	output.add_argument(['-E', '--extractor-info'],
		dest:   'jobtype'
		action: .store_const
		const_: v('InfoJob')
		help:   'Print extractor defaults and settings'
	)
	output.add_argument(['-K', '--list-keywords'],
		dest:   'jobtype'
		action: .store_const
		const_: v('KeywordJob')
		help:   'Print a list of available keywords and example values for the given URLs'
	)
	output.add_argument(['-e', '--error-file'],
		dest:    'errorfile'
		metavar: 'FILE'
		call:    config_action
		help:    'Add input URLs which returned an error to FILE'
	)
	output.add_argument(['-N', '--print'],
		dest:    'postprocessors'
		metavar: '[EVENT:]FORMAT'
		call:    print_action
		const_:  v('-')
		default: new_list()
		help:    "Write FORMAT during EVENT (default 'prepare') to standard output instead of " +
			"downloading files. Can be used multiple times. Examples: 'id' or " +
			"'post:{md5[:8]}'"
	)
	output.add_argument(['--Print'],
		dest:    'postprocessors'
		metavar: '[EVENT:]FORMAT'
		call:    print_action
		const_:  v('+')
		help:    'Like --print, but downloads files as well'
	)
	output.add_argument(['--print-to-file'],
		dest:    'postprocessors'
		metavar: '[EVENT:]FORMAT FILE'
		call:    print_action
		nargs:   2
		help:    'Append FORMAT during EVENT to FILE instead of downloading files. Can be used ' +
			'multiple times'
	)
	output.add_argument(['--Print-to-file'],
		dest:    'postprocessors'
		metavar: '[EVENT:]FORMAT FILE'
		call:    print_action
		const_:  v(false)
		nargs:   2
		help:    'Like --print-to-file, but downloads files as well'
	)
	output.add_argument(['--list-modules'],
		dest:   'list_modules'
		action: .store_true
		help:   'Print a list of available extractor modules'
	)
	output.add_argument(['--list-extractors'],
		dest:    'list_extractors'
		metavar: '[CATEGORIES]'
		nargs:   argparse.zero_or_more
		help:    'Print a list of extractor classes with description, (sub)category and example ' +
			'URL'
	)
	output.add_argument(['--write-log'],
		dest:    'logfile'
		metavar: 'FILE'
		call:    config_action
		help:    'Write logging output to FILE'
	)
	output.add_argument(['--write-unsupported'],
		dest:    'unsupportedfile'
		metavar: 'FILE'
		call:    config_action
		help:    'Write URLs, which get emitted by other extractors but cannot be handled, to FILE'
	)
	output.add_argument(['--write-pages'],
		dest:   'write-pages'
		nargs:  0
		call:   config_const_action
		const_: v(true)
		help:   'Write downloaded intermediary pages to files in the current directory to debug ' +
			'problems'
	)
	output.add_argument(['--print-traffic'],
		dest:   'print_traffic'
		action: .store_true
		help:   'Display sent and read HTTP traffic'
	)
	output.add_argument(['--no-colors'],
		dest:   'colors'
		action: .store_false
		help:   'Do not emit ANSI color codes in output'
	)

	mut networking := parser.add_argument_group('Networking Options')
	networking.add_argument(['-R', '--retries'],
		dest:    'retries'
		metavar: 'N'
		typ:     .integer
		call:    config_action
		help:    'Maximum number of retries for failed HTTP requests or -1 for infinite retries ' +
			'(default: 4)'
	)
	networking.add_argument(['-a', '--user-agent'],
		dest:    'user-agent'
		metavar: 'UA'
		call:    config_action
		help:    'User-Agent request header'
	)
	networking.add_argument(['--http-timeout'],
		dest:    'timeout'
		metavar: 'SECONDS'
		typ:     .float
		call:    config_action
		help:    'Timeout for HTTP connections (default: 30.0)'
	)
	networking.add_argument(['--proxy'],
		dest:    'proxy'
		metavar: 'URL'
		call:    config_action
		help:    'Use the specified proxy'
	)
	networking.add_argument(['--xff'],
		dest:    'geo-bypass'
		metavar: 'VALUE'
		call:    config_action
		help:    "Use a fake 'X-Forwarded-For' HTTP header to try bypassing geographic " +
			'restrictions. Can be IP blocks in CIDR notation or two-letter ISO 3166-2 ' +
			'country codes (12.0.0.0/8,FR,CN)'
	)
	networking.add_argument(['--source-address'],
		dest:    'source-address'
		metavar: 'IP'
		call:    config_action
		help:    'Client-side IP address to bind to'
	)
	networking.add_argument(['-4', '--force-ipv4'],
		dest:   'source-address'
		nargs:  0
		call:   config_const_action
		const_: v('0.0.0.0')
		help:   'Make all connections via IPv4'
	)
	networking.add_argument(['-6', '--force-ipv6'],
		dest:   'source-address'
		nargs:  0
		call:   config_const_action
		const_: v('::')
		help:   'Make all connections via IPv6'
	)
	networking.add_argument(['--no-check-certificate'],
		dest:   'verify'
		nargs:  0
		call:   config_const_action
		const_: v(false)
		help:   'Disable HTTPS certificate validation'
	)

	mut downloader := parser.add_argument_group('Downloader Options')
	downloader.add_argument(['-r', '--limit-rate'],
		dest:    'rate'
		metavar: 'RATE'
		call:    config_action
		help:    'Maximum download rate (e.g. 500k, 2.5M, or 800k-2M)'
	)
	downloader.add_argument(['--chunk-size'],
		dest:    'chunk-size'
		metavar: 'SIZE'
		call:    config_action
		help:    'Size of in-memory data chunks (default: 32k)'
	)
	downloader.add_argument(['--no-part'],
		dest:   'part'
		nargs:  0
		call:   config_const_action
		const_: v(false)
		help:   'Do not use .part files'
	)
	downloader.add_argument(['--no-skip'],
		dest:   'skip'
		nargs:  0
		call:   config_const_action
		const_: v(false)
		help:   'Do not skip downloads; overwrite existing files'
	)
	downloader.add_argument(['--no-mtime'],
		dest:   'mtime'
		nargs:  0
		call:   config_const_action
		const_: v(false)
		help:   'Do not set file modification times according to Last-Modified HTTP response ' +
			'headers'
	)
	downloader.add_argument(['--no-download'],
		dest:   'download'
		nargs:  0
		call:   config_const_action
		const_: v(false)
		help:   'Do not download any files'
	)

	mut sleep := parser.add_argument_group('Sleep Options')
	sleep.add_argument(['--sleep'],
		dest:    'sleep'
		metavar: 'SECONDS'
		call:    config_action
		help:    'Number of seconds to wait before each download. This can be either a constant ' +
			'value or a range (e.g. 2.7 or 2.0-3.5)'
	)
	sleep.add_argument(['--sleep-skip'],
		dest:    'sleep-skip'
		metavar: 'SECONDS'
		call:    config_action
		help:    'Number of seconds to wait after skipping a file download'
	)
	sleep.add_argument(['--sleep-extractor'],
		dest:    'sleep-extractor'
		metavar: 'SECONDS'
		call:    config_action
		help:    'Number of seconds to wait before starting data extraction for an input URL'
	)
	sleep.add_argument(['--sleep-request'],
		dest:    'sleep-request'
		metavar: 'SECONDS'
		call:    config_action
		help:    'Number of seconds to wait between HTTP requests during data extraction'
	)
	sleep.add_argument(['--sleep-retries'],
		dest:    'sleep-retries'
		metavar: '[TYPE=]SECONDS'
		call:    config_action
		help:    'Number of seconds to wait before retrying an HTTP request. Can be prefixed with ' +
			"'lin[:START[:MAX]]' or 'exp[:BASE[:START[:MAX]]]' for linear or exponential " +
			"growth between consecutive retries (e.g. '30', 'exp=40', 'lin:20=30-60'"
	)
	sleep.add_argument(['--sleep-429'],
		dest:    'sleep-429'
		metavar: '[TYPE=]SECONDS'
		call:    config_action
		help:    "Number of seconds to wait when receiving a '429 Too Many Requests' response"
	)

	mut configuration := parser.add_argument_group('Configuration Options')
	configuration.add_argument(['-o', '--option'],
		dest:    'options'
		metavar: 'KEY=VALUE'
		call:    config_parse_action
		default: new_list()
		help:    'Additional options. Example: -o browser=firefox'
	)
	configuration.add_argument(['-c', '--config'],
		dest:    'configs_extra'
		metavar: 'FILE'
		action:  .append
		help:    'Additional configuration files in default format'
	)
	configuration.add_argument(['--config-json'],
		dest:    'configs_json'
		metavar: 'FILE'
		action:  .append
		help:    'Additional configuration files in JSON format'
	)
	configuration.add_argument(['--config-yaml'],
		dest:    'configs_yaml'
		metavar: 'FILE'
		action:  .append
		help:    'Additional configuration files in YAML format'
	)
	configuration.add_argument(['--config-toml'],
		dest:    'configs_toml'
		metavar: 'FILE'
		action:  .append
		help:    'Additional configuration files in TOML format'
	)
	configuration.add_argument(['--config-type'],
		dest:    'config_type'
		metavar: 'TYPE'
		help:    'Set filetype of default configuration files (json, yaml, toml)'
	)
	configuration.add_argument(['--config-ignore'],
		dest:   'config_load'
		action: .store_false
		help:   'Do not load default configuration files'
	)
	configuration.add_argument(['--ignore-config'],
		dest:   'config_load'
		action: .store_false
		help:   argparse.suppress
	)
	configuration.add_argument(['--config-strict'],
		dest:   'config_strict'
		action: .store_true
		help:   'Exit on invalid default configuration files'
	)
	configuration.add_argument(['--config-create'],
		dest:   'config'
		action: .store_const
		const_: v('init')
		help:   'Create a basic configuration file'
	)
	configuration.add_argument(['--config-status'],
		dest:   'config'
		action: .store_const
		const_: v('status')
		help:   'Show configuration file status'
	)
	configuration.add_argument(['--config-open'],
		dest:   'config'
		action: .store_const
		const_: v('open')
		help:   'Open configuration file in external application'
	)

	mut cache := parser.add_argument_group('Cache Options')
	cache.add_argument(['--cache-file'],
		dest:    'cache_file'
		metavar: 'PATH'
		help:    'Use PATH as cache file'
	)
	cache.add_argument(['--cache-status'],
		dest:   'cache_status'
		action: .store_true
		help:   'Show cache file information'
	)
	cache.add_argument(['--cache-show'],
		dest:    'cache_show'
		metavar: 'MODULE'
		help:    'Show cached values for MODULE (ALL to show all entries, EXP to show only ' +
			'expired entries, VAL to show only valid entries)'
	)
	cache.add_argument(['--cache-clear'],
		dest:    'cache_clear'
		metavar: 'MODULE'
		help:    'Delete cached login sessions, cookies, etc. for MODULE (ALL to delete ' +
			'everything, EXP to delete only expired values)'
	)
	cache.add_argument(['--cache-vacuum'],
		dest:   'cache_vacuum'
		action: .store_const
		const_: v('vacuum')
		help:   'Clean up the cache database by removing unused space and reorganizing the data ' +
			'to improve performance'
	)
	cache.add_argument(['--clear-cache'],
		dest: 'cache_clear'
		help: argparse.suppress
	)

	mut authentication := parser.add_argument_group('Authentication Options')
	authentication.add_argument(['-u', '--username'],
		dest:    'username'
		metavar: 'USER'
		call:    config_action
		help:    'Username to login with'
	)
	authentication.add_argument(['-p', '--password'],
		dest:    'password'
		metavar: 'PASS'
		call:    config_action
		help:    'Password belonging to the given username'
	)
	authentication.add_argument(['--netrc'],
		dest:   'netrc'
		nargs:  0
		call:   config_const_action
		const_: v(true)
		help:   'Enable .netrc authentication data'
	)

	mut cookies := parser.add_argument_group('Cookie Options')
	cookies.add_argument(['-C', '--cookies'],
		dest:    'cookies'
		metavar: 'FILE'
		call:    config_action
		help:    'File to load additional cookies from'
	)
	cookies.add_argument(['--cookies-export'],
		dest:    'cookies-update'
		metavar: 'FILE'
		call:    config_action
		help:    'Export session cookies to FILE'
	)
	cookies.add_argument(['--cookies-from-browser'],
		dest:    'cookies_from_browser'
		metavar: 'BROWSER[/DOMAIN][+KEYRING][:PROFILE][::CONTAINER]'
		help:    'Name of the browser to load cookies from, with optional domain prefixed with ' +
			"'/', keyring name prefixed with '+', profile prefixed with ':', and container " +
			"prefixed with '::' ('none' for no container (default), 'all' for all " +
			'containers)'
	)

	mut selection := parser.add_argument_group('Selection Options')
	selection.add_argument(['-A', '--abort'],
		dest:    'abort'
		metavar: 'N[:TARGET]'
		help:    'Stop current extractor(s) after N consecutive file downloads were skipped. ' +
			'Specify a TARGET to set how many levels to ascend or to which subcategory to ' +
			"jump to. Examples: '-A 3', '-A 3:2', '-A 3:manga'"
	)
	selection.add_argument(['-T', '--terminate'],
		dest:    'terminate'
		metavar: 'N'
		help:    'Stop current & parent extractors and proceed with the next input URL after N ' +
			'consecutive file downloads were skipped'
	)
	selection.add_argument(['--filesize-min'],
		dest:    'filesize-min'
		metavar: 'SIZE'
		call:    config_action
		help:    'Do not download files smaller than SIZE (e.g. 500k or 2.5M)'
	)
	selection.add_argument(['--filesize-max'],
		dest:    'filesize-max'
		metavar: 'SIZE'
		call:    config_action
		help:    'Do not download files larger than SIZE (e.g. 500k or 2.5M)'
	)
	selection.add_argument(['--download-archive'],
		dest:    'archive'
		metavar: 'FILE'
		call:    config_action
		help:    'Record successfully downloaded files in FILE and skip downloading any file ' +
			'already in it'
	)
	selection.add_argument(['--date-before'],
		dest:    'date-before'
		metavar: 'DATE'
		call:    config_action
		help:    'Process only posts created before this date given in ISO 8601 format or as Unix ' +
			"timestamp (e.g. '2025-10-31', '2026-01-09T15:30:00', '1767972600')"
	)
	selection.add_argument(['--date-after'],
		dest:    'date-after'
		metavar: 'DATE'
		call:    config_action
		help:    'Process only posts created after this date. Stop extraction when an older post ' +
			'is encountered'
	)
	selection.add_argument(['--blacklist'],
		dest:    'blacklist'
		metavar: 'CATEGORIES'
		call:    config_action
		help:    'Ignore the given comma-separated category names or category:subcategory pairs ' +
			"when spawning child extractors for external URLs (e.g. 'pixiv', " +
			"'pixiv:user,*:artist')"
	)
	selection.add_argument(['--whitelist'],
		dest:    'whitelist'
		metavar: 'CATEGORIES'
		call:    config_action
		help:    'Allow only the given comma-separated category names or category:subcategory ' +
			'pairs to allow when spawning child extractors for external URLs'
	)
	selection.add_argument(['--tags-blacklist'],
		dest:    'tags-blacklist'
		metavar: 'TAGS'
		call:    config_action
		help:    'Ignore posts tagged with any of the tags given as comma-separated list or path ' +
			'to a file containing them. Danbooru blacklist rules are supported. Can be ' +
			"'/import' to use your account's blacklist. (e.g. '1girl', 'shirt,highres " +
			"-blush,smile', 'C:\\path\\to\\list.txt')"
	)
	selection.add_argument(['--tags-whitelist'],
		dest:    'tags-whitelist'
		metavar: 'TAGS'
		call:    config_action
		help:    'Allow only posts tagged with at least one of the tags given as comma-separated ' +
			'list or path to a file containing them'
	)
	selection.add_argument(['--range'],
		dest:    'file-range'
		metavar: 'RANGE'
		call:    config_action
		help:    'Index range(s) specifying which files to download. These can be either a ' +
			"constant value, range, or slice (e.g. '5', '8-20', or '1:24:3')"
	)
	selection.add_argument(['--post-range'],
		dest:    'post-range'
		metavar: 'RANGE'
		call:    config_action
		help:    "Like '--range', but for posts"
	)
	selection.add_argument(['--child-range'],
		dest:    'child-range'
		metavar: 'RANGE'
		call:    config_action
		help:    "Like '--range', but for child extractors handling manga chapters, external " +
			'URLs, etc.'
	)
	selection.add_argument(['--filter'],
		dest:    'file-filter'
		metavar: 'EXPR'
		call:    config_action
		help:    'Python expression controlling which files to download. Files for which the ' +
			'expression evaluates to False are ignored. Available keys are the ' +
			'filename-specific ones listed by \'-K\'. Example: --filter "image_width >= 1000 ' +
			'and rating in (\'s\', \'q\')"'
	)
	selection.add_argument(['--post-filter'],
		dest:    'post-filter'
		metavar: 'EXPR'
		call:    config_action
		help:    "Like '--filter', but for posts"
	)
	selection.add_argument(['--child-filter'],
		dest:    'child-filter'
		metavar: 'EXPR'
		call:    config_action
		help:    "Like '--filter', but for child extractors handling manga chapters, external " +
			'URLs, etc.'
	)
	selection.add_argument(['--file-range', '--image-range'],
		dest: 'file-range'
		call: config_action
		help: argparse.suppress
	)
	selection.add_argument(['--chapter-range'],
		dest: 'child-range'
		call: config_action
		help: argparse.suppress
	)
	selection.add_argument(['--file-filter', '--image-filter'],
		dest: 'file-filter'
		call: config_action
		help: argparse.suppress
	)
	selection.add_argument(['--chapter-filter'],
		dest: 'child-filter'
		call: config_action
		help: argparse.suppress
	)

	infojson := dict({
		'name':     v('metadata')
		'event':    v('init')
		'filename': v('info.json')
	})

	mut postprocessor := parser.add_argument_group('Post-processing Options')
	postprocessor.add_argument(['-P', '--postprocessor'],
		dest:    'postprocessors'
		metavar: 'NAME'
		action:  .append
		help:    'Activate the specified post processor'
	)
	postprocessor.add_argument(['--no-postprocessors'],
		dest:   'postprocess'
		nargs:  0
		call:   config_const_action
		const_: v(false)
		help:   'Do not run any post processors'
	)
	postprocessor.add_argument(['-O', '--postprocessor-option'],
		dest:    'options_pp'
		metavar: 'KEY=VALUE'
		call:    pp_parse_action
		default: new_dict()
		help:    'Additional post processor options'
	)
	postprocessor.add_argument(['--write-metadata'],
		dest:   'postprocessors'
		action: .append_const
		const_: v('metadata')
		help:   'Write metadata to separate JSON files'
	)
	postprocessor.add_argument(['--write-info-json'],
		dest:   'postprocessors'
		action: .append_const
		const_: infojson
		help:   'Write gallery metadata to a info.json file'
	)
	postprocessor.add_argument(['--write-infojson'],
		dest:   'postprocessors'
		action: .append_const
		const_: infojson
		help:   argparse.suppress
	)
	postprocessor.add_argument(['--write-tags'],
		dest:   'postprocessors'
		action: .append_const
		const_: dict({
			'name': v('metadata')
			'mode': v('tags')
		})
		help:   'Write image tags to separate text files'
	)
	postprocessor.add_argument(['--zip'],
		dest:   'postprocessors'
		action: .append_const
		const_: v('zip')
		help:   'Store downloaded files in a ZIP archive'
	)
	postprocessor.add_argument(['--cbz'],
		dest:   'postprocessors'
		action: .append_const
		const_: dict({
			'name':      v('zip')
			'extension': v('cbz')
		})
		help:   'Store downloaded files in a CBZ archive'
	)
	postprocessor.add_argument(['--mtime'],
		dest:    'postprocessors'
		metavar: 'NAME'
		call:    mtime_action
		help:    'Set file modification times according to metadata selected by NAME. Examples: ' +
			"'date' or 'status[date]'"
	)
	postprocessor.add_argument(['--mtime-from-date'],
		dest:   'postprocessors'
		nargs:  0
		call:   mtime_action
		const_: v('date|status[date]')
		help:   argparse.suppress
	)
	postprocessor.add_argument(['--rename'],
		dest:    'postprocessors'
		metavar: 'FORMAT'
		call:    rename_action
		const_:  v(0)
		help:    'Rename previously downloaded files from FORMAT to the current filename format'
	)
	postprocessor.add_argument(['--rename-to'],
		dest:    'postprocessors'
		metavar: 'FORMAT'
		call:    rename_action
		const_:  v(1)
		help:    'Rename previously downloaded files from the current filename format to FORMAT'
	)
	postprocessor.add_argument(['--ugoira'],
		dest:    'postprocessors'
		metavar: 'FMT'
		call:    ugoira_action
		help:    "Convert Pixiv Ugoira to FMT using FFmpeg. Supported formats are 'webm', 'mp4', " +
			"'gif', 'vp8', 'vp9', 'vp9-lossless', 'copy', 'zip'."
	)
	postprocessor.add_argument(['--ugoira-conv'],
		dest:   'postprocessors'
		nargs:  0
		call:   ugoira_action
		const_: v('vp8')
		help:   argparse.suppress
	)
	postprocessor.add_argument(['--ugoira-conv-lossless'],
		dest:   'postprocessors'
		nargs:  0
		call:   ugoira_action
		const_: v('vp9-lossless')
		help:   argparse.suppress
	)
	postprocessor.add_argument(['--ugoira-conv-copy'],
		dest:   'postprocessors'
		nargs:  0
		call:   ugoira_action
		const_: v('copy')
		help:   argparse.suppress
	)
	postprocessor.add_argument(['--exec'],
		dest:    'postprocessors'
		metavar: 'CMD'
		call:    append_command_action
		const_:  dict({
			'name': v('exec')
		})
		help:    'Execute CMD for each downloaded file. Supported replacement fields are {} or ' +
			'{_path}, {_temppath}, {_directory}, {_filename}. On Windows, use {_path_unc} or ' +
			'{_directory_unc} for UNC paths. Example: --exec "convert {} {}.png && rm {}"'
	)
	postprocessor.add_argument(['--exec-after'],
		dest:    'postprocessors'
		metavar: 'CMD'
		call:    append_command_action
		const_:  dict({
			'name':  v('exec')
			'event': v('finalize')
		})
		help:    'Execute CMD after all files were downloaded. Example: --exec-after "cd ' +
			'{_directory} && convert * ../doc.pdf"'
	)

	// restore normal behavior when adding '-4' or '-6' as arguments
	parser.has_negative_number_optionals = false

	return parser
}
