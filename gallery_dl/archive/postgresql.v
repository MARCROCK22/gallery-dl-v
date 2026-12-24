module archive

import dl
import gallery_dl.value
import log

// libpq is loaded when it is needed, as upstream does with psycopg: the program runs without it.

type PQconnectdb = fn (conninfo &char) voidptr

type PQstatus = fn (conn voidptr) int

type PQtext = fn (p voidptr) &char

type PQexecParams = fn (conn voidptr, command &char, n int, types voidptr, values &&char, lengths voidptr, formats voidptr, result_format int) voidptr

type PQnumber = fn (result voidptr) int

type PQfree = fn (p voidptr)

type PQsetClientEncoding = fn (conn voidptr, encoding &char) int

type PQerrorField = fn (result voidptr, field int) &char

const libpq_names = $if windows {
	['libpq.dll']
} $else $if macos {
	['libpq.5.dylib', 'libpq.dylib', '/opt/homebrew/opt/libpq/lib/libpq.5.dylib',
		'/usr/local/opt/libpq/lib/libpq.5.dylib']
} $else {
	['libpq.so.5', 'libpq.so']
}

@[heap]
struct Libpq {
	connectdb           PQconnectdb         = unsafe { nil }
	status              PQstatus            = unsafe { nil }
	error_message       PQtext              = unsafe { nil }
	set_client_encoding PQsetClientEncoding = unsafe { nil }
	exec_params         PQexecParams        = unsafe { nil }
	result_status       PQnumber            = unsafe { nil }
	result_error        PQtext              = unsafe { nil }
	result_field        PQerrorField        = unsafe { nil }
	ntuples             PQnumber            = unsafe { nil }
	clear               PQfree              = unsafe { nil }
	finish              PQfree              = unsafe { nil }
}

fn load_libpq() !&Libpq {
	mut lib := unsafe { nil }
	for name in libpq_names {
		lib = dl.open(name, dl.rtld_now)
		if !isnil(lib) {
			break
		}
	}
	if isnil(lib) {
		return value.new_error('ModuleNotFoundError', "No library named '${libpq_names[0]}'")
	}
	return &Libpq{
		connectdb:           PQconnectdb(dl.sym_opt(lib, 'PQconnectdb')!)
		status:              PQstatus(dl.sym_opt(lib, 'PQstatus')!)
		error_message:       PQtext(dl.sym_opt(lib, 'PQerrorMessage')!)
		set_client_encoding: PQsetClientEncoding(dl.sym_opt(lib, 'PQsetClientEncoding')!)
		exec_params:         PQexecParams(dl.sym_opt(lib, 'PQexecParams')!)
		result_status:       PQnumber(dl.sym_opt(lib, 'PQresultStatus')!)
		result_error:        PQtext(dl.sym_opt(lib, 'PQresultErrorMessage')!)
		result_field:        PQerrorField(dl.sym_opt(lib, 'PQresultErrorField')!)
		ntuples:             PQnumber(dl.sym_opt(lib, 'PQntuples')!)
		clear:               PQfree(dl.sym_opt(lib, 'PQclear')!)
		finish:              PQfree(dl.sym_opt(lib, 'PQfinish')!)
	}
}

@[heap]
struct PostgresqlConnection {
	pq &Libpq = unsafe { nil }
mut:
	conn voidptr
}

fn (mut c PostgresqlConnection) close() {
	if !isnil(c.conn) {
		c.pq.finish(c.conn)
		c.conn = unsafe { nil }
	}
}

@[heap]
struct PostgresqlStore {
	pq      &Libpq = unsafe { nil }
	select_ string
	insert  string
	reuse   bool
mut:
	connection &PostgresqlConnection = unsafe { nil }
}

fn open_postgresql(uri string, reuse bool) !&PostgresqlConnection {
	mut cached := unsafe { connections }
	if reuse {
		if con := cached.postgresql[uri] {
			return con
		}
	}

	pq := load_libpq()!
	conn := pq.connectdb(&char(uri.str))
	if pq.status(conn) != 0 {
		message := text_of(pq.error_message(conn))
		pq.finish(conn)
		return value.new_error('OperationalError', message)
	}
	pq.set_client_encoding(conn, c'UTF8')

	con := &PostgresqlConnection{
		pq:   pq
		conn: conn
	}
	if reuse {
		cached.paths << uri
		cached.postgresql[uri] = con
	}
	return con
}

fn connect_postgresql(uri string, table string, reuse bool) !&PostgresqlStore {
	con := open_postgresql(uri, reuse)!
	mut s := &PostgresqlStore{
		pq:         con.pq
		select_:    'SELECT true FROM ${table} WHERE entry=\$1 LIMIT 1'
		insert:     'INSERT INTO ${table} (entry) VALUES (\$1) ON CONFLICT DO NOTHING'
		reuse:      reuse
		connection: con
	}
	s.exec('CREATE TABLE IF NOT EXISTS ${table} (entry TEXT PRIMARY KEY)') or {
		log.error("${s}: ${value.error_name(err)} when creating '${table}' table: ${err.msg()}")
		s.close()
		return err
	}
	return s
}

fn (s &PostgresqlStore) str() string {
	return '<psycopg.Connection>'
}

// exec runs a statement and returns the number of rows of its result.
fn (s &PostgresqlStore) exec(statement string, params ...string) !int {
	values := params.map(&char(it.str))
	result := s.pq.exec_params(s.connection.conn, &char(statement.str), params.len, unsafe { nil },
		unsafe { &&char(values.data) }, unsafe { nil }, unsafe { nil }, 0)
	defer {
		s.pq.clear(result)
	}
	// PGRES_COMMAND_OK, PGRES_TUPLES_OK
	if s.pq.result_status(result) !in [1, 2] {
		// 'C' is PG_DIAG_SQLSTATE
		state := text_of(s.pq.result_field(result, int(`C`)))
		return value.new_error(error_class(state), text_of(s.pq.result_error(result)))
	}
	return s.pq.ntuples(result)
}

// error_class is the exception that DB-API has for an SQLSTATE.
fn error_class(state string) string {
	return match state#[..2] {
		'0A' { 'NotSupportedError' }
		'20', '21', '42', '44' { 'ProgrammingError' }
		'22' { 'DataError' }
		'23' { 'IntegrityError' }
		'24', '25', '26', '27', '28', '2D', '34', '38', '39', '3B' { 'InternalError' }
		else { 'OperationalError' }
	}
}

fn text_of(p &char) string {
	return if isnil(p) { '' } else { unsafe { cstring_to_vstring(p) }.trim_space() }
}

fn (s &PostgresqlStore) has(key string) !bool {
	rows := s.exec(s.select_, key) or {
		log.error('${s}: ${value.error_name(err)} when checking entry: ${err.msg()}')
		return false
	}
	return rows > 0
}

fn (s &PostgresqlStore) add(keys []string) ! {
	s.add_all(keys) or {
		what := if keys.len == 1 { 'entry' } else { 'entries' }
		log.error('${s}: ${value.error_name(err)} when writing ${what}: ${err.msg()}')
	}
}

fn (s &PostgresqlStore) add_all(keys []string) ! {
	if keys.len == 1 {
		s.exec(s.insert, keys[0])!
		return
	}
	s.exec('BEGIN')!
	for key in keys {
		s.exec(s.insert, key) or {
			failure := err
			s.exec('ROLLBACK') or {}
			return failure
		}
	}
	s.exec('COMMIT')!
}

fn (mut s PostgresqlStore) close() {
	if !s.reuse {
		s.connection.close()
	}
}
