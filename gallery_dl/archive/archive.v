// Copyright 2024-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Download Archives
module archive

import db.sqlite
import gallery_dl.fs
import gallery_dl.formatter
import gallery_dl.logging
import gallery_dl.path
import gallery_dl.util
import gallery_dl.value { Value, v }

const log = logging.get_logger('archive')

// Store is where the entries of an archive are.
interface Store {
	// add adds entries that are not there yet.
	add(keys []string) !
	has(key string) !bool
mut:
	close()
}

// Connections are the databases that several archives share ("archive-reuse"). They stay open until
// the end of the program.
@[heap]
struct Connections {
mut:
	paths      []string
	sqlite     map[string]sqlite.DB
	postgresql map[string]&PostgresqlConnection
}

const connections = &Connections{}

// close_cached closes the databases that archives share. The program does it at its end.
pub fn close_cached() {
	mut c := unsafe { connections }
	if c.paths.len == 0 {
		return
	}
	log.debug('Closing database connections')
	for location in c.paths {
		log.debug('- ${location}')
		if db := c.sqlite[location] {
			mut con := db
			con.close() or {}
		}
		if con_ := c.postgresql[location] {
			mut con := unsafe { con_ }
			con.close()
		}
	}
	c.paths.clear()
	c.sqlite.clear()
	c.postgresql.clear()
}

// Archive knows which files have been downloaded before.
@[heap]
pub struct Archive {
	keygen    &formatter.Formatter = unsafe { nil }
	cache_key string
	memory    bool // add entries to the store at the end, and only if nothing failed
pub mut:
	// ignore makes check() return false for everything.
	ignore bool
mut:
	store Store
	keys  map[string]bool
}

@[params]
pub struct ConnectArgs {
pub:
	table     Value
	mode      Value // 'memory', or anything else
	pragma    Value
	reuse     bool // whether to use the connection of another archive with the same path
	pathfmt   &path.PathFormat = unsafe { nil }
	cache_key string           = '_archive_key'
}

// connect opens the archive at a path, or at the path that a list of format strings gives, or in a
// PostgreSQL database. `prefix` and `format` make the format string of the entries.
pub fn connect(location Value, prefix Value, format Value, a ConnectArgs) !&Archive {
	if !prefix.is_str() || !format.is_str() {
		return value.new_error('TypeError', "unsupported operand type(s) for +: '${prefix.type_name()}' and '${format.type_name()}'")
	}
	keygen := formatter.parse(prefix.s + format.s)!
	memory := a.mode == v('memory')

	mut table := a.table
	if !isnil(a.pathfmt) && table.truthy() {
		table = formatter.parse(table.str())!.format_map(a.pathfmt.kwdict)!
	}
	name := if table.is_none() { 'archive' } else { sanitize(table.str()) }

	store := if location.is_str() && (location.s.starts_with('postgres://')
		|| location.s.starts_with('postgresql://')) {
		Store(connect_postgresql(location.s, name, a.reuse)!)
	} else {
		Store(connect_sqlite(file_of(location, a.pathfmt)!, name, a.pragma, a.reuse)!)
	}
	return &Archive{
		keygen:    keygen
		cache_key: a.cache_key
		memory:    memory
		store:     store
	}
}

fn file_of(location Value, pathfmt &path.PathFormat) !string {
	if location.is_list() {
		return pathfmt.generate_path(location.strings())!
	}
	if !location.is_str() {
		return value.new_error('TypeError', 'expected str, bytes or os.PathLike object, not ${location.type_name()}')
	}
	return util.expand_path(location.s)
}

fn sanitize(name string) string {
	return '"${name.replace('"', '_')}"'
}

// add adds the item described by `kwdict` to the archive.
pub fn (mut a Archive) add(kwdict Value) ! {
	mut entry := kwdict.get(a.cache_key)
	if !entry.truthy() {
		entry = a.keygen.format_map(kwdict)!
	}
	key := key_of(entry) or { return }
	if a.memory {
		a.keys[key] = true
	} else {
		a.store.add([key])!
	}
}

// check returns true if the item described by `kwdict` exists in the archive.
pub fn (mut a Archive) check(kwdict Value) !bool {
	if a.ignore {
		return false
	}
	entry := a.keygen.format_map(kwdict)!
	kwdict.set(a.cache_key, entry)
	key := key_of(entry) or { return false }
	return a.keys[key] || a.store.has(key)!
}

// key_of is the text of an entry. There is none for None, which the table does not take.
fn key_of(entry Value) ?string {
	return if entry.is_none() { none } else { entry.str() }
}

// finalize writes the entries that are only in memory.
pub fn (mut a Archive) finalize() ! {
	if a.keys.len > 0 {
		a.store.add(a.keys.keys())!
	}
}

pub fn (mut a Archive) close() {
	a.store.close()
}

// --------------------------------------------------------------------
// SQLite

@[heap]
struct SqliteStore {
	select_ string
	insert  string
	reuse   bool
mut:
	db sqlite.DB
}

fn open_sqlite(file string, pragma Value, reuse bool) !sqlite.DB {
	mut cached := unsafe { connections }
	if reuse {
		if db := cached.sqlite[file] {
			return db
		}
	}

	db := sqlite.connect(file) or {
		fs.makedirs(util.dirname(file))!
		sqlite.connect(file) or { return sqlite_error(err) }
	}
	db.busy_timeout(60_000)

	if pragma.truthy() {
		for stmt in pragma.iter()! {
			db.exec('PRAGMA ${stmt}') or { return sqlite_error(err) }
		}
	}
	if reuse {
		cached.paths << file
		cached.sqlite[file] = db
	}
	return db
}

fn connect_sqlite(file string, table string, pragma Value, reuse bool) !&SqliteStore {
	db := open_sqlite(file, pragma, reuse)!
	db.exec('CREATE TABLE IF NOT EXISTS ${table} (entry TEXT PRIMARY KEY) WITHOUT ROWID') or {
		// fallback for missing WITHOUT ROWID support (#553)
		db.exec('CREATE TABLE IF NOT EXISTS ${table} (entry TEXT PRIMARY KEY)') or {
			return sqlite_error(err)
		}
	}
	return &SqliteStore{
		select_: 'SELECT 1 FROM ${table} WHERE entry=? LIMIT 1'
		insert:  'INSERT OR IGNORE INTO ${table} (entry) VALUES (?)'
		reuse:   reuse
		db:      db
	}
}

fn (s &SqliteStore) has(key string) !bool {
	return s.db.exec_param_many(s.select_, [key]) or { return sqlite_error(err) }.len > 0
}

fn (s &SqliteStore) add(keys []string) ! {
	if keys.len == 1 {
		s.db.exec_param_many(s.insert, keys) or { return sqlite_error(err) }
		return
	}
	s.db.exec('BEGIN') or {}
	s.insert_all(keys) or {
		s.db.exec('ROLLBACK') or {}
		return sqlite_error(err)
	}
	s.db.exec('COMMIT') or { return sqlite_error(err) }
}

fn (s &SqliteStore) insert_all(keys []string) ! {
	stmt := s.db.prepare_stmt(s.insert)!
	defer {
		stmt.close()
	}
	for key in keys {
		stmt.exec_param_many([key])!
	}
}

fn (mut s SqliteStore) close() {
	if !s.reuse {
		s.db.close() or {}
	}
}

// sqlite_error is the exception that Python's sqlite3 has for an error.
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
