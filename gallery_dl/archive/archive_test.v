module archive

import db.sqlite
import os
import gallery_dl.config
import gallery_dl.extractor
import gallery_dl.path
import gallery_dl.re
import gallery_dl.value { Value, v }

const dir = os.join_path(os.temp_dir(), 'gallery-dl-archive-test-${os.getpid()}')

fn testsuite_begin() {
	config.clear()
	os.mkdir_all(dir)!
}

fn testsuite_end() {
	os.rmdir_all(dir) or {}
}

fn kw(id Value) Value {
	return value.dict({
		'id':       id
		'category': v('test')
	})
}

fn entries(file string, table string) ![]string {
	mut db := sqlite.connect(file)!
	defer {
		db.close() or {}
	}
	return db.exec('SELECT entry FROM ${table} ORDER BY entry')!.map(it.vals[0])
}

fn error_of(err IError) string {
	return '${value.error_name(err)}: ${err.msg()}'
}

fn test_memory_database() {
	mut a := connect(v(':memory:'), v('test'), v('{id}'))!
	kwdict := kw(v(1))
	assert !a.check(kwdict)!
	assert kwdict.get('_archive_key') == v('test1')
	a.add(kwdict)!
	assert a.check(kwdict)!
	assert !a.check(kw(v(2)))!

	// the key that check() left is what add() uses
	other := kw(v(3))
	other.set('_archive_key', 'key')
	a.add(other)!
	assert !a.check(other)!

	// without check() before, add() makes it
	a.add(kw(v(4)))!
	a.add(kw(v(4)))!
	assert a.check(kw(v(4)))!

	a.ignore = true
	assert !a.check(kwdict)!
	a.close()
}

fn test_file() {
	// the directories are made
	file := os.join_path(dir, 'a', 'b', 'archive.sqlite3')
	mut a := connect(v(file), v(''), v('{category}_{id}'),
		cache_key: '_other'
		pragma:    v(['journal_mode=WAL', 'synchronous=NORMAL'])
	)!
	kwdict := kw(v("it's"))
	assert !a.check(kwdict)!
	assert kwdict.get('_other') == v("test_it's")
	a.add(kwdict)!
	a.add(kw(v('テスト')))!
	a.finalize()!
	a.close()
	assert entries(file, 'archive')! == ["test_it's", 'test_テスト']

	mut again := connect(v(file), v(''), v('{category}_{id}'))!
	assert again.check(kwdict)!
	again.close()
}

fn test_mode_memory() {
	file := os.join_path(dir, 'memory.sqlite3')
	mut a := connect(v(file), v(''), v('{id}'), mode: v('memory'))!
	for i in 0 .. 3 {
		a.add(kw(v(i)))!
	}
	a.add(kw(v(2)))!
	assert a.check(kw(v(2)))!
	assert !a.check(kw(v(3)))!
	assert entries(file, 'archive')! == []
	a.finalize()!
	a.finalize()!
	a.close()
	assert entries(file, 'archive')! == ['0', '1', '2']

	mut b := connect(v(file), v(''), v('{id}'), mode: v('memory'))!
	assert b.check(kw(v(1)))!
	b.close()
}

fn test_table_and_path() {
	cls := &extractor.Class{
		name:     'NoopExtractor'
		category: 'noop'
		pattern:  'noop'
	}
	mut site := cls.make(re.re('noop').match_('noop') or { panic('no match') })!
	config.set([]string{}, 'base-directory', v(dir))
	mut p := path.new_path_format(site.base())!
	p.set_directory(kw(v(1)))!

	mut a := connect(v([dir, '{category}', 'archive{id}.db']), v(''), v('{id}'),
		table:   v('{category}"s')
		pathfmt: p
	)!
	a.add(kw(v(5)))!
	a.close()
	assert entries(os.join_path(dir, 'test', 'archive1.db'), '"test_s"')! == ['5']

	// a table without a PathFormat is what it is
	file := os.join_path(dir, 'table.db')
	mut b := connect(v(file), v(''), v('{id}'), table: v('{category}'))!
	b.add(kw(v(6)))!
	b.close()
	assert entries(file, '"{category}"')! == ['6']
}

fn test_reuse() {
	file := os.join_path(dir, 'reuse.sqlite3')
	mut a := connect(v(file), v(''), v('{id}'), reuse: true)!
	mut b := connect(v(file), v('b'), v('{id}'), reuse: true)!
	a.add(kw(v(1)))!
	b.add(kw(v(1)))!
	a.close()
	// the connection is still open
	b.add(kw(v(2)))!
	assert a.check(kw(v(1)))!
	b.close()
	close_cached()
	assert entries(file, 'archive')! == ['1', 'b1', 'b2']

	mut c := connect(v(file), v('b'), v('{id}'), reuse: true, mode: v('memory'))!
	assert c.check(kw(v(2)))!
	c.add(kw(v(3)))!
	c.finalize()!
	c.close()
	close_cached()
	assert entries(file, 'archive')! == ['1', 'b1', 'b2', 'b3']
}

fn test_none() {
	mut a := connect(v(':memory:'), v(''), v('\fE id'))!
	assert !a.check(kw(v('')))!
	kwdict := kw(value.none_)
	assert !a.check(kwdict)!
	a.add(kwdict)!
	assert !a.check(kwdict)!
	a.close()
}

fn test_errors() {
	connect(v(dir), v(''), v('{id}')) or {
		assert error_of(err) == 'FileExistsError: ' + err.msg() || error_of(err) == 'OperationalError: unable to open database file'
	}
	file := os.join_path(dir, 'text.db')
	os.write_file(file, 'this is not a database. '.repeat(100))!
	if _ := connect(v(file), v(''), v('{id}')) {
		assert false
	} else {
		assert error_of(err) == 'DatabaseError: file is not a database'
	}
	for location, message in {
		'1':    'TypeError: expected str, bytes or os.PathLike object, not int'
		'null': 'TypeError: expected str, bytes or os.PathLike object, not NoneType'
	} {
		if _ := connect(value.json_loads(location)!, v(''), v('{id}')) {
			assert false
		} else {
			assert error_of(err) == message
		}
	}
	if _ := connect(v(':memory:'), v(''), v('{id')) {
		assert false
	} else {
		assert value.error_name(err) == 'ValueError'
	}
}

// PostgreSQL's address is in an environment variable, because not everyone has a server.
fn test_postgresql() {
	uri := os.getenv('GDL_TEST_POSTGRESQL')
	if uri == '' {
		println('no PostgreSQL server')
		return
	}
	table := v('test ${os.getpid()}')
	mut a := connect(v(uri), v('p_'), v('{id}'), table: table)!
	kwdict := kw(v("it's テスト"))
	assert !a.check(kwdict)!
	a.add(kwdict)!
	a.add(kwdict)!
	assert a.check(kwdict)!
	assert !a.check(kw(v(2)))!
	a.close()

	mut b := connect(v(uri), v('p_'), v('{id}'), table: table, mode: v('memory'))!
	assert b.check(kwdict)!
	b.add(kw(v(2)))!
	b.add(kw(v(3)))!
	b.add(kwdict)!
	b.finalize()!
	b.close()
	mut c := connect(v(uri), v('p_'), v('{id}'), table: table)!
	assert c.check(kw(v(2)))!
	assert c.check(kw(v(3)))!
	c.close()

	if _ := connect(v('postgresql://nobody:wrong@127.0.0.1:1/none'), v(''), v('')) {
		assert false
	} else {
		assert value.error_name(err) == 'OperationalError'
	}
}
