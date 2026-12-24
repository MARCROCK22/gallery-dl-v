module script

import os
import gallery_dl.logging
import gallery_dl.value { Value, v }

const base = os.join_path(os.vtmp_dir(), 'script_test_${os.getpid()}')

fn testsuite_begin() {
	os.mkdir_all(base)!
	os.setenv(if os.user_os() == 'windows' { 'APPDATA' } else { 'XDG_CACHE_HOME' }, os.join_path(base,
		'cache'), true)
}

fn testsuite_end() {
	os.rmdir_all(base) or {}
}

// write writes a script, and returns what the option has for its function `process`.
fn write(name string, source string) string {
	path := os.join_path(base, name)
	os.write_file(path, source) or { panic(err) }
	return path + ':process'
}

fn compiled(spec string) !&Script {
	return open(spec, logging.get_logger('test'))!
}

fn programs() []string {
	return os.ls(os.join_path(base, 'cache', 'gallery-dl', 'scripts')) or { [] }
}

fn json(s string) Value {
	return value.json_loads(s) or { panic(err) }
}

fn message(err IError) string {
	return '${value.error_name(err)}: ${err.msg()}'
}

fn test_wrap() {
	assert wrap('import os\n\nfn a() ! {}\n', 'a', false) == 'import gdl_script; import os\n\nfn a() ! {}\n\nfn main() { gdl_script.serve(a) }\n'
	assert wrap('// x\r\nmodule main\r\nimport os', 'a', false) == '// x\r\nmodule main; import gdl_script\nimport os\nfn main() { gdl_script.serve(a) }\n'
	assert wrap('#!/usr/bin/env -S v\nfn a() ! {}', 'a', true) == '#!/usr/bin/env -S v\nimport gdl_script; fn a() ! {}\ngdl_script.serve(a)\n'
	assert wrap('', 'a', true) == 'import gdl_script; \ngdl_script.serve(a)\n'
}

fn test_changes() {
	mut s := compiled(write('changes.v', 'module main

import json2

pub fn process(mut meta map[string]json2.Any) ! {
	title := (meta[\'title\'] or { json2.Any(\'\') }).str()
	if title == \'fail\' {
		meta[\'title\'] = json2.Any(\'lost\')
		return error(\'no "title"\\n\')
	}
	if title == \'panic\' {
		panic(\'at the disco\')
	}
	meta[\'title\'] = json2.Any(title.to_upper())
	meta[\'tags\'] = json2.Any([json2.Any(\'a\'), json2.Any(\'ñ\')])
	meta[\'count\'] = json2.Any(3)
	meta.delete(\'old\')
}
'))!
	meta := json('{"title": "a b", "old": 1, "same": {"a": [1, 2.5, null, true, "\\ud83d\\ude00\\n"]},
		"id": 18446744073709551615, "float": 30.0, "date": "2026-12-24 00:00:00"}')
	for _ in 0 .. 2 {
		changed, removed := s.call(meta)!
		assert changed == json('{"title": "A B", "tags": ["a", "ñ"], "count": 3}')
		assert removed == ['old']
	}
	// a line that is longer than what a pipe holds
	changed, _ := s.call(value.dict({
		'title': v('x'.repeat(300_000))
	}))!
	assert changed.get('title') == v('X'.repeat(300_000))

	mut res := ''
	s.call(json('{"title": "fail"}')) or { res = message(err) }
	assert res == 'RuntimeError: no "title"\n'
	s.call(json('{"title": "panic"}')) or { res = message(err) }
	assert res.starts_with('RuntimeError: ${s.name} has ended with status ')
	// it starts again
	again, _ := s.call(json('{"title": "c"}'))!
	assert again.get('title') == v('C')
}

fn test_vsh() {
	spec := write('files.vsh', "#!/usr/bin/env -S v run

import json2

const suffix = '.txt'
fn process(mut meta map[string]json2.Any) ! {
	path := (meta['_path'] or { return error('no path') }).str()
	write_file(path + suffix, 'x')!
	println('from the script')
	meta['files'] = json2.Any(ls(dir(path))!.filter(it.ends_with(suffix)).len)
}
")
	mut s := compiled(spec)!
	os.mkdir_all(os.join_path(base, 'files'))!
	changed, removed := s.call(value.dict({
		'_path': v(os.join_path(base, 'files', 'a'))
	}))!
	assert changed == json('{"files": 1}')
	assert removed.len == 0
	assert os.read_file(os.join_path(base, 'files', 'a.txt'))! == 'x'
}

fn test_compile() {
	source := '// a script

import json2

fn process(mut meta map[string]json2.Any) ! {
}
'
	spec := write('compile.v', source)
	before := programs().len
	first := compiled(spec)!
	assert programs().len == before + 1

	// it does not need V any more
	path := os.getenv('PATH')
	os.setenv('PATH', base, true)
	second := compiled(spec)!
	assert second.program == first.program
	mut res := ''
	compiled(write('other.v', source)) or { res = message(err) }
	os.setenv('PATH', path, true)
	assert res == "FileNotFoundError: V is needed to compile '${os.join_path(base, 'other.v')}', and it is not installed"

	// the new program takes the place of the old one
	compiled(write('compile.v', source + '\n'))!
	assert programs().len == before + 1
	assert !os.exists(first.program)

	compiled(write('compile.v', source.replace('{\n}', '{\n\tnothing()\n}'))) or { res = message(err) }
	assert res.starts_with("RuntimeError: V cannot compile '${os.join_path(base, 'compile.v')}':\n"), res
	assert res.contains('compile.v:6:2: error: unknown function: nothing'), res
	assert !res.contains('scripts'), res
	assert programs().len == before + 1
}

// test_docs compiles the script of docs/v-scripts.md.
fn test_docs() {
	docs := os.read_file(os.join_path(@VMODROOT, 'docs', 'v-scripts.md'))!
	mut s := compiled(write('docs.v', docs.find_between('```v\n', '```')))!
	file := os.join_path(base, 'docs.v')
	changed, _ := s.call(value.dict({
		'_path': v(file)
	}))!
	assert changed == value.dict({
		'size': v(int(os.file_size(file)))
	})
}

fn test_spec() {
	for spec, expected in {
		'':                     "ValueError: '' is not '<file>:<function>'"
		'a.v':                  "ValueError: 'a.v' is not '<file>:<function>'"
		'a.v:':                 "ValueError: 'a.v:' is not '<file>:<function>'"
		'C:\\a.v':              "ValueError: 'C:\\a.v' is not '<file>:<function>'"
		'a.py:process':         "ValueError: 'a.py' is no .v or .vsh file"
		'/missing/a.v:process': "FileNotFoundError: [Errno 2] No such file or directory: '/missing/a.v'"
	} {
		mut res := ''
		compiled(spec) or { res = message(err) }
		assert res == expected
	}
}
