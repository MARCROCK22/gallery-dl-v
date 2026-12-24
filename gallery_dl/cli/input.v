module cli

import gallery_dl.config
import gallery_dl.exception
import gallery_dl.expr
import gallery_dl.fs
import gallery_dl.interrupt
import gallery_dl.logging
import gallery_dl.output
import gallery_dl.re
import gallery_dl.server
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, v }

// Action is what happens with the lines of a URL in its file after its download.
enum Action {
	keep
	comment
	delete
}

// InputUrl is a URL, with the options and the lines of the input file that it is from.
pub struct InputUrl {
pub:
	value   string
	gconfig []config.Setting // for this and all following URLs
	lconfig []config.Setting // for this URL only
	path    string
	action  Action
	indices []int
}

// InputManager has the URLs that the program was given.
pub struct InputManager {
pub mut:
	urls []InputUrl
	log  &logging.Logger = logging.get_logger('inputfile')
	// err gets the URLs that failed ("errorfile").
	err &logging.Logger = unsafe { nil }
	// server has the URLs instead, when the program waits for them ("--server").
	server &server.InputManager = unsafe { nil }
mut:
	files   map[string][]string // the lines of each file
	index   int
	pformat string
}

pub fn (mut m InputManager) add_url(url string) {
	m.urls << InputUrl{
		value: url
	}
}

pub fn (mut m InputManager) add_list(urls []string) {
	for url in urls {
		m.add_url(url)
	}
}

// add_file processes an input file.
//
// Lines starting with '#' and empty lines will be ignored.
// Lines starting with '-' will be interpreted as a key-value pair separated by an '='. where
//   'key' is a dot-separated option name and
//   'value' is a JSON-parsable string.
//   These configuration options will be applied while processing the next URL only.
// Lines starting with '-G' are the same as above, except these options will be applied for *all*
//   following URLs, i.e. they are Global.
// Everything else will be used as a potential URL.
//
// Example input file:
//
// # settings global options
// -G base-directory = "/tmp/"
// -G skip = false
//
// # setting local options for the next URL
// -filename="spaces_are_optional.jpg"
// -skip    = true
//
// https://example.org/
//
// # next URL uses default filename and 'skip' is false.
// https://example.com/index.htm # comment1
// https://example.com/404.htm   # comment2
pub fn (mut m InputManager) add_file(path string, action_ string) ! {
	mut lines := []string{}
	mut action := Action.keep
	mut shown := path
	if path == '-' && action_ == '' {
		data := read_stdin() or {
			interrupt.check()!
			return exception.new(.input_file, 'stdin is not readable')
		}
		lines = split_lines(data)
		shown = 'None'
	} else {
		lines = split_lines(read_text(path) or {
			return exception.new(.input_file, err.msg())
		})
		m.files[path] = lines
		action = match action_ {
			'c' { Action.comment }
			'd' { Action.delete }
			else { Action.keep }
		}
	}

	mut gconf := []config.Setting{}
	mut lconf := []config.Setting{}
	mut indices := []int{}

	for n, full_line in lines {
		mut line := text.strip(full_line)

		if line == '' || line[0] == `#` {
			// empty line or comment
			continue
		}

		if line[0] == `-` {
			// config spec
			global := line.len >= 2 && line[1] == `G`
			if global {
				line = line[2..]
			} else {
				line = line[1..]
				if action != .keep {
					indices << n
				}
			}

			key, sep, val := text.partition(line, '=')
			if sep == '' {
				return exception.new(.input_file, "Invalid KEY=VALUE pair '${line}' on line ${n + 1} in ${shown}")
			}

			parsed := util.json_loads(text.strip(val)) or {
				m.log.debug('${exception.name(err)}: ${err.msg()}')
				return exception.new(.input_file, "Unable to parse '${val}' on line ${n + 1} in ${shown}")
			}

			keys := text.strip(key).split('.')
			setting := config.Setting{
				path: keys[..keys.len - 1].clone()
				key:  keys.last()
				val:  parsed
			}
			if global {
				gconf << setting
			} else {
				lconf << setting
			}
			continue
		}

		// url
		if line.contains(' #') || line.contains('\t#') {
			line = re.re(r'\s+#.*').sub('', line)
		}
		if action != .keep {
			indices << n
		}
		m.urls << InputUrl{
			value:   line
			gconfig: gconf
			lconfig: lconf
			path:    path
			action:  action
			indices: indices
		}
		gconf = []
		lconf = []
		indices = []
	}
}

// progress shows a line for each URL ("output.progress"): `pformat` is True or a format string.
pub fn (mut m InputManager) progress(pformat Value) {
	if !isnil(m.server) {
		m.server.progress(pformat)
		return
	}
	m.pformat = if pformat == v(true) && pformat.is_bool() {
		'[{current}/{total}] {url}\n'
	} else {
		pformat.str() + '\n'
	}
}

// next goes on to the next URL.
pub fn (mut m InputManager) next() {
	if !isnil(m.server) {
		m.server.next()
		return
	}
	m.index++
}

pub fn (mut m InputManager) success() {
	if isnil(m.server) {
		m.rewrite()
	}
}

pub fn (mut m InputManager) error() {
	if isnil(m.err) || !isnil(m.server) {
		return
	}
	url := m.urls[m.index]
	mut out := url.value
	if url.action != .keep {
		lines := m.files[url.path]
		out = url.indices.map(lines[it]).join('').trim_string_right('\n')
		m.rewrite()
	}
	m.err.info(out)
}

fn (mut m InputManager) rewrite() {
	url := m.urls[m.index]
	if url.action == .keep {
		return
	}
	mut lines := m.files[url.path]
	for i in url.indices {
		lines[i] = if url.action == .comment { '# ' + lines[i] } else { '' }
	}
	m.files[url.path] = lines

	path_tmp := url.path + '.tmp'
	util.write_file(path_tmp, lines.join('')) or {
		m.warn(url.path, err)
		return
	}
	target := util.follow(url.path)
	fs.replace(path_tmp, target) or { m.warn(target, err) }
}

fn (m &InputManager) warn(path string, err IError) {
	m.log.warning("Unable to update '${path}' (${exception.name(err)}: ${err.msg()})")
}

// current is the URL whose turn it is; none after the last one.
pub fn (mut m InputManager) current() !(InputUrl, bool) {
	if !isnil(m.server) {
		url, found := m.server.current()!
		return InputUrl{
			value: url
		}, found
	}
	if m.index >= m.urls.len {
		return InputUrl{}, false
	}
	url := m.urls[m.index]
	if m.pformat != '' {
		output.stderr_write(expr.str_format_map(m.pformat, value.dict({
			'total':   v(m.urls.len)
			'current': v(m.index + 1)
			'url':     v(url.value)
		}))!)!
	}
	return url, true
}

// read_text reads a file in UTF-8.
fn read_text(path string) !string {
	return newlines(expr.decode(util.read_file(path)!, 'utf-8', 'strict')!)
}

fn read_stdin() !string {
	mut data := []u8{}
	mut buf := []u8{len: 65536}
	for {
		n := C.read(0, buf.data, buf.len)
		if n < 0 {
			return value.os_error(C.errno)
		}
		if n == 0 {
			break
		}
		data << buf[..n]
	}
	streams := output.streams()
	return newlines(expr.decode(data.bytestr(), streams.stdin_encoding, streams.stdin_errors)!)
}

// newlines makes every end of a line a '\n', as Python does with text files.
fn newlines(s string) string {
	return if s.contains('\r') { s.replace('\r\n', '\n').replace('\r', '\n') } else { s }
}

// split_lines is readlines(): the lines with their ends.
fn split_lines(s string) []string {
	mut res := []string{}
	mut start := 0
	for start < s.len {
		end := s.index_after('\n', start) or { s.len - 1 }
		res << s[start..end + 1]
		start = end + 1
	}
	return res
}
