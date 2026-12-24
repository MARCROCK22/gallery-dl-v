module downloader

// Upstream's test/test_downloader.py, and what the recorded cases do not have.
import encoding.base64
import os
import time
import gallery_dl.config
import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor
import gallery_dl.hooks
import gallery_dl.http
import gallery_dl.interrupt
import gallery_dl.logging
import gallery_dl.path
import gallery_dl.re
import gallery_dl.util
import gallery_dl.value { Value, v }

fn new_job() !&hooks.Job {
	cls := &extractor.Class{
		name:        'TestExtractor'
		category:    'test'
		subcategory: 'sub'
		pattern:     'test:'
	}
	mut site := cls.make(re.re('test:').match_('test:') or { panic('no match') })!
	mut x := site.base()
	extractor.prepare(mut site)!
	return &hooks.Job{
		extractor: x
		pathfmt:   path.new_path_format(x)!
	}
}

fn http_downloader(mut job hooks.Job) !&HttpDownloader {
	cls := find('http') or { return error('no class') }
	dl := cls.new(mut job)!
	if dl is HttpDownloader {
		return dl
	}
	return error('no HttpDownloader')
}

// --------------------------------------------------------------------
// TestDownloaderModule

struct OtherDownloader {}

fn (mut d OtherDownloader) download(url string, mut pathfmt path.PathFormat) !bool {
	return url == 'other:x'
}

fn test_find() ! {
	mut job := new_job()!
	for scheme in ['http', 'https'] {
		cls := find(scheme) or { return error('no class for ${scheme}') }
		assert cls.scheme == 'http'
		assert cls.new(mut job)! is HttpDownloader
	}

	cls := find('text') or { return error('no class for text') }
	assert cls.scheme == 'text'
	assert cls.new(mut job)! is TextDownloader

	assert find('ftp') == none
	assert find('foo') == none
	assert find('') == none
}

fn test_register() ! {
	assert find('other') == none
	register(Class{
		scheme: 'other'
		new:    fn (mut job hooks.Job) !Downloader {
			return &OtherDownloader{}
		}
	})
	mut job := new_job()!
	cls := find('other') or { return error('no class') }
	mut dl := cls.new(mut job)!
	assert dl.download('other:x', mut job.pathfmt)!
}

// --------------------------------------------------------------------
// TestDownloaderConfig

fn test_default_http() ! {
	config.clear()
	mut job := new_job()!
	extr := job.extractor
	dl := http_downloader(mut job)!

	assert dl.adjust_extension
	assert dl.chunk_size == v(32768)
	assert dl.metadata.is_none()
	assert dl.progress or { 0 } == 3.0
	assert dl.validate
	assert dl.validate_html
	assert dl.headers.is_none()
	assert dl.minsize == 0
	assert dl.maxsize == 0
	assert dl.mtime
	assert !dl.rate.set
	assert dl.part
	assert dl.partdir == none
	assert !dl.consume_content

	assert dl.interval_429.get(1) == extr.interval_429.get(1)
	assert dl.interval_429.get(1) == 60.0
	assert dl.retry_codes == v([v(429)])
	assert !dl.interval_retry.set
	assert dl.retries == 4
	assert dl.timeout == v(30)
	assert dl.proxies.len == 0
	assert dl.verify == v(true)
	assert dl.session == extr.session
}

fn test_config_http() ! {
	config.clear()
	defer {
		config.clear()
	}
	config.set([], 'rate', v(42))
	config.set([], 'mtime', v(false))
	config.set([], 'headers', value.dict({
		'foo': v('bar')
	}))
	config.set(['downloader'], 'retries', v(-1))
	config.set(['downloader', 'http'], 'filesize-min', v('10k'))
	config.set(['extractor', 'test'], 'verify', v(false))
	config.set(['extractor', 'test', 'sub'], 'timeout', v(10))
	config.set(['extractor', 'test', 'http'], 'part', v(false))
	config.set(['extractor', 'test', 'sub', 'http'], 'headers', value.new_dict())

	mut job := new_job()!
	dl := http_downloader(mut job)!

	assert dl.headers.repr() == "{'foo': 'bar'}"
	assert dl.minsize == 10240
	assert count(dl.retries + 1) == 'inf'
	assert dl.timeout == v(10)
	assert dl.verify == v(false)
	assert !dl.mtime
	assert dl.rate.get() == 42
	assert dl.chunk_size == v(42)
	assert !dl.part
}

fn test_config_of_the_extractor() ! {
	config.clear()
	defer {
		config.clear()
	}
	config.set(['extractor'], 'verify', v('/path/to/ca.pem'))
	config.set(['extractor'], 'proxy', v('example.org:8080'))
	config.set(['extractor'], 'sleep-429', v('linear=2'))
	mut job := new_job()!
	mut dl := http_downloader(mut job)!
	assert dl.verify == v('/path/to/ca.pem')
	assert dl.proxies == {
		'http':  'http://example.org:8080'
		'https': 'http://example.org:8080'
	}
	assert dl.interval_429.get(3) == 6.0

	config.set(['downloader', 'http'], 'verify', v(true))
	config.set(['downloader', 'http'], 'proxy', value.dict({
		'https': v('socks5://example.org')
	}))
	dl = http_downloader(mut job)!
	assert dl.verify == v(true)
	assert dl.proxies == {
		'https': 'socks5://example.org'
	}
}

// --------------------------------------------------------------------
// TestHTTPDownloader

const jpg = base64.decode('/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAAEBAQEBAQEBAQEBAQEBAQEBAQEBAQEB' +
	'AQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQH/2wBDAQEB' +
	'AQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEB' +
	'AQEBAQEBAQEBAQEBAQH/wAARCAABAAEDAREAAhEBAxEB/8QAFAABAAAAAAAAAAAA' +
	'AAAAAAAACv/EABQQAQAAAAAAAAAAAAAAAAAAAAD/xAAUAQEAAAAAAAAAAAAAAAAA' +
	'AAAA/8QAFBEBAAAAAAAAAAAAAAAAAAAAAP/aAAwDAQACEQMRAD8AfwD/2Q==')
const png = base64.decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAAAAAA6fptVAAAACklEQVQIHWP4DwAB' +
	'AQEANl9ngAAAAABJRU5ErkJggg==')
const gif = base64.decode('R0lGODdhAQABAIAAAP///////ywAAAAAAQABAAACAkQBADs=')

struct Sample {
	ext     string
	content []u8
}

const samples = [
	Sample{'jpg', jpg},
	Sample{'png', png},
	Sample{'gif', gif},
	Sample{'bmp', 'BM'.bytes()},
	Sample{'webp', 'RIFF????WEBP'.bytes()},
	Sample{'avif', '????ftypavif'.bytes()},
	Sample{'avif', '????ftypavis'.bytes()},
	Sample{'heic', '????ftypheic'.bytes()},
	Sample{'heic', '????ftypheim'.bytes()},
	Sample{'heic', '????ftypheis'.bytes()},
	Sample{'heic', '????ftypheix'.bytes()},
	Sample{'svg', '<?xml'.bytes()},
	Sample{'htm', '<!DOCTYPE html><html>...</html>'.bytes()},
	Sample{'htm', '  \n  \n\r\t\n  <!DOCTYPE html><html>...</html>'.bytes()},
	Sample{'ico', [u8(0), 0, 1, 0]},
	Sample{'cur', [u8(0), 0, 2, 0]},
	Sample{'psd', '8BPS'.bytes()},
	Sample{'mp4', '????ftypmp4'.bytes()},
	Sample{'mp4', '????ftypavc1'.bytes()},
	Sample{'mp4', '????ftypiso3'.bytes()},
	Sample{'m4v', '????ftypM4V'.bytes()},
	Sample{'mov', '????ftypqt  '.bytes()},
	Sample{'webm', [u8(0x1a), 0x45, 0xdf, 0xa3]},
	Sample{'ogg', 'OggS'.bytes()},
	Sample{'wav', 'RIFF????WAVE'.bytes()},
	Sample{'mp3', 'ID3'.bytes()},
	Sample{'mp3', [u8(0xff), 0xfb]},
	Sample{'mp3', [u8(0xff), 0xf3]},
	Sample{'mp3', [u8(0xff), 0xf2]},
	Sample{'aac', [u8(0xff), 0xf9]},
	Sample{'aac', [u8(0xff), 0xf1]},
	Sample{'m3u8', '#EXTM3U\n#EXT-X-STREAM-INF:PROGRAM-ID=1, BANDWIDTH=200000'.bytes()},
	Sample{'mpd', '<MPD xmlns="urn:mpeg:dash:schema:mpd:2011"'.bytes()},
	Sample{'zip', 'PK\x03\x04'.bytes()},
	Sample{'zip', 'PK\x05\x06'.bytes()},
	Sample{'zip', 'PK\x07\x08'.bytes()},
	Sample{'rar', 'Rar!\x1A\x07'.bytes()},
	Sample{'rar', [u8(0x52), 0x61, 0x72, 0x21, 0x1a, 0x07]},
	Sample{'7z', [u8(0x37), 0x7a, 0xbc, 0xaf, 0x27, 0x1c]},
	Sample{'pdf', '%PDF-'.bytes()},
	Sample{'swf', 'FWS'.bytes()},
	Sample{'swf', 'CWS'.bytes()},
	Sample{'blend', 'BLENDER-v303RENDH'.bytes()},
	Sample{'obj', "# Blender v3.2.0 OBJ File: 'foo.blend'".bytes()},
	Sample{'clip', 'CSFCHUNK\x00\x00\x00\x00'.bytes()},
]

// Files is a server that has the samples: '/jpg' is the first one of 'jpg', '/3' is the fourth.
struct Files {}

fn (mut f Files) send(req &http.Prepared) !&http.Response {
	name := req.url.all_after_last('/')
	mut content := []u8{}
	if name[0].is_digit() && name != '7z' {
		content = samples[name.int()].content.clone()
	} else if name != 'empty' {
		for s in samples {
			if s.ext == name {
				content = s.content.clone()
				break
			}
		}
	}
	range := req.headers.get_or('Range', '')
	if range != '' {
		start := range.all_after('=').int()
		return http.new_response(req, 206, 'Partial Content', [
			http.Header{
				name: 'Content-Length'
				val:  (content.len - start).str()
			},
			http.Header{
				name: 'Content-Range'
				val:  'bytes ${start}-${content.len - 1}/${content.len}'
			},
		], content[start..])
	}
	return http.new_response(req, 200, 'OK', [
		http.Header{
			name: 'Content-Length'
			val:  content.len.str()
		},
	], content)
}

@[heap]
struct Fixture {
	dir string
mut:
	job  &hooks.Job
	http &HttpDownloader
	num  int
}

fn new_fixture(name string) !&Fixture {
	config.clear()
	dir := os.join_path(os.temp_dir(), 'gdl-downloader-${name}-${os.getpid()}')
	config.set([], 'base-directory', v(dir))
	extractor.set_transport(&Files{})
	mut job := new_job()!
	return &Fixture{
		dir:  dir
		job:  job
		http: http_downloader(mut job)!
	}
}

fn (mut f Fixture) prepare(content []u8, extension Value) ! {
	kwdict := value.dict({
		'category':    v('test')
		'subcategory': v('test')
		'filename':    v('file-${f.num}')
		'extension':   extension
	})
	f.num++
	mut pathfmt := f.job.pathfmt
	pathfmt.set_directory(kwdict)!
	pathfmt.set_filename(kwdict)!
	pathfmt.build_path()!
	if content.len > 0 {
		os.mkdir_all(pathfmt.realdirectory)!
		os.write_file_array(pathfmt.temppath, content)!
	}
}

fn (mut f Fixture) check(mut dl Downloader, url string, input []u8, expected []u8, extension Value, expected_extension string) ! {
	f.prepare(input, extension)!
	mut pathfmt := f.job.pathfmt
	assert dl.download(url, mut pathfmt)!, url
	assert os.read_bytes(pathfmt.temppath)! == expected, url
	assert pathfmt.extension == expected_extension, url
	assert os.file_ext(pathfmt.realpath) == '.' + expected_extension, url
}

fn (mut f Fixture) check_http(name string, input []u8, expected []u8, extension Value, expected_extension string) ! {
	mut dl := Downloader(f.http)
	f.check(mut dl, 'http://example.org/${name}', input, expected, extension, expected_extension)!
}

fn (mut f Fixture) warnings(url string) !(bool, []string) {
	f.prepare([]u8{}, value.none_)!
	mut messages := value.new_list()
	mut log := f.http.log
	log.hook = fn [messages] (level int, message string) bool {
		if level >= logging.warning {
			messages.push(message)
		}
		return false
	}
	defer {
		log.hook = none
	}
	success := f.http.download(url, mut f.job.pathfmt)!
	return success, messages.strings()
}

fn test_http() ! {
	mut f := new_fixture('http')!
	defer {
		os.rmdir_all(f.dir) or {}
	}

	// test_http_download
	f.check_http('jpg', []u8{}, jpg, v('jpg'), 'jpg')!
	f.check_http('png', []u8{}, png, v('png'), 'png')!
	f.check_http('gif', []u8{}, gif, v('gif'), 'gif')!

	// test_http_offset
	f.http.part = false
	f.check_http('jpg', jpg[..123], jpg, v('jpg'), 'jpg')!
	f.check_http('png', png[..12], png, v('png'), 'png')!
	f.check_http('gif', gif[..1], gif, v('gif'), 'gif')!
	f.http.part = true

	// test_http_extension
	f.check_http('jpg', []u8{}, jpg, value.none_, 'jpg')!
	f.check_http('png', []u8{}, png, value.none_, 'png')!
	f.check_http('gif', []u8{}, gif, value.none_, 'gif')!

	// test_http_adjust_extension
	f.check_http('jpg', []u8{}, jpg, v('png'), 'jpg')!
	f.check_http('png', []u8{}, png, v('gif'), 'png')!
	f.check_http('gif', []u8{}, gif, v('jpg'), 'gif')!

	// test_http_ext_*
	for i, sample in samples {
		ext := if sample.ext == 'htm' { 'htm' } else { 'bin' }
		f.check_http(i.str(), []u8{}, sample.content, v(ext), sample.ext)!
	}

	// test_http_filesize_min
	f.http.minsize = 100
	mut success, mut log := f.warnings('http://example.org/gif')!
	assert success
	assert log == ['File size smaller than allowed minimum (${gif.len} < 100)']
	assert f.job.pathfmt.temppath == ''
	f.http.minsize = 0

	// test_http_filesize_max
	f.http.maxsize = 100
	success, log = f.warnings('http://example.org/jpg')!
	assert success
	assert log == ['File size larger than allowed maximum (${jpg.len} > 100)']
	assert f.job.pathfmt.temppath == ''
	f.http.maxsize = 0

	// test_http_empty
	success, log = f.warnings('http://example.org/empty')!
	assert !success
	assert log == ['Empty file']
}

fn test_signatures() ! {
	for sample in samples {
		for ext in signature_checks {
			expected := ext == sample.ext || (ext == 'html' && sample.ext == 'htm')
			assert signature_matches(ext, sample.content) == expected, '${ext}: ${sample.content}'
		}
	}
	for ext in signature_checks {
		assert !signature_matches(ext, []u8{}), ext
	}
}

fn test_mime_types() {
	assert guess_extension('text/x-python') or { '' } == 'py'
	assert guess_extension('text/xul') or { '' } == 'xul'
	assert guess_extension('foo/bar-baz') == none

	mut m := MimeTypes{}
	m.read('# a comment\n\nfoo/a\tx y z\nfoo/b\nfoo/c # none\n#foo/d d\nfoo/a w\n  foo/e   e#1 #2\n')
	assert m.types == {
		'foo/a': 'x'
		'foo/e': 'e#1'
	}
}

// the rate, with a real clock and a real server
fn test_rate() ! {
	config.clear()
	dir := os.join_path(os.temp_dir(), 'gdl-downloader-rate-${os.getpid()}')
	defer {
		os.rmdir_all(dir) or {}
		config.clear()
	}
	config.set([], 'base-directory', v(dir))
	config.set(['downloader'], 'rate', v(['1000', '2000']))
	config.set(['downloader', 'http'], 'chunk-size', v(5000))
	mut job := new_job()!
	mut dl := http_downloader(mut job)!
	assert dl.chunk_size == v(2000)
	dl.rate = util.build_selection_func(v('10k'), bytes: true)!
	dl.chunk_size = v(1000)
	dl.session.transport = &Large{}

	mut pathfmt := job.pathfmt
	pathfmt.set_directory(value.new_dict())!
	pathfmt.set_filename(value.dict({
		'filename':  v('file')
		'extension': v('txt')
	}))!
	pathfmt.build_path()!
	watch := time.new_stopwatch()
	assert dl.download('http://example.org/', mut pathfmt)!
	seconds := watch.elapsed().seconds()
	// 5120 bytes with 10240 per second
	assert seconds > 0.45, seconds.str()
	assert os.file_size(pathfmt.temppath) == 5120

	// each piece waits until its time
	os.rm(pathfmt.temppath)!
	dt.freeze(0)
	defer {
		dt.unfreeze()
	}
	pathfmt.set_filename(value.dict({
		'filename':  v('file')
		'extension': v('txt')
	}))!
	pathfmt.build_path()!
	assert dl.download('http://example.org/', mut pathfmt)!
	slept := dt.slept()
	assert slept.len == 6
	assert slept.all(it > 0 && it <= 0.5)
}

struct Large {}

fn (mut l Large) send(req &http.Prepared) !&http.Response {
	return http.new_response(req, 200, 'OK', []http.Header{}, []u8{len: 5120, init: `x`})
}

// Broken is a server that always fails.
struct Broken {
mut:
	requests int
}

fn (mut b Broken) send(req &http.Prepared) !&http.Response {
	b.requests++
	return http.new_response(req, 500, 'Internal Server Error', []http.Header{}, []u8{})
}

fn test_no_wait() ! {
	mut f := new_fixture('no-wait')!
	defer {
		os.rmdir_all(f.dir) or {}
		dt.unfreeze()
		config.clear()
	}
	dt.freeze(0)
	config.set(['downloader', 'http'], 'sleep-retries', v(0))
	mut dl := http_downloader(mut f.job)!
	mut server := &Broken{}
	dl.session.transport = server
	f.prepare([]u8{}, value.none_)!
	assert !dl.download('http://example.org/', mut f.job.pathfmt)!
	assert server.requests == 5
	assert dt.slept() == []
}

// What the actions of a log message raise ends a download, and so does a Ctrl+C.
fn test_interrupt() ! {
	mut f := new_fixture('interrupt')!
	defer {
		os.rmdir_all(f.dir) or {}
		dt.unfreeze()
	}
	dt.freeze(0)
	mut server := &Broken{}
	mut dl := f.http
	dl.session.transport = server
	mut log := dl.log
	log.hook = fn (level int, message string) bool {
		if message.ends_with('(2/5)') {
			interrupt.raise(exception.abort('enough'))
		}
		return false
	}
	f.prepare([]u8{}, value.none_)!
	mut res := ''
	dl.download('http://example.org/', mut f.job.pathfmt) or { res = err.msg() }
	log.hook = none
	assert res == 'enough'
	assert server.requests == 2

	res = ''
	dl.session.transport = &Large{}
	interrupt.set()
	dl.download('http://example.org/', mut f.job.pathfmt) or { res = value.error_name(err) }
	assert res == 'KeyboardInterrupt'
	assert interrupt.take()
	interrupt.check()!
}
