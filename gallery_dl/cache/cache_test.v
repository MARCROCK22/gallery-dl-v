// Upstream's test/test_cache.py, and tests of cache.py
module cache

import db.sqlite
import os
import gallery_dl.config
import gallery_dl.logging
import gallery_dl.util
import gallery_dl.value { Value, new_list, v }

const dir = os.join_path(os.temp_dir(), 'gallery-dl-cache-${os.getpid()}')
const xdg = os.getenv('XDG_CACHE_HOME')

fn testsuite_begin() {
	os.mkdir_all(dir)!
	reset(v(os.join_path(dir, 'cache.sqlite3')))
}

fn testsuite_end() {
	os.rmdir_all(dir)!
}

fn before_each() {
	clear_memory()
	set_time(0)
}

// reset forgets the connection, and sets the option 'cache.file'.
fn reset(file Value) {
	mut s := mutable()
	if !isnil(s.db) {
		s.db.close() or { panic(err) }
	}
	s.db = unsafe { nil }
	s.connected = false
	s.path = ''
	s.error(value.new_error('NoneType', 'None'))
	clear_memory()
	config.clear()
	config.set(['cache'], 'file', file)
}

// set_time replaces the current time, or restores it when it is 0.
fn set_time(t f64) {
	mut s := mutable()
	s.now = if t == 0 {
		unix_time
	} else {
		fn [t] () f64 {
			return t
		}
	}
}

@[params]
struct CallArgs {
	MemoArgs
	key int // the index of the argument that is the key, or -1 for None
}

// eq calls a cached function, which adds its arguments.
fn eq(name string, expected int, args []int, a CallArgs) {
	key := if a.key < 0 { 'test.${name}' } else { 'test.${name}-${args[a.key]}' }
	result := memo(key, fn [args] () !Value {
		return v(args[0] + args[1] + args[2])
	}, a.MemoArgs) or { panic(err) }
	assert result == v(expected), '${name}(${args}, ${a})'
}

fn test_keyarg_mem_simple() {
	before_each()
	eq('ka', 3, [1, 1, 1], key: 2)
	eq('ka', 6, [2, 2, 2], key: 2)

	eq('ka', 3, [0, 0, 1], key: 2)
	eq('ka', 3, [9, 9, 1], key: 2)
	eq('ka', 6, [0, 0, 2], key: 2)
	eq('ka', 6, [9, 9, 2], key: 2)
}

fn test_keyarg_mem() {
	before_each()
	eq('ka', 3, [1, 1, 1], key: 2, exp: 10)
	eq('ka', 6, [2, 2, 2], key: 2, exp: 10)

	eq('ka', 3, [0, 0, 1], key: 2, exp: 10)
	eq('ka', 3, [9, 9, 1], key: 2, exp: 10)
	eq('ka', 6, [0, 0, 2], key: 2, exp: 10)
	eq('ka', 6, [9, 9, 2], key: 2, exp: 10)
}

fn test_keyarg_db() {
	before_each()
	eq('ka', 3, [1, 1, 1], key: 2, exp: 10, mem: false)
	eq('ka', 6, [2, 2, 2], key: 2, exp: 10, mem: false)

	eq('ka', 3, [0, 0, 1], key: 2, exp: 10, mem: false)
	eq('ka', 3, [9, 9, 1], key: 2, exp: 10, mem: false)
	eq('ka', 6, [0, 0, 2], key: 2, exp: 10, mem: false)
	eq('ka', 6, [9, 9, 2], key: 2, exp: 10, mem: false)
}

fn test_expires_mem() {
	before_each()
	set_time(8.001)
	eq('ex', 3, [1, 1, 1], key: -1, exp: 2)
	eq('ex', 3, [2, 2, 2], key: -1, exp: 2)
	eq('ex', 3, [3, 3, 3], key: -1, exp: 2)

	// value is still cached after 1 second
	set_time(9.001)
	eq('ex', 3, [3, 3, 3], key: -1, exp: 2)
	eq('ex', 3, [2, 2, 2], key: -1, exp: 2)
	eq('ex', 3, [1, 1, 1], key: -1, exp: 2)

	// new value after 'exp' seconds
	set_time(10.001)
	eq('ex', 9, [3, 3, 3], key: -1, exp: 2)
	eq('ex', 9, [2, 2, 2], key: -1, exp: 2)
	eq('ex', 9, [1, 1, 1], key: -1, exp: 2)
}

fn test_expires_db() {
	before_each()
	update('test.ex-None', value.none_) // delete old db entry
	set_time(8.999)
	eq('ex', 3, [1, 1, 1], key: -1, exp: 2, mem: false)
	eq('ex', 3, [2, 2, 2], key: -1, exp: 2, mem: false)
	eq('ex', 3, [3, 3, 3], key: -1, exp: 2, mem: false)

	// value is still cached after 1 second
	set_time(9.999)
	eq('ex', 3, [3, 3, 3], key: -1, exp: 2, mem: false)
	eq('ex', 3, [2, 2, 2], key: -1, exp: 2, mem: false)
	eq('ex', 3, [1, 1, 1], key: -1, exp: 2, mem: false)

	// also without the one in memory
	clear_memory()
	eq('ex', 3, [3, 3, 3], key: -1, exp: 2, mem: false)

	// new value after 'exp' seconds
	set_time(10.999)
	eq('ex', 9, [3, 3, 3], key: -1, exp: 2, mem: false)
	eq('ex', 9, [2, 2, 2], key: -1, exp: 2, mem: false)
	eq('ex', 9, [1, 1, 1], key: -1, exp: 2, mem: false)
}

fn test_update_mem_simple() {
	before_each()
	eq('up', 3, [1, 1, 1])
	update('test.up-1', v(0))
	update('test.up-2', v(9))
	eq('up', 0, [1, 0, 0])
	eq('up', 9, [2, 0, 0])
}

fn test_update_mem() {
	before_each()
	eq('up', 3, [1, 1, 1], exp: 10)
	update('test.up-1', v(0), exp: 10)
	update('test.up-2', v(9), exp: 10)
	eq('up', 0, [1, 0, 0], exp: 10)
	eq('up', 9, [2, 0, 0], exp: 10)
}

fn test_update_db() {
	before_each()
	update('test.up-1', value.none_) // delete old db entry
	eq('up', 3, [1, 1, 1], exp: 10, mem: false)

	update('test.up-1', v(0), exp: 10)
	update('test.up-2', v(9), exp: 10)
	eq('up', 0, [1, 0, 0], exp: 10, mem: false)
	eq('up', 9, [2, 0, 0], exp: 10, mem: false)
}

fn test_invalidate_mem_simple() {
	before_each()
	eq('inv', 3, [1, 1, 1])
	update('test.inv-1', value.none_, mem: true)
	update('test.inv-2', value.none_, mem: true)
	eq('inv', 1, [1, 0, 0])
	eq('inv', 2, [2, 0, 0])
}

fn test_invalidate_mem() {
	before_each()
	eq('inv', 3, [1, 1, 1], exp: 10)
	update('test.inv-1', value.none_, mem: true)
	update('test.inv-2', value.none_, mem: true)
	eq('inv', 1, [1, 0, 0], exp: 10)
	eq('inv', 2, [2, 0, 0], exp: 10)
}

fn test_invalidate_db() {
	before_each()
	update('test.inv-1', value.none_) // delete old db entry
	eq('inv', 3, [1, 1, 1], exp: 10, mem: false)

	update('test.inv-1', value.none_)
	update('test.inv-2', value.none_)
	eq('inv', 1, [1, 0, 0], exp: 10, mem: false)
	eq('inv', 2, [2, 0, 0], exp: 10, mem: false)
}

fn test_database_read() {
	before_each()
	// delete old db entries
	update('test.db-1', value.none_)
	update('test.db-2', value.none_)

	// initialize cache
	eq('db', 3, [1, 1, 1], mem: false)
	update('test.db-2', v(6))

	// check and clear the in-memory portion of said cache
	assert in_memory('test.db-1') == Cached{v(3), 0}
	assert in_memory('test.db-2') == Cached{v(6), 0}
	clear_memory()
	assert mutable().memory.len == 0

	// fetch results from database
	eq('db', 3, [1, 0, 0], mem: false)
	eq('db', 6, [2, 0, 0], mem: false)

	// check in-memory cache updates
	assert in_memory('test.db-1') == Cached{v(3), 0}
	assert in_memory('test.db-2') == Cached{v(6), 0}
}

fn in_memory(key string) Cached {
	return mutable().memory[key] or { panic(key) }
}

// --------------------------------------------------------------------
// not in upstream's tests

fn entries(module_ string) []string {
	return (get(module_) or { return ['none'] }).map(it.value)
}

fn keys() []string {
	mut keys := (get('ALL') or { return ['none'] }).map(it.key)
	keys.sort()
	return keys
}

fn test_values() {
	before_each()
	clear('ALL')?
	set_time(100.5)
	val := value.json_loads('{"a":[1,2.5,null,true,"é\\ud83d\\ude00\'"],"b":{}}')!
	assert memo('test.val', fn [val] () !Value {
		return val
	}, exp: 5, mem: false)! == val
	assert get('ALL')? == [
		Entry{
			key:     'test.val'
			value:   '{"a":[1,2.5,null,true,"\\u00e9\\ud83d\\ude00\'"],"b":{}}'
			expires: 105
		},
	]
	clear_memory()
	assert memo('test.val', fn () !Value {
		return value.new_error('ValueError', 'not called')
	}, exp: 5, mem: false)! == val
	assert in_memory('test.val').expires == 105

	// None is a value like any other
	assert memo('test.none', fn () !Value {
		return value.none_
	}, mem: false)! == value.none_
	assert memo('test.none', fn () !Value {
		return v(1)
	}, mem: false)! == value.none_
}

fn test_nested() {
	before_each()
	clear('ALL')?
	inner := fn () !Value {
		return v(2)
	}
	fail := fn () !Value {
		return value.new_error('ValueError', 'x')
	}
	seen := new_list()

	// the end of the inner call commits
	outer := fn [inner, seen] () !Value {
		r := memo('test.inner', inner, mem: false)!
		mut other := sqlite.connect(path()) or { panic(err) }
		seen.push(other.q_int('SELECT count(*) FROM data_json') or { panic(err) })
		other.close() or { panic(err) }
		return v(r.int() * 10)
	}
	assert memo('test.outer', outer, mem: false)! == v(20)
	assert seen.repr() == '[1]'
	assert keys() == ['test.inner', 'test.outer']

	// and a failure ends the transaction of the outer one
	outer2 := fn [fail, seen] () !Value {
		db := database() or { panic('no database') }
		db.exec("INSERT INTO data_json VALUES ('k', '1', 0)") or { panic(err) }
		memo('test.fail', fail, mem: false) or { seen.push(err.msg()) }
		return v(5)
	}
	assert memo('test.outer2', outer2, mem: false)! == v(5)
	assert seen.repr() == "[1, 'x']"
	assert keys() == ['test.inner', 'test.outer', 'test.outer2']

	memo('test.fail', fail, mem: false) or { seen.push(value.error_name(err)) }
	assert seen.repr() == "[1, 'x', 'ValueError']"
	assert 'test.fail' !in mutable().memory
	assert keys() == ['test.inner', 'test.outer', 'test.outer2']

	assert memo('test.upd', fn () !Value {
		update('test.inner', v(7))
		return v(6)
	}, mem: false)! == v(6)
	assert keys() == ['test.inner', 'test.outer', 'test.outer2', 'test.upd']
	assert memo('test.inner', inner, mem: false)! == v(7)
}

fn test_get_clear() {
	before_each()
	clear('ALL')?
	db := database()?
	for row in [
		['gallery_dl.extractor.pixiv._login-a', '1', '0'],
		['gallery_dl.extractor.Pixiv.x', '2', '50'],
		['gallery_dl.extractor.pixivx.x', '3', '150'],
		['gallery_dl.extractor.utils.pixiv_api.f-1', '4', '100'],
		['gallery_dl.extractor.utils.pixivapi.f-1', '5', '100'],
		["gallery_dl.oauth._oauth-'x'", '6', '1000'],
	] {
		db.exec_param_many('INSERT INTO data_json VALUES (?,?,?)', row)!
	}
	set_time(100.9)
	assert entries('ALL') == ['1', '2', '3', '4', '5', '6']
	assert entries('VAL') == ['3', '6']
	assert entries('EXP') == ['2']
	assert entries('PIXIV') == ['1', '2', '4', '5']
	assert entries('pixiv') == ['1', '2', '4', '5']
	assert entries('all') == []
	assert entries('oauth') == []
	assert entries('p%') == ['1', '2', '3', '4', '5']

	assert clear('VAL')? == 0
	assert entries('ALL') == ['1', '2', '3', '4', '5', '6']
	assert clear('EXP')? == 1
	assert entries('ALL') == ['1', '3', '4', '5', '6']
	assert clear('Pixiv')? == 3
	assert entries('ALL') == ['3', '6']
	assert clear('ALL')? == 2
	assert entries('ALL') == []

	db.exec('DROP TABLE data_json')!
	assert entries('ALL') == ['none']
	assert clear('ALL')? == 0
}

// logged is what is logged during a call.
fn logged(func fn ()) []string {
	lines := new_list()
	mut root := logging.root()
	handler := &logging.Handler{
		format: fn (r &logging.Record) !string {
			return '[${r.name}][${r.levelname}] ${r.message}'
		}
		write:  fn [lines] (line string) ! {
			lines.push(line)
		}
	}
	root.add_handler(handler)
	root.level = logging.debug
	func()
	root.level = logging.warning
	root.remove_handler(handler)
	return lines.strings()
}

fn test_new_file() {
	file := os.join_path(dir, 'new.sqlite3')
	reset(v(file))
	assert path() == file
	assert logged(fn () {
		assert !isnil(database() or { panic('no database') })
		assert !isnil(database() or { panic('no database') })
	}) == ["[cache][debug] Connected to SQLite3 database '${file}'"]
	assert os.stat(file)!.mode & 0o777 == 0o600
	eq('new', 3, [1, 1, 1], mem: false)

	// the table of upstream stays as it is
	db := database()?
	db.exec('CREATE TABLE data (key TEXT PRIMARY KEY, value TEXT, expires INTEGER)')!
	db.exec("INSERT INTO data VALUES ('test.new-1', 'x', 0)")!
	os.chmod(file, 0o640)!
	reset(v(file))
	eq('new', 3, [1, 9, 9], mem: false)
	assert clear('ALL')? == 1
	assert database()?.q_string('SELECT value FROM data')! == 'x'
	assert os.stat(file)!.mode & 0o777 == 0o640

	reset(v(':memory:'))
	eq('new', 3, [1, 1, 1], mem: false)
	assert keys() == ['test.new-1']
	assert !os.exists(':memory:')
}

fn test_default_path() {
	reset(value.none_)
	config.clear()
	os.setenv('XDG_CACHE_HOME', '\${HOME_OF_TEST}/a/b', true)
	os.setenv('HOME_OF_TEST', dir, true)
	assert path() == os.join_path(dir, 'a/b/gallery-dl/cache.sqlite3')
	assert os.is_dir(os.join_path(dir, 'a/b/gallery-dl'))
	assert entries('ALL') == []
	assert os.is_file(os.join_path(dir, 'a/b/gallery-dl/cache.sqlite3'))

	// the default does not change
	os.setenv('XDG_CACHE_HOME', os.join_path(dir, 'c'), true)
	assert path() == os.join_path(dir, 'a/b/gallery-dl/cache.sqlite3')

	// a file instead of a directory
	reset(value.none_)
	config.clear()
	os.mkdir(os.join_path(dir, 'c'))!
	os.write_file(os.join_path(dir, 'c/gallery-dl'), '')!
	assert path() == ''
	assert logged(fn () {
		assert entries('ALL') == ['none']
	}) == ["[cache][debug] Failed to connect to SQLite3 database (FileExistsError: [Errno 17] File exists: '${dir}/c/gallery-dl')"]

	os.setenv('XDG_CACHE_HOME', '~/x', true)
	home := os.getenv('HOME')
	os.setenv('HOME', dir, true)
	reset(value.none_)
	config.clear()
	assert path() == os.join_path(dir, 'x/gallery-dl/cache.sqlite3')
	os.unsetenv('XDG_CACHE_HOME')
	reset(value.none_)
	config.clear()
	assert path() == os.join_path(dir, '.cache/gallery-dl/cache.sqlite3')

	os.setenv('HOME', home, true)
	if xdg != '' {
		os.setenv('XDG_CACHE_HOME', xdg, true)
	}
}

fn test_no_database() {
	for file, message in {
		'null':           'TypeError: open: path should be string, bytes or os.PathLike, not NoneType'
		'0':              'TypeError: open: path should be string, bytes or os.PathLike, not int'
		'5':              'TypeError: expected str, bytes or os.PathLike object, not int'
		'""':             "FileNotFoundError: [Errno 2] No such file or directory: ''"
		'"/etc"':         "IsADirectoryError: [Errno 21] Is a directory: '/etc'"
		'"/proc/nope/x"': "FileNotFoundError: [Errno 2] No such file or directory: '/proc/nope/x'"
	} {
		reset(value.json_loads(file)!)
		mut expected := [
			'[cache][debug] Failed to connect to SQLite3 database (${message})',
			'[cache][error] No database connection (${message})',
		]
		if file == '5' {
			expected.prepend('[gallery-dl][error] Non-string paths are no longer supported.')
		}
		assert logged(fn () {
			assert database() == none
			assert get('ALL') == none
			assert clear('ALL') == none
			mutable().log_error()
		}) == expected
		// only the memory is left
		eq('no', 3, [1, 1, 1], mem: false)
		eq('no', 3, [1, 2, 2], mem: false)
		update('test.no-1', v(4))
		eq('no', 4, [1, 2, 2], mem: false)
		update('test.no-1', value.none_)
		eq('no', 5, [1, 2, 2], mem: false)
	}
	reset(value.none_)
	assert logged(fn () {
		mutable().log_error()
	}) == ['[cache][error] No database connection (NoneType: None)']
}

fn test_not_a_database() {
	file := os.join_path(dir, 'text')
	os.write_file(file, 'x'.repeat(200))!
	reset(v(file))
	message := 'DatabaseError: file is not a database'
	assert logged(fn () {
		assert get('ALL') == none
		mutable().log_error()
		memo('test.bad', fn () !Value {
			return v(1)
		}, mem: false) or {
			logging.get_logger('cache').info('${value.error_name(err)}: ${err.msg()}')
			value.none_
		}
		update('test.bad', v(1))
	}) == [
		"[cache][debug] Connected to SQLite3 database '${file}'",
		'[cache][error] No database connection (${message})',
		"[cache][debug] Connected to SQLite3 database '${file}'",
		'[cache][info] ${message}',
		"[cache][debug] Connected to SQLite3 database '${file}'",
		'[cache][error] ${message}',
	]
}

fn test_locked() {
	file := os.join_path(dir, 'locked.sqlite3')
	reset(v(file))
	db := database()?
	db.busy_timeout(0)
	mut other := sqlite.connect(file)!
	other.exec('BEGIN EXCLUSIVE')!
	if _ := memo('test.locked', fn () !Value {
		return v(1)
	}, mem: false)
	{
		assert false
	} else {
		assert value.error_name(err) == 'OperationalError'
		assert err.msg() == 'database is locked'
	}
	other.exec('COMMIT')!
	other.close()!
	eq('locked', 3, [1, 1, 1], mem: false)
	util.remove_file(file)
}
