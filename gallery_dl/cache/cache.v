// Copyright 2016-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Utilities for caching function results
//
// The values are JSON in the table `data_json`. Upstream has pickled ones in `data`, in the same
// file, which stay as they are.
module cache

import db.sqlite
import os
import time
import gallery_dl.config
import gallery_dl.logging
import gallery_dl.util
import gallery_dl.value { Value }

pub const log = logging.get_logger('cache')

// Entry is a row of the database. `value` is JSON, `expires` a timestamp or 0.
pub struct Entry {
pub:
	key     string
	value   string
	expires i64
}

struct Cached {
	value   Value
	expires i64
}

@[heap]
struct State {
mut:
	path      string
	db        &sqlite.DB = unsafe { nil }
	connected bool // the outcome of the first connect() is final
	err_name  string = 'NoneType'
	err_msg   string = 'None'
	memory    map[string]Cached
	now       fn () f64 = unix_time
}

const state = &State{}

fn mutable() &State {
	return unsafe { state }
}

fn unix_time() f64 {
	return f64(time.now().unix_micro()) / 1e6
}

// time is the current timestamp in seconds.
fn (s &State) time() i64 {
	return i64(s.now())
}

fn (mut s State) error(err IError) {
	s.err_name = value.error_name(err)
	s.err_msg = err.msg()
}

// database is the connection to the database, which is opened once. There is none after a failure:
// see error().
pub fn database() ?&sqlite.DB {
	mut s := mutable()
	db := s.connect() or {
		s.error(err)
		return none
	}
	return if isnil(db) { none } else { db }
}

// connect returns nil when the database cannot be opened, and an error when it cannot be used.
fn (mut s State) connect() !&sqlite.DB {
	if s.connected {
		return s.db
	}
	mut db := s.open() or {
		log.debug('Failed to connect to SQLite3 database (${value.error_name(err)}: ${err.msg()})')
		s.error(err)
		s.connected = true
		return s.db
	}
	db.exec('CREATE TABLE IF NOT EXISTS data_json (key TEXT PRIMARY KEY, value TEXT, expires INTEGER)') or {
		failure := sqlite_error(err)
		db.close() or {}
		return failure
	}
	s.db = db
	s.connected = true
	return s.db
}

fn (mut s State) open() !&sqlite.DB {
	path_ := s.file()!
	if path_ != ':memory:' {
		create(path_)!
	}
	db := sqlite.connect(path_) or { return sqlite_error(err) }
	db.busy_timeout(60_000)
	log.debug("Connected to SQLite3 database '${path_}'")
	return &db
}

// path is the file of the database, or '' if it cannot have one.
pub fn path() string {
	mut s := mutable()
	return s.file() or { '' }
}

fn (mut s State) file() !string {
	if s.path != '' {
		return s.path
	}
	if file := config.find(['cache'], 'file') {
		if file.is_str() {
			return util.expand_path(file.s)
		}
		if !file.truthy() {
			return value.new_error('TypeError', 'open: path should be string, bytes or os.PathLike, not ${file.type_name()}')
		}
		logging.get_logger('gallery-dl').error('Non-string paths are no longer supported.')
		return value.new_error('TypeError', 'expected str, bytes or os.PathLike object, not ${file.type_name()}')
	}
	parent := if util.windows {
		os.getenv_opt('APPDATA') or { '~' }
	} else {
		os.getenv_opt('XDG_CACHE_HOME') or { '~/.cache' }
	}
	cachedir := util.expand_path(os.join_path(parent, 'gallery-dl'))
	os.mkdir_all(cachedir) or {
		// without a code, it is a file
		return value.os_error(if err.code() == 0 { 17 } else { err.code() }, cachedir)
	}
	s.path = os.join_path(cachedir, 'cache.sqlite3')
	return s.path
}

// error logs why there is no database.
pub fn error(ret ...int) int {
	mutable().log_error()
	return ret[0] or { 1 }
}

fn (s &State) log_error() {
	log.error('No database connection (${s.err_name}: ${s.err_msg})')
}

// get is the entries of a module, or 'ALL' of them, or the expired ('EXP') or valid ('VAL') ones of
// those that can expire.
pub fn get(module_ string) ?[]Entry {
	db := database()?
	mut where, mut params := condition(module_)
	if module_ == 'VAL' {
		where, params = 'WHERE expires > ?', [mutable().time().str()]
	}
	// database not initialized, cannot be modified, etc.
	rows := db.exec_param_many('SELECT * FROM data_json ${where}', params) or { return none }
	return rows.map(Entry{
		key:     it.vals[0]
		value:   it.vals[1]
		expires: it.vals[2].i64()
	})
}

// clear deletes the entries of a module, or 'ALL' of them, or the expired ones ('EXP'), and returns
// their number.
pub fn clear(module_ string) ?int {
	db := database()?
	where, params := condition(module_)
	// database not initialized, cannot be modified, etc.
	db.exec_param_many('DELETE FROM data_json ${where}', params) or { return 0 }
	return db.get_affected_rows_count()
}

fn condition(module_ string) (string, []string) {
	if module_ == 'ALL' {
		return '', []string{}
	}
	if module_ == 'EXP' {
		return 'WHERE expires < ? AND expires <> 0', [mutable().time().str()]
	}
	name := module_.to_lower()
	return "WHERE key LIKE 'gallery_dl.extractor.' || ? || '.%' OR key LIKE 'gallery_dl.extractor.utils.' || ? || '_%'", [
		name,
		name,
	]
}

@[params]
pub struct MemoArgs {
pub:
	exp int // the seconds until the value expires, or 0 for never
	mem bool = true // keep it in memory only, and not in the database
}

// memo is the cached value of `key`, or the one that `func` returns, which it caches. It is the
// cache() of upstream's extractors.
pub fn memo(key string, func fn () !Value, a MemoArgs) !Value {
	mut s := mutable()
	now := s.time()
	if c := s.memory[key] {
		if c.expires == 0 || c.expires > now {
			return c.value
		}
	}
	mut c := Cached{}
	mut db := if a.mem { unsafe { &sqlite.DB(nil) } } else { s.connect()! }
	if isnil(db) {
		c = Cached{func()!, expires_at(a.exp, now)}
	} else {
		// fails when already in a transaction: that of a memo() that calls this one
		db.begin(transaction_level: .exclusive) or {}
		c = stored(db, key, func, a.exp, now) or {
			failure := err
			db.rollback() or {}
			return failure
		}
		commit(mut db)!
	}
	s.memory[key] = c
	return c.value
}

fn stored(db &sqlite.DB, key string, func fn () !Value, exp int, now i64) !Cached {
	rows := db.exec_param_many('SELECT value, expires FROM data_json WHERE key=? LIMIT 1', [
		key,
	]) or { return sqlite_error(err) }
	if rows.len > 0 {
		expires := rows[0].vals[1].i64()
		if expires == 0 || expires > now {
			return Cached{value.json_loads(rows[0].vals[0])!, expires}
		}
	}
	c := Cached{func()!, expires_at(exp, now)}
	db.exec_param_many('INSERT OR REPLACE INTO data_json VALUES (?,?,?)', [key,
		value.json_dumps(c.value), c.expires.str()]) or { return sqlite_error(err) }
	return c
}

fn expires_at(exp int, now i64) i64 {
	return if exp == 0 { i64(0) } else { exp + now }
}

@[params]
pub struct UpdateArgs {
pub:
	exp int  // the seconds until the value expires, or 0 for never
	mem bool // change it in memory only, and not in the database
}

// update replaces the cached value of `key`, or deletes it if `val` is None. It is the
// cache_update() of upstream's extractors, but logs an error of the database, which ends upstream's.
pub fn update(key string, val Value, a UpdateArgs) {
	mut s := mutable()
	mut query := 'DELETE FROM data_json WHERE key=?'
	mut params := [key]
	if val.is_none() {
		s.memory.delete(key)
	} else {
		expires := expires_at(a.exp, s.time())
		s.memory[key] = Cached{val, expires}
		query = 'INSERT OR REPLACE INTO data_json VALUES (?,?,?)'
		params << [value.json_dumps(val), expires.str()]
	}
	if !a.mem {
		s.write(query, params) or { log.error('${value.error_name(err)}: ${err.msg()}') }
	}
}

fn (mut s State) write(query string, params []string) ! {
	mut db := s.connect()!
	if isnil(db) {
		return
	}
	db.exec_param_many(query, params) or {
		failure := sqlite_error(err)
		db.rollback() or {}
		return failure
	}
	commit(mut db)!
}

// clear_memory forgets the values in memory.
pub fn clear_memory() {
	mut s := mutable()
	s.memory.clear()
}

fn commit(mut db sqlite.DB) ! {
	db.commit() or {
		if err.msg().contains('no transaction is active') {
			return
		}
		failure := sqlite_error(err)
		db.rollback() or {}
		return failure
	}
}

// sqlite_error is the exception that Python's sqlite3 has for an error of SQLite.
fn sqlite_error(err IError) IError {
	name := match err.code() & 0xff {
		2, 12 { 'InternalError' }
		7 { 'MemoryError' }
		18 { 'DataError' }
		19, 20 { 'IntegrityError' }
		21 { 'ProgrammingError' }
		1, 3, 4, 5, 6, 8, 9, 10, 13, 14, 15, 16, 17 { 'OperationalError' }
		else { 'DatabaseError' }
	}
	// vlib adds the code and the query to the message
	return value.new_error(name, err.msg().all_before(' (${err.code()}) ('))
}
