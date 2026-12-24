module path

import os
import gallery_dl.config
import gallery_dl.exception
import gallery_dl.expr
import gallery_dl.extractor
import gallery_dl.re
import gallery_dl.util
import gallery_dl.value { Value, v }

// noop is upstream's NoopExtractor.
fn noop() !&extractor.Extractor {
	cls := &extractor.Class{
		name:     'NoopExtractor'
		category: 'noop'
		pattern:  'noop'
	}
	mut site := cls.make(re.re('noop').match_('noop') or { panic('no match') })!
	return site.base()
}

fn read_table() !Value {
	return value.json_loads(os.read_file(os.join_path(os.dir(@FILE), 'testdata', 'path.json'))!)!
}

fn kwdicts(t Value) !Value {
	return expr.compile(t.get('kwdicts').str(), 'kwdicts')!.eval(value.new_dict(), util.globals)!
}

fn testsuite_begin() {
	os.setenv('_GDL_TEST', '/opt', true)
	mut s := mutable()
	s.windows = false
	s.sep = '/'
	s.altsep = ''
}

// Steps compares a PathFormat with what upstream's has after each step.
struct Steps {
	expected []Value
mut:
	n     int
	state Value = value.new_dict()
	wrong []string
}

fn (mut s Steps) check(p &PathFormat, step string, got Value) {
	expected := s.expected[s.n] or {
		s.wrong << '${step}: not expected'
		return
	}
	s.n++
	s.state.update(expected.idx(2) or { value.new_dict() })
	if expected.idx(0) or { v('') } != v(step) || expected.idx(1) or { v('') } != got {
		s.wrong << '${step}: ${expected}: ${got}'
	}
	for key, x in s.state.items() {
		mine := if key == 'ext' { p.kwdict.get('extension') } else { p.attr(key) or { v('?') } }
		if mine != x {
			s.wrong << '${step}: ${key}: ${x.repr()}: ${mine.repr()}'
		}
	}
}

fn failure(err IError) Value {
	return v([exception.name(err), err.msg()])
}

fn nothing(result ?bool) Value {
	return value.none_
}

fn (mut s Steps) run(kwdict Value, parentdir string) ! {
	mut x := noop()!
	x.parentdir = parentdir
	mut p := new_path_format(x) or {
		if s.expected.len != 1 || s.expected[0] != v([v('init'), failure(err)]) {
			s.wrong << 'init: ${s.expected[0]}: ${failure(err)}'
		}
		return
	}
	s.check(p, 'init', value.none_)
	s.check(p, 'set_directory', outcome(fn [mut p, kwdict] () ! {
		p.set_directory(kwdict)!
	}))
	s.check(p, 'set_filename', outcome(fn [mut p, kwdict] () ! {
		p.set_filename(kwdict)!
	}))
	mut fixed := v(true)
	p.fix_extension() or { fixed = failure(err) }
	s.check(p, 'fix_extension', fixed)
	s.check(p, 'build_path', outcome(fn [mut p] () ! {
		p.build_path()!
	}))
	for _ in 0 .. 2 {
		s.check(p, 'part_enable', outcome(fn [mut p] () ! {
			p.part_enable(none)!
		}))
	}
	s.check(p, 'set_filename', outcome(fn [mut p, kwdict] () ! {
		p.set_filename(kwdict)!
	}))
	s.check(p, 'part_enable', outcome(fn [mut p] () ! {
		p.part_enable(PartDirectory{
			directory: '/parts/dir'
		})!
	}))
	p.set_extension('jfif')
	s.check(p, 'set_extension', value.none_)
	s.check(p, 'build_path', outcome(fn [mut p] () ! {
		p.build_path()!
	}))
}

fn outcome(f fn () !) Value {
	f() or { return failure(err) }
	return value.none_
}

fn test_options() {
	t := read_table()!
	all := kwdicts(t)!
	mut wrong := 0
	for case in t.get('cases').arr() {
		config.clear()
		options := case.idx(0)!
		for key, x in options.items() {
			config.set([]string{}, key, x)
		}
		name := case.idx(1)!.str()
		mut s := Steps{
			expected: case.idx(2)!.arr()
		}
		s.run(all.get(name).copy(), options.get_or('_parentdir', '').str())!
		if s.wrong.len > 0 {
			wrong++
			println('${options} ${name}\n  ${s.wrong.join('\n  ')}')
		}
	}
	config.clear()
	assert wrong == 0
}

fn test_generate_path() {
	config.clear()
	t := read_table()!
	all := kwdicts(t)!
	for case in t.get('generate').arr() {
		mut p := new_path_format(noop()!)!
		p.set_directory(all.get(case.idx(0)!.str()).copy())!
		segments := case.idx(1)!.strings()
		got := if s := p.generate_path(segments) { v(s) } else { failure(err) }
		assert got == case.idx(2)!, segments.str()
	}
	mut s := mutable()
	s.expand_user = fn (path string) string {
		return '/home/USER'
	}
	defer {
		s.expand_user = util.expand_user
	}
	mut p := new_path_format(noop()!)!
	p.set_directory(all.get('a').copy())!
	for root in [':~', ':~FOO'] {
		assert p.generate_path([root, '{category}/foo', 'bar', '{name}.{ext}'])! == "/home/USER/test_foo/bar/test-テスト-'&>-_:~.txt"
	}
}

fn test_generate_path_windows() {
	config.clear()
	mut s := mutable()
	before := *s
	s.windows = true
	s.sep = '\\'
	s.expand_user = fn (path string) string {
		return r'C:\Users\USER'
	}
	os.setenv('_GDL_TEST', 'C:\\', true)
	defer {
		os.setenv('_GDL_TEST', '/opt', true)
		s.windows = before.windows
		s.sep = before.sep
		s.expand_user = before.expand_user
	}

	mut p := new_path_format(noop()!)!
	assert p.basedirectory == r'.\gallery-dl\'
	p.set_directory(kwdicts(read_table()!)!.get('a').copy())!
	tail := ['{category}/foo', 'bar', '{name}.{ext}']
	name := "test-テスト-'&_-__~.txt"
	end := r'test_foo\bar\' + name
	assert p.generate_path(tail)! == end
	for root, expected in {
		':':                p.basedirectory + end
		':b':               p.basedirectory + end
		':d':               p.realdirectory + end
		':\$_GDL_TEST':     r'C:\' + end
		'C:':               r'C:\' + end
		'C:\\':             r'C:\' + end
		r'\\server\share':  r'\\server\share\' + end
		r'\\server\share\': r'\\server\share\' + end
		':~':               r'C:\Users\USER\' + end
		':~USER':           r'C:\Users\USER\' + end
	} {
		mut segments := [root]
		segments << tail
		assert p.generate_path(segments)! == expected
	}
	assert p.generate_path([r'\\', 'server', 'share', '{category}/foo', '{name}.{ext}'])! == r'\\server\share\test_foo\' + name
}

fn test_extension_map() {
	config.clear()
	mut p := new_path_format(noop()!)!
	kwdict := kwdicts(read_table()!)!.get('a').copy()
	p.set_filename(kwdict)!
	assert p.extension == 'ext'
	for ext, expected in {
		'jpg':  'jpg'
		'png':  'png'
		'jpeg': 'jpg'
		'jpe':  'jpg'
		'jfif': 'jpg'
		'jif':  'jpg'
		'jfi':  'jpg'
		'html': 'htm'
	} {
		p.set_extension(ext)
		assert p.extension == expected
		assert kwdict.get('extension') == v(expected)
	}
}

fn test_files() {
	config.clear()
	dir := os.join_path(os.temp_dir(), 'gallery-dl-path-test-${os.getpid()}')
	defer {
		config.clear()
		os.rmdir_all(dir) or {}
	}
	config.set([]string{}, 'base-directory', v(dir))
	mut p := new_path_format(noop()!)!
	kwdict := value.dict({
		'category':    v('test')
		'filename':    v('file')
		'extension':   v('txt')
		'_mtime_http': v('Fri, 01 Jan 2010 00:00:00 GMT')
	})
	p.set_directory(kwdict)!
	p.set_filename(kwdict)!
	p.build_path()!
	assert p.str() == '${dir}/test/file.txt'
	assert !p.exists()!
	p.part_enable(none)!
	assert p.temppath == '${dir}/test/file.txt.part'
	assert p.part_size() == 0

	_, missing := p.open('r+b')!
	assert !missing
	mut fp, opened := p.open('wb')!
	assert opened
	fp.write_string('content')!
	fp.close()
	assert p.part_size() == 7
	p.finalize()!
	assert os.read_file(p.realpath)! == 'content'
	assert !os.exists(p.temppath)
	assert os.file_last_mod_unix(p.realpath) == 1262304000

	// a file that is there already
	assert p.exists()!
	p.overwrite = true
	assert !p.exists()!
	p.overwrite = false
	os.write_file('${dir}/test/file.1.txt', '')!
	p.enumerate = true
	assert !p.exists()!
	assert p.prefix == '2.'
	assert p.path == '${dir}/test/file.2.txt'
	p.set_extension('jpeg')
	assert kwdict.get('extension').str() == '2.jpg'

	// a directory that is not there yet, and one for the part files
	parts := os.join_path(dir, 'parts')
	os.mkdir_all(parts)!
	p.enumerate = false
	kwdict.set('category', 'other')
	kwdict.set('extension', 'txt')
	p.set_directory(kwdict)!
	p.set_filename(kwdict)!
	p.build_path()!
	p.part_enable(PartDirectory{
		conditional: true
		conditions:  [
			PartCondition{
				condition: util.compile_filter(v('category == "test"'))!
				directory: '/none'
			},
			PartCondition{
				condition: util.compile_filter(v('category == "other"'))!
				directory: parts
			},
		]
	})!
	assert p.temppath == '${parts}/file.txt.part'
	mut part, _ := p.open('wb')!
	part.write_string('moved')!
	part.close()
	p.finalize()!
	assert os.read_file('${dir}/other/file.txt')! == 'moved'

	// without a temporary file, nothing happens
	p.finalize()!

	p.delete = true
	p.temppath = p.realpath
	p.finalize()!
	assert !os.exists(p.realpath)
	assert !p.delete
}
