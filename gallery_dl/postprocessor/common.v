// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

module postprocessor

import gallery_dl.archive
import gallery_dl.exception
import gallery_dl.expr
import gallery_dl.formatter
import gallery_dl.hooks
import gallery_dl.interrupt
import gallery_dl.logging
import gallery_dl.path
import gallery_dl.util
import gallery_dl.value { Value, new_error, v }

// Common is the base of the postprocessors.
@[heap]
struct Common {
	name string
	log  &logging.Logger = unsafe { nil }
mut:
	archive &archive.Archive = unsafe { nil }
}

fn new_common(job &hooks.Job, name string) Common {
	return Common{
		name: name
		log:  job.get_logger('postprocessor.' + name)
	}
}

pub fn (p &Common) repr() string {
	return p.name.capitalize() + 'PP'
}

// archive_init opens the archive of the option 'archive', and tells whether there is one.
fn (mut p Common) archive_init(job &hooks.Job, options Value, prefix ...string) !bool {
	archive_path := options.get('archive')
	if !archive_path.truthy() {
		return false
	}
	extr := job.extractor

	archive_table := options.get('archive-table')
	mut archive_prefix := options.get('archive-prefix')
	if archive_prefix.is_none() {
		archive_prefix = v(if archive_table.is_none() { extr.category } else { '' })
	}

	mut archive_format := options.get('archive-format')
	if archive_format.is_none() {
		archive_format = v((prefix[0] or { '_${p.name.to_upper()}_' }) + extr.archive_fmt)
	}

	p.archive = archive.connect(archive_path, archive_prefix, archive_format,
		table:     archive_table
		mode:      v('file')
		reuse:     options.get('archive-reuse').truthy()
		pragma:    options.get('archive-pragma')
		pathfmt:   job.pathfmt
		cache_key: '_archive_' + p.name
	) or {
		if !is_exception(err) {
			return err
		}
		p.log.warning("Failed to open ${p.name} archive at '${archive_path}' (${exception.name(err)}: ${err.msg()})")
		interrupt.check()!
		return false
	}
	p.log.debug("Using ${p.name} archive '${archive_path}'")
	interrupt.check()!
	return true
}

fn (mut p Common) archive_register(mut job hooks.Job) ! {
	job.register_hooks({
		'finalize': hooks.Callback(fn [mut p] (mut _ path.PathFormat) ! {
			p.archive_close()!
		})
	})!
}

fn (mut p Common) archive_close() ! {
	if isnil(p.archive) {
		// see ExecPP.exec_many()
		return new_error('AttributeError', "'bool' object has no attribute 'close'")
	}
	p.archive.close()
}

// register_events adds a callback to the events of the option 'event'.
fn register_events(mut job hooks.Job, options Value, default string, callback hooks.Callback) ! {
	events := options.get('event')
	names := if events.is_none() {
		[default]
	} else if events.is_str() {
		events.s.split(',')
	} else {
		events.iter()!.map(it.str())
	}
	mut callbacks := map[string]hooks.Callback{}
	for name in names {
		callbacks[name] = callback
	}
	job.register_hooks(callbacks, options)!
}

// parse_format makes a formatter of an option.
fn parse_format(format_string Value, a formatter.ParseArgs) !&formatter.Formatter {
	if format_string.is_str() {
		return formatter.parse(format_string.s, a)!
	}
	typ := format_string.type_name()
	if format_string.is_list() || format_string.is_dict() {
		return new_error('TypeError', "unhashable type: '${typ}'")
	}
	if format_string.truthy() {
		return new_error('TypeError', "'${typ}' object is not subscriptable")
	}
	logging.get_logger('formatter').error("Invalid format string '${format_string}' (TypeError: expected str, got ${typ})")
	interrupt.check()!
	return new_error('TypeError', 'expected str, got ${typ}')
}

// path_of is the text of an option that has to be a path.
fn path_of(x Value) !string {
	if !x.is_str() {
		return new_error('TypeError', 'expected str, bytes or os.PathLike object, not ${x.type_name()}')
	}
	return x.s
}

// add_strings is the `+` of a string and a value.
fn add_strings(a string, b Value) !string {
	if !b.is_str() {
		return new_error('TypeError', 'can only concatenate str (not "${b.type_name()}") to str')
	}
	return a + b.s
}

// expand_path is util.expand_path() of an option.
fn expand_path(x Value) !string {
	return util.expand_path(path_of(x)!)
}

fn items_of(x Value) !map[string]Value {
	if !x.is_dict() {
		return new_error('AttributeError', "'${x.type_name()}' object has no attribute 'items'")
	}
	return x.items()
}

// is_exception tells whether `except Exception` catches an error.
// check_pair fails for a list that cannot be unpacked into two variables.
fn check_pair(pair []Value) ! {
	if pair.len != 2 {
		return new_error('ValueError', if pair.len > 2 {
			'too many values to unpack (expected 2)'
		} else {
			'not enough values to unpack (expected 2, got ${pair.len})'
		})
	}
}

fn is_exception(err IError) bool {
	return err !is exception.Exit
		&& value.error_name(err) !in ['KeyboardInterrupt', 'GeneratorExit', 'BaseException']
}

// is_os_error tells whether `except OSError` catches an error.
fn is_os_error(err IError) bool {
	return expr.is_subclass(value.error_name(err), 'OSError')
}
