module postprocessor

import os
import gallery_dl.actions
import gallery_dl.archive
import gallery_dl.config
import gallery_dl.exception
import gallery_dl.extractor
import gallery_dl.hooks
import gallery_dl.interrupt
import gallery_dl.logging
import gallery_dl.output
import gallery_dl.path
import gallery_dl.re
import gallery_dl.util
import gallery_dl.value { Value, dict, new_dict, new_list, v }
import gallery_dl.zipfile

const none_ = value.none_
const basedir = os.join_path(os.temp_dir(), 'gdl-postprocessor-${os.getpid()}')

fn testsuite_begin() {
	os.mkdir_all(basedir)!
	// before Python is started
	os.setenv('PYTHONPATH', basedir, true)
	os.write_file(os.join_path(basedir, 'gdl_module.py'), '
def calc(kwdict):
    kwdict["_result"] = kwdict["_value"] * 2

def calc_fma(kwdict, a, b, c):
    kwdict["_result"] = a * b + int(c)
')!
}

fn testsuite_end() {
	os.rmdir_all(basedir) or {}
}

// Mock has replaced what a postprocessor writes to and starts.
@[heap]
struct Mock {
mut:
	job    &hooks.Job = unsafe { nil }
	status int
	log    Value = new_list()
	stdout Value = new_list()
	calls  []util.PopenArgs
	waits  int
	result int // the exit status of the programs
	// what it was before
	handler &logging.Handler = unsafe { nil }
	write   fn (s string) !  = unsafe { nil }
}

fn new_mock(data map[string]Value) &Mock {
	config.clear()
	config.set([], 'base-directory', v(basedir))
	cls := &extractor.Class{
		name:        'NoopExtractor'
		category:    'generic'
		pattern:     'noop'
		archive_fmt: '{filename}.{extension}'
	}
	mut site := cls.make(re.re('noop').match_('noop') or { panic('no match') }) or { panic(err) }
	mut m := &Mock{}
	m.job = &hooks.Job{
		extractor: site.base()
		pathfmt:   path.new_path_format(site.base()) or { panic(err) }
		status:    &m.status
	}
	m.next(data)

	mut streams := output.streams()
	m.write = streams.stdout
	streams.stdout = fn [m] (s string) ! {
		m.stdout.push(s)
	}
	m.handler = &logging.Handler{
		format: fn (r &logging.Record) !string {
			return '${r.levelname}:${r.name}:${r.message}'
		}
		write:  fn [m] (line string) ! {
			m.log.push(line)
		}
	}
	mut root := logging.root()
	root.add_handler(m.handler)
	root.level = logging.debug
	util.set_popen(fn [mut m] (a util.PopenArgs) !&util.Popen {
		m.calls << a
		return util.mock_popen(fn [mut m] () !int {
			m.waits++
			return m.result
		})
	})
	return m
}

fn (mut m Mock) next(data map[string]Value) {
	kwdict := dict({
		'category':  v('test')
		'filename':  v('file')
		'extension': v('ext')
	})
	kwdict.update(dict(data))
	mut p := m.job.pathfmt
	p.set_directory(kwdict) or { panic(err) }
	p.set_filename(kwdict) or { panic(err) }
	p.build_path() or { panic(err) }
}

fn (mut m Mock) restore() {
	mut root := logging.root()
	root.remove_handler(m.handler)
	root.level = logging.warning
	mut streams := output.streams()
	streams.stdout = m.write
	util.set_popen(none)
	os.rmdir_all(os.join_path(basedir, 'test')) or {}
}

fn (mut m Mock) create(name string, options string) !PostProcessor {
	new := find(name) or { panic(name) }
	return new(mut m.job, value.json_loads(options)!)!
}

fn (mut m Mock) trigger(events ...string) ! {
	for event in if events.len > 0 { events } else { ['prepare', 'file'] } {
		m.job.run(event)!
	}
}

fn (m &Mock) get(key string) Value {
	return m.job.pathfmt.kwdict.get(key)
}

fn (m &Mock) lines() []string {
	return m.log.strings()
}

fn (m &Mock) printed() string {
	return m.stdout.strings().join('')
}

// written is the content of a file next to the downloaded one.
fn (m &Mock) written(name string) string {
	return os.read_file(os.norm_path(m.job.pathfmt.realdirectory + name)) or { 'missing' }
}

fn message(err IError) string {
	return '${exception.name(err)}: ${err.msg()}'
}

fn test_find() {
	for name in ['actions', 'classify', 'compare', 'directory', 'exec', 'hash', 'metadata', 'mtime',
		'python', 'rename', 'ugoira', 'zip'] {
		mut m := new_mock({})
		pp := m.create(name, '{"command": "a", "action": "exit", "expression": "1", "to": "a"}')!
		m.restore()
		assert pp.repr() == name.capitalize() + 'PP'
	}
	for name in ['foo', '', 'common', 'Exec'] {
		assert find(name) == none
	}
}

// --------------------------------------------------------------------
// v

fn test_v() {
	os.setenv(if util.windows { 'APPDATA' } else { 'XDG_CACHE_HOME' }, os.join_path(basedir, 'cache'), true)
	os.write_file(os.join_path(basedir, 'media.v'), "import json2

fn process(mut meta map[string]json2.Any) ! {
	if 'fail' in meta {
		return error('no')
	}
	meta['path'] = meta['_path'] or { return error('no path') }
	meta['private'] = json2.Any('_private' in meta)
	meta['_path'] = json2.Any('x')
	meta['_new'] = json2.Any(1)
	meta.delete('extension')
}
")!
	date := value.json_loads('"2026-12-24"')!
	mut m := new_mock({
		'_private': v(1)
		'date':     date
	})
	defer {
		m.restore()
	}
	pp := m.create('v', '{"function": "GDL/media.v:process", "archive": ":memory:", "archive-format": "{n}"}'.replace('GDL',
		basedir.replace('\\', '/')))!
	assert pp.repr() == 'VPP'
	m.job.pathfmt.kwdict.set('n', v(1))
	m.trigger('after')!
	assert m.get('path') == v(m.job.pathfmt.path)
	assert m.get('private') == v(false)
	assert m.get('_private') == v(1)
	assert m.get('_new') == v(1)
	assert !m.job.pathfmt.kwdict.has('_path')
	assert !m.job.pathfmt.kwdict.has('extension')

	// the archive has it
	m.job.pathfmt.kwdict.delete('path')
	m.trigger('after')!
	assert !m.job.pathfmt.kwdict.has('path')

	m.job.pathfmt.kwdict.set('n', v(2))
	m.job.pathfmt.kwdict.set('fail', v(true))
	for _ in 0 .. 2 {
		m.trigger('after')!
		assert m.lines().last().ends_with("media.v:process' failed (RuntimeError: no)")
	}
}

// --------------------------------------------------------------------
// actions

fn test_actions() {
	mut m := new_mock({})
	defer {
		m.restore()
	}
	m.create('actions', '{"action": "print Hello World"}')!
	m.create('actions', '{"action": "status = 123"}')!
	m.create('actions', '{"action": "raise AbortExtraction foobar"}')!
	m.create('actions', '{"action": "print never"}')!
	assert m.status == 0
	mut res := ''
	m.trigger() or { res = message(err) }
	assert res == 'AbortExtraction: foobar'
	assert m.printed() == 'Hello World\n'
	assert m.status == 123
}

// What the actions of a log message raise ends the event, and is not what a postprocessor catches.
fn test_log_actions() {
	mut m := new_mock({})
	defer {
		m.restore()
	}
	parsed := actions.parse_logging(value.json_loads('{"warning": "abort because"}')!)!
	stop := message(exception.stop('because'))
	mut job := m.job
	job.get_logger = fn [parsed, mut m] (name string) &logging.Logger {
		return actions.adapter(logging.get_logger(name), {}, parsed, &m.status, m.job.kwdict)
	}
	m.create('exec', '{"command": "false"}')!
	m.create('exec', '{"command": "second"}')!
	m.result = 1
	mut res := ''
	m.trigger('after') or { res = message(err) }
	assert res == stop
	assert m.calls.len == 1
	assert m.lines()[1] == "warning:postprocessor.exec:'false' returned with non-zero exit status (1)"
	interrupt.check()!

	res = ''
	m.create('exec', '{"command": "a", "archive": "${basedir}"}') or {
		res = message(err)
	}
	assert res == stop
	interrupt.check()!
}

// --------------------------------------------------------------------
// classify

fn test_classify_default() {
	mut m := new_mock({})
	defer {
		m.restore()
	}
	pp := m.create('classify', '{}')!
	if pp is ClassifyPP {
		assert pp.mapping.len == 40
		assert pp.mapping['jpg'] == 'Pictures'
		assert pp.mapping['pdf'] == 'Documents'
		assert pp.directory == ''
	} else {
		assert false
	}
	m.trigger('post')!
	mut p := m.job.pathfmt
	for ext, directory in {
		'jpg': 'Pictures'
		'mp4': 'Video'
	} {
		p.set_extension(ext)
		m.trigger('prepare')!
		p.build_path()!
		assert p.path == '${basedir}/test/${directory}/file.${ext}'
		assert p.realpath == p.path
	}
}

fn test_classify_noop() {
	mut m := new_mock({})
	defer {
		m.restore()
	}
	m.create('classify', '{}')!
	m.trigger('post', 'prepare')!
	mut p := m.job.pathfmt
	p.build_path()!
	assert p.path == '${basedir}/test/file.ext'
	assert p.realpath == p.path
}

fn test_classify_custom() {
	mut m := new_mock({})
	defer {
		m.restore()
	}
	pp := m.create('classify', '{"mapping": {"foo/bar": ["foo", "bar"]}}')!
	if pp is ClassifyPP {
		assert pp.mapping == {
			'foo': 'foo/bar'
			'bar': 'foo/bar'
		}
	}
	m.trigger('post')!
	mut p := m.job.pathfmt
	p.set_extension('foo')
	m.trigger('prepare')!
	p.build_path()!
	assert p.realpath == '${basedir}/test/foo/bar/file.foo'
}

// --------------------------------------------------------------------
// directory

fn test_directory() {
	mut m := new_mock({})
	defer {
		m.restore()
	}
	m.create('directory', '{}')!
	mut p := m.job.pathfmt
	assert p.realdirectory == '${basedir}/test/'
	assert p.realpath == '${basedir}/test/file.ext'
	p.kwdict.set('category', 'custom')
	m.trigger()!
	assert p.realdirectory == '${basedir}/custom/'
	p.build_path()!
	assert p.realpath == '${basedir}/custom/file.ext'
}

// --------------------------------------------------------------------
// exec

fn test_exec_command_string() {
	mut m := new_mock({})
	defer {
		m.restore()
	}
	m.create('exec', '{"command": "echo {} {_path} {_path_unc} {_temppath} {_directory} {_directory_unc} {_filename} && rm {};"}')!
	m.trigger('after')!
	p := m.job.pathfmt
	assert m.calls == [
		util.PopenArgs{
			args:  [
				'echo ${p.path} ${p.path} ${p.realpath} ${p.temppath} ${p.directory} ${p.realdirectory} ${p.filename} && rm ${p.path};',
			]
			shell: true
		},
	]
	assert m.waits == 1
}

fn test_exec_command_many() {
	mut m := new_mock({})
	defer {
		m.restore()
	}
	m.create('exec', '{"commands": ["echo {} && rm {};", ["~/script.sh", "{category}", "\\fE _directory.upper()"]]}')!
	m.trigger('after')!
	p := m.job.pathfmt
	assert m.calls == [
		util.PopenArgs{
			args:  ['echo ${p.realpath} && rm ${p.realpath};']
			shell: true
		},
		util.PopenArgs{
			args: [os.home_dir().trim_right('/') + '/script.sh', 'test', p.realdirectory.to_upper()]
		},
	]
}

fn test_exec_returncode() {
	mut m := new_mock({})
	defer {
		m.restore()
	}
	m.result = 123
	m.create('exec', '{"command": "echo {}"}')!
	m.create('exec', '{"command": ["echo", "foo", "bar"], "verbose": false}')!
	m.trigger('after')!
	assert m.lines() == [
		"debug:postprocessor.exec:Running 'echo ${basedir}/test/file.ext'",
		"warning:postprocessor.exec:'echo ${basedir}/test/file.ext' returned with non-zero exit status (123)",
		"debug:postprocessor.exec:Running 'echo'",
		"warning:postprocessor.exec:'echo' returned with non-zero exit status (123)",
	]
}

fn test_exec_async() {
	mut m := new_mock({})
	defer {
		m.restore()
	}
	m.create('exec', '{"command": "echo {}", "async": true}')!
	m.trigger('after')!
	assert m.calls.len == 1
	assert m.waits == 0
}

fn test_exec_session() {
	mut m := new_mock({})
	defer {
		m.restore()
	}
	m.create('exec', '{"command": ["echo", "foobar"], "session": true, "output": false}')!
	m.trigger('after')!
	assert m.calls == [
		util.PopenArgs{
			args:              ['echo', 'foobar']
			devnull:           true
			creationflags:     if util.windows { util.create_new_process_group } else { 0 }
			start_new_session: !util.windows
		},
	]
}

fn test_exec_success_error() {
	mut m := new_mock({})
	defer {
		m.restore()
	}
	m.create('exec', '{"command": "echo foo bar", "success": "status = 11", "error": "status = 23"}')!
	m.trigger('after')!
	assert m.status == 11
	m.result = 1
	m.trigger('after')!
	assert m.status == 23
}

// open_files is how often this process has a file open.
fn open_files(name string) int {
	mut n := 0
	for fd in os.ls('/proc/self/fd') or { return 0 } {
		if os.real_path('/proc/self/fd/${fd}') == os.real_path(name) {
			n++
		}
	}
	return n
}

fn test_archive() {
	for name, option in {
		'exec':     '"command": ["echo", "foobar"]'
		'metadata': '"mode": "json"'
		'python':   '"expression": "True"'
	} {
		mut m := new_mock({})
		file := os.join_path(basedir, '${name}.sqlite3')
		pp := m.create(name, '{${option}, "archive": "${file}", "event": "finalize"}')!
		assert open_files(file) == 1
		m.trigger('finalize')!
		assert open_files(file) == 0
		m.restore()

		prefix := if name == 'metadata' { '_MD_' } else { '_${name.to_upper()}_' }
		mut a := archive.connect(v(file), v('generic'), v(prefix + '{filename}.{extension}'))!
		assert a.check(m.job.pathfmt.kwdict)!, pp.repr()
		a.close()
	}
}

// With real processes.
fn test_exec_processes() {
	mut m := new_mock({
		'filename': v("it's a file")
	})
	defer {
		m.restore()
	}
	util.set_popen(none)
	p := m.job.pathfmt
	os.mkdir_all(p.realdirectory)!
	m.create('exec', '{"command": "echo {_filename} > {}; exit 3"}')!
	m.create('exec', '{"command": ["sh", "-c", "echo \\"$1\\" > \\"$2\\"", "sh", "{category} x", "{_directory}list"]}')!
	m.trigger('after')!
	assert m.written("it's a file.ext") == "it's a file.ext\n"
	assert m.written('list') == 'test x\n'
	assert m.lines()[1].ends_with(' returned with non-zero exit status (3)')

	m.create('exec', '{"command": ["gdl-no-such-program"], "event": "post"}')!
	mut res := ''
	m.trigger('post') or { res = message(err) }
	assert res == "FileNotFoundError: [Errno 2] No such file or directory: 'gdl-no-such-program'"
}

// --------------------------------------------------------------------
// hash

const sha256 = '4775b55be17206445d7015a5fc7656f38a74b880670523c3b175455f885f2395'
const sha512 = '6028f9e6957f4ca929941318c4bba6258713fd5162f9e33bd10e1c456d2527003e1095b50736c4fd1e2deea152e3c8ecd5993462a747208e4d842659935a1c62'

fn test_hash() {
	for options, expected in {
		'{}':                                         {
			'md5':  '35c9c9c7c90ad764bae9e2623f522c24'
			'sha1': '14d3d804494ef4e57d72de63e4cfee761240471a'
		}
		'{"hashes": "sha256:a,sha512:b"}':            {
			'a': sha256
			'b': sha512
		}
		'{"hashes": {"a": "sha256", "b": "sha512"}}': {
			'a': sha256
			'b': sha512
		}
		'{"mode": "sha256,sha512"}':                  {
			'sha256': sha256
			'sha512': sha512
		}
	} {
		mut m := new_mock({})
		m.create('hash', options)!
		mut p := m.job.pathfmt
		os.mkdir_all(p.realdirectory)!
		os.write_file(p.temppath, 'Foo Bar\n')!
		m.trigger()!
		m.restore()
		for key, digest in expected {
			assert m.get(key).str() == digest
		}
	}
}

// --------------------------------------------------------------------
// metadata

const wards = {
	'public':   v('hello ワールド')
	'_private': v('foo バー')
}

fn test_metadata_default() {
	mut m := new_mock({})
	defer {
		m.restore()
	}
	pp := m.create('metadata', '{}')!
	if pp is MetadataPP {
		assert pp.extension == v('json')
		assert !pp.private
		assert !pp.skip
		assert !pp.mtime
	} else {
		assert false
	}
}

fn test_metadata_files() {
	json := '{
    "category": "test",
    "filename": "file",
    "extension": "ext"
}
'
	for c in [
		['{"mode": "json", "extension": "JSON"}', 'file.ext.JSON',
			'{
    "category": "test",
    "filename": "file",
    "extension": "ext",
    "public": "hello ワールド"
}
'],
		[
			'{"mode": "json", "ascii": true, "sort": true, "separators": [",", " : "], "private": true, "indent": null, "open": "a", "encoding": "UTF-8", "newline": "\\r\\n", "extension": "JSON"}',
			'file.ext.JSON',
			'{"_private" : "foo \\u30d0\\u30fc","category" : "test","extension" : "ext","filename" : "file","public" : "hello \\u30ef\\u30fc\\u30eb\\u30c9"}\r\n',
		],
		['{"include": ["_private", "filename", "foo"], "sort": true}', 'file.ext.json',
			'{
    "_private": "foo バー",
    "filename": "file"
}
'],
		['{"exclude": ["category", "filename", "foo"], "sort": true}', 'file.ext.json',
			'{
    "extension": "ext",
    "public": "hello ワールド"
}
'],
	] {
		mut m := new_mock(wards)
		m.create('metadata', c[0])!
		m.trigger()!
		assert m.written(c[1]) == c[2], c[0]
		m.restore()
	}

	for options, name in {
		'{"extension": "ignored", "extension-format": "json"}':                                'file.json'
		'{"directory": "metadata"}':                                                           'metadata/file.ext.json'
		'{"directory": "metadata////", "extension-format": "json"}':                           'metadata/file.json'
		'{"directory": ["..", "json", "\\fE str(12345 // 500 * 500 + 500)"]}':                 '../json/12500/file.ext.json'
		'{"directory": []}':                                                                   './file.ext.json'
		'{"base-directory": true}':                                                            '../file.ext.json'
		'{"base-directory": "${basedir}/home", "directory": "meta"}':                          '../home/meta/file.ext.json'
		'{"filename": "{category}_{filename}_/meta/\\n\\r.data", "extension-format": "json"}': 'test_file__meta_.data'
	} {
		mut m := new_mock({})
		m.create('metadata', options)!
		m.trigger()!
		assert m.written(name) == json, options
		m.restore()
	}
}

fn test_metadata_extension_format() {
	mut m := new_mock({})
	defer {
		m.restore()
	}
	m.create('metadata', '{"extension-format": "{extension!u}-data:{category:Res/ES/}"}')!
	mut p := m.job.pathfmt
	p.prefix = '2.'
	m.trigger()!
	assert os.ls(p.realdirectory)! == ['file.2.EXT-data:tESt']
}

fn test_metadata_tags() {
	for data, expected in {
		'{"tags": ["foo", "bar", "baz"]}':                                                                     'foo\nbar\nbaz\n'
		'{"tags": "foo, bar, baz"}':                                                                           'foo\nbar\nbaz\n'
		'{"tags": "foobar1 foobar2 foobarbaz"}':                                                               'foobar1\nfoobar2\nfoobarbaz\n'
		'{"tag_string": "foo, bar, baz"}':                                                                     'foo\nbar\nbaz\n'
		'{"tags": [{"g": "foobar1", "m": "foobar2", "u": true}, {"g": null, "m": "foobarbaz", "u": [3, 4]}]}': 'foobar1\nfoobar2\nfoobarbaz\n'
	} {
		mut m := new_mock(value.json_loads(data)!.items())
		m.create('metadata', '{"mode": "tags"}')!
		m.trigger()!
		assert m.written('file.ext.txt') == expected
		m.restore()
	}
}

fn test_metadata_custom() {
	for options in ['{"mode": "custom", "content-format": "{foo}\\n{missing}\\n"}',
		'{"mode": "custom", "content-format": ["{foo}", "{missing}"]}',
		'{"mode": "custom", "format": "{foo}\\n{missing}\\n"}', '{"format": "{foo}\\n{missing}\\n"}'] {
		mut m := new_mock({
			'foo': v('bar')
		})
		m.create('metadata', options)!
		m.trigger()!
		assert m.written('file.ext.txt') == 'bar\nNone\n'
		m.restore()
	}
}

fn test_metadata_stdout() {
	mut m := new_mock({})
	defer {
		m.restore()
	}
	m.create('metadata', '{"mode": "print", "format": "{filename}\\n{missing}"}')!
	m.create('metadata', '{"filename": "-", "indent": null, "sort": true}')!
	m.trigger()!
	assert m.printed() == 'file\nNone\n{"category": "test", "extension": "ext", "filename": "file"}\n'
	assert !os.exists(m.job.pathfmt.realdirectory)
}

fn test_metadata_meta_path() {
	mut m := new_mock({})
	defer {
		m.restore()
	}
	m.create('metadata', '{"metadata-path": "_meta_path"}')!
	m.trigger()!
	assert m.get('_meta_path').str() == m.job.pathfmt.realpath + '.json'
}

fn test_metadata_modify() {
	mut m := new_mock({
		'foo': v(0)
		'bar': value.json_loads('{"bax": 1, "bay": 2, "baz": 3, "ba2": {}}')!
	})
	defer {
		m.restore()
	}
	m.create('metadata', '{"mode": "modify", "fields": {
		"foo": "{filename}-{foo!s}",
		"foo2": "\\fE bar[\'bax\'] + 122",
		"bar[\\"baz\\"]": "{_now}",
		"bar[\'ba2\'][a]": "test"
	}}'.replace('\n\t\t', ' ').replace('\n\t', ''))!
	assert m.get('foo') == v(0)
	m.trigger()!
	assert m.get('foo') == v('file-0')
	assert m.get('foo2') == v(123)
	assert m.get('bar').get('ba2').get('a') == v('test')
	assert m.get('bar').get('baz').is_datetime()
}

fn test_metadata_delete() {
	mut m := new_mock({
		'foo': v(0)
		'bar': value.json_loads('{"bax": 1, "bay": 2, "baz": {"a": 3, "b": 4}}')!
	})
	defer {
		m.restore()
	}
	m.create('metadata', '{"mode": "delete", "fields": ["foo", "bar[\'bax\']", "bar[\\"baz\\"][a]"]}')!
	// no errors for deleted/undefined fields
	for _ in 0 .. 2 {
		m.trigger()!
		assert !m.job.pathfmt.kwdict.has('foo')
		assert m.get('bar').repr() == "{'bay': 2, 'baz': {'b': 4}}"
	}
}

fn test_metadata_skip() {
	mut m := new_mock({})
	defer {
		m.restore()
	}
	m.create('metadata', '{"skip": true}')!
	m.trigger()!
	assert m.written('file.ext.json').len > 10
	os.write_file(m.job.pathfmt.realpath + '.json', 'x')!
	m.trigger()!
	assert m.written('file.ext.json') == 'x'
	m.create('metadata', '{"skip": false}')!
	m.trigger()!
	assert m.written('file.ext.json').len > 10
}

fn test_metadata_newline() {
	mut m := new_mock({})
	defer {
		m.restore()
	}
	m.create('metadata', '{"newline": "\\r\\n", "filename": "data.json", "directory": "", "base-directory": "${basedir}"}')!
	m.trigger()!
	assert os.read_file('${basedir}/data.json')! == '{\r\n    "category": "test",\r\n    "filename": "file",\r\n    "extension": "ext"\r\n}\r\n'
}

// --------------------------------------------------------------------
// mtime

fn test_mtime() {
	date := v(value.DateTime{
		year:  1980
		month: 1
		day:   1
	})
	for i, c in [
		[v('{}'), date, v(315532800)],
		[v('{}'), v(315532800), v(315532800)],
		[v('{}'), none_, none_],
		[v('{}'), v('foobar'), v(0)],
		[v('{"key": "foo"}'), v(315532800), v(315532800)],
		[v('{"value": "{foo}"}'), v(315532800), v(315532800)],
		[v('{"value": "{missing}"}'), v(315532800), none_],
	] {
		mut m := new_mock({
			if i < 4 { 'date' } else { 'foo' }: c[1]
		})
		m.create('mtime', c[0].str())!
		m.trigger()!
		assert m.get('_mtime_meta') == c[2]
		m.restore()
	}
}

// --------------------------------------------------------------------
// python

fn test_python() {
	for function in ['gdl_module', os.join_path(basedir, 'gdl_module.py')] {
		mut m := new_mock({
			'_value': v(123)
		})
		m.create('python', '{"function": "${function}:calc"}')!
		assert !m.job.pathfmt.kwdict.has('_result')
		m.trigger()!
		assert m.get('_result') == v(246)
		m.restore()
	}
}

fn test_python_arguments() {
	for options, expected in {
		'"args": ["{\'1\'!i}", "\\fE 2", "3"]':                                                        1 * 2 + 3
		r'"args": ["{_v1:A-120/I}"], "kwargs": {"c": "\fF -{2*_v1 - _v2}", "b": "\fE _v2 // 23"}':     3 * 10 - 12
		r'"args": ["{_v1:A-120/I}"], "kwargs": [["c", "\fF -{2*_v1 - _v2}"], ["b", "\fE _v2 // 23"]]': 3 * 10 - 12
		r'"kwargs": {"a": "\fE 1", "b": "\fE 2", "c": "{_v1}"}':                                       1 * 2 + 123
	} {
		mut m := new_mock({
			'_v1': v(123)
			'_v2': v(234)
		})
		m.create('python', '{"function": "gdl_module:calc_fma", ${options}}')!
		m.trigger()!
		assert m.get('_result') == v(expected), options
		m.restore()
	}
}

fn test_python_eval() {
	for options in ['{"mode": "eval", "expression": "abort()"}', '{"expression": "abort()"}'] {
		mut m := new_mock({})
		m.create('python', options)!
		mut res := ''
		m.trigger() or { res = exception.name(err) }
		m.restore()
		assert res == 'StopExtraction'
	}
}

// --------------------------------------------------------------------
// rename

fn test_rename() {
	for c in [
		['{"from": "{id}.{extension}"}', '12345.ext', 'prepare', 'file.ext'],
		['{"to": "{id}.{extension}"}', 'file.ext', 'skip', '12345.ext'],
		['{"from": "name", "to": "{id}"}', 'name', 'prepare', '12345'],
	] {
		mut m := new_mock({
			'id': v(12345)
		})
		m.create('rename', c[0])!
		directory := m.job.pathfmt.realdirectory
		os.mkdir_all(directory)!
		os.write_file(directory + c[1], '')!
		m.trigger(c[2])!
		assert os.ls(directory)! == [c[3]]
		m.restore()
	}
}

fn test_rename_noopt() {
	mut m := new_mock({})
	mut res := ''
	m.create('rename', '{}') or { res = exception.name(err) }
	m.restore()
	assert res == 'ValueError'
}

fn test_rename_skip() {
	mut m := new_mock({
		'id': v(12345)
	})
	defer {
		m.restore()
	}
	m.create('rename', '{"from": "{id}.{extension}"}')!
	directory := m.job.pathfmt.realdirectory
	os.mkdir_all(directory)!
	os.write_file(directory + '12345.ext', '')!
	os.write_file(directory + 'file.ext', '')!
	m.trigger()!
	assert m.lines()[0].starts_with("warning:postprocessor.rename:Not renaming '12345.ext' to 'file.ext'")
	mut names := os.ls(directory)!
	names.sort()
	assert names == ['12345.ext', 'file.ext']
}

// --------------------------------------------------------------------
// zip

fn test_zip_options() {
	for options, expected in {
		'{}':                                                             ['zip', '0', 'true']
		'{"mode": "safe"}':                                               ['zip', '0', 'true']
		'{"keep-files": true, "compression": "zip", "extension": "cbz"}': ['cbz', '8', 'false']
	} {
		mut m := new_mock({})
		pp := m.create('zip', options)!
		if pp is ZipPP {
			assert pp.path == '${basedir}/test'
			assert pp.filename == '${basedir}/test.${expected[0]}'
			assert pp.compression.str() == expected[1]
			assert pp.delete.str() == expected[2]
		} else {
			assert false
		}
		m.restore()
	}
}

fn test_zip_write() {
	mut m := new_mock({})
	defer {
		m.restore()
	}
	file := os.join_path(basedir, 'dummy')
	os.write_file(file, 'foobar\n')!
	pp := m.create('zip', '{"files": ["${file}", "_info_.json"], "keep-files": true}')!
	mut p := m.job.pathfmt

	// write dummy file with 3 different names, and the last file a second time (will be skipped)
	for i in [0, 1, 2, 2] {
		p.temppath = file
		p.filename = 'file${i}.ext'
		m.trigger()!
		if pp is ZipPP {
			assert pp.zfile.name_to_info.len == i + 2
			assert p.filename in pp.zfile.name_to_info
		}
		assert !p.delete
	}
	m.trigger('finalize')!
	assert m.lines()[0] == 'warning:postprocessor.zip:Unable to write ${basedir}/test/_info_.json to ${basedir}/test.zip'

	// reopen to check persistence
	mut zfile := zipfile.open('${basedir}/test.zip')!
	assert zfile.infolist().map(it.filename) == ['dummy', 'file0.ext', 'file1.ext', 'file2.ext']
	assert zfile.read('file2.ext')!.bytestr() == 'foobar\n'
	zfile.close()!
	os.rm('${basedir}/test.zip')!
}

fn test_zip_delete() {
	for mode in ['default', 'safe'] {
		mut m := new_mock({})
		pp := m.create('zip', '{"mode": "${mode}"}')!
		mut p := m.job.pathfmt
		os.mkdir_all(p.realdirectory)!
		for i in 0 .. 3 {
			p.temppath = '${p.realdirectory}file.ext'
			p.filename = 'file${i}.ext'
			os.write_file(p.temppath, 'x')!
			p.delete = false
			m.trigger()!
			assert p.delete
			os.rm(p.temppath)!
			// the archive stays open in the default mode
			if pp is ZipPP {
				assert isnil(pp.zfile) == (mode == 'safe')
			}
		}
		m.trigger('finalize')!
		assert !os.exists(p.realdirectory)
		mut zfile := zipfile.open('${basedir}/test.zip')!
		assert zfile.infolist().len == 3
		zfile.close()!
		os.rm('${basedir}/test.zip')!
		m.restore()
	}
}
