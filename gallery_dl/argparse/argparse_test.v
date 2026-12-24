module argparse

import os
import gallery_dl.exception
import gallery_dl.value { Value, json_dumps, new_dict, v }

// What option.v does not need, and so its tests do not cover. The expected values are Python's.

@[heap]
struct Output {
mut:
	text string
}

fn new_parser(mut output Output) &Parser {
	mut parser := &Parser{
		prog:      'prog'
		formatter: fn (prog string) Formatter {
			return Formatter{
				prog:       prog
				usage:      fn (prog string) string {
					return 'Usage: ${prog}\n\n'
				}
				invocation: fn (a &Action) string {
					return a.option_strings.join('|')
				}
			}
		}
		stdout:    fn [mut output] (s string) {
			output.text += s
		}
		stderr:    fn [mut output] (s string) {
			output.text += s
		}
	}
	mut group := parser.add_argument_group('Options')
	group.add_argument(['numbers'], metavar: 'N', nargs: zero_or_more, typ: .integer)
	group.add_argument(['--color'], dest: 'color', choices: v(['red', "bl'ue"]))
	group.add_argument(['--level'], dest: 'level', typ: .integer, choices: v([v(1), v(2)]))
	group.add_argument(['--one'], dest: 'one', nargs: 1)
	return parser
}

// check parses arguments, and compares the namespace without what is None, or the error message.
fn check(expected string, args ...string) {
	mut output := &Output{}
	parser := new_parser(mut output)
	check_with(parser, output, expected, args)
}

fn check_with(parser &Parser, output &Output, expected string, args []string) {
	ns := parser.parse_args(args) or {
		assert exception.name(err) == 'Exit' && err.code() == 2
		assert output.text == 'Usage: prog\nprog: error: ${expected}\n', args.str()
		return
	}
	res := new_dict()
	for key, val in ns.items() {
		if !val.is_none() {
			res.set(key, val)
		}
	}
	assert json_dumps(res) == expected, args.str()
	assert output.text == ''
}

fn test_positional() {
	check('{"numbers":[]}')
	check('{"numbers":[1,2]}', '1', '2')
	check('{"numbers":[-1]}', '-1')
	check("argument N: invalid int value: 'x'", '1', 'x')
}

fn test_choices() {
	check('{"numbers":[],"color":"red"}', '--color', 'red')
	check('{"numbers":[],"color":"bl\'ue"}', "--color=bl'ue")
	check('{"numbers":[],"level":2}', '--level', '2')
	check('argument --color: invalid choice: \'green\' (choose from \'red\', "bl\'ue")', '--color',
		'green')
	check('argument --level: invalid choice: 3 (choose from 1, 2)', '--level', '3')
}

fn test_nargs() {
	check('{"numbers":[],"one":["a"]}', '--one', 'a')
	check('{"numbers":[2],"one":["a"]}', '--one', 'a', '2')
	check('argument --one: expected 1 argument', '--one')
}

// Since Python 3.12.5; before, it was an empty list.
fn test_dashes_as_value() {
	check('{"numbers":[],"one":["--"]}', '--one=--')
}

fn test_negative_number_options() {
	for args, expected in {
		'-1':   'unrecognized arguments: -1'
		'-5 7': '{"numbers":[7],"five":1}'
		'-55':  '{"numbers":[],"five":2}'
	} {
		mut output := &Output{}
		mut parser := new_parser(mut output)
		mut group := parser.add_argument_group('More options')
		group.add_argument(['-5'], dest: 'five', action: .count)
		assert parser.has_negative_number_optionals
		check_with(parser, output, expected, args.split(' '))
	}
}

fn test_custom_action() {
	mut output := &Output{}
	mut parser := new_parser(mut output)
	mut group := parser.add_argument_group('More options')
	group.add_argument(['--sum'],
		dest:  'sum'
		nargs: 3
		typ:   .integer
		call:  fn (p &Parser, ns Value, a &Action, values Value) ! {
			mut sum := i64(0)
			for x in values.arr() {
				sum += x.int()
			}
			if sum < 0 {
				return p.error('the sum of ${a.name()} is negative')
			}
			ns.set(a.dest, sum)
		}
	)
	check_with(parser, output, '{"numbers":[],"sum":6}', ['--sum', '1', '2', '3'])
	check_with(parser, output, 'the sum of --sum is negative', ['--sum', '1', '2', '-4'])
}

fn test_format_help() {
	mut output := &Output{}
	mut parser := new_parser(mut output)
	parser.add_argument_group('Nothing')
	mut group := parser.add_argument_group('More')
	group.add_argument(['-a', '--all'], action: .store_true, dest: 'all', help: ' All \n\n of it ')
	group.add_argument(['-n'], action: .store_true, dest: 'n', help: suppress)
	os.setenv('COLUMNS', '100', true)
	assert parser.format_help() == 'Usage: prog

Options:
  numbers
  --color
  --level
  --one

More:
  -a|--all  All of it
'
}

fn test_terminal_width() {
	os.setenv('COLUMNS', '123', true)
	assert terminal_width() == 123
	os.setenv('COLUMNS', '0', true)
	assert terminal_width() >= 0
	os.unsetenv('COLUMNS')
	assert terminal_width() >= 0
}

fn test_wrap() {
	assert wrap('', 11) == []
	assert wrap('Look, goof-ball -- use the -b option!', 11) == ['Look, goof-', 'ball -- use',
		'the -b', 'option!']
	assert wrap('a-very-long-hyphenated-word and verylongwordwithouthyphens', 12) == [
		'a-very-long-',
		'hyphenated-',
		'word and ver',
		'ylongwordwit',
		'houthyphens',
	]
	assert wrap('one --option=value foo--bar x-y ab-cd 1-2', 11) == ['one --optio', 'n=value foo',
		'--bar x-y', 'ab-cd 1-2']
	assert wrap('ünï-cödé wörds äöüäöüäöüäöüäöü', 11) == [
		'ünï-cödé',
		'wörds äöüäö',
		'üäöüäöüäöü',
	]
	assert wrap('----------------------', 11) == ['-----------', '-----------']
	assert wrap('aaaaaaaaaaa bbbbbbbbbbbbbbb', 11) == ['aaaaaaaaaaa', 'bbbbbbbbbbb', 'bbbb']
	assert wrap('aaaaaaaaaa bbbbbbbbbbbbbbb', 11) == ['aaaaaaaaaa ', 'bbbbbbbbbbb', 'bbbb']
	assert wrap('https://example.org/a/b-c/d?e=f-g', 15) == ['https://example', '.org/a/b-', 'c/d?e=f-g']
}
