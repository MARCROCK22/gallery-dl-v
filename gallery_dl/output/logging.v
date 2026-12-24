module output

import os
import gallery_dl.config
import gallery_dl.expr
import gallery_dl.fs
import gallery_dl.formatter
import gallery_dl.logging
import gallery_dl.util
import gallery_dl.value { Value, new_dict, v }

pub const log_format = '[{name}][{levelname}] {message}'
pub const log_format_date = '%Y-%m-%d %H:%M:%S'
pub const log_level = logging.info
pub const log_levels = ['debug', 'info', 'warning', 'error']

// LevelFormat formats the messages of a level.
struct LevelFormat {
	fmt     &formatter.Formatter = unsafe { nil } // none is log_format
	asctime bool // whether the format has the time
}

// Formatter is a formatter that supports different formats per loglevel.
@[heap]
pub struct Formatter {
	formats map[string]LevelFormat
	datefmt string
}

// new_formatter makes a Formatter of a format string, or a dict with one for each level.
pub fn new_formatter(fmt Value, datefmt string) !&Formatter {
	mut formats := map[string]LevelFormat{}
	for level in log_levels {
		formats[level] = level_format(if fmt.is_dict() {
			fmt.get_or(level, log_format)
		} else {
			fmt
		})!
	}
	return &Formatter{
		formats: formats
		datefmt: datefmt
	}
}

fn level_format(fmt Value) !LevelFormat {
	if !fmt.is_str() {
		return value.new_error('TypeError', "'${fmt.type_name()}' object is not a format string")
	}
	if fmt.s == log_format {
		return LevelFormat{}
	}
	return LevelFormat{
		fmt:     formatter.parse(fmt.s)!
		asctime: fmt.s.contains('{asctime')
	}
}

// format is the text for a record, without its exception.
pub fn (f &Formatter) format(r &logging.Record) !string {
	level := f.formats[r.levelname] or { return value.new_error('KeyError', value.str_repr(r.levelname)) }
	if isnil(level.fmt) {
		return '[${r.name}][${r.levelname}] ${r.message}'
	}
	d := r.dict()
	if level.asctime {
		d.set('asctime', r.format_time(f.datefmt))
	}
	return level.fmt.format_map(d)!.str()
}

// FileHandler writes to a file.
@[heap]
struct FileHandler {
	path     string
	mode     string
	encoding string
mut:
	stream os.File
	opened bool
	closed bool
}

fn new_file_handler(path string, mode string, encoding string, delay bool) !&FileHandler {
	mut h := &FileHandler{
		path:     path
		mode:     mode
		encoding: encoding
	}
	if !delay {
		h.open()!
	}
	return h
}

fn (mut h FileHandler) open() ! {
	h.stream = util.open_file(h.path, h.mode) or {
		if !util.is_file_not_found(err) {
			return err
		}
		fs.makedirs(util.dirname(h.path))!
		util.open_file(h.path, h.mode)!
	}
	h.opened = true
}

fn (mut h FileHandler) write(line string) ! {
	if !h.opened {
		if h.mode == 'w' && h.closed {
			return value.new_error('AttributeError', "'NoneType' object has no attribute 'write'")
		}
		h.open()!
	}
	data := expr.encode(line + '\n', h.encoding, 'strict')!
	h.stream.write(data)!
	h.stream.flush()
}

fn (mut h FileHandler) close() {
	if h.opened {
		h.stream.close()
	}
	h.opened = false
	h.closed = true
}

// initialize_logging sets up basic logging functionality before configfiles have been loaded.
pub fn initialize_logging(loglevel int) &logging.Logger {
	// setup basic logging to stderr
	mut root := logging.root()
	root.level = 0
	root.add_handler(&logging.Handler{
		level:  loglevel
		format: format_plain
		write:  write_log_line
	})
	return logging.get_logger('gallery-dl')
}

fn format_plain(r &logging.Record) !string {
	return '[${r.name}][${r.levelname}] ${r.message}'
}

fn write_log_line(line string) ! {
	stderr_write(line + '\n')!
}

// configure_logging sets up what the options 'log', 'colors', and 'logfile' say.
pub fn configure_logging(loglevel int) ! {
	mut root := logging.root()
	mut minlevel := loglevel

	// stream logging handler
	mut handler := root.handlers[0]
	mut opts := config.interpolate(['output'], 'log')

	palette := config.interpolate(['output'], 'colors').or_none(colors_default)
	if palette.truthy() && !opts.truthy() {
		opts = v(log_format)
	}

	if opts.truthy() {
		mut logfmt := v(log_format)
		if opts.is_str() {
			logfmt = opts
			opts = new_dict()
		} else if opts.has('format') {
			logfmt = opts.get('format')
		}

		if !logfmt.is_dict() && palette.truthy() {
			formats := new_dict()
			for level in log_levels {
				color := palette.get(level)
				formats.set(level, if color.truthy() {
					v('\x1b[${color}m${logfmt}\x1b[0m')
				} else {
					logfmt
				})
			}
			logfmt = formats
		}

		f := new_formatter(logfmt, opts.get_or('format-date', log_format_date).str())!
		handler.format = fn [f] (r &logging.Record) !string {
			return f.format(r)
		}

		if opts.has('level') && handler.level == log_level {
			handler.level = logging.parse_level(opts.get('level'))!
		}

		if minlevel > handler.level {
			minlevel = handler.level
		}
	}

	// file logging handler
	file_handler, found := setup_logging_handler('logfile', lvl: loglevel)!
	if found {
		root.add_handler(file_handler)
		if minlevel > file_handler.level {
			minlevel = file_handler.level
		}
	}

	root.level = minlevel
}

@[params]
pub struct HandlerArgs {
pub:
	fmt    string = log_format
	lvl    int    = log_level
	mode   string = 'w'
	defer_ bool
}

// setup_logging_handler sets up a new logging handler for an 'output' option. It returns
// false if the option is not set, or its file cannot be used.
pub fn setup_logging_handler(key string, a HandlerArgs) !(&logging.Handler, bool) {
	mut opts := config.interpolate(['output'], key)
	if !opts.truthy() {
		return &logging.Handler{}, false
	}
	if !opts.is_dict() {
		opts = value.dict({
			'path': opts
		})
	}

	path := opts.get('path')
	log := logging.get_logger('gallery-dl')
	if !path.is_str() {
		log.warning('${key}: missing or invalid path (expected str, bytes or os.PathLike object, not ${path.type_name()})')
		return &logging.Handler{}, false
	}
	mut file := new_file_handler(util.expand_path(path.s), opts.get_or('mode', a.mode).str(),
		opts.get_or('encoding', 'utf-8').str(), opts.get_or('defer', a.defer_).truthy()) or {
		log.warning('${key}: ${err.msg()}')
		return &logging.Handler{}, false
	}

	level := logging.parse_level(opts.get_or('level', a.lvl))!
	f := new_formatter(opts.get_or('format', a.fmt), opts.get_or('format-date', log_format_date).str())!
	return &logging.Handler{
		level:  level
		format: fn [f] (r &logging.Record) !string {
			return f.format(r)
		}
		write:  fn [mut file] (line string) ! {
			file.write(line)!
		}
		close:  fn [mut file] () {
			file.close()
		}
	}, true
}
