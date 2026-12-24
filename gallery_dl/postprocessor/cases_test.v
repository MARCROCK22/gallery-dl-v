module postprocessor

import db.sqlite
import os
import gallery_dl.config
import gallery_dl.exception
import gallery_dl.expr
import gallery_dl.extractor
import gallery_dl.hooks
import gallery_dl.interrupt
import gallery_dl.logging
import gallery_dl.output
import gallery_dl.path
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, new_dict, new_list, v }
import gallery_dl.zipfile

// Case does what a case of tools/gen-postprocessor-tests.py does.
@[heap]
struct Case {
	c   Value
	dir string
mut:
	job    &hooks.Job = unsafe { nil }
	status int
	popen  []Value
	calls  Value = new_list()
	log    Value = new_list()
	stdout Value = new_list()
	stderr Value = new_list()
}

fn message(err IError) Value {
	name := if err is exception.Exit { 'SystemExit' } else { exception.name(err) }
	// this exception has no message, which Python shows as None
	msg := if err.msg() == '' && name in ['StopExtraction', 'TerminateExtraction'] {
		'None'
	} else if name == 'SystemExit' && err.msg() == '0' {
		''
	} else {
		err.msg()
	}
	return v('${name}: ${msg}')
}

fn (c &Case) load(x Value) Value {
	return value.json_loads(util.json_dumps(x).replace(r'$DIR', c.dir)) or { panic(err) }
}

fn tempdir() string {
	return re.escape(os.temp_dir()) + '/tmp[a-z0-9_]{8}'
}

fn read(name string) Value {
	return short(os.read_bytes(name) or { panic('${name}: ${err}') })
}

fn short(data []u8) Value {
	if data.len > 500 {
		return v('md5:' + util.md5(data.bytestr()))
	}
	return v(text.decode_utf8(data) or { 'hex:' + data.hex() })
}

fn (mut c Case) kwdict(data string) ! {
	kwdict := value.dict({
		'category':  v('test')
		'filename':  v('file')
		'extension': v('ext')
	})
	kwdict.update(expr.compile(data.replace(r'$DIR', c.dir), 'data')!.eval(new_dict(), util.globals)!)
	mut p := c.job.pathfmt
	p.set_directory(kwdict)!
	p.set_filename(kwdict)!
	p.build_path()!
}

fn (c &Case) path(name Value) !string {
	res := match name.str() {
		'temppath' { c.job.pathfmt.temppath }
		'realpath' { c.job.pathfmt.realpath }
		else { c.load(name).str() }
	}
	os.mkdir_all(os.dir(res))!
	return res
}

fn (mut c Case) step(step Value) ! {
	if step.is_str() {
		c.job.run(step.str())!
	} else if step.has('next') {
		c.kwdict(step.get('next').str())!
	} else if step.has('write') {
		name := c.path(step.get('to'))!
		os.write_file(name, step.get('write').str().repeat(int(step.get_or('times', 1).int())))!
		os.utime(name, 1600000000, 1600000000)!
	} else if step.has('zip') {
		mut zfile := zipfile.open(c.path(step.get('to'))!, mode: 'w')!
		for name, data in step.get('zip').items() {
			mut fp := zfile.create(zipfile.new_info(name, 2020, 1, 2, 3, 4, 6)!)!
			fp.write(data.str().bytes())!
			fp.close()!
		}
		zfile.close()!
	} else if step.has('set') {
		for name, x in c.load(step.get('set')).items() {
			match name {
				'temppath' { c.job.pathfmt.temppath = x.str() }
				'filename' { c.job.pathfmt.filename = x.str() }
				'prefix' { c.job.pathfmt.prefix = x.str() }
				else { panic(name) }
			}
		}
	} else if step.has('mkdir') {
		os.mkdir_all(c.load(step.get('mkdir')).str())!
	}
}

fn (mut c Case) start(a util.PopenArgs) !&util.Popen {
	status := if c.popen.len > 0 { c.popen.first() } else { v(0) }
	if c.popen.len > 0 {
		c.popen.delete(0)
	}
	call := value.dict({
		'args':    v(a.args)
		'shell':   v(a.shell)
		'devnull': v(a.devnull)
		'flags':   v(a.creationflags)
		'session': v(a.start_new_session)
	})
	if m := re.re(tempdir()).search(a.args.join(' ')) {
		mut names := os.ls(m.group(0))!
		names.sort()
		files, mtimes := new_dict(), new_list()
		for name in names {
			full := os.join_path(m.group(0), name)
			files.set(name, read(full))
			if name.ends_with('.jpg') {
				st := os.stat(full)!
				mtimes.push(if st.mtime < 1000 {
					v(st.mtime * 1000 + mtime_ms(full))
				} else {
					v('now')
				})
			}
		}
		call.set('files', files)
		if 'image2' in a.args {
			call.set('mtimes', mtimes)
		}
	}
	c.calls.push(call)
	if status.is_str() {
		return value.os_error(status.str().int(), a.args[0])
	}
	return util.mock_popen(fn [status] () !int {
		return int(status.int())
	})
}

// mtime_ms are the milliseconds of a modification time, which os.stat() does not have.
fn mtime_ms(name string) i64 {
	res := os.exec(['stat', '-c', '%.3Y', name])
	return res.output.trim_space().all_after('.').i64()
}

fn (c &Case) files() !Value {
	files := new_dict()
	os.walk(c.dir, fn [c, files] (name string) {
		c.add_file(files, name) or { panic('${name}: ${err}') }
	})
	c.add_directories(files, c.dir)!
	return files
}

fn (c &Case) add_directories(files Value, directory string) ! {
	for name in os.ls(directory)! {
		full := os.join_path(directory, name)
		if os.is_dir(full) {
			key := full[c.dir.len + 1..] + '/'
			files.set(key, '')
			mtime := os.file_last_mod_unix(full)
			if mtime < 1599999999 {
				files.set(key + ' mtime', mtime)
			}
			c.add_directories(files, full)!
		}
	}
}

fn (c &Case) add_file(files Value, full string) ! {
	key := full[c.dir.len + 1..]
	if full.ends_with('.sqlite3') {
		mut db := sqlite.connect(full)!
		tables := new_dict()
		for row in db.exec("SELECT name FROM sqlite_master WHERE type='table'")! {
			name := row.vals[0]
			tables.set(name, db.exec('SELECT entry FROM "${name}" ORDER BY entry')!.map(it.vals[0]))
		}
		db.close()!
		files.set(key, tables)
		return
	}
	if mut zfile := zipfile.open(full) {
		list := new_list()
		for i in zfile.infolist() {
			dates := if c.c.get_or('dates', true).truthy() { i.date_time } else { []int{} }
			list.push(value.list([v(i.filename), v(i.compress_type), value.list(dates.map(v(it))),
				v(i.external_attr >> 28), short(zfile.read(i.filename)!)]))
		}
		zfile.close()!
		files.set(key, list)
		return
	}
	files.set(key, read(full))
	mtime := os.file_last_mod_unix(full)
	if mtime < 1599999999 {
		files.set(key + ' mtime', mtime)
	}
}

fn (mut c Case) run() !Value {
	config.clear()
	config.set([], 'base-directory', v(c.dir))
	for key, x in c.c.get('config').items() {
		config.set(['extractor'], key, x)
	}
	cls := &extractor.Class{
		name:        'NoopExtractor'
		category:    'generic'
		pattern:     'noop'
		archive_fmt: '{filename}.{extension}'
	}
	mut site := cls.make(re.re('noop').match_('noop') or { panic('no match') })!
	x := site.base()
	c.job = &hooks.Job{
		extractor: x
		pathfmt:   path.new_path_format(x)!
		status:    &c.status
	}
	c.popen = c.c.get('popen').arr()
	c.kwdict(c.c.get('data').str())!

	handler := &logging.Handler{
		format: fn (r &logging.Record) !string {
			return '${r.levelname}:${r.name}:${r.message}'
		}
		write:  fn [c] (line string) ! {
			c.log.push(line.replace(':\n', ':'))
		}
	}
	mut root := logging.root()
	root.add_handler(handler)
	root.level = logging.debug
	mut streams := output.streams()
	stdout, stderr := streams.stdout, streams.stderr
	streams.stdout = fn [c] (s string) ! {
		c.stdout.push(s)
	}
	streams.stderr = fn [c] (s string) ! {
		c.stderr.push(s)
	}
	util.set_popen(fn [mut c] (a util.PopenArgs) !&util.Popen {
		return c.start(a)!
	})
	defer {
		root.remove_handler(handler)
		root.level = logging.warning
		streams.stdout, streams.stderr = stdout, stderr
		util.set_popen(none)
	}

	mut init := value.none_
	new := find(c.c.get('name').str()) or { panic(c.c.get('name').str()) }
	new(mut c.job, c.load(c.c.get('options'))) or { init = message(err) }
	steps := new_list()
	for step in c.c.get('steps').arr() {
		mut result := value.none_
		c.step(step) or { result = message(err) }
		steps.push(result)
	}

	p := c.job.pathfmt
	res := util.json_dumps(value.dict({
		'init':   init
		'steps':  steps
		'stdout': v(c.stdout.join(''))
		'stderr': v(c.stderr.join(''))
		'log':    c.log
		'calls':  c.calls
		'status': v(c.status)
		'job':    v(c.job.kwdict.repr())
		'kwdict': v(p.kwdict.repr())
		'path':   value.list([v(p.delete), v(p.prefix), v(p.filename), v(p.extension), v(p.directory),
			v(p.realdirectory), v(p.path), v(p.realpath), v(p.temppath)])
		'files':  c.files()!
	}))
	return value.json_loads(re.re(tempdir()).sub(r'$TMP', res.replace(c.dir, r'$DIR')))!
}

fn test_cases() {
	os.setenv('HOME', '/home/user', true)
	table := value.json_loads(os.read_file(os.join_path(os.dir(@FILE), 'testdata', 'postprocessor.json'))!)!
	mut wrong := 0
	for i, c in table.arr() {
		dir := os.join_path(os.temp_dir(), 'gdl-pp-${os.getpid()}-${i}')
		os.mkdir_all(dir)!
		mut case := &Case{
			c:   c
			dir: dir
		}
		got := case.run()!
		interrupt.check() or {}
		os.rmdir_all(dir)!
		expect := c.get('expect')
		if got == expect {
			continue
		}
		wrong++
		println('${i} ${c.get('name')} ${util.json_dumps(c.get('options'))} ${c.get('data')} ${util.json_dumps(c.get('steps'))}')
		for key, x in expect.items() {
			if got.get(key) != x {
				println('  ${key}:\n    expected ${x.repr()}\n    got      ${got.get(key).repr()}')
			}
		}
	}
	assert table.len() > 300
	assert wrong == 0
}
