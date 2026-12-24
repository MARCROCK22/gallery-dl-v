module option

import os
import gallery_dl.argparse
import gallery_dl.exception
import gallery_dl.logging
import gallery_dl.value { Value, json_dumps, json_loads, v }

// The files of testdata/ have what upstream's parser does; testdata/generate.py makes them.
fn testdata(name string) string {
	return os.read_file(os.join_path(os.dir(@FILE), 'testdata', name)) or { panic(err) }
}

@[heap]
struct Output {
mut:
	stdout string
	stderr string
}

fn new_parser(mut output Output) &Parser {
	mut parser := build_parser()
	parser.prog = 'gallery-dl'
	parser.stdout = fn [mut output] (s string) {
		output.stdout += s
	}
	parser.stderr = fn [mut output] (s string) {
		output.stderr += s
	}
	return parser
}

fn test_cases() {
	rows := json_loads(testdata('cases.json'))!.arr()
	defaults := rows[0].get('namespace')
	mut seen := map[string]bool{}
	for row in rows {
		args := row.get('args').strings()
		for arg in args {
			seen[arg.all_before('=')] = true
		}
		mut output := &Output{}
		parser := new_parser(mut output)
		ns := parser.Parser.parse_args(args) or {
			if row.has('exception') {
				exc := row.get('exception').strings()
				assert exception.name(err) == exc[0], args.str()
				assert err.msg() == exc[1], args.str()
				continue
			}
			assert exception.name(err) == 'Exit', args.str()
			assert err.code() == int(row.at('status')!.int()), args.str()
			assert output.stderr == row.get('stderr').s, args.str()
			if err.code() == 0 && !row.has('stdout') {
				assert output.stdout == parser.format_help()
			} else {
				assert output.stdout == row.get('stdout').s, args.str()
			}
			continue
		}
		assert json_dumps(ns) == json_dumps(defaults.merge(row.at('namespace')!)), args.str()
		assert output.stdout + output.stderr == '', args.str()
	}

	// every option of the help text is in a case
	for word in testdata('help_132.txt').split_any(' ,\n') {
		if word.starts_with('-') && word.len > 1 && word[1..].trim_left('-') != '' {
			assert word in seen || word == '-blush', word
		}
	}
}

fn test_help() {
	mut output := &Output{}
	parser := new_parser(mut output)
	columns := os.getenv_opt('COLUMNS')
	for width in [30, 50, 80, 132] {
		os.setenv('COLUMNS', width.str(), true)
		expected := testdata('help_${width}.txt')
		help := parser.format_help()
		lines := help.split_into_lines()
		for i, line in expected.split_into_lines() {
			assert lines[i] or { '' } == line, 'line ${i + 1} of ${width} columns'
		}
		assert help == expected
	}
	if val := columns {
		os.setenv('COLUMNS', val, true)
	} else {
		os.unsetenv('COLUMNS')
	}
}

fn test_args_default() {
	args := build_parser().parse_args([])!
	assert args.filename == ''
	assert args.directory == none
	assert args.extractor_sources == []
	assert args.update == ''
	assert args.urls == []
	assert args.input_files == []
	assert args.loglevel == logging.info
	assert args.list_urls == 0
	assert args.dump_json == 0
	assert args.jobtype == .download
	assert args.postprocessors == v([]Value{})
	assert !args.list_modules
	assert args.list_extractors == none
	assert !args.print_traffic
	assert args.colors
	assert args.options.len == 0
	assert args.configs_extra == []
	assert args.configs_json == []
	assert args.configs_yaml == []
	assert args.configs_toml == []
	assert args.config_type == ''
	assert args.config_load
	assert !args.config_strict
	assert !args.server
	assert args.config == ''
	assert args.cache_file == none
	assert !args.cache_status
	assert args.cache_show == ''
	assert args.cache_clear == ''
	assert !args.cache_vacuum
	assert args.cookies_from_browser == ''
	assert args.abort == ''
	assert args.terminate == ''
	assert args.options_pp == value.new_dict()
}

fn test_args() {
	args := build_parser().parse_args(['-f', '{id}', '-D', '', '-X', 'a', '-X', 'b', '--update-to',
		'dev', '-i', '-', '-I', 'urls.txt', '-x', 'list', '-v', '-gg', '-J', '-j', '-K', '-P',
		'zip', '--cbz', '--list-modules', '--list-extractors', 'pixiv', 'imgur', '--print-traffic',
		'--no-colors', '-o', 'a.b.c={"d": [1]}', '-u', 'me', '-c', '1', '--config-json', '2',
		'--config-yaml', '3', '--config-toml', '4', '--config-type', 'yaml', '--config-ignore',
		'--config-strict', '-S', '--config-open', '--cache-file', 'c.db', '--cache-status',
		'--cache-show', 'ALL', '--cache-clear', 'EXP', '--cache-vacuum', '--cookies-from-browser',
		'firefox', '-A', '3:manga', '-T', '5', '-O', 'x=2.5', 'url1', 'url2'])!
	assert args.filename == '{id}'
	assert args.directory or { 'none' } == ''
	assert args.extractor_sources == ['a', 'b']
	assert args.update == 'dev'
	assert args.urls == ['url1', 'url2']
	assert args.input_files == [InputFile{'-', ''}, InputFile{'urls.txt', 'c'}, InputFile{'list', 'd'}]
	assert args.loglevel == logging.debug
	assert args.list_urls == 2
	assert args.dump_json == 129
	assert args.jobtype == .keyword
	assert args.postprocessors.repr() == "['zip', {'name': 'zip', 'extension': 'cbz'}]"
	assert args.list_modules
	assert args.list_extractors or { [] } == ['pixiv', 'imgur']
	assert args.print_traffic
	assert !args.colors
	assert args.options.len == 2
	assert args.options[0].path == ['a', 'b']
	assert args.options[0].key == 'c'
	assert args.options[0].val.repr() == "{'d': [1]}"
	assert args.options[1].path == []
	assert args.options[1].key == 'username'
	assert args.options[1].val == v('me')
	assert args.configs_extra == ['1']
	assert args.configs_json == ['2']
	assert args.configs_yaml == ['3']
	assert args.configs_toml == ['4']
	assert args.config_type == 'yaml'
	assert !args.config_load
	assert args.config_strict
	assert args.server
	assert args.config == 'open'
	assert args.cache_file or { 'none' } == 'c.db'
	assert args.cache_status
	assert args.cache_show == 'ALL'
	assert args.cache_clear == 'EXP'
	assert args.cache_vacuum
	assert args.cookies_from_browser == 'firefox'
	assert args.abort == '3:manga'
	assert args.terminate == '5'
	assert args.options_pp.repr() == "{'x': 2.5}"
}

fn test_jobtype() {
	for option, jobtype in {
		'-s':               JobType.simulation
		'-E':               .info
		'--list-keywords':  .keyword
		'--extractor-info': .info
	} {
		assert build_parser().parse_args([option])!.jobtype == jobtype
	}
}

// A parser can be used again: what it returned before does not change.
fn test_parse_again() {
	parser := build_parser()
	first := parser.parse_args(['-u', 'me', '-N', 'id', '-O', 'a=1'])!
	second := parser.parse_args(['-O', 'b=1'])!
	assert first.options.len == 4
	assert first.options_pp.repr() == "{'a': 1}"
	assert second.options.len == 0
	assert second.postprocessors.len() == 0
	assert second.options_pp.repr() == "{'b': 1}"
}

fn test_error() {
	mut output := &Output{}
	parser := new_parser(mut output)
	err := parser.error("The following arguments are required: URL\nUse 'gallery-dl --help' to get a list of all options.")
	assert err.code() == 2
	assert output.stderr == "Usage: gallery-dl [OPTIONS] URL [URL...]
gallery-dl: error: The following arguments are required: URL
Use 'gallery-dl --help' to get a list of all options.
"
}

fn test_deprecated_config_const_action() {
	mut output := &Output{}
	mut parser := new_parser(mut output)
	mut group := parser.add_argument_group('Deprecated')
	group.add_argument(['-Z', '--old'],
		dest:    'new-key'
		nargs:   0
		call:    deprecated_config_const_action
		const_:  v('x')
		choices: v('--new')
		help:    argparse.suppress
	)
	args := parser.parse_args(['--old'])!
	assert output.stderr == 'Warning: -Z/--old is deprecated. Use --new instead.\n'
	assert args.options.len == 1
	assert args.options[0].key == 'new-key'
	assert args.options[0].val == v('x')
}

fn test_split_path() {
	$if !windows {
		for path, expected in {
			'':       ['', '']
			'a':      ['', 'a']
			'/':      ['/', '']
			'/a':     ['/', 'a']
			'//a':    ['//', 'a']
			'a/':     ['a', '']
			'a//b/c': ['a//b', 'c']
			'a/b//c': ['a/b', 'c']
		} {
			dir, name := split_path(path)
			assert [dir, name] == expected
		}
	}
}
