// Loggers and handlers: what gallery-dl uses of Python's logging module.
module logging

import os
import time
import gallery_dl.value

pub const debug = 10
pub const info = 20
pub const warning = 30
pub const error = 40
pub const critical = 50

// Record is a log message on its way to the handlers.
@[heap]
pub struct Record {
pub:
	name      string // of the logger
	level     int
	message   string
	created   time.Time = time.now()
	exc_text  string                 // the exception of traceback()
	extra     map[string]value.Value // "job", "extractor", "path", and "keywords"
	levelname string
}

// attr is an attribute of the record, for log format strings.
pub fn (r &Record) attr(name string) ?value.Value {
	return match name {
		'name' { value.v(r.name) }
		'levelno' { value.v(r.level) }
		'levelname' { value.v(r.levelname) }
		'message', 'msg' { value.v(r.message) }
		'created' { value.v(f64(r.created.unix_micro()) / 1_000_000) }
		'msecs' { value.v(f64(r.created.unix_milli() % 1000)) }
		'process' { value.v(os.getpid()) }
		else { r.extra[name] or { return none } }
	}
}

// dict are the attributes of the record, for the format strings of `formatter`.
pub fn (r &Record) dict() value.Value {
	d := value.new_dict()
	for name in ['name', 'msg', 'levelname', 'levelno', 'created', 'msecs', 'process', 'message'] {
		if x := r.attr(name) {
			d.set(name, x)
		}
	}
	d.set('exc_text', if r.exc_text == '' { value.none_ } else { value.v(r.exc_text) })
	for name, x in r.extra {
		d.set(name, x)
	}
	return d
}

// format_time is Python's logging.Formatter().formatTime(record, datefmt).
pub fn (r &Record) format_time(datefmt string) string {
	t := r.created.local()
	d := value.new_datetime(t.year, t.month, t.day, t.hour, t.minute, t.second, 0) or { return '' }
	if datefmt == '' {
		return d.strftime('%Y-%m-%d %H:%M:%S') + ',${t.nanosecond / 1_000_000:03}'
	}
	offset := time.offset() / 60
	sign := if offset < 0 { '-' } else { '+' }
	minutes := if offset < 0 { -offset } else { offset }
	return d.strftime(datefmt.replace('%z', '${sign}${minutes / 60:02}${minutes % 60:02}'))
}

// Handler writes the records of its level and above.
@[heap]
pub struct Handler {
pub mut:
	level  int
	format fn (r &Record) !string = default_format
	write  fn (line string) !     = write_stderr
	close  fn ()                  = fn () {}
}

fn default_format(r &Record) !string {
	return r.message
}

fn write_stderr(line string) ! {
	eprintln(line)
	flush_stderr()
}

pub fn (h &Handler) emit(r &Record) {
	h.handle(r) or {
		eprintln('--- Logging error ---\n${value.error_name(err)}: ${err.msg()}\nMessage: ${value.str_repr(r.message)}')
	}
}

fn (h &Handler) handle(r &Record) ! {
	mut line := h.format(r)!
	if r.exc_text != '' {
		line += '\n' + r.exc_text
	}
	h.write(line)!
}

// Root is the root logger: it holds the handlers.
@[heap]
pub struct Root {
pub mut:
	level    int = warning
	handlers []&Handler
}

const the_root = &Root{}

// root is Python's logging.getLogger().
pub fn root() &Root {
	return the_root
}

pub fn (mut r Root) add_handler(h &Handler) {
	r.handlers << h
}

pub fn (mut r Root) remove_handler(h &Handler) {
	r.handlers = r.handlers.filter(voidptr(it) != voidptr(h))
}

// Logger is a named logger, and gallery-dl's LoggerAdapter around one.
@[heap]
pub struct Logger {
pub mut:
	name      string
	level     int // 0: that of the root logger
	propagate bool = true
	handlers  []&Handler
	extra     map[string]value.Value
	// hook sees every message first; the message is dropped when it returns false (see actions).
	hook ?fn (level int, message string) bool
}

const the_loggers = &Loggers{}

@[heap]
struct Loggers {
mut:
	m map[string]&Logger
}

// get_logger is Python's logging.getLogger(name): always the same logger for a name.
pub fn get_logger(name string) &Logger {
	mut l := unsafe { the_loggers }
	if log := l.m[name] {
		return log
	}
	log := &Logger{
		name: name
	}
	l.m[name] = log
	return log
}

// adapter is the same logger with extra values for its records.
pub fn (l &Logger) adapter(extra map[string]value.Value) &Logger {
	return &Logger{
		name:      l.name
		level:     l.level
		propagate: l.propagate
		handlers:  l.handlers
		extra:     extra
	}
}

// enabled tells whether messages of a level go anywhere.
pub fn (l &Logger) enabled(level int) bool {
	return level >= (if l.level > 0 { l.level } else { the_root.level })
}

// log logs a message of any level, with the text of a traceback.
pub fn (l &Logger) log(level int, message string, exc_text string) {
	if hook := l.hook {
		if !hook(level, message) {
			return
		}
	}
	l.write(level, message, exc_text)
}

fn (l &Logger) write(level int, message string, exc_text string) {
	if !l.enabled(level) {
		return
	}
	r := &Record{
		name:      l.name
		level:     level
		levelname: level_name(level)
		message:   message
		exc_text:  exc_text
		extra:     l.extra
	}
	for h in l.handlers {
		if level >= h.level {
			h.emit(r)
		}
	}
	if l.propagate {
		for h in the_root.handlers {
			if level >= h.level {
				h.emit(r)
			}
		}
	}
}

pub fn (l &Logger) debug(message string) {
	l.log(debug, message, '')
}

pub fn (l &Logger) info(message string) {
	l.log(info, message, '')
}

pub fn (l &Logger) warning(message string) {
	l.log(warning, message, '')
}

pub fn (l &Logger) error(message string) {
	l.log(error, message, '')
}

// traceback logs an error as debug output, which the hook does not see. Python shows its stack there;
// V errors have none.
pub fn (l &Logger) traceback(err IError) {
	if l.enabled(debug) {
		mut text := value.error_name(err)
		if err.msg() != '' {
			text += ': ' + err.msg()
		}
		if err is value.PyError {
			if err.traceback != '' {
				text = err.traceback
			}
		}
		l.write(debug, '', text)
	}
}

// level_name is the name of a level, in lower case as gallery-dl shows it.
pub fn level_name(level int) string {
	return match level {
		debug { 'debug' }
		info { 'info' }
		warning { 'warning' }
		error { 'error' }
		critical { 'critical' }
		else { 'Level ${level}' }
	}
}

// parse_level is the number of a level given by name or number.
pub fn parse_level(x value.Value) !int {
	if x.is_int() {
		return int(x.int())
	}
	if x.is_str() {
		return match x.str().to_lower() {
			'notset' { 0 }
			'debug' { debug }
			'info' { info }
			'warning', 'warn' { warning }
			'error' { error }
			'critical', 'fatal' { critical }
			else { value.new_error('ValueError', 'Unknown level: ${x.repr()}') }
		}
	}
	return value.new_error('TypeError', 'Level not an integer or a valid string: ${x.repr()}')
}
