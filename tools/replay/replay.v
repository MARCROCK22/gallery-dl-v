// Runs the extractors on the made-up responses of gallery_dl/extractor/SITE/replay.json, and compares
// what they do with what upstream did (expect.json, by record.py).
//
// replay [SITE...]
module main

import net
import os
import encoding.base64
import runtime
import time
import gallery_dl.cache
import gallery_dl.config
import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor
import gallery_dl.http
import gallery_dl.logging
import gallery_dl.output
import gallery_dl.random
import gallery_dl.re
import gallery_dl.sites
import gallery_dl.util
import gallery_dl.value { Value, new_dict, new_list, v }

const now = 1768478400.0 // as in record.py
const base = 'gallery_dl/extractor'

fn main() {
	mut args := os.args[1..].clone()
	if args.len >= 2 && args[0] == '--site' {
		// with the number of a case: only that one
		only := if args.len > 2 { args[2].int() } else { -1 }
		exit(if replay_site(args[1], only)! { 0 } else { 1 })
	}
	if args.len == 0 {
		// PENDING: the port of a site is older than the release in tools/upstream.py (#162)
		args = os.ls(base)!.filter(os.exists('${base}/${it}/replay.json')
			&& !os.exists('${base}/${it}/PENDING'))
		args.sort()
	}

	// Every site has its own process, like in record.py.
	jobs := chan string{cap: args.len}
	results := chan Result{cap: args.len}
	for site in args {
		jobs <- site
	}
	jobs.close()
	for _ in 0 .. runtime.nr_jobs() {
		spawn work(jobs, results)
	}
	mut failed := []string{}
	for _ in args {
		res := <-results
		println('${if res.ok { 'ok  ' } else { 'FAIL' }} ${res.site}')
		if !res.ok {
			failed << res.site
			println(res.output)
		}
	}
	println('${args.len - failed.len} of ${args.len} sites do what upstream does')
	if failed.len > 0 {
		println('failed: ${failed.join(' ')}')
		exit(1)
	}
}

struct Result {
	site   string
	ok     bool
	output string
}

fn work(jobs chan string, results chan Result) {
	for {
		site := <-jobs or { return }
		res := os.exec(['env', 'TZ=UTC', 'timeout', '120', os.executable(), '--site', site])
		results <- Result{
			site:   site
			ok:     res.exit_code == 0
			output: res.output.limit(20000)
		}
	}
}

// --------------------------------------------------------------------
// the made-up network

@[heap]
struct Server {
mut:
	responses []Value
	used      []bool
	requests  Value = new_list()
	missing   string
}

fn (mut s Server) find(method string, url string) ?Value {
	mut last := ?Value(none)
	for i, r in s.responses {
		if r.has('method') && r.get('method').str() != method {
			continue
		}
		u := r.get('url').str()
		if u != url && !(u.ends_with('*') && url.starts_with(u.trim_string_right('*'))) {
			continue
		}
		if !s.used[i] {
			s.used[i] = true
			return r
		}
		if last == none {
			last = r
		}
	}
	return last
}

fn (mut s Server) send(req &http.Prepared) !&http.Response {
	headers := new_dict()
	for h in req.headers.items() {
		name := h.name.to_lower()
		if name != 'accept-encoding' && !h.null {
			headers.set(name, if name == 'user-agent' { versionless(h.val) } else { h.val })
		}
	}
	body := req.body or { []u8{} }
	text := body.bytestr()
	s.requests.push(value.dict({
		'method':  v(req.method)
		'url':     v(req.url)
		'headers': headers
		'body':    v(if is_text(text) { text } else { 'base64:' + base64.encode(body) })
	}))
	r := s.find(req.method, req.url) or {
		s.missing = '${req.method} ${req.url}'
		return value.new_error('NoResponse', s.missing)
	}
	mut kind := 'text/html; charset=utf-8'
	mut data := []u8{}
	if r.has('json') {
		data = value.json_dumps(r.get('json')).bytes()
		kind = 'application/json'
	} else if r.has('base64') {
		data = base64.decode(r.get('base64').str())
		kind = 'application/octet-stream'
	} else {
		data = r.get_or('text', '').str().bytes()
	}
	mut list := []http.Header{}
	mut has_kind := false
	for name, vals in r.get('headers').items() {
		has_kind = has_kind || name.to_lower() == 'content-type'
		for val in if vals.is_list() { vals.arr() } else { [vals] } {
			list << http.Header{
				name: name
				val:  val.str()
			}
		}
	}
	if !has_kind {
		list << http.Header{
			name: 'Content-Type'
			val:  kind
		}
	}
	return http.new_response(req, int(r.get_or('status', 200).int()), r.get_or('reason', 'OK').str(),
		list, data)
}

// versionless removes the versions of browsers and of requests: they depend on the date and on the
// machine.
fn versionless(useragent string) string {
	return re.re(r'(rv:|Firefox/|Chrome/)\d+|(python-requests/)[\d.]+').sub(r'\1\2N', useragent)
}

// is_text tells whether a request's body can be a string of JSON.
fn is_text(s string) bool {
	return s.is_pure_ascii() || s.runes().string() == s
}

// --------------------------------------------------------------------
// a case

fn replay_site(site string, only int) !bool {
	sites.load()
	dt.freeze(now)
	random.freeze(true)
	replay := value.json_loads(os.read_file('${base}/${site}/replay.json')!)!
	expects := value.json_loads(os.read_file('${base}/${site}/expect.json')!)!
	mut ok := true
	cases := replay.get('cases')
	if cases.len() != expects.len() {
		println('expect.json is not from this replay.json: run record.py')
		return false
	}
	for i, case in cases.arr() {
		if only >= 0 && i != only {
			continue
		}
		if only < 0 && case.get('fresh').truthy() {
			res := os.exec([os.executable(), '--site', site, i.str()])
			if res.exit_code != 0 {
				ok = false
				println(res.output)
			}
			continue
		}
		expect := expects.idx(i)!
		mut differences := []string{}
		got, missing := run_case(case, replay.get('responses'))
		compare('', got, expect, mut differences)
		if missing != '' {
			differences << 'a request without a response: ${missing}'
		}
		if differences.len > 0 {
			ok = false
			println('case ${i}: ${case.get('url')}')
			for d in differences#[..12] {
				println('  ${d.limit(1500)}')
			}
			if differences.len > 12 {
				println('  and ${differences.len - 12} more')
			}
		}
	}
	return ok
}

// cached is a value of the cache, which can be or have cookie jars.
fn cached(val Value) Value {
	if val.is_list() {
		return v(val.arr().map(cached(it)))
	}
	// an extractor.cookie_jar() is the text of a cookies.txt file
	return val.get('\$cookies').or_none(val)
}

fn run_case(case Value, shared Value) (Value, string) {
	config.clear()
	config.set(['cache'], 'file', v(':memory:'))
	options := case.get('options')
	if options.is_dict() {
		config.set([], 'extractor', options.deepcopy())
	}
	cache.clear_memory()
	cache.clear('ALL')
	for key, val in case.get('cache').items() {
		// in memory only, like record.py
		cache.update('gallery_dl.extractor.' + key, cached(val), mem: true)
	}

	mut server := &Server{
		responses: case.get('responses').arr()
	}
	server.responses << shared.arr()
	server.used = []bool{len: server.responses.len}
	extractor.set_transport(server)

	stdout := new_list()
	mut streams := output.streams()
	streams.stdout = fn [stdout] (s string) ! {
		stdout.push(s)
	}
	if case.has('input') {
		set_input(case.get('input').str())
	}
	received := chan string{cap: 1}
	if case.has('callback') {
		port := int(case.get('options').get('oauth').get_or('port', 6414).int())
		spawn browse(port, case.get('callback').str(), received)
	}

	log := new_list()
	mut root := logging.root()
	root.handlers = [
		&logging.Handler{
			level:  logging.info
			format: fn [log] (r &logging.Record) !string {
				log.push(v([v(r.levelname.to_lower()), v(r.name), v(r.message)]))
				return ''
			}
			write:  fn (line string) ! {}
		},
	]
	root.level = logging.debug

	got := new_dict()
	messages := new_list()
	order := new_list()
	got.set('log', log)
	run_extractor(case, got, messages, order, server) or { set_error(got, err) }
	if got.has('class') {
		got.set('requests', server.requests)
		got.set('messages', messages)
		got.set('order', order)
	} else {
		got.delete('log')
	}
	if stdout.len() > 0 {
		got.set('stdout', stdout.join(''))
	}
	if case.has('callback') {
		got.set('callback', <-received)
	}
	if case.get('show_cache').truthy() {
		rows := new_list()
		for entry in (cache.get('ALL') or { [] }).sorted(a.key < b.key) {
			rows.push([v(entry.key), value.json_loads(entry.value) or { value.none_ }])
		}
		got.set('cache', rows)
	}
	return got, server.missing
}

// browse sends the 'callback' of a case to the server that the extractor opens.
fn browse(port int, data string, received chan string) {
	mut conn := &net.TcpConn(unsafe { nil })
	for {
		conn = net.dial_tcp('127.0.0.1:${port}') or {
			time.sleep(10 * time.millisecond)
			continue
		}
		break
	}
	conn.set_read_timeout(1 * time.second)
	if data != '' {
		conn.write(data.runes().map(u8(it))) or {}
	} else {
		C.shutdown(conn.handle, C.SHUT_WR)
	}
	mut out := []u8{}
	mut buf := []u8{len: 4096}
	for {
		n := conn.read(mut buf) or { break }
		out << buf[..n]
	}
	conn.close() or {}
	received <- out.bytestr()
}

// set_input makes a text the standard input.
fn set_input(s string) {
	path := os.join_path(os.vtmp_dir(), 'replay_${os.getpid()}')
	os.write_file(path, s + '\n') or { panic(err) }
	file := os.open(path) or { panic(err) }
	C.dup2(file.fd, 0)
	os.rm(path) or {}
}

fn set_error(got Value, err IError) {
	// an error of gallery-dl without a message has None as its message upstream
	message := if err.msg() == '' && exception.get(err) != none { 'None' } else { err.msg() }
	got.set('error', [exception.name(err), message])
}

fn run_extractor(case Value, got Value, messages Value, order Value, server &Server) ! {
	url := case.get('url').str()
	mut site := if case.has('class') {
		extractor.from_url(case.get('class').str(), url)!
	} else {
		extractor.find(url)!
	}
	mut x := site.base()
	limit := int(case.get_or('limit', 1000).int())

	extract(case, got, messages, order, server, limit, mut site) or {
		if err !is value.StopIteration {
			set_error(got, err)
		}
	}
	site.finalize(int(case.get_or('status', 0).int())) or { set_error(got, err) }

	got.set('class', x.name)
	got.set('category', x.category)
	got.set('subcategory', x.subcategory)
	got.set('basecategory', x.basecategory)
	got.set('root', x.root)
	got.set('directory', plain(v(x.directory_fmt), false))
	got.set('filename', x.filename_fmt)
	got.set('archive', x.archive_fmt)
	got.set('status', x.status)
	got.set('kwdict', plain(x.kwdict, false))
}

fn extract(case Value, got Value, messages Value, order Value, server &Server, limit int, mut site extractor.Site) ! {
	extractor.prepare(mut site)!
	for what, num in case.get('skip').items() {
		n := int(num.int())
		res := match what {
			'files' { v(site.skip_files(n)!) }
			'posts' { v(site.skip_posts(n)!) }
			'children' { v(site.skip_children(n)!) }
			else { v(site.skip_date(dt.convert(num))!) }
		}
		if !got.has('skipped') {
			got.set('skipped', new_dict())
		}
		got.get('skipped').set(what, res)
	}
	if case.get('import_blacklist').truthy() {
		got.set('blacklist', plain(site.import_blacklist()!, false))
	}
	extractor.run(mut site, fn [messages, order, server, limit] (msg extractor.Message, url string, data Value) ! {
		order.push(server.requests.len())
		messages.push(match msg {
			.directory { v([v('directory'), plain(data, false)]) }
			.url { v([v('url'), v(url), plain(data, false)]) }
			.queue { v([v('queue'), v(url), plain(data, false)]) }
			.noop { v([v('noop'), v(url), plain(data, false)]) }
		})
		if messages.len() >= limit {
			return value.stop_iteration()
		}
	})!
}

// plain is record.py's plain(): something of JSON.
fn plain(x Value, lazy bool) Value {
	match x.kind {
		.datetime {
			d := x.datetime()
			return value.dict({
				'\$date': if x.truthy() { v(d.isoformat('T')) } else { value.none_ }
			})
		}
		.timedelta {
			return value.dict({
				'\$delta': v(x.timedelta().total_seconds())
			})
		}
		.float {
			s := x.str()
			return if s in ['inf', '-inf', 'nan'] {
				value.dict({
					'\$float': v(s)
				})
			} else {
				x
			}
		}
		.dict {
			res := new_dict()
			for key in x.keys() {
				val := x.get(key)
				if val.kind == .iterator {
					// as in record.py: something else can need the values, too
					x.set(key, val.iter() or { [v('error: ${err.msg()}')] })
				}
				res.set(key, if key == 'User-Agent' && val.is_str() {
					v(versionless(val.s))
				} else {
					plain(x.get(key), key == '_fallback')
				})
			}
			return res
		}
		.list, .tuple {
			res := new_list()
			for val in x.arr() {
				res.push(plain(val, false))
			}
			return res
		}
		.iterator {
			// a generator, which record.py's plain() reads to its end
			vals := x.iter() or { [v('error: ${err.msg()}')] }
			return plain(v(vals), false)
		}
		.custom_none {
			// record.py's plain() finds an iterator without anything in it
			return new_list()
		}
		.bytes {
			return value.dict({
				'\$bytes': v(x.to_bytes().hex())
			})
		}
		.func {
			if lazy {
				return plain(x.call() or { v('error: ${err.msg()}') }, false)
			}
			return value.dict({
				'\$func': v(true)
			})
		}
		.object, .native {
			return value.dict({
				'\$object': v(x.type_name())
			})
		}
		else {
			return x
		}
	}
}

// --------------------------------------------------------------------
// differences

// The messages of these errors are Python's own.
const internal_errors = ['TypeError', 'AttributeError', 'KeyError', 'IndexError', 'ValueError',
	'UnboundLocalError', 'NameError', 'StopIteration']

fn compare(path string, got Value, expect Value, mut out []string) {
	if path == '.error' && got.is_list() && expect.is_list() {
		a, b := got.strings(), expect.strings()
		if a[0] == b[0] && a[0] in internal_errors {
			return
		}
	}
	if got.kind != expect.kind {
		out << '${path}: got ${show(got)}, expected ${show(expect)}'
		return
	}
	if got.is_dict() {
		for key, val in expect.items() {
			if !got.has(key) {
				out << '${path}.${key}: missing, expected ${show(val)}'
			} else {
				compare('${path}.${key}', got.get(key), val, mut out)
			}
		}
		for key, val in got.items() {
			if !expect.has(key) {
				out << '${path}.${key}: got ${show(val)}, expected nothing'
			}
		}
		return
	}
	if got.is_list() {
		a, b := got.arr(), expect.arr()
		if path == '.messages' || path == '.requests' {
			expand(path, b)
		}
		for i in 0 .. if a.len < b.len { a.len } else { b.len } {
			compare('${path}[${i}]', a[i], b[i], mut out)
		}
		if a.len < b.len {
			out << '${path}: got ${a.len} items, expected ${b.len}; the next is ${show(b[a.len])}'
		} else if a.len > b.len {
			out << '${path}: got ${a.len} items, expected ${b.len}; the next is ${show(a[b.len])}'
		}
		return
	}
	if got.repr() != expect.repr() {
		out << '${path}: got ${show(got)}, expected ${show(expect)}'
	}
}

// expand replaces every '=' of record.py by what it stands for: the same as before.
fn expand(path string, items []Value) {
	for i in 1 .. items.len {
		if path == '.requests' {
			if items[i].get('headers').is_str() {
				items[i].set('headers', items[i - 1].get('headers'))
			}
		} else if items[i].idx(-1) or { continue }.is_str() {
			last := items[i - 1].idx(-1) or { continue }
			items[i].set_idx(items[i].len() - 1, last) or {}
		}
	}
}

fn show(x Value) string {
	return util.json_dumps(x).limit(600)
}
