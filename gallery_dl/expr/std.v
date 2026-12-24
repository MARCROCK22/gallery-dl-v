module expr

import crypto.blake2b
import crypto.md5
import crypto.sha1
import crypto.sha256
import crypto.sha3
import crypto.sha512
import os
import gallery_dl.text
import gallery_dl.unicodedata
import gallery_dl.value { Value, new_error, v }

// The modules of Python's library that expressions get through `std`.

const modules = {
	'base64':       base64_attr
	'collections':  collections_attr
	'datetime':     datetime_attr
	'functools':    functools_attr
	'hashlib':      hashlib_attr
	'html':         html_attr
	'itertools':    itertools_attr
	'json':         json_attr
	'math':         math_attr
	'operator':     operator_attr
	'os':           os_attr
	'os.path':      path_attr
	'random':       random_attr
	're':           re_attr
	'string':       string_attr
	'sys':          sys_attr
	'textwrap':     textwrap_attr
	'time':         time_attr
	'unicodedata':  unicodedata_attr
	'urllib':       urllib_attr
	'urllib.parse': urllib_parse_attr
}

fn python_module(name string) ?Value {
	find := modules[name] or { return none }
	return module_(if name != 'os.path' {
		name
	} else if os.path_separator == '/' {
		'posixpath'
	} else {
		'ntpath'
	}, find)
}

// Std is upstream's util.ModuleProxy: every attribute and every item is a module, and util.NONE
// when it cannot be imported.
struct Std {
	value.Plain
}

const std_proxy = native(&Std{
	Plain: value.Plain{
		type_: 'ModuleProxy'
	}
})

fn (s Std) attr(name string) ?Value {
	return python_module(name) or { custom_none }
}

fn (s Std) item(key Value) !Value {
	return python_module(key.str()) or { custom_none }
}

// construct_std calls a class of one of the modules.
fn construct_std(name string, args []Value, kw Value) !Value {
	if name.starts_with('datetime.') {
		return construct_date(name, args, kw)!
	}
	match name {
		'itertools.chain' {
			mut its := []Value{}
			for x in args {
				its << iterate(x)!
			}
			return chain(iter_list('', its))
		}
		'time.struct_time' {
			items := bind(name, ['/iterable'], args, kw)![0].iter()!
			if items.len != 9 {
				return type_error('time.struct_time() takes an at least 9-sequence (${items.len}-sequence given)')
			}
			return value.named_tuple(name, struct_time_fields, items)
		}
		else {
			return type_error("cannot create '${name}' instances")
		}
	}
}

// --------------------------------------------------------------------
// os

fn os_error(path string) IError {
	return if os.exists(path) {
		new_error('PermissionError', '[Errno 13] Permission denied: ${value.str_repr(path)}')
	} else {
		new_error('FileNotFoundError', '[Errno 2] No such file or directory: ${value.str_repr(path)}')
	}
}

fn path_arg(x Value) !string {
	return match x.kind {
		.text, .bytes { x.s }
		.object { x.str() }
		else { type_error('expected str, bytes or os.PathLike object, not ${x.full_type_name()}') }
	}
}

const os_functions = ['fspath', 'getcwd', 'getenv', 'getlogin', 'getpid', 'listdir', 'makedirs',
	'mkdir', 'remove', 'rename', 'replace', 'rmdir', 'stat', 'unlink', 'urandom']

fn os_attr(name string) ?Value {
	match name {
		'path' {
			return python_module('os.path')
		}
		'environ' {
			d := value.new_dict()
			for key, val in os.environ() {
				d.set(key, val)
			}
			return d
		}
		'name' {
			return v(if os.path_separator == '/' { 'posix' } else { 'nt' })
		}
		'sep' {
			return v(os.path_separator)
		}
		'altsep' {
			return if os.path_separator == '/' { none_ } else { v('/') }
		}
		'extsep', 'curdir' {
			return v('.')
		}
		'pardir' {
			return v('..')
		}
		'pathsep' {
			return v(os.path_delimiter)
		}
		'linesep' {
			return v(if os.path_separator == '/' { '\n' } else { '\r\n' })
		}
		'devnull' {
			return v(os.path_devnull)
		}
		else {}
	}

	if name !in os_functions {
		return none
	}
	return func(name, fn [name] (args []Value, kw Value) !Value {
		return os_call(name, args, kw)!
	})
}

fn os_call(name string, args []Value, kw Value) !Value {
	match name {
		'getenv' {
			a := bind(name, ['key', 'default?'], args, kw)!
			if !a[0].is_str() {
				return type_error('str expected, not ${a[0].full_type_name()}')
			}
			return v(os.getenv_opt(a[0].s) or { return if given(a[1]) { a[1] } else { none_ } })
		}
		'getcwd' {
			bind('posix.getcwd', [], args, kw)!
			return v(os.getwd())
		}
		'getpid' {
			bind('posix.getpid', [], args, kw)!
			return v(os.getpid())
		}
		'getlogin' {
			bind('posix.getlogin', [], args, kw)!
			return v(os.loginname()!)
		}
		'urandom' {
			a := bind(name, ['/size'], args, kw)!
			return random_call('randbytes', a, none_)!
		}
		'listdir' {
			a := bind(name, ['path?'], args, kw)!
			path := if given(a[0]) && !a[0].is_none() { path_arg(a[0])! } else { '.' }
			return v(os.ls(path) or { return os_error(path) })
		}
		'fspath' {
			return v(path_arg(bind(name, ['path'], args, kw)![0])!)
		}
		'rename', 'replace' {
			a := bind(name, ['src', 'dst'], args, kw)!
			src := path_arg(a[0])!
			os.rename(src, path_arg(a[1])!) or { return os_error(src) }
			return none_
		}
		'makedirs' {
			a := bind(name, ['name', 'mode?', 'exist_ok?'], args, kw)!
			path := path_arg(a[0])!
			if os.exists(path) {
				if os.is_dir(path) && given(a[2]) && a[2].truthy() {
					return none_
				}
				return new_error('FileExistsError', '[Errno 17] File exists: ${value.str_repr(path)}')
			}
			os.mkdir_all(path) or { return os_error(path) }
			return none_
		}
		'stat' {
			a := bind(name, ['path', '*dir_fd?', '*follow_symlinks?'], args, kw)!
			path := path_arg(a[0])!
			s := os.stat(path) or { return os_error(path) }
			return value.named_tuple('os.stat_result', ['st_mode', 'st_ino', 'st_dev', 'st_nlink',
				'st_uid', 'st_gid', 'st_size', 'st_atime', 'st_mtime', 'st_ctime'], [
				v(i64(s.mode)),
				v(i64(s.inode)),
				v(i64(s.dev)),
				v(i64(s.nlink)),
				v(i64(s.uid)),
				v(i64(s.gid)),
				v(i64(s.size)),
				v(s.atime),
				v(s.mtime),
				v(s.ctime),
			])
		}
		else {
			a := bind(name, if name == 'mkdir' { ['path', 'mode?'] } else { ['path'] }, args, kw)!
			path := path_arg(a[0])!
			match name {
				'mkdir' {
					if os.exists(path) {
						return new_error('FileExistsError', '[Errno 17] File exists: ${value.str_repr(path)}')
					}
					os.mkdir(path) or { return os_error(path) }
				}
				'rmdir' {
					os.rmdir(path) or { return os_error(path) }
				}
				else {
					os.rm(path) or { return os_error(path) }
				}
			}

			return none_
		}
	}
}

// --------------------------------------------------------------------
// os.path

fn is_sep(c u8) bool {
	return c == `/` || (c == `\\` && os.path_separator == '\\')
}

fn is_absolute(path string) bool {
	return path != ''
		&& (is_sep(path[0]) || (os.path_separator == '\\' && path.len > 1 && path[1] == `:`))
}

// split_path is os.path.split().
fn split_path(path string) (string, string) {
	mut i := path.len
	for i > 0 && !is_sep(path[i - 1]) {
		i--
	}
	head := path[..i]
	mut end := head.len
	for end > 0 && is_sep(head[end - 1]) {
		end--
	}
	return if end == 0 { head } else { head[..end] }, path[i..]
}

fn split_ext(path string) (string, string) {
	mut start := path.len
	for start > 0 && !is_sep(path[start - 1]) {
		start--
	}
	dot := path.last_index('.') or { return path, '' }
	// the dots at the start of a name do not begin an extension
	if dot < start || path[start..dot].trim_left('.') == '' {
		return path, ''
	}
	return path[..dot], path[dot..]
}

fn join_path(parts []string) string {
	mut path := parts[0]
	for part in parts[1..] {
		if is_absolute(part) {
			path = part
		} else if path == '' || is_sep(path[path.len - 1]) {
			path += part
		} else {
			path += os.path_separator + part
		}
	}
	return path
}

fn norm_path(path string) string {
	if path == '' {
		return '.'
	}
	mut root := ''
	for root.len < path.len && is_sep(path[root.len]) {
		root += os.path_separator
	}
	// POSIX: two slashes at the start can have a meaning of their own
	if root.len > 2 {
		root = os.path_separator
	}
	mut parts := []string{}
	for part in path.replace(os.path_separator, '/').split('/') {
		if part in ['', '.'] {
			continue
		}
		if part != '..' || (root == '' && parts.len == 0) || (parts.len > 0 && parts.last() == '..') {
			parts << part
		} else if parts.len > 0 {
			parts.pop()
		}
	}
	r := root + parts.join(os.path_separator)
	return if r == '' { '.' } else { r }
}

fn abs_path(path string) string {
	return norm_path(join_path([os.getwd(), path]))
}

fn expand_vars(path string) string {
	mut out := ''
	mut i := 0
	for i < path.len {
		if path[i] == `$` && i + 1 < path.len {
			mut end := i + 1
			mut name := ''
			if path[end] == `{` {
				end = path.index_after('}', end) or { path.len }
				name = path[i + 2..end]
				end = if end < path.len { end + 1 } else { end }
			} else {
				for end < path.len && (path[end].is_alnum() || path[end] == `_`) {
					end++
				}
				name = path[i + 1..end]
			}
			out += os.getenv_opt(name) or { path[i..end] }
			i = end
			continue
		}
		out += path[i..i + 1]
		i++
	}
	return out
}

fn relative_path(path string, start string) string {
	from := abs_path(start).split(os.path_separator).filter(it != '')
	to := abs_path(path).split(os.path_separator).filter(it != '')
	mut n := 0
	for n < from.len && n < to.len && from[n] == to[n] {
		n++
	}
	mut parts := []string{len: from.len - n, init: '..'}
	parts << to[n..]
	return if parts.len == 0 { '.' } else { parts.join(os.path_separator) }
}

const path_functions = ['abspath', 'basename', 'commonpath', 'commonprefix', 'dirname', 'exists',
	'expanduser', 'expandvars', 'getatime', 'getctime', 'getmtime', 'getsize', 'isabs', 'isdir',
	'isfile', 'islink', 'join', 'lexists', 'normcase', 'normpath', 'realpath', 'relpath', 'split',
	'splitext']

fn path_attr(name string) ?Value {
	if name in ['sep', 'altsep', 'extsep', 'curdir', 'pardir', 'pathsep', 'devnull'] {
		return os_attr(name)
	}
	if name !in path_functions {
		return none
	}
	return func(name, fn [name] (args []Value, kw Value) !Value {
		return path_call(name, args, kw)!
	})
}

fn path_call(name string, args []Value, kw Value) !Value {
	match name {
		'join' {
			if args.len == 0 {
				return type_error("join() missing 1 required positional argument: 'a'")
			}
			mut parts := []string{}
			for x in args {
				parts << path_arg(x) or {
					if args[0].is_str() && x.kind !in [.bytes, .object] && parts.len > 0 {
						return type_error("join() argument must be str, bytes, or os.PathLike object, not '${x.full_type_name()}'")
					}
					return err
				}
			}
			return v(join_path(parts))
		}
		'commonprefix', 'commonpath' {
			paths := bind(name, ['paths'], args, kw)![0].iter()!
			mut lists := []string{}
			for x in paths {
				lists << path_arg(x)!
			}
			if lists.len == 0 {
				return if name == 'commonprefix' {
					v('')
				} else {
					value_error('commonpath() arg is an empty sequence')
				}
			}
			if name == 'commonprefix' {
				mut prefix := lists[0]
				for s in lists {
					for !s.starts_with(prefix) {
						prefix = prefix[..prefix.len - 1]
					}
				}
				return v(prefix)
			}
			absolute := lists[0].starts_with(os.path_separator)
			if lists.any(it.starts_with(os.path_separator) != absolute) {
				return value_error("Can't mix absolute and relative paths")
			}
			split := lists.map(it.split(os.path_separator).filter(it !in ['', '.']))
			mut common := split[0].clone()
			for parts in split {
				mut n := 0
				for n < common.len && n < parts.len && common[n] == parts[n] {
					n++
				}
				common = common[..n].clone()
			}
			return v((if absolute { os.path_separator } else { '' }) +
				common.join(os.path_separator))
		}
		'relpath' {
			a := bind(name, ['path', 'start?'], args, kw)!
			path := path_arg(a[0])!
			if path == '' {
				return value_error('no path specified')
			}
			return v(relative_path(path, if given(a[1]) && !a[1].is_none() {
				path_arg(a[1])!
			} else {
				'.'
			}))
		}
		else {}
	}

	x := bind(name, ['path'], args, kw)![0]
	path := path_arg(x)!
	return match name {
		'abspath' {
			v(abs_path(path))
		}
		'realpath' {
			v(if os.exists(path) { os.real_path(path) } else { abs_path(path) })
		}
		'normpath' {
			v(norm_path(path))
		}
		'normcase' {
			v(if os.path_separator == '/' { path } else { path.replace('/', '\\').to_lower() })
		}
		'basename' {
			_, tail := split_path(path)
			v(tail)
		}
		'dirname' {
			head, _ := split_path(path)
			v(head)
		}
		'split' {
			head, tail := split_path(path)
			value.tuple([v(head), v(tail)])
		}
		'splitext' {
			root, ext := split_ext(path)
			value.tuple([v(root), v(ext)])
		}
		'isabs' {
			v(is_absolute(path))
		}
		'exists' {
			v(os.exists(path))
		}
		'lexists' {
			v(os.exists(path) || os.is_link(path))
		}
		'isfile' {
			v(os.is_file(path))
		}
		'isdir' {
			v(os.is_dir(path))
		}
		'islink' {
			v(os.is_link(path))
		}
		'expanduser' {
			v(if path == '~' || (path.len > 1 && path[0] == `~` && is_sep(path[1])) {
				os.home_dir() + path[1..]
			} else {
				path
			})
		}
		'expandvars' {
			v(expand_vars(path))
		}
		else {
			s := os.stat(path) or { return os_error(path) }
			match name {
				'getsize' { v(i64(s.size)) }
				'getatime' { v(f64(s.atime)) }
				'getmtime' { v(f64(s.mtime)) }
				else { v(f64(s.ctime)) }
			}
		}
	}
}

// --------------------------------------------------------------------
// sys

fn sys_attr(name string) ?Value {
	return match name {
		'platform' {
			v($if windows {
				'win32'
			} $else $if macos {
				'darwin'
			} $else {
				os.user_os()
			})
		}
		'argv' {
			v(os.args)
		}
		'maxsize' {
			v(max_i64)
		}
		'maxunicode' {
			v(0x10ffff)
		}
		'byteorder' {
			v('little')
		}
		'stdout', 'stderr' {
			native(&Stream{
				Plain: value.Plain{
					type_: '_io.TextIOWrapper'
				}
				name:  name
			})
		}
		else {
			none
		}
	}
}

struct Stream {
	value.Plain
	name string
}

fn (s Stream) repr() string {
	mode := if s.name == 'stdin' { 'r' } else { 'w' }
	return "<_io.TextIOWrapper name='<${s.name}>' mode='${mode}' encoding='utf-8'>"
}

fn (s Stream) attr(name string) ?Value {
	return match name {
		'name' {
			v('<${s.name}>')
		}
		'write' {
			function('TextIOWrapper.write', ['/text'], fn [s] (a []Value) !Value {
				if !a[0].is_str() {
					return type_error('write() argument must be str, not ${a[0].full_type_name()}')
				}
				if s.name == 'stderr' {
					eprint(a[0].s)
				} else {
					print(a[0].s)
				}
				return v(a[0].len())
			})
		}
		'flush' {
			function('TextIOWrapper.flush', [], fn (a []Value) !Value {
				flush_stdout()
				return none_
			})
		}
		'isatty' {
			function('TextIOWrapper.isatty', [], fn [s] (a []Value) !Value {
				return v(os.is_atty(if s.name == 'stderr' { 2 } else { 1 }) > 0)
			})
		}
		else {
			none
		}
	}
}

// --------------------------------------------------------------------
// json

fn json_attr(name string) ?Value {
	return match name {
		'loads' {
			func(name, fn (args []Value, kw Value) !Value {
				x := bind('loads', ['s'], args, kw)![0]
				if x.kind !in [.text, .bytes] {
					return type_error('the JSON object must be str, bytes or bytearray, not ${x.full_type_name()}')
				}
				s := if x.is_str() { x.s } else { decode(x.s, 'utf-8', 'surrogatepass')! }
				if s.starts_with('\ufeff') {
					return new_error('JSONDecodeError', 'Unexpected UTF-8 BOM (decode using utf-8-sig): line 1 column 1 (char 0)')
				}
				return value.json_loads(s)!
			})
		}
		'dumps' {
			func(name, json_dumps)
		}
		'JSONDecodeError' {
			type_object('json.decoder.JSONDecodeError')
		}
		else {
			none
		}
	}
}

fn json_dumps(args []Value, kw Value) !Value {
	a := bind('dumps', ['obj', '*skipkeys?', '*ensure_ascii?', '*check_circular?', '*allow_nan?',
		'*cls?', '*indent?', '*separators?', '*default?', '*sort_keys?'], args, kw)!
	x := jsonable(a[0], if given(a[8]) { a[8] } else { none_ }, given(a[9]) && a[9].truthy())!
	mut indent := -1
	mut indent_with := ' '
	if given(a[6]) && !a[6].is_none() {
		if a[6].is_str() {
			indent = 1
			indent_with = a[6].s
		} else {
			indent = int(int_arg(a[6])!)
			indent = if indent < 0 { 0 } else { indent }
		}
	}
	mut separators := [if indent < 0 { ', ' } else { ',' }, ': ']
	if given(a[7]) && !a[7].is_none() {
		separators = a[7].iter()!.map(it.str())
		if separators.len != 2 {
			return value_error('not enough values to unpack (expected 2, got ${separators.len})')
		}
	}
	return v(value.json_dumps(x,
		indent:       indent
		indent_with:  indent_with
		ensure_ascii: !given(a[2]) || a[2].truthy()
		item_sep:     separators[0]
		key_sep:      separators[1]
	))
}

// jsonable replaces what JSON has no type for with the result of `default`, and sorts the keys.
fn jsonable(x Value, default Value, sorted bool) !Value {
	match x.kind {
		.null, .boolean, .integer, .bigint, .float, .text {
			return x
		}
		.list, .tuple {
			mut out := []Value{cap: x.len()}
			for e in x.arr() {
				out << jsonable(e, default, sorted)!
			}
			return value.list(out)
		}
		.dict {
			d := value.new_dict()
			keys := x.key_values()
			for key in if sorted { sort_values(keys, none_, false)! } else { keys } {
				if key.kind !in [.null, .boolean, .integer, .bigint, .float, .text] {
					return type_error('keys must be str, int, float, bool or None, not ${key.full_type_name()}')
				}
				d.set_key(key, jsonable(getitem(x, key)!, default, sorted)!)!
			}
			return d
		}
		else {
			if default.is_none() {
				return type_error('Object of type ${x.type_name()} is not JSON serializable')
			}
			return jsonable(call_function(default, [x], none_)!, default, sorted)!
		}
	}
}

// --------------------------------------------------------------------
// hashlib

struct Algorithm {
	sum   fn ([]u8) []u8 @[required]
	size  int
	block int
}

const algorithms = {
	'md5':      Algorithm{md5.sum, 16, 64}
	'sha1':     Algorithm{sha1.sum, 20, 64}
	'sha224':   Algorithm{sha256.sum224, 28, 64}
	'sha256':   Algorithm{sha256.sum, 32, 64}
	'sha384':   Algorithm{sha512.sum384, 48, 128}
	'sha512':   Algorithm{sha512.sum512, 64, 128}
	'sha3_224': Algorithm{sha3.sum224, 28, 144}
	'sha3_256': Algorithm{sha3.sum256, 32, 136}
	'sha3_384': Algorithm{sha3.sum384, 48, 104}
	'sha3_512': Algorithm{sha3.sum512, 64, 72}
	'blake2b':  Algorithm{blake2b.sum512, 64, 128}
}

fn hashlib_attr(name string) ?Value {
	if name in algorithms {
		return function('openssl_' + name, ['string?', '*usedforsecurity?'], fn [name] (a []Value) !Value {
			return new_hash(name, a[0])!
		})
	}
	return match name {
		'new' {
			function(name, ['name', 'data?', '*usedforsecurity?'], fn (a []Value) !Value {
				algorithm := a[0].str().to_lower().replace('-', '')
				if algorithm !in algorithms {
					return value_error('unsupported hash type ${a[0].str()}')
				}
				return new_hash(algorithm, a[1])!
			})
		}
		'algorithms_available', 'algorithms_guaranteed' {
			value.new_set(algorithms.keys().map(v(it))) or { return none }
		}
		else {
			none
		}
	}
}

// Hash is what hashlib.md5() and the like make.
struct Hash {
	value.Plain
	name string
	data &Box
}

fn hash_data(x Value) !string {
	if x.is_str() {
		return type_error('Strings must be encoded before hashing')
	}
	if x.kind != .bytes {
		return type_error('object supporting the buffer API required')
	}
	return x.s
}

fn new_hash(name string, data Value) !Value {
	return native(&Hash{
		Plain: value.Plain{
			type_: '_hashlib.HASH'
		}
		name:  name
		data:  &Box{
			x: value.bytes(if given(data) { hash_data(data)! } else { '' }.bytes())
		}
	})
}

fn (h Hash) repr() string {
	return '<${h.name} _hashlib.HASH object @ 0x${voidptr(h.data)}>'
}

fn (h Hash) attr(name string) ?Value {
	algorithm := algorithms[h.name] or { return none }
	return match name {
		'name' {
			v(h.name)
		}
		'digest_size' {
			v(algorithm.size)
		}
		'block_size' {
			v(algorithm.block)
		}
		'update' {
			mut data := unsafe { h.data }
			function('HASH.update', ['/obj'], fn [mut data] (a []Value) !Value {
				data.x = value.bytes((data.x.s + hash_data(a[0])!).bytes())
				return none_
			})
		}
		'digest', 'hexdigest', 'copy' {
			function('HASH.' + name, [], fn [h, name, algorithm] (a []Value) !Value {
				if name == 'copy' {
					return new_hash(h.name, h.data.x)!
				}
				sum := algorithm.sum(h.data.x.s.bytes())
				return if name == 'digest' { value.bytes(sum) } else { v(sum.hex()) }
			})
		}
		else {
			none
		}
	}
}

// --------------------------------------------------------------------
// string, html, unicodedata

const punctuation = '!"#$%&\'()*+,-./:;<=>?@[\\]^_`{|}~'
const lowercase = 'abcdefghijklmnopqrstuvwxyz'
const uppercase = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
const whitespace = ' \t\n\r\x0b\x0c'

fn string_attr(name string) ?Value {
	return match name {
		'ascii_lowercase' {
			v(lowercase)
		}
		'ascii_uppercase' {
			v(uppercase)
		}
		'ascii_letters' {
			v(lowercase + uppercase)
		}
		'digits' {
			v('0123456789')
		}
		'hexdigits' {
			v('0123456789abcdefABCDEF')
		}
		'octdigits' {
			v('01234567')
		}
		'punctuation' {
			v(punctuation)
		}
		'whitespace' {
			v(whitespace)
		}
		'printable' {
			v('0123456789' + lowercase + uppercase + punctuation + whitespace)
		}
		'capwords' {
			function(name, ['s', 'sep?'], fn (a []Value) !Value {
				sep := if given(a[1]) { a[1] } else { none_ }
				words := Str{a[0].s, false}.split(sep, -1, false)!
				return v(words.map(unicodedata.capitalize(it)).join(if sep.is_none() {
					' '
				} else {
					sep.s
				}))
			})
		}
		else {
			none
		}
	}
}

fn html_attr(name string) ?Value {
	return match name {
		'escape' {
			function(name, ['s', 'quote?'], fn (a []Value) !Value {
				if !a[0].is_str() {
					return attribute_error(a[0], 'replace')
				}
				if given(a[1]) && !a[1].truthy() {
					return v(a[0].s.replace_each(['&', '&amp;', '<', '&lt;', '>', '&gt;']))
				}
				return v(text.escape(a[0].s))
			})
		}
		'unescape' {
			function(name, ['s'], fn (a []Value) !Value {
				if !a[0].is_str() {
					return type_error("argument of type '${a[0].full_type_name()}' is not iterable")
				}
				return v(text.unescape(a[0].s))
			})
		}
		else {
			none
		}
	}
}

fn unicodedata_attr(name string) ?Value {
	return match name {
		'unidata_version' {
			v('13.0.0')
		}
		'normalize', 'is_normalized' {
			function(name, ['/form', '/unistr'], fn [name] (a []Value) !Value {
				if !a[1].is_str() {
					return type_error('${name}() argument 2 must be str, not ${a[1].full_type_name()}')
				}
				s := unicodedata.normalize(a[0].str(), a[1].s) or {
					return value_error('invalid normalization form')
				}
				return if name == 'normalize' { v(s) } else { v(s == a[1].s) }
			})
		}
		'category', 'combining', 'east_asian_width', 'decimal' {
			function(name, if name == 'decimal' { ['/chr', '/default?'] } else { ['/chr'] }, fn [name] (a []Value) !Value {
				if !a[0].is_str() || a[0].len() != 1 {
					of := if name == 'decimal' { ' 1' } else { '' }
					return type_error('${name}() argument${of} must be a unicode character, not ${a[0].full_type_name()}')
				}
				r := unicodedata.code_points(a[0].s)[0]
				return match name {
					'category' {
						v(unicodedata.category(r))
					}
					'combining' {
						v(int(unicodedata.combining(r)))
					}
					'east_asian_width' {
						v(unicodedata.east_asian_width(r))
					}
					else {
						if unicodedata.is_decimal(r) {
							v(int(unicodedata.decimal_value(r)))
						} else if given(a[1]) {
							a[1]
						} else {
							value_error('not a decimal')
						}
					}
				}
			})
		}
		else {
			none
		}
	}
}

// --------------------------------------------------------------------
// base64

const base64_alphabet = uppercase + lowercase + '0123456789+/'
const base32_alphabet = uppercase + '234567'

const base64_functions = ['b64encode', 'b64decode', 'standard_b64encode', 'standard_b64decode',
	'urlsafe_b64encode', 'urlsafe_b64decode', 'b32encode', 'b32decode', 'b16encode', 'b16decode']

fn base64_attr(name string) ?Value {
	if name !in base64_functions {
		return none
	}
	return func(name, fn [name] (args []Value, kw Value) !Value {
		return base64_call(name, args, kw)!
	})
}

fn base64_call(name string, args []Value, kw Value) !Value {
	a := bind(name, match name {
		'b64encode' { ['s', 'altchars?'] }
		'b64decode' { ['s', 'altchars?', 'validate?'] }
		'b32decode' { ['s', 'casefold?', 'map01?'] }
		'b16decode' { ['s', 'casefold?'] }
		else { ['s'] }
	}, args, kw)!
	x := a[0]
	if name.ends_with('encode') {
		if x.kind != .bytes {
			return type_error("a bytes-like object is required, not '${x.full_type_name()}'")
		}
	} else if x.kind == .text && !unicodedata.is_ascii(x.s) {
		return value_error('string argument should contain only ASCII characters')
	} else if x.kind !in [.text, .bytes] {
		return type_error("argument should be a bytes-like object or ASCII string, not '${x.full_type_name()}'")
	}
	mut other := '+/'
	if name.starts_with('urlsafe_') {
		other = '-_'
	} else if name.starts_with('b64') && given(a[1]) && !a[1].is_none() {
		other = a[1].s
	}
	casefold := a.len > 1 && given(a[1]) && a[1].truthy()
	mut out := []u8{}
	match name.all_after_last('_') {
		'b64encode' {
			out = encode_bits(x.s, base64_alphabet[..62] + other, 6, 4)
		}
		'b32encode' {
			out = encode_bits(x.s, base32_alphabet, 5, 8)
		}
		'b16encode' {
			out = x.s.bytes().hex().to_upper().bytes()
		}
		'b64decode' {
			strict := name == 'b64decode' && given(a[2]) && a[2].truthy()
			out = decode_base64(x.s, base64_alphabet[..62] + other, strict)!
		}
		'b32decode' {
			s := if casefold { x.s.to_upper() } else { x.s }
			digits := s.trim_right('=')
			padding := s.len - digits.len
			if s.len % 8 != 0 || padding !in [0, 1, 3, 4, 6] {
				return new_error('Error', 'Incorrect padding')
			}
			if digits.bytes().any(!base32_alphabet.contains_u8(it)) {
				return new_error('Error', 'Non-base32 digit found')
			}
			out = decode_bits(digits, base32_alphabet, 5)
		}
		else {
			s := if casefold { x.s.to_upper() } else { x.s }
			if s.bytes().any(!it.is_hex_digit() || (it >= `a` && it <= `f`)) {
				return new_error('Error', 'Non-base16 digit found')
			}
			if s.len % 2 != 0 {
				return new_error('Error', 'Odd-length string')
			}
			return bytes_fromhex(v(s))!
		}
	}

	return value.bytes(out)
}

// encode_bits writes `bits` bits with every character, and `=` up to a multiple of `group`.
fn encode_bits(s string, alphabet string, bits int, group int) []u8 {
	mut out := []u8{cap: s.len * 8 / bits + group}
	mut acc := u32(0)
	mut have := 0
	for c in s.bytes() {
		acc = (acc << 8) | c
		have += 8
		for have >= bits {
			have -= bits
			out << alphabet[int((acc >> u32(have)) & ((u32(1) << u32(bits)) - 1))]
		}
		acc &= (u32(1) << u32(have)) - 1
	}
	if have > 0 {
		out << alphabet[int((acc << u32(bits - have)) & ((u32(1) << u32(bits)) - 1))]
	}
	for out.len % group != 0 {
		out << `=`
	}
	return out
}

fn decode_bits(s string, alphabet string, bits int) []u8 {
	mut out := []u8{cap: s.len * bits / 8}
	mut acc := u32(0)
	mut have := 0
	for c in s.bytes() {
		acc = (acc << u32(bits)) | u32(alphabet.index_u8(c))
		have += bits
		if have >= 8 {
			have -= 8
			out << u8(acc >> u32(have))
			acc &= (u32(1) << u32(have)) - 1
		}
	}
	return out
}

// decode_base64 skips what is not in the alphabet, as Python does, unless it is strict.
fn decode_base64(s string, alphabet string, strict bool) ![]u8 {
	if strict {
		digits := s.trim_string_right('=').trim_string_right('=')
		if digits.bytes().any(!alphabet.contains_u8(it)) {
			return new_error('Error', 'Non-base64 digit found')
		}
	}
	mut digits := []u8{cap: s.len}
	mut pads := 0
	mut done := false
	for c in s.bytes() {
		if c == `=` {
			position := digits.len % 4
			if position >= 2 {
				pads++
				if position + pads >= 4 {
					done = true
					break
				}
			}
		} else if alphabet.contains_u8(c) {
			pads = 0
			digits << c
		}
	}
	if !done && digits.len % 4 != 0 {
		return new_error('Error', if digits.len % 4 == 1 {
			'Invalid base64-encoded string: number of data characters (${digits.len}) cannot be 1 more than a multiple of 4'
		} else {
			'Incorrect padding'
		})
	}
	return decode_bits(digits.bytestr(), alphabet, 6)
}
