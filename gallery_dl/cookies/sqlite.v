// Copyright 2022-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.
module cookies

import db.sqlite as _
import os
import rand
import gallery_dl.value { Value }

// What db.sqlite does not declare. The rows of its own functions are strings, where a NULL is an empty
// one and a BLOB ends at its first zero.
fn C.sqlite3_errcode(&C.sqlite3) i32
fn C.sqlite3_column_blob(&C.sqlite3_stmt, i32) &u8

const sqlite_open_readwrite = 0x02
const sqlite_open_create = 0x04
const sqlite_open_uri = 0x40

// DatabaseConnection is Python's sqlite3.Connection to a database that a browser may have in use.
struct DatabaseConnection {
	path string
mut:
	database  &C.sqlite3 = unsafe { nil }
	directory string
}

fn open_database(path string) !DatabaseConnection {
	mut db := DatabaseConnection{
		path: path
	}
	// https://www.sqlite.org/uri.html#the_uri_path
	mut uri_path := path.replace('?', '%3f').replace('#', '%23')
	$if windows {
		uri_path = '/' + os.abs_path(uri_path)
	}
	db.connect('file:${uri_path}?mode=ro&immutable=1', sqlite_open_uri) or {
		log_debug('Falling back to temporary database copy (${value.error_name(err)}: ${err.msg()})')
		db.directory = temporary_directory()!
		path_copy := join(db.directory, 'copy.sqlite')
		copy_file(path, path_copy) or {
			db.close()
			return err
		}
		db.connect(path_copy, 0) or {
			db.close()
			return err
		}
	}
	return db
}

fn (mut db DatabaseConnection) connect(filename string, flags int) ! {
	code := C.sqlite3_open_v2(&char(filename.str), &db.database, sqlite_open_readwrite | sqlite_open_create | flags,
		unsafe { nil })
	if code != 0 {
		err := db.error()
		C.sqlite3_close(db.database)
		db.database = unsafe { nil }
		return err
	}
	C.sqlite3_busy_timeout(db.database, 5000)
}

fn (mut db DatabaseConnection) close() {
	C.sqlite3_close(db.database)
	if db.directory != '' {
		os.rmdir_all(db.directory) or {}
	}
}

// execute returns the rows of a query. TEXT is a str, or bytes when text_factory is 'bytes'.
fn (db &DatabaseConnection) execute(query string, parameters []string, text_factory string) ![][]Value {
	stmt := &C.sqlite3_stmt(unsafe { nil })
	if C.sqlite3_prepare_v2(db.database, &char(query.str), query.len, &stmt, unsafe { nil }) != 0 {
		return db.error()
	}
	defer {
		C.sqlite3_finalize(stmt)
	}
	for i, parameter in parameters {
		if C.sqlite3_bind_text(stmt, i + 1, &char(parameter.str), parameter.len, unsafe { nil }) != 0 {
			return db.error()
		}
	}
	columns := int(C.sqlite3_column_count(stmt))
	mut rows := [][]Value{}
	for {
		match int(C.sqlite3_step(stmt)) {
			100 { // SQLITE_ROW
				mut row := []Value{cap: columns}
				for i in 0 .. columns {
					row << column_value(stmt, i, text_factory)!
				}
				rows << row
			}
			101 { // SQLITE_DONE
				return rows
			}
			else {
				return db.error()
			}
		}
	}
	return rows
}

fn column_value(stmt &C.sqlite3_stmt, i int, text_factory string) !Value {
	match int(C.sqlite3_column_type(stmt, i)) {
		1 { // SQLITE_INTEGER
			return value.v(C.sqlite3_column_int64(stmt, i))
		}
		2 { // SQLITE_FLOAT
			return value.v(C.sqlite3_column_double(stmt, i))
		}
		3 { // SQLITE_TEXT
			text := C.sqlite3_column_text(stmt, i)
			data := copy_bytes(text, int(C.sqlite3_column_bytes(stmt, i)))
			if text_factory == 'bytes' {
				return value.bytes(data)
			}
			return value.v(decode(data) or {
				name := unsafe { cstring_to_vstring(C.sqlite3_column_name(stmt, i)) }
				return value.new_error('OperationalError', "Could not decode to UTF-8 column '${name}' with text '${data.bytestr()}'")
			})
		}
		4 { // SQLITE_BLOB
			blob := C.sqlite3_column_blob(stmt, i)
			return value.bytes(copy_bytes(blob, int(C.sqlite3_column_bytes(stmt, i))))
		}
		else { // SQLITE_NULL
			return value.none_
		}
	}
}

fn copy_bytes(data &u8, len int) []u8 {
	if len == 0 {
		return []
	}
	return unsafe { data.vbytes(len) }.clone()
}

// error is the last error as the exception that Python's sqlite3 module makes of it.
fn (db &DatabaseConnection) error() IError {
	name := match int(C.sqlite3_errcode(db.database)) {
		2, 12 { 'InternalError' }
		7 { 'MemoryError' }
		1, 3, 4, 5, 6, 8, 9, 10, 13, 14, 15, 16, 17 { 'OperationalError' }
		18 { 'DataError' }
		19, 20 { 'IntegrityError' }
		21 { 'ProgrammingError' }
		else { 'DatabaseError' }
	}
	return value.new_error(name, unsafe { cstring_to_vstring(C.sqlite3_errmsg(db.database)) })
}

// temporary_directory is Python's tempfile.mkdtemp(prefix="gallery-dl-").
fn temporary_directory() !string {
	path := join(os.temp_dir(), 'gallery-dl-' +
		rand.string_from_set('abcdefghijklmnopqrstuvwxyz0123456789_', 8))
	os.mkdir(path, mode: 0o700) or { return os_error(err, path) }
	return path
}

// copy_file is Python's shutil.copyfile.
fn copy_file(src string, dst string) ! {
	data := os.read_bytes(src) or { return os_error(err, src) }
	os.write_file_array(dst, data) or { return os_error(err, dst) }
}
