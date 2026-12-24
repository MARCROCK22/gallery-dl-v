// Copyright 2015-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// What the user sees: the standard streams, and the messages about downloads
module output

import os
import term
import gallery_dl.config
import gallery_dl.expr
import gallery_dl.interrupt
import gallery_dl.unicodedata
import gallery_dl.util
import gallery_dl.value { Value, new_dict, v }

// --------------------------------------------------------------------
// Globals

pub const tty_stdout = os.is_atty(1) > 0
pub const tty_stderr = os.is_atty(2) > 0
pub const tty_stdin = os.is_atty(0) > 0

pub const colors = os.getenv('NO_COLOR') == ''
pub const colors_default = default_colors()

pub const offset = if util.windows { 1 } else { 0 }
pub const char_skip = '# '
pub const char_success = if util.windows { '* ' } else { '✔ ' }
pub const char_ellipsies = if util.windows { '...' } else { '…' }

// Units is how the numbers of bytes are written.
struct Units {
mut:
	format_bytes fn (num i64) string = util.format_bytes_decimal
	offset_bytes int                 = 7
}

const units = &Units{}

// format_bytes is a number of bytes as the option 'units' wants it.
pub fn format_bytes(num i64) string {
	return units.format_bytes(num)
}

// configure_units chooses the units of the 'output' option 'units'.
pub fn configure_units() {
	mut u := unsafe { units }
	binary := config.get(['output'], 'units').str() in ['binary', 'base-2', 'iec']
	u.format_bytes = if binary { util.format_bytes_binary } else { util.format_bytes_decimal }
	u.offset_bytes = if binary { 8 } else { 7 }
}

fn default_colors() Value {
	res := new_dict()
	if colors {
		if tty_stdout {
			res.set('success', '1;32')
			res.set('skip', '2')
		}
		if tty_stderr {
			res.set('debug', '0;37')
			res.set('info', '1;37')
			res.set('warning', '1;33')
			res.set('error', '1;31')
		}
	}
	return res
}

// --------------------------------------------------------------------
// Standard streams

// Streams is where the text goes to. A test can replace the functions.
@[heap]
pub struct Streams {
pub mut:
	stdout fn (s string) ! = write_stdout
	stderr fn (s string) ! = write_stderr
	// ansi tells whether the terminal knows escape sequences.
	ansi bool = if util.windows { colors && os.getenv('TERM') == 'ANSI' } else { colors }
	// the options for the standard input
	stdin_encoding string = 'utf-8'
	stdin_errors   string = 'replace'
}

const the_streams = &Streams{}

// what ends a line of text
const line_end = if util.windows { '\r\n' } else { '\n' }

fn init() {
	translate_line_ends(1, true)
	translate_line_ends(2, true)
}

pub fn streams() &Streams {
	return unsafe { the_streams }
}

fn write_stdout(s string) ! {
	flush_stdout()
	write_all(1, s)!
}

fn write_stderr(s string) ! {
	flush_stderr()
	write_all(2, s)!
}

// write_all writes to a file descriptor. It does without the buffers of C, whose functions do not
// tell that nobody reads the output any more.
fn write_all(fd int, s string) ! {
	mut done := 0
	for done < s.len {
		n := unsafe { C.write(fd, s.str + done, s.len - done) }
		if n < 0 {
			errno := C.errno
			if errno == C.EINTR {
				interrupt.check()!
				continue
			}
			return value.os_error(errno)
		}
		done += int(n)
	}
}

pub fn stdout_write(s string) ! {
	the_streams.stdout(s)!
}

pub fn stderr_write(s string) ! {
	the_streams.stderr(s)!
}

// configure_standard_streams sets the encodings of the 'output' options 'stdout', 'stderr', and
// 'stdin'.
pub fn configure_standard_streams() {
	mut s := streams()
	for name in ['stdout', 'stderr', 'stdin'] {
		option := config.get(['output'], name)
		if !option.truthy() {
			continue
		}
		options := if option.is_str() {
			value.dict({
				'encoding': option
			})
		} else {
			option
		}
		encoding := options.get('encoding').or_(v('utf-8')).str()
		errors := options.get('errors').or_(v('replace')).str()
		newline := options.get('newline').or_(v(line_end)).str()

		if name == 'stdin' {
			s.stdin_encoding = encoding
			s.stdin_errors = errors
			continue
		}
		if encoding.to_lower() in ['utf-8', 'utf8'] && newline == line_end {
			continue
		}
		fd := if name == 'stdout' { 1 } else { 2 }
		write := fn [fd, encoding, errors, newline] (s string) ! {
			text := if newline in ['', '\n'] { s } else { s.replace('\n', newline) }
			data := expr.encode(text, encoding, errors)!
			translate_line_ends(fd, false)
			defer {
				translate_line_ends(fd, true)
			}
			if fd == 1 {
				write_stdout(data.bytestr())!
			} else {
				write_stderr(data.bytestr())!
			}
		}
		if name == 'stdout' {
			s.stdout = write
		} else {
			s.stderr = write
		}
	}
}

// --------------------------------------------------------------------
// Downloader output

// Output are the functions that show what happens to a download. Without one, nothing is shown.
@[heap]
pub struct Output {
pub mut:
	// start shows that a download starts.
	start fn (path string) ! = fn (path string) ! {}
	// skip shows that a download has been skipped.
	skip fn (path string) ! = fn (path string) ! {}
	// success shows that a download is complete.
	success fn (path string) ! = fn (path string) ! {}
	// progress shows how far a download is. A total of less than 0 is one that is not known.
	progress fn (bytes_total i64, bytes_downloaded i64, bytes_per_second i64) ! = fn (bytes_total i64, bytes_downloaded i64, bytes_per_second i64) ! {}
}

// select_ is output.select(): it selects a suitable output.
pub fn select_() !&Output {
	mode := config.get(['output'], 'mode')

	mut out := if mode.is_none() || mode == v('auto') {
		if tty_stdout {
			(if the_streams.ansi { color_output() } else { terminal_output() }) or { pipe_output() }
		} else {
			pipe_output()
		}
	} else if mode.is_dict() {
		custom_output(mode)!
	} else if !mode.truthy() {
		null_output()
	} else if mode.is_str() {
		match mode.s.to_lower() {
			'default', 'pipe' { pipe_output() }
			'term', 'terminal' { terminal_output()! }
			'color' { color_output()! }
			'null' { null_output() }
			else { return value.new_error('KeyError', value.str_repr(mode.s.to_lower())) }
		}
	} else {
		return value.new_error('AttributeError', "'${mode.type_name()}' object has no attribute 'lower'")
	}

	if !config.get(['output'], 'skip', v(true)).truthy() {
		out.skip = fn (path string) ! {}
	}
	return out
}

pub fn null_output() &Output {
	return &Output{}
}

pub fn pipe_output() &Output {
	return &Output{
		skip:    fn (path string) ! {
			stdout_write('${char_skip}${path}\n')!
		}
		success: fn (path string) ! {
			stdout_write('${path}\n')!
		}
	}
}

type Shorten = fn (txt string) string

// shorten_func is the function that the option 'shorten' selects for a width.
fn shorten_func(limit int) Shorten {
	shorten := config.get(['output'], 'shorten', v(true))
	if !shorten.truthy() {
		return fn (txt string) string {
			return txt
		}
	}
	if shorten == v('eaw') {
		return fn [limit] (txt string) string {
			return shorten_string_eaw(txt, limit, char_ellipsies)
		}
	}
	return fn [limit] (txt string) string {
		return shorten_string(txt, limit, char_ellipsies)
	}
}

pub fn terminal_output() !&Output {
	shorten := shorten_func(terminal_columns() - offset)
	return &Output{
		start:    fn [shorten] (path string) ! {
			stdout_write(shorten('  ${path}'))!
		}
		skip:     fn [shorten] (path string) ! {
			stdout_write('${shorten(char_skip + path)}\n')!
		}
		success:  fn [shorten] (path string) ! {
			stdout_write('\r${shorten(char_success + path)}\n')!
		}
		progress: terminal_progress
	}
}

fn terminal_progress(bytes_total i64, bytes_downloaded i64, bytes_per_second i64) ! {
	bdl := rjust(format_bytes(bytes_downloaded), units.offset_bytes)
	bps := rjust(format_bytes(bytes_per_second), units.offset_bytes)
	if bytes_total < 0 {
		stderr_write('\r${bdl}B ${bps}B/s ')!
	} else {
		percent := rjust(percentage(bytes_downloaded, bytes_total)!.str(), 3)
		stderr_write('\r${percent}% ${bdl}B ${bps}B/s ')!
	}
}

fn percentage(downloaded i64, total i64) !i64 {
	if total == 0 {
		return value.new_error('ZeroDivisionError', 'integer division or modulo by zero')
	}
	return downloaded * 100 / total
}

fn rjust(s string, width int) string {
	return if s.len < width { ' '.repeat(width - s.len) + s } else { s }
}

pub fn color_output() !&Output {
	mut out := terminal_output()!
	shorten := shorten_func(terminal_columns() - offset)

	palette := config.interpolate(['output'], 'colors').or_none(colors_default)
	color_skip := '\x1b[${palette.get_or('skip', '2')}m'
	color_success := '\r\x1b[${palette.get_or('success', '1;32')}m'

	out.start = fn [shorten] (path string) ! {
		stdout_write(shorten(path))!
	}
	out.skip = fn [shorten, color_skip] (path string) ! {
		stdout_write('${color_skip}${shorten(path)}\x1b[0m\n')!
	}
	out.success = fn [shorten, color_success] (path string) ! {
		stdout_write('${color_success}${shorten(path)}\x1b[0m\n')!
	}
	return out
}

pub fn custom_output(options Value) !&Output {
	progress := options.get('progress').or_(v('\r{0:>7}B {1:>7}B/s ')).str()
	progress_total := options.get('progress-total').or_(v('\r{3:>3}% {0:>7}B {1:>7}B/s ')).str()
	return &Output{
		skip:     custom_message(options.get('skip'))!
		start:    custom_message(options.get('start'))!
		success:  custom_message(options.get('success'))!
		progress: fn [progress, progress_total] (bytes_total i64, bytes_downloaded i64, bytes_per_second i64) ! {
			bdl := v(format_bytes(bytes_downloaded))
			bps := v(format_bytes(bytes_per_second))
			if bytes_total < 0 {
				stderr_write(expr.str_format(progress, [bdl, bps], new_dict())!)!
			} else {
				stderr_write(expr.str_format(progress_total, [bdl, bps,
					v(format_bytes(bytes_total)), v(percentage(bytes_downloaded, bytes_total)!)], new_dict())!)!
			}
		}
	}
}

// custom_message makes a function of a format string, or of the length of the rest of its line and
// a format string.
fn custom_message(option Value) !fn (path string) ! {
	mut fmt := option
	mut off := 0
	if option.is_list() {
		if option.len() != 2 {
			return value.new_error('ValueError', if option.len() > 2 {
				'too many values to unpack (expected 2)'
			} else {
				'not enough values to unpack (expected 2, got ${option.len()})'
			})
		}
		off = int(option.idx(0)!.to_int()!.int())
		fmt = option.idx(1)!
	}
	if !fmt.is_str() {
		return value.new_error('AttributeError', "'${fmt.type_name()}' object has no attribute 'format'")
	}
	format_string := fmt.s
	shorten := shorten_func(terminal_columns() - off)
	return fn [format_string, shorten] (path string) ! {
		stdout_write(expr.str_format(format_string, [v(shorten(path))], new_dict())!)!
	}
}

// terminal_columns is shutil.get_terminal_size().columns.
fn terminal_columns() int {
	columns := os.getenv('COLUMNS').trim_space().int()
	if columns > 0 {
		return columns
	}
	if !tty_stdout {
		return 80
	}
	width, _ := term.get_terminal_size()
	return if width > 0 { width } else { 80 }
}

// --------------------------------------------------------------------
// Utility functions

// shorten_string limits the width of `txt`; it assumes that all characters have a width of 1.
pub fn shorten_string(txt string, limit int, separator ...string) string {
	if txt.len <= limit || txt.runes().len <= limit {
		return txt
	}
	sep := separator[0] or { '…' }
	return cut(txt, limit - sep.runes().len, sep)
}

// cut leaves `limit` characters of a text, half of them from its start and half from its end.
fn cut(txt string, limit int, sep string) string {
	// `>> 1` rounds down, as `// 2` does
	return value.slice(txt, 0, limit >> 1) + sep + value.slice(txt, -((limit + 1) >> 1))
}

// shorten_string_eaw limits the width of `txt`; it checks for east-asian characters with a width of
// more than 1.
pub fn shorten_string_eaw(txt string, limit_ int, separator ...string) string {
	chars := txt.runes()
	char_widths := chars.map(char_width(it))
	mut text_width := 0
	for w in char_widths {
		text_width += w
	}

	if text_width <= limit_ {
		// no shortening required
		return txt
	}

	sep := separator[0] or { '…' }
	limit := limit_ - sep.runes().len
	if text_width == chars.len {
		// all characters have a width of 1
		return cut(txt, limit, sep)
	}

	// wide characters
	mut left := 0
	mut lwidth := limit >> 1
	for left < chars.len {
		lwidth -= char_widths[left]
		if lwidth < 0 {
			break
		}
		left++
	}

	mut right := chars.len - 1
	mut rwidth := ((limit + 1) >> 1) + (lwidth + char_widths[left] or { 0 })
	for right >= 0 {
		rwidth -= char_widths[right]
		if rwidth < 0 {
			break
		}
		right--
	}

	return chars[..left].string() + sep + chars[right + 1..].string()
}

fn char_width(c rune) int {
	return if c < 0x1100 {
		1
	} else if unicodedata.east_asian_width(c) in ['W', 'F'] {
		2
	} else {
		1
	}
}
