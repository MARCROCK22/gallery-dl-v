module downloader

import crypto.md5
import net
import os
import sync
import time
import gallery_dl.config
import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor
import gallery_dl.fs
import gallery_dl.hooks
import gallery_dl.logging
import gallery_dl.output
import gallery_dl.path
import gallery_dl.re
import gallery_dl.util
import gallery_dl.value { Value, new_dict, new_list, v }

// The cases of tools/gen-downloader-tests.py, which has what upstream does in them, and says what
// their parts are.

const skipped_headers = ['Host', 'User-Agent', 'Accept-Encoding', 'Accept-Language', 'Connection']

fn read_data(name string) !Value {
	return value.json_loads(os.read_file(os.join_path(os.dir(@FILE), 'testdata', name))!)!
}

// bytes_of are the bytes that a text of the cases stands for.
fn bytes_of(x Value) []u8 {
	if x.is_list() {
		part := bytes_of(x.arr()[0])
		mut res := []u8{cap: part.len * int(x.arr()[1].int())}
		for _ in 0 .. x.arr()[1].int() {
			res << part
		}
		return res
	}
	return x.str().runes().map(u8(it))
}

fn text_of(data []u8) string {
	return data.map(rune(it)).string()
}

fn describe(data []u8) Value {
	return if data.len > 100 { v([v(data.len), v(md5.sum(data).hex())]) } else { v(text_of(data)) }
}

// Server sends the responses of a case, and notes the requests.
@[heap]
struct Server {
	address string
mut:
	mutex       &sync.Mutex = sync.new_mutex()
	stopping    bool
	stopped     chan bool = chan bool{cap: 1}
	listener    &net.TcpListener
	responses   []Value
	requests    []Value
	connections int
}

fn start_server(responses []Value) !&Server {
	mut listener := net.listen_tcp(.ip, '127.0.0.1:0')!
	mut s := &Server{
		address:   '127.0.0.1:${listener.addr()!.port()!}'
		listener:  listener
		responses: responses
	}
	spawn fn (mut s Server) {
		for {
			mut conn := s.listener.accept() or { break }
			if s.stopping {
				conn.close() or {}
				break
			}
			s.connections++
			spawn s.serve(mut conn, s.connections)
		}
		s.stopped <- true
	}(mut s)
	return s
}

// stop ends the thread that accepts connections before it closes the listener. The thread could
// otherwise take those of the next server, whose listener gets the same file descriptor.
fn (mut s Server) stop() ! {
	s.stopping = true
	mut conn := net.dial_tcp(s.address)!
	_ := <-s.stopped
	conn.close()!
	s.listener.close()!
}

fn (mut s Server) serve(mut conn net.TcpConn, number int) {
	conn.set_read_timeout(60 * time.second)
	mut data := []u8{}
	for s.exchange(mut conn, mut data, number) or { false } {
	}
	conn.close() or {}
}

fn (mut s Server) exchange(mut conn net.TcpConn, mut data []u8, number int) !bool {
	mut buf := []u8{len: 4096}
	for !data.bytestr().contains('\r\n\r\n') {
		n := conn.read(mut buf)!
		if n == 0 {
			return false
		}
		data << buf[..n]
	}
	head := data.bytestr().all_before('\r\n\r\n')
	lines := head.split('\r\n')
	mut headers := []string{}
	mut length := 0
	for header in lines[1..] {
		name := header.all_before(': ')
		if name == 'Content-Length' {
			length = header.all_after(': ').int()
		}
		if name !in skipped_headers {
			headers << header
		}
	}
	for data.len < head.len + 4 + length {
		n := conn.read(mut buf)!
		if n == 0 {
			return false
		}
		data << buf[..n]
	}
	body := text_of(data[head.len + 4..head.len + 4 + length])
	data = data[head.len + 4 + length..].clone()

	s.mutex.lock()
	s.requests << v([v(number), v(lines[0].replace(' HTTP/1.1', '')), v(headers), v(body)])
	mut response := value.none_
	if s.responses.len > 0 {
		response = s.responses[0]
		s.responses.delete(0)
	}
	s.mutex.unlock()
	if response.is_none() {
		return false
	}

	pause(response.get('wait'))
	response_head, response_body := message(response)
	conn.write(response_head)!
	half := if response.has('pause') { response_body.len / 2 } else { 0 }
	conn.write(response_body[..half])!
	pause(response.get('pause'))
	conn.write(response_body[half..])!
	return !response.get('cut').truthy()
}

fn pause(seconds Value) {
	time.sleep(i64(seconds.f64() * 1e9))
}

fn message(r Value) ([]u8, []u8) {
	if r.has('raw') {
		return []u8{}, bytes_of(r.get('raw'))
	}
	mut lines := ['HTTP/1.1 ' + r.get_or('status', '200 OK').str()]
	for name, val in r.get('headers').items() {
		lines << '${name}: ${val}'
	}
	mut body := []u8{}
	if r.has('chunks') {
		lines << 'Transfer-Encoding: chunked'
		for chunk in r.get('chunks').arr() {
			data := bytes_of(chunk)
			body << '${data.len:x}\r\n'.bytes()
			body << data
			body << '\r\n'.bytes()
		}
		body << '0\r\n\r\n'.bytes()
	} else {
		body = bytes_of(r.get_or('body', ''))
		if r.get_or('length', true).truthy() && !r.get('headers').has('Content-Length') {
			lines << 'Content-Length: ${body.len}'
		}
	}
	return (lines.join('\r\n') + '\r\n\r\n').bytes(), body
}

// Run is what happens in a case.
@[heap]
struct Run {
	dir string
mut:
	server  &Server
	events  []Value
	current Value
}

// clean removes from a text what is different every time.
fn (r &Run) clean(s string) string {
	port := r.server.address.all_after(':')
	return s.replace(r.server.address, 'SERVER').replace(r.dir, 'DIR').replace('port=${port}',
		'port=PORT')
}

fn (mut r Run) add(event ...Value) {
	r.events << v(event.map(if it.is_str() { v(r.clean(it.s)) } else { it }))
}

fn (r &Run) failure(err IError) Value {
	return v(r.clean('${exception.name(err)}: ${err.msg()}'))
}

fn (mut r Run) emit(record &logging.Record) {
	if record.name == 'config' || record.name.starts_with('downloader.') {
		if record.exc_text != '' {
			r.add(v('log'), v(record.name), v('traceback'), v(''))
		} else {
			r.add(v('log'), v(record.name), v(record.levelname), v(record.message))
		}
	}
}

fn (mut r Run) hook(name string, results Value) Value {
	left := results.copy()
	return value.func(name, fn [mut r, name, left] (args []Value) !Value {
		x := args[0]
		if x.is_object() {
			r.add(v('call'), v(name), x.get('status_code'), x.get('url'), v(x.get('history').len()), x.get('headers').get('content-type').or_(v('')),
				if name.ends_with('content') {
					v(text_of(x.get('content').to_bytes()))
				} else {
					v('')
				})
		} else {
			data := x.to_bytes()
			r.add(v('call'), v(name), v(text_of(if data.len > 20 { data[..20] } else { data })))
		}
		result := left.pop_idx(0)!
		if result.has('remove') {
			fs.unlink('${r.dir}/${result.get('remove')}')!
			return v(true)
		}
		if result.has('raise') {
			class, text := result.get('raise').idx(0)!.s, result.get('raise').idx(1)!.s
			if kind := exception.kind_of(class) {
				return exception.new(kind, text)
			}
			return value.new_error(class, text)
		}
		if result.is_str() && result.s.starts_with('/') {
			return v('http://${r.server.address}${result.s}')
		}
		return result
	})
}

fn (mut r Run) set_flag(flag Value) {
	mut flags := util.flags()
	flags.set('download', flag)
}

// new_job makes a job with an extractor of a category 'test' and a subcategory 'sub'.
fn new_job(paths [][]string) !&hooks.Job {
	cls := &extractor.Class{
		name:        'TestExtractor'
		category:    'test'
		subcategory: 'sub'
		pattern:     'test:'
	}
	mut site := cls.make(re.re('test:').match_('test:') or { panic('no match') })!
	mut x := site.base()
	x.cfgpaths = paths
	extractor.prepare(mut site)!
	return &hooks.Job{
		extractor: x
		pathfmt:   path.new_path_format(x)!
	}
}

fn (mut r Run) run(c Value) ! {
	for opts in c.get('config').arr() {
		opt := value.json_loads(util.json_dumps(opts).replace('DIR', r.dir).replace('SERVER',
			r.server.address))!
		config.set(opt.idx(0)!.strings(), opt.idx(1)!.s, opt.idx(2)!)
	}
	config.set([], 'base-directory', v(r.dir))

	mut job := new_job(c.get('paths').arr().map(it.strings()))!
	job.out = &output.Output{
		start:    fn [mut r] (name string) ! {
			r.add(v('start'), v(name))
			if r.current.has('start') {
				r.set_flag(r.current.get('start'))
			}
		}
		progress: fn [mut r] (total i64, done i64, speed i64) ! {
			r.add(v('progress'), if total < 0 { value.none_ } else { v(total) }, v(done))
		}
	}
	files := c.get('files').arr()
	cls := find(files[0].get('url').s.all_before(':')) or { find('http') or { panic('no class') } }
	mut dl := cls.new(mut job) or {
		r.add(v('init'), r.failure(err))
		return
	}
	for file in files {
		r.file(mut dl, mut job.pathfmt, file)!
	}
	r.server.stop()!
	r.add(v('requests'), v(r.server.requests))
}

fn (mut r Run) file(mut dl Downloader, mut pathfmt path.PathFormat, file Value) ! {
	r.current = file
	kwdict := value.dict({
		'category':    v('test')
		'subcategory': v('sub')
		'filename':    v('file')
		'extension':   v('jpg')
	})
	kwdict.update(file.get('kwdict'))
	for name, results in file.get('hooks').items() {
		kwdict.set(name.all_before('+'), r.hook(name, results))
	}
	for name, text in file.get('before').items() {
		full := '${r.dir}/${name}'
		os.mkdir_all(os.dir(full))!
		if text.is_dict() {
			os.symlink(text.get('link').s, full)!
		} else {
			os.write_file_array(full, bytes_of(text))!
		}
	}
	r.set_flag(file.get('flag'))

	pathfmt.set_directory(kwdict)!
	pathfmt.set_filename(kwdict)!
	if pathfmt.extension != '' {
		pathfmt.build_path()!
	}
	mut url := file.get('url').s.replace('SERVER', r.server.address)
	if url.starts_with('/') {
		url = 'http://${r.server.address}${url}'
	}
	result := if success := dl.download(url, mut pathfmt) { v(success) } else { r.failure(err) }

	r.set_flag(value.none_)
	rest := new_dict()
	for key, x in kwdict.items() {
		if key.starts_with('_http_') || key in ['category', 'subcategory'] {
			continue
		}
		if key == 'http' && x.is_dict() {
			headers := new_dict()
			for name, val in x.items() {
				headers.set(name, val.str())
			}
			rest.set(key, headers)
		} else {
			rest.set(key, x)
		}
	}
	mut downloading := false
	if mut dl is HttpDownloader {
		downloading = dl.downloading
	}
	r.add(v('result'), result, v(downloading))
	r.add(v('path'), v(pathfmt.path), v(pathfmt.temppath), if pathfmt.extension == '' {
		value.none_
	} else {
		v(pathfmt.extension)
	})
	r.add(v('kwdict'), rest)
	mut names := []string{}
	mut names_ref := &names
	os.walk(r.dir, fn [mut names_ref] (name string) {
		names_ref << name
	})
	contents := new_dict()
	for name in names.sorted() {
		if !os.is_link(name) {
			contents.set(name[r.dir.len + 1..], describe(os.read_bytes(name)!))
		}
	}
	r.add(v('files'), contents)
}

fn test_cases() ! {
	mut root := logging.root()
	root.level = logging.debug
	dt.freeze(1_800_000_000)
	defer {
		dt.unfreeze()
		root.level = logging.warning
	}
	base := os.join_path(os.temp_dir(), 'gdl-downloader-${os.getpid()}')
	expected := read_data('expect.json')!
	mut wrong := 0
	for i, c in read_data('cases.json')!.arr() {
		name := c.get('name').s
		config.clear()
		dir := '${base}-${i}'
		os.mkdir_all(dir)!
		mut r := &Run{
			dir:    dir
			server: start_server(c.get('responses').arr())!
		}
		handler := &logging.Handler{
			format: fn [mut r] (record &logging.Record) !string {
				r.emit(record)
				return ''
			}
			write:  fn (line string) ! {}
		}
		root.add_handler(handler)
		mut streams := output.streams()
		streams.stdout = fn [mut r] (s string) ! {
			r.add(v('stdout'), v(s))
		}
		streams.stderr = fn [mut r] (s string) ! {
			r.add(v('stderr'), v(s))
		}
		sleeps := dt.slept().len
		r.run(c) or { r.add(v('error'), r.failure(err)) }
		root.remove_handler(handler)
		os.rmdir_all(dir)!

		// the clock notes on its own how long the downloader sleeps
		mut events := expected.get(name).arr()
		slept := v(dt.slept()[sleeps..].map(v(it)))
		expected_sleeps := v(events.filter(it.idx(0) or { v('') } == v('sleep')).map(it.idx(1) or {
			v('')
		}))
		events = events.filter(it.idx(0) or { v('') } != v('sleep'))
		if v(r.events) != v(events) || slept != expected_sleeps {
			wrong++
			eprintln('## ${name}\n  sleep ${slept} instead of ${expected_sleeps}')
			for n in 0 .. if events.len > r.events.len { events.len } else { r.events.len } {
				a, b := events[n] or { value.none_ }, r.events[n] or { value.none_ }
				if a != b {
					eprintln('  expected ${a.repr()}\n       got ${b.repr()}')
				}
			}
		}
	}
	config.clear()
	assert expected.len() > 150
	assert wrong == 0
}

// a large file is written while it arrives
fn test_stream() ! {
	config.clear()
	dir := os.join_path(os.temp_dir(), 'gdl-downloader-stream-${os.getpid()}')
	defer {
		os.rmdir_all(dir) or {}
		config.clear()
	}
	config.set([], 'base-directory', v(dir))
	config.set(['downloader'], 'progress', v(0))
	mut server := start_server([
		value.dict({
			'body':  v([v('x'), v(300_000)])
			'pause': v(0.5)
		}),
	])!
	mut job := new_job([][]string{})!
	cls := find('http') or { panic('no class') }
	mut dl := cls.new(mut job)!
	mut pathfmt := job.pathfmt
	pathfmt.set_directory(value.new_dict())!
	pathfmt.set_filename(value.dict({
		'filename':  v('file')
		'extension': v('txt')
	}))!
	pathfmt.build_path()!
	sizes := value.new_list()
	job.out.progress = fn [sizes, pathfmt] (total i64, done i64, speed i64) ! {
		assert total == 300_000
		assert os.file_size(pathfmt.temppath) == done
		sizes.push(done)
	}
	assert dl.download('http://${server.address}/', mut pathfmt)!
	assert sizes.len() >= 300_000 / 32768
	assert sizes.idx(-1)! == v(300_000)
	server.stop()!
}

// What arrives before a connection breaks is not lost, also in the middle of a chunk and in the bytes
// for the signature. This is no case, as urllib3 forgets that part of a chunk since its version 2.
fn test_cut() ! {
	config.clear()
	dir := os.join_path(os.temp_dir(), 'gdl-downloader-cut-${os.getpid()}')
	mut root := logging.root()
	mut lines := []string{}
	mut lines_ref := &lines
	handler := &logging.Handler{
		write: fn [mut lines_ref] (line string) ! {
			lines_ref << line
		}
	}
	root.add_handler(handler)
	dt.freeze(1_800_000_000)
	defer {
		dt.unfreeze()
		root.remove_handler(handler)
		os.rmdir_all(dir) or {}
		config.clear()
	}
	config.set([], 'base-directory', v(dir))
	jpg := '\u00ff\u00d8\u00ff\u00e0JPEG data, 24 bytes.'
	for extension, body in {
		'txt': 'some text of 24 bytes...'
		'jpg': jpg
	} {
		lines.clear()
		chars := body.runes()
		mut server := start_server([
			value.dict({
				'headers': value.dict({
					'Content-Length': v('24')
				})
				'body':    v(chars[..10].string())
				'cut':     v(true)
			}),
			value.dict({
				'status':  v('206 Partial Content')
				'headers': value.dict({
					'Content-Range': v('bytes 10-23/24')
				})
				'body':    v(chars[10..].string())
			}),
		])!
		mut job := new_job([][]string{})!
		cls := find('http') or { panic('no class') }
		mut dl := cls.new(mut job)!
		mut pathfmt := job.pathfmt
		pathfmt.set_directory(value.new_dict())!
		pathfmt.set_filename(value.dict({
			'filename':  v('file')
			'extension': v(extension)
		}))!
		pathfmt.build_path()!
		assert dl.download('http://${server.address}/', mut pathfmt)!
		assert text_of(os.read_bytes(pathfmt.temppath)!) == body
		assert server.requests.map(it.idx(2)!.repr()) == ["['Accept: */*']",
			"['Accept: */*', 'Range: bytes=10-']"]
		assert lines == [
			"('Connection broken: IncompleteRead(10 bytes read, 14 more expected)', IncompleteRead(10 bytes read, 14 more expected)) (1/5)",
		]
		server.stop()!
	}
}
