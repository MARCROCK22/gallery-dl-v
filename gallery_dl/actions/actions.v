// Copyright 2023-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Actions: what the options 'actions' and 'signals-actions' and the postprocessor of that name do.
module actions

import os
import time
import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.interrupt
import gallery_dl.logging
import gallery_dl.output
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, new_error, v }

// Args is what an action sees and changes. There is no job for the actions of signals.
pub struct Args {
pub:
	status &int = unsafe { nil } // the one of the job
	kwdict Value // that of the job
pub mut:
	level int // of the log message
}

pub type Action = fn (mut args Args) !

// Pair is an action as (before, after): it runs before or after a message is logged.
struct Pair {
	before ?Action
	after  ?Action
}

fn parse_pair(spec Value) !Pair {
	name, _, args := text.partition(spec.as_str('partition')!, ' ')
	return match name {
		'abort' { action_abort(args) }
		'exec' { action_exec(args) }
		'exit' { action_exit(args) }
		'flag' { action_flag(args)! }
		'keyword' { action_keyword(args) }
		'level' { action_level(args)! }
		'print' { action_print(args) }
		'raise' { action_raise(args) }
		'restart' { action_restart(args) }
		'status' { action_status(args)! }
		'terminate' { action_terminate(args) }
		'wait' { action_wait(args)! }
		else { new_error('KeyError', value.str_repr(name)) }
	}
}

fn parse_pairs(spec Value) !([]Action, []Action) {
	mut actions_before, mut actions_after := []Action{}, []Action{}
	for s in spec.iter()! {
		pair := parse_pair(s)!
		if before := pair.before {
			actions_before << before
		}
		if after := pair.after {
			actions_after << after
		}
	}
	return actions_before, actions_after
}

// parse makes one action out of the text of one, or of a list of several.
pub fn parse(spec Value) !Action {
	if spec.is_str() {
		pair := parse_pair(spec)!
		if after := pair.after {
			return after
		}
		return pair.before or { chain_actions([]) }
	}

	mut actions, actions_after := parse_pairs(spec)!
	actions << actions_after
	return chain_actions(actions)
}

// Item is an action for the messages that a pattern matches.
struct Item {
	pattern ?&re.Regex
	action  Action @[required]
}

fn (i Item) matches(message string) bool {
	pattern := i.pattern or { return true }
	return pattern.search(message) != none
}

// Actions are those for log messages: a negative level has the ones that run before a message of this
// level is logged, a positive one those that run after it.
pub struct Actions {
mut:
	m map[int][]Item
}

fn (mut a Actions) add(level int, item Item) ! {
	if level !in a.m {
		return new_error('KeyError', level.str())
	}
	a.m[level] << item
}

// key_values are the pairs of an object, or of a list of pairs.
fn key_values(actionspec Value) ![][]Value {
	mut pairs := [][]Value{}
	if actionspec.is_dict() {
		for key, val in actionspec.items() {
			pairs << [v(key), val]
		}
		return pairs
	}
	for item in actionspec.iter()! {
		pair := item.iter() or {
			return new_error('TypeError', 'cannot unpack non-iterable ${item.type_name()} object')
		}
		if pair.len > 2 {
			return new_error('ValueError', 'too many values to unpack (expected 2)')
		}
		if pair.len < 2 {
			return new_error('ValueError', 'not enough values to unpack (expected 2, got ${pair.len})')
		}
		pairs << pair
	}
	return pairs
}

fn compile(pattern string) !&re.Regex {
	return re.compile(pattern) or { return new_error('error', err.msg()) }
}

const levels = [logging.debug, logging.info, logging.warning, logging.error]

// parse_logging parses the option 'actions' of an extractor, for adapter().
pub fn parse_logging(actionspec Value) !Actions {
	mut actions := Actions{}
	for level in levels {
		actions.m[-level] = []Item{}
		actions.m[level] = []Item{}
	}

	for pair in key_values(actionspec)! {
		event, spec := pair[0], pair[1]
		mut level, _, pattern := text.partition(event.as_str('partition')!, ':')
		search := if pattern == '' { ?&re.Regex(none) } else { ?&re.Regex(compile(pattern)!) }

		mut parsed := Pair{}
		if spec.is_str() {
			parsed = parse_pair(spec)!
		} else {
			actions_before, actions_after := parse_pairs(spec)!
			parsed = Pair{
				before: chain_actions(actions_before)
				after:  chain_actions(actions_after)
			}
		}

		level = text.strip(level)
		numbers := if level == '' || level == '*' { levels } else { [level_to_int(level)!] }
		if before := parsed.before {
			for number in numbers {
				actions.add(-number, Item{ pattern: search, action: before })!
			}
		}
		if after := parsed.after {
			for number in numbers {
				actions.add(number, Item{ pattern: search, action: after })!
			}
		}
	}

	return actions
}

// parse_signals sets the actions of the option 'signals-actions' as handlers of their signals.
pub fn parse_signals(actionspec Value) ! {
	for pair in key_values(actionspec)! {
		signal_name, spec := pair[0], pair[1]
		signal_num := interrupt.signal_number(signal_name.str()) or {
			log := logging.get_logger('gallery-dl')
			log.warning("signal '${signal_name}' is not defined")
			continue
		}
		interrupt.handle(signal_num, signals_handler(parse(spec)!))!
	}
}

// adapter is a logger that does the actions for the messages that it logs: upstream's LoggerAdapter.
// `status` and `kwdict` are those of the job, which actions change.
//
// Python raises the exception of an action where the message is logged. V's log functions cannot fail:
// here interrupt.raise() gets it, and what the job calls next returns it. Until then nothing more is
// logged, as Python would no longer have been there.
pub fn adapter(logger &logging.Logger, extra map[string]Value, actions Actions, status &int, kwdict Value) &logging.Logger {
	plain := logger.adapter(extra)
	mut log := logger.adapter(extra)
	log.hook = fn [plain, actions, status, kwdict] (level int, message string) bool {
		if interrupt.is_raised() {
			return false
		}
		mut args := Args{
			status: status
			kwdict: kwdict
			level:  level
		}
		run(actions.m[-level], message, mut args) or {
			interrupt.raise(err)
			return false
		}
		plain.log(args.level, message, '')
		run(actions.m[level], message, mut args) or { interrupt.raise(err) }
		return false
	}
	return log
}

fn run(items []Item, message string, mut args Args) ! {
	for item in items {
		if item.matches(message) {
			item.action(mut args)!
		}
	}
}

fn level_to_int(level string) !int {
	return match level {
		'CRITICAL', 'FATAL', 'critical' { logging.critical }
		'ERROR', 'error' { logging.error }
		'WARN', 'WARNING', 'warning' { logging.warning }
		'INFO', 'info' { logging.info }
		'DEBUG', 'debug' { logging.debug }
		'NOTSET' { 0 }
		else { int(v(level).to_int()!.int()) }
	}
}

fn chain_actions(actions []Action) Action {
	return fn [actions] (mut args Args) ! {
		for action in actions {
			action(mut args)!
		}
	}
}

fn signals_handler(action Action) interrupt.Handler {
	return fn [action] () ! {
		mut args := Args{}
		action(mut args)!
	}
}

// --------------------------------------------------------------------

fn action_print(opts string) Pair {
	return Pair{
		after: fn [opts] (mut _ Args) ! {
			output.stdout_write(opts + '\n')!
		}
	}
}

fn action_status(opts string) !Pair {
	m := re.re(r'\s*([&|^=])=?\s*(\d+)').match_(opts) or { return no_match() }
	op := m.group(1)
	val := int(v(m.group(2)).to_int()!.int())

	return Pair{
		before: fn [op, val] (mut args Args) ! {
			mut status := args.job_status()!
			unsafe {
				*status = match op {
					'&' { *status & val }
					'|' { *status | val }
					'^' { *status ^ val }
					else { val }
				}
			}
		}
	}
}

fn action_level(opts string) !Pair {
	level := level_to_int(opts.trim_left(' ~='))!

	return Pair{
		before: fn [level] (mut args Args) ! {
			args.level = level
		}
	}
}

fn action_exec(opts string) Pair {
	return Pair{
		after: fn [opts] (mut _ Args) ! {
			mut p := util.popen(args: [opts], shell: true)!
			p.wait()!
		}
	}
}

fn action_wait(opts string) !Pair {
	if opts != '' {
		seconds := util.build_duration_func(v(opts))!
		return Pair{
			after: fn [seconds] (mut _ Args) ! {
				dt.sleep(seconds.get())
				interrupt.check()!
			}
		}
	}
	return Pair{
		after: fn (mut _ Args) ! {
			output.stdout_write('Press Enter to continue')!
			// a Ctrl+C does not end the reading of a line
			for os.is_atty(0) > 0 && !os.fd_is_pending(0) {
				interrupt.check()!
				time.sleep(50 * time.millisecond)
			}
			line := os.get_raw_line()
			interrupt.check()!
			if line == '' {
				return new_error('EOFError', 'EOF when reading a line')
			}
		}
	}
}

fn action_flag(opts string) !Pair {
	m := re.re(r'(?i)(file|post|child|download|clear)(?:\s*[= ]\s*(.+))?').match_(opts) or {
		return no_match()
	}
	flag := m.group(1).to_lower()

	if flag == 'clear' {
		return Pair{
			before: fn (mut _ Args) ! {
				mut flags := util.flags()
				flags.clear()
			}
		}
	}
	if m.has(2) && m.group(2) == 'toggle' {
		return Pair{
			before: fn [flag] (mut _ Args) ! {
				mut flags := util.flags()
				flags.set(flag, if flags.get(flag)!.is_none() { v('stop') } else { value.none_ })
			}
		}
	}

	val := if !m.has(2) {
		v('stop')
	} else if m.group(2) == 'skip' {
		v(false)
	} else if m.group(2) == 'clear' {
		value.none_
	} else {
		v(text.lower(m.group(2)))
	}

	return Pair{
		before: fn [flag, val] (mut _ Args) ! {
			mut flags := util.flags()
			flags.set(flag, val)
		}
	}
}

fn action_keyword(opts string) Pair {
	name, _, arg := text.partition(opts, ' ')
	stripped := text.strip(arg)
	val := util.json_loads(stripped) or { v(stripped) }

	return Pair{
		before: fn [name, val] (mut args Args) ! {
			args.job_kwdict()!.set(name, val)
		}
	}
}

fn action_raise(opts string) Pair {
	name, _, arg := text.partition(opts, ' ')
	return Pair{
		after: fn [name, arg] (mut _ Args) ! {
			return make_exception(name, arg)
		}
	}
}

fn action_abort(opts string) Pair {
	return Pair{
		after: fn [opts] (mut _ Args) ! {
			return exception.stop(opts)
		}
	}
}

fn action_terminate(opts string) Pair {
	return Pair{
		after: fn [opts] (mut _ Args) ! {
			return exception.terminate(opts)
		}
	}
}

fn action_restart(opts string) Pair {
	return Pair{
		after: fn [opts] (mut _ Args) ! {
			return exception.restart(opts)
		}
	}
}

fn action_exit(opts string) Pair {
	return Pair{
		after: fn [opts] (mut _ Args) ! {
			status := v(opts).to_int() or { return exception.exit_message(opts) }
			return exception.exit(int(status.int()))
		}
	}
}

fn no_match() IError {
	return new_error('AttributeError', "'NoneType' object has no attribute 'groups'")
}

fn (a &Args) job_status() !&int {
	if isnil(a.status) {
		return new_error('KeyError', "'job'")
	}
	return a.status
}

fn (a &Args) job_kwdict() !Value {
	if !a.kwdict.is_dict() {
		return new_error('KeyError', "'job'")
	}
	return a.kwdict
}

// make_exception is `exc(arg)`, or `exc()` without an argument, for an exception of gallery-dl or one
// of Python's.
fn make_exception(name string, arg string) IError {
	if kind := exception.kind_of(name) {
		return match kind {
			.auth_required {
				exception.auth_required(if arg == '' { []string{} } else { [arg] })
			}
			.challenge {
				new_error('TypeError', if arg == '' {
					"ChallengeError.__init__() missing 2 required positional arguments: 'challenge' and 'response'"
				} else {
					"ChallengeError.__init__() missing 1 required positional argument: 'response'"
				})
			}
			.stop {
				exception.stop(arg)
			}
			.filename_format, .directory_format, .filter {
				if arg == '' {
					new_error('TypeError', 'replace() argument 2 must be str, not None')
				} else {
					exception.new(kind, arg)
				}
			}
			.gallery_dl, .extraction, .input, .format, .input_file, .no_extractor {
				exception.new(kind, if arg == '' { 'None' } else { arg })
			}
			else {
				exception.new(kind, arg)
			}
		}
	}
	if name == 'SystemExit' {
		return if arg == '' { exception.exit(0) } else { exception.exit_message(arg) }
	}
	if name == 'EnvironmentError' || name == 'IOError' {
		return new_error('OSError', arg)
	}
	if name == 'KeyError' && arg != '' {
		return new_error(name, value.str_repr(arg))
	}
	if name in ['SyntaxError', 'IndentationError', 'TabError'] && arg == '' {
		return new_error(name, 'None')
	}
	if name in unicode_errors {
		return new_error('TypeError', 'function takes exactly ${unicode_errors[name]} arguments (${if arg == '' {
			0
		} else {
			1
		}} given)')
	}
	if name in exceptions {
		return new_error(name, arg)
	}
	if name in other_builtins {
		return new_error('TypeError', 'exceptions must derive from BaseException')
	}
	return new_error('Exception', arg)
}

const unicode_errors = {
	'UnicodeDecodeError':    5
	'UnicodeEncodeError':    5
	'UnicodeTranslateError': 4
}

const exceptions = ['ArithmeticError', 'AssertionError', 'AttributeError', 'BaseException',
	'BlockingIOError', 'BrokenPipeError', 'BufferError', 'BytesWarning', 'ChildProcessError',
	'ConnectionAbortedError', 'ConnectionError', 'ConnectionRefusedError', 'ConnectionResetError',
	'DeprecationWarning', 'EOFError', 'EncodingWarning', 'Exception', 'FileExistsError',
	'FileNotFoundError', 'FloatingPointError', 'FutureWarning', 'GeneratorExit', 'ImportError',
	'ImportWarning', 'IndentationError', 'IndexError', 'InterruptedError', 'IsADirectoryError',
	'KeyError', 'KeyboardInterrupt', 'LookupError', 'MemoryError', 'ModuleNotFoundError', 'NameError',
	'NotADirectoryError', 'NotImplementedError', 'OSError', 'OverflowError', 'PendingDeprecationWarning',
	'PermissionError', 'ProcessLookupError', 'RecursionError', 'ReferenceError', 'ResourceWarning',
	'RuntimeError', 'RuntimeWarning', 'StopAsyncIteration', 'StopIteration', 'SyntaxError',
	'SyntaxWarning', 'SystemError', 'TabError', 'TimeoutError', 'TypeError', 'UnboundLocalError',
	'UnicodeError', 'UnicodeWarning', 'UserWarning', 'ValueError', 'Warning', 'ZeroDivisionError']

// These are no exceptions, so that Python cannot raise what they return.
const other_builtins = ['Ellipsis', 'False', 'None', 'NotImplemented', 'True', 'abs', 'aiter',
	'all', 'anext', 'any', 'ascii', 'bin', 'bool', 'breakpoint', 'bytearray', 'bytes', 'callable',
	'chr', 'classmethod', 'compile', 'complex', 'copyright', 'credits', 'delattr', 'dict', 'dir',
	'divmod', 'enumerate', 'eval', 'exec', 'exit', 'filter', 'float', 'format', 'frozenset', 'getattr',
	'globals', 'hasattr', 'hash', 'help', 'hex', 'id', 'input', 'int', 'isinstance', 'issubclass',
	'iter', 'len', 'license', 'list', 'locals', 'map', 'max', 'memoryview', 'min', 'next', 'object',
	'oct', 'open', 'ord', 'pow', 'print', 'property', 'quit', 'range', 'repr', 'reversed', 'round',
	'set', 'setattr', 'slice', 'sorted', 'staticmethod', 'str', 'sum', 'super', 'tuple', 'type',
	'vars', 'zip']
