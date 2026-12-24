// The parser of the command line: what gallery-dl uses of Python's argparse module, with its
// messages and its quirks. They are those of Python 3.13; 3.10 differs in a few wrong command lines.
module argparse

import os
import gallery_dl.exception
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Value, new_dict, new_list, v }

// suppress is the help of an argument that the help text leaves out.
pub const suppress = '==SUPPRESS=='

// The `nargs` of an action that are not a number.
pub const single = -1 // one argument: the value is not a list of it, but the argument itself
pub const zero_or_more = -2 // Python's '*'

pub enum Kind {
	store
	store_const
	store_true
	store_false
	append
	append_const
	count
	help
	version
}

pub enum Type {
	text
	integer
	float
}

// ActionFn is what a custom action does with the values of an argument: an Action's __call__.
// `ns` is the namespace, a dict.
// V bug: https://github.com/vlang/v/issues/35888 (`Value` without its module)
pub type ActionFn = fn (p &Parser, ns value.Value, a &Action, values value.Value) !

// Action is what happens for an argument.
@[heap; params]
pub struct Action {
pub:
	option_strings []string
	action         Kind
	call           ?ActionFn // a custom action, instead of `action`
	dest           string
	nargs          int = single
	const_         Value
	default        Value
	typ            Type
	choices        Value // a list
	version        string
	metavar        string
	help           string
}

// name is the argument in an error message.
fn (a &Action) name() string {
	return if a.option_strings.len > 0 {
		a.option_strings.join('/')
	} else if a.metavar != '' {
		a.metavar
	} else {
		a.dest
	}
}

// Group is a section of the help text.
@[heap]
pub struct Group {
	title string
mut:
	parser  &Parser
	actions []&Action
}

@[heap]
pub struct Parser {
pub mut:
	prog      string = os.file_name(os.args[0])
	formatter fn (prog string) Formatter @[required]
	// whether an option looks like a negative number: then '-1' is an unknown option, and not a value
	has_negative_number_optionals bool
	stdout                        fn (s string) = write_stdout
	stderr                        fn (s string) = write_stderr
	actions                       []&Action
mut:
	options map[string]&Action // by their option strings
	groups  []&Group
}

fn write_stdout(s string) {
	print(s)
	flush_stdout()
}

fn write_stderr(s string) {
	eprint(s)
	flush_stderr()
}

pub fn (mut p Parser) add_argument_group(title string) &Group {
	group := &Group{
		title:  title
		parser: p
	}
	p.groups << group
	return group
}

// add_argument adds an option, whose option strings are like '-o' or '--option', or a positional
// argument, which has a name instead. Positional arguments are of any number: `zero_or_more`.
pub fn (mut g Group) add_argument(option_strings []string, a Action) {
	positional := !option_strings[0].starts_with('-')
	action := &Action{
		...a
		option_strings: if positional { []string{} } else { option_strings }
		dest:           if positional {
			option_strings[0]
		} else if a.call == none && a.action in [.help, .version] {
			suppress
		} else {
			a.dest
		}
		nargs:          if a.call == none && a.action !in [.store, .append] { 0 } else { a.nargs }
		const_:         match a.action {
			.store_true { v(true) }
			.store_false { v(false) }
			else { a.const_ }
		}
		default:        match a.action {
			.store_true { v(false) }
			.store_false { v(true) }
			else { a.default }
		}
	}
	g.actions << action
	g.parser.actions << action
	for option_string in action.option_strings {
		g.parser.options[option_string] = action
		if is_negative_number(option_string) {
			g.parser.has_negative_number_optionals = true
		}
	}
}

fn is_negative_number(s string) bool {
	return re.re(r'^-\d+$|^-\d*\.\d+$').match_(s) != none
}

// parse_args is the namespace of the arguments: the value of every `dest`. The error is an
// exception.Exit after --help, --version, or an error message.
pub fn (p &Parser) parse_args(args []string) !Value {
	ns := new_dict()
	for a in p.actions {
		if a.dest != suppress && !ns.has(a.dest) {
			ns.set(a.dest, a.default.copy())
		}
	}
	mut r := &Run{
		p:           p
		args:        args
		ns:          ns
		positionals: p.actions.filter(it.option_strings.len == 0)
	}
	r.run()!
	if r.extras.len > 0 {
		return p.error('unrecognized arguments: ${r.extras.join(' ')}')
	}
	return ns
}

// Match is an option in an argument, and the value in it: '--option=value', '-ovalue'.
struct Match {
	action       ?&Action // none for an unknown option
	option       string
	sep          string // '=' if there is one before the value
	explicit_arg ?string
}

// Taken is an option with its arguments.
struct Taken {
	action &Action
	args   []string
}

// Run is the parsing of a list of arguments.
struct Run {
	p    &Parser
	args []string
	ns   Value
mut:
	// what each argument is: 'O' for an option, 'A' for any other, and '-' for the '--' that makes
	// all those after it 'A'
	pattern     []u8
	options     map[int][]Match // more than one for an ambiguous option
	positionals []&Action
	extras      []string
}

fn (mut r Run) run() ! {
	mut last := -1 // the last option
	for i, arg in r.args {
		if `-` in r.pattern {
			r.pattern << `A`
		} else if arg == '--' {
			r.pattern << `-`
		} else {
			matches := r.p.parse_optional(arg)
			if matches.len > 0 {
				r.pattern << `O`
				r.options[i] = matches
				last = i
			} else {
				r.pattern << `A`
			}
		}
	}

	// positional arguments and options, until the last option
	mut start := 0
	for start <= last {
		mut next := start
		for r.pattern[next] != `O` {
			next++
		}
		if start != next {
			end := r.consume_positionals(start)!
			if end > start {
				start = end
				continue
			}
			// all positional arguments have their values already
			r.extras << r.args[start..next]
		}
		start = r.consume_optional(next)!
	}

	// the positional arguments after the last option
	stop := r.consume_positionals(start)!
	r.extras << r.args[stop..]
}

// consume_optional takes the action of the option at an index, and returns where its arguments end.
fn (mut r Run) consume_optional(start int) !int {
	matches := r.options[start] or { []Match{} }
	if matches.len > 1 {
		names := matches.map(it.option).join(', ')
		return r.p.error('ambiguous option: ${r.args[start]} could match ${names}')
	}
	m := matches[0]
	mut action := m.action or {
		r.extras << r.args[start]
		return start + 1
	}
	mut option := m.option
	mut sep := m.sep
	mut explicit_arg := m.explicit_arg
	mut taken := []Taken{} // -xyz is the same as -x -y -z if no args are required
	mut stop := start + 1
	for {
		arg := explicit_arg or {
			// the arguments are the following strings
			stop += r.p.match_argument(action, r.pattern[stop..])!
			taken << Taken{action, r.args[start + 1..stop]}
			break
		}
		count := r.p.match_argument(action, [u8(`A`)])!
		if count == 1 {
			taken << Taken{action, [arg]}
			break
		}
		if count != 0 || option.starts_with('--') || arg == '' || sep != '' || arg[0] == `-` {
			return r.p.argument_error(action, 'ignored explicit argument ${value.str_repr(arg)}')
		}
		// another option in the rest of the string
		taken << Taken{action, []}
		option = '-' + arg[..1]
		action = r.p.options[option] or {
			r.extras << '-' + arg
			break
		}
		sep = if arg[1..].starts_with('=') { '=' } else { '' }
		rest := arg[1 + sep.len..]
		explicit_arg = if arg.len > 1 { ?string(rest) } else { none }
	}
	for t in taken {
		r.take_action(t.action, t.args)!
	}
	return stop
}

// consume_positionals takes the actions of the positional arguments that are left, and returns
// where their values end. The first one gets them all.
fn (mut r Run) consume_positionals(start int) !int {
	mut stop := start
	for action in r.positionals {
		mut args := []string{}
		for stop < r.args.len && r.pattern[stop] != `O` {
			if r.pattern[stop] == `A` {
				args << r.args[stop]
			}
			stop++
		}
		r.take_action(action, args)!
	}
	r.positionals.clear()
	return stop
}

fn (r &Run) take_action(a &Action, args []string) ! {
	mut values := []Value{cap: args.len}
	for arg in args {
		values << r.p.get_value(a, arg)!
	}
	val := if a.nargs == single { values[0] } else { v(values) }

	if call := a.call {
		call(r.p, r.ns, a, val)!
		return
	}
	match a.action {
		.store {
			r.ns.set(a.dest, val)
		}
		.store_const, .store_true, .store_false {
			r.ns.set(a.dest, a.const_)
		}
		.append, .append_const {
			items := if r.ns.get(a.dest).is_none() { new_list() } else { r.ns.get(a.dest).copy() }
			items.push(if a.action == .append { val } else { a.const_ })
			r.ns.set(a.dest, items)
		}
		.count {
			r.ns.set(a.dest, r.ns.get(a.dest).int() + 1)
		}
		.help {
			r.p.print_help()
			return exception.exit(0)
		}
		.version {
			f := r.p.formatter(r.p.prog)
			r.p.stdout(f.format_text(a.version))
			return exception.exit(0)
		}
	}
}

// parse_optional are the options that an argument can be: none for a positional argument, and more
// than one for an ambiguous one.
fn (p &Parser) parse_optional(arg string) []Match {
	if !arg.starts_with('-') {
		return []
	}
	if action := p.options[arg] {
		return [Match{
			action: action
			option: arg
		}]
	}
	if arg.len == 1 {
		return []
	}

	prefix, sep, val := text.partition(arg, '=')
	explicit_arg := if sep == '' { none } else { ?string(val) }
	if action := p.options[prefix] {
		return [Match{action, prefix, sep, explicit_arg}]
	}
	mut matches := []Match{}
	if arg.starts_with('--') {
		// an abbreviation
		for option, action in p.options {
			if option.starts_with(prefix) {
				matches << Match{action, option, sep, explicit_arg}
			}
		}
	} else if action := p.options[arg[..2]] {
		// single character options can be concatenated with their arguments
		matches << Match{action, arg[..2], '', ?string(arg[2..])}
	}
	if matches.len > 0 {
		return matches
	}

	// if it was not found as an option, but it looks like a negative number, it was meant to be
	// positional unless there are negative-number-like options
	if is_negative_number(arg) && !p.has_negative_number_optionals {
		return []
	}
	// if it contains a space, it was meant to be a positional
	if arg.contains(' ') {
		return []
	}
	return [Match{
		option: arg
	}]
}

// match_argument is how many of the arguments in a pattern are those of an option. A number of
// arguments takes options too.
fn (p &Parser) match_argument(a &Action, pattern []u8) !int {
	mut n := 0
	for n < pattern.len && (pattern[n] == `A` || (a.nargs > 0 && pattern[n] == `O`)) {
		n++
	}
	if a.nargs == zero_or_more {
		return n
	}
	if a.nargs == single {
		if n == 0 {
			return p.argument_error(a, 'expected one argument')
		}
		return 1
	}
	if n < a.nargs {
		plural := if a.nargs == 1 { '' } else { 's' }
		return p.argument_error(a, 'expected ${a.nargs} argument${plural}')
	}
	return a.nargs
}

// get_value converts an argument to the type of an action.
fn (p &Parser) get_value(a &Action, arg string) !Value {
	val := match a.typ {
		.text {
			v(arg)
		}
		.integer {
			value.parse_int(text.strip(arg), 10) or {
				return p.argument_error(a, 'invalid int value: ${value.str_repr(arg)}')
			}
		}
		.float {
			v(value.parse_float(text.strip(arg)) or {
				return p.argument_error(a, 'invalid float value: ${value.str_repr(arg)}')
			})
		}
	}
	if !a.choices.is_none() && !a.choices.contains(val) {
		choices := a.choices.arr().map(value.str_repr(it.str())).join(', ')
		return p.argument_error(a, 'invalid choice: ${value.str_repr(val.str())} (choose from ${choices})')
	}
	return val
}

pub fn (p &Parser) format_usage() string {
	f := p.formatter(p.prog)
	return f.format_usage()
}

pub fn (p &Parser) format_help() string {
	f := p.formatter(p.prog)
	return f.format_help(p.groups)
}

pub fn (p &Parser) print_help() {
	p.stdout(p.format_help())
}

// error prints the usage and a message: `return parser.error('...')`. The error that it returns
// ends the program with status 2.
pub fn (p &Parser) error(message string) IError {
	p.stderr(p.format_usage())
	p.stderr('${p.prog}: error: ${message}\n')
	return exception.exit(2)
}

fn (p &Parser) argument_error(a &Action, message string) IError {
	return p.error('argument ${a.name()}: ${message}')
}
