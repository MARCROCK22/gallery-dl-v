module ytdl

import net
import os
import sync
import time
import gallery_dl.config
import gallery_dl.downloader
import gallery_dl.exception
import gallery_dl.extractor
import gallery_dl.extractor.ytdl as ytdl_extractor
import gallery_dl.hooks
import gallery_dl.interrupt
import gallery_dl.logging
import gallery_dl.output
import gallery_dl.path
import gallery_dl.python
import gallery_dl.re
import gallery_dl.value { Value, dict, new_dict, v }

// Downloads with yt-dlp and youtube-dl from a server of this test

const video = []u8{len: 5000, init: u8(index * 7)}
const last_modified = 'Sun, 06 Nov 1994 08:49:37 GMT'

const media_playlist = '#EXTM3U
#EXT-X-VERSION:3
#EXT-X-TARGETDURATION:2
#EXT-X-MEDIA-SEQUENCE:0
#EXTINF:2.0,
/segment/0.ts
#EXTINF:2.0,
/segment/1.ts
#EXTINF:2.0,
/segment/2.ts
#EXT-X-ENDLIST
'

const mpd = '<?xml version="1.0"?>
<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" type="static" mediaPresentationDuration="PT4S">
 <BaseURL>http://SERVER/segment/</BaseURL>
 <Period>
  <AdaptationSet mimeType="video/mp4">
   <SegmentTemplate initialization="init.mp4" media="\$Number\$.m4s" startNumber="1" duration="2" timescale="1"/>
   <Representation id="v" bandwidth="1000" codecs="avc1.64001f" width="640" height="360"/>
  </AdaptationSet>
 </Period>
</MPD>
'

// Server has a video, manifests, and segments, which are only for those with a cookie and a header.
@[heap]
struct Server {
	address string
mut:
	listener &net.TcpListener
	mutex    &sync.Mutex = sync.new_mutex()
	thread_  thread
	stopped  bool
	requests []string
	cuts     int // how many responses end too early
}

fn start_server() !&Server {
	mut listener := net.listen_tcp(.ip, '127.0.0.1:0')!
	mut s := &Server{
		address:  '127.0.0.1:${listener.addr()!.port()!}'
		listener: listener
	}
	s.thread_ = spawn s.accept()
	return s
}

fn (mut s Server) accept() {
	for {
		mut conn := s.listener.accept() or { return }
		if s.stopped {
			conn.close() or {}
			return
		}
		spawn fn (mut s Server, mut conn net.TcpConn) {
			conn.set_read_timeout(20 * time.second)
			s.serve(mut conn) or {}
			conn.close() or {}
		}(mut s, mut conn)
	}
}

// stop ends the thread before the socket is closed: it would go on with the next one that has the
// same number, which is that of another server.
fn (mut s Server) stop() {
	s.stopped = true
	if mut conn := net.dial_tcp(s.address) {
		s.thread_.wait()
		conn.close() or {}
	}
	s.listener.close() or {}
}

fn (mut s Server) serve(mut conn net.TcpConn) ! {
	mut request := ''
	mut buf := []u8{len: 4096}
	for !request.contains('\r\n\r\n') {
		n := conn.read(mut buf)!
		if n == 0 {
			return
		}
		request += buf[..n].bytestr()
	}
	lines := request.split('\r\n')
	method, target := lines[0].split(' ')[0], lines[0].split(' ')[1]
	mut headers := map[string]string{}
	for line in lines[1..] {
		headers[line.all_before(': ').to_lower()] = line.all_after_first(': ')
	}

	mut status := '200 OK'
	mut typ := 'video/mp4'
	mut body := []u8{}
	match true {
		target.ends_with('.mp4') && target.starts_with('/video') {
			body = video.clone()
		}
		target == '/media.m3u8' {
			typ = 'application/vnd.apple.mpegurl'
			body = media_playlist.bytes()
		}
		target == '/manifest.mpd' {
			typ = 'application/dash+xml'
			body = mpd.replace('SERVER', s.address).bytes()
		}
		target.starts_with('/segment/') {
			if headers['cookie'].contains('key=value') && headers['referer'] == 'https://example.org/' {
				body = '[${target}]'.repeat(100).bytes()
			} else {
				status = '403 Forbidden'
			}
		}
		else {
			status = '404 Not Found'
		}
	}

	range := headers['range']
	mut extra := ''
	if range != '' && body.len > 0 {
		start := range.all_after('=').all_before('-').int()
		end := if range.ends_with('-') { body.len } else { range.all_after('-').int() + 1 }
		extra = 'Content-Range: bytes ${start}-${end - 1}/${body.len}\r\n'
		body = body[start..end].clone()
		status = '206 Partial Content'
	}
	length := body.len

	s.mutex.lock()
	s.requests << '${method} ${target} ${range}|${headers['cookie']}'
	if method == 'HEAD' {
		body = []u8{}
	} else if s.cuts > 0 {
		s.cuts--
		body = body[..body.len / 2].clone()
	}
	s.mutex.unlock()

	conn.write_string('HTTP/1.1 ${status}\r\nContent-Type: ${typ}\r\nContent-Length: ${length}\r\nAccept-Ranges: bytes\r\n' +
		'Last-Modified: ${last_modified}\r\n${extra}Connection: close\r\n\r\n')!
	conn.write(body)!
}

fn segments(names ...string) []u8 {
	mut res := []u8{}
	for name in names {
		res << '[/segment/${name}]'.repeat(100).bytes()
	}
	return res
}

// Fixture is a job with a directory of its own.
@[heap]
struct Fixture {
	module_ string
	dir     string
mut:
	server   &Server
	job      &hooks.Job = unsafe { nil }
	dl       downloader.Downloader
	log      []string
	starts   []string
	progress [][]i64
	handler  &logging.Handler = unsafe { nil }
}

fn new_fixture(module_ string, options map[string]Value, site ?extractor.Site) !&Fixture {
	dir := os.join_path(os.temp_dir(), 'gdl-ytdl-test-${os.getpid()}')
	config.clear()
	config.set([], 'base-directory', v(dir))
	for key in ['extractor', 'downloader'] {
		config.set([key, 'ytdl'], 'module', v(module_))
	}
	// ffmpeg, if there is one, can not do anything with these files
	config.set(['downloader', 'ytdl'], 'raw-options', dict({
		'fixup': v('never')
	}))
	config.set(['extractor', 'ytdl'], 'raw-options', dict({
		'fixup': v('never')
	}))
	config.set(['extractor'], 'cookies', dict({
		'session': v('abc')
	}))
	for key, x in options {
		config.set(['downloader', 'ytdl'], key, x)
	}

	mut s := site or {
		cls := &extractor.Class{
			name:        'TestExtractor'
			category:    'test'
			subcategory: 'sub'
			pattern:     'test:'
		}
		cls.make(re.re('test:').match_('test:') or { panic('no match') })!
	}
	extractor.prepare(mut s)!
	mut x := s.base()
	mut f := &Fixture{
		module_: module_
		dir:     dir
		server:  start_server()!
		dl:      &NoDownloader{}
	}
	f.job = &hooks.Job{
		extractor: x
		pathfmt:   path.new_path_format(x)!
		out:       &output.Output{
			start:    fn [mut f] (name string) ! {
				f.starts << name
			}
			progress: fn [mut f] (total i64, done i64, speed i64) ! {
				f.progress << [total, done, speed]
			}
		}
	}
	cls := downloader.find('ytdl') or { return error('no class for ytdl') }
	assert cls.scheme == 'ytdl'
	f.dl = cls.new(mut f.job)!

	f.handler = &logging.Handler{
		format: fn [mut f] (record &logging.Record) !string {
			f.log << '${record.levelname} ${record.message}'
			return ''
		}
		write:  fn (line string) ! {}
	}
	mut root := logging.root()
	root.level = logging.debug
	root.add_handler(f.handler)
	return f
}

struct NoDownloader {}

fn (mut d NoDownloader) download(url string, mut pathfmt path.PathFormat) !bool {
	return false
}

fn (mut f Fixture) close() {
	mut root := logging.root()
	root.remove_handler(f.handler)
	root.level = logging.warning
	f.server.stop()
	os.rmdir_all(f.dir) or {}
	config.clear()
}

fn (mut f Fixture) download(target string, metadata map[string]Value) !bool {
	kwdict := dict({
		'category':    v('test')
		'subcategory': v('sub')
		'filename':    v('file')
		'extension':   value.none_
	})
	for key, x in metadata {
		kwdict.set(key, x)
	}
	return f.download_url('ytdl:http://${f.server.address}${target}', kwdict)!
}

fn (mut f Fixture) download_url(url string, kwdict Value) !bool {
	mut pathfmt := f.job.pathfmt
	pathfmt.set_directory(kwdict)!
	pathfmt.set_filename(kwdict)!
	return f.dl.download(url, mut pathfmt)!
}

// content is what the downloaded file has.
fn (f &Fixture) content() ![]u8 {
	return os.read_bytes(f.job.pathfmt.temppath)!
}

fn (f &Fixture) errors() []string {
	return f.log.filter(it.starts_with('error '))
}

// modules are those that are installed: both in Actions.
fn modules() []string {
	return ['yt_dlp', 'youtube_dl'].filter(fn (name string) bool {
		python.import_file(name) or {
			eprintln('skipped: ${err.msg()}')
			return false
		}
		return true
	})
}

fn test_modules() {
	if os.getenv('CI') != '' {
		assert modules() == ['yt_dlp', 'youtube_dl']
	}
}

fn test_video() ! {
	for name in modules() {
		mut f := new_fixture(name, {
			'progress': v(0)
		}, none)!
		assert f.download('/video.mp4', {})!, '${name}: ${f.log}'
		assert f.errors() == []
		assert f.job.pathfmt.path == '${f.dir}/test/file.mp4'
		assert f.job.pathfmt.temppath == '${f.dir}/test/file.mp4'
		assert f.starts == ['${f.dir}/test/file.mp4']
		assert f.content()! == video
		assert os.file_last_mod_unix(f.job.pathfmt.temppath) == 784111777
		assert f.progress.len > 0
		assert f.progress.last()[..2] == [i64(5000), 5000]
		assert f.log.any(it.starts_with("debug Using <module '${name}' from "))
		assert f.log.contains('debug Forwarding cookies to ${name}.YoutubeDL')
		assert f.server.requests.all(it.ends_with('|session=abc')), f.server.requests.str()

		// the same once more
		assert f.download('/video.mp4', {})!
		assert f.job.pathfmt.temppath == ''
		f.close()
	}
}

fn test_part() ! {
	for name in modules() {
		mut f := new_fixture(name, {}, none)!
		os.mkdir_all('${f.dir}/test')!
		os.write_file_array('${f.dir}/test/file.mp4.part', video[..1000])!
		assert f.download('/video.mp4', {})!, '${name}: ${f.log}'
		assert f.content()! == video
		assert f.server.requests.last().starts_with('GET /video.mp4 bytes=1000-'), f.server.requests.str()
		assert os.ls('${f.dir}/test')! == ['file.mp4']
		f.close()

		// a connection that ends too early
		f = new_fixture(name, {
			'part-directory': v('${f.dir}/parts')
		}, none)!
		f.server.cuts = 9
		assert !f.download('/video.mp4', {
			'_ytdl_params': dict({
				'retries': v(0)
			})
		}) or { return err }, '${name}: ${f.log} ${f.server.requests}'
		f.server.cuts = 0
		assert f.download('/video.mp4', {})!, '${name}: ${f.log}'
		assert f.job.pathfmt.path == '${f.dir}/test/file.mp4'
		assert f.job.pathfmt.temppath == '${f.dir}/parts/file.mp4'
		assert f.content()! == video
		f.close()

		f = new_fixture(name, {
			'part':    v(false)
			'rate':    v('1M')
			'mtime':   v(false)
			'outtmpl': v('100%% %(id)s.%(ext)s')
		}, none)!
		assert f.download('/video1.mp4', {})!, '${name}: ${f.log}'
		assert f.job.pathfmt.temppath == '${f.dir}/test/100% video1.mp4'
		assert f.content()! == video
		assert os.file_last_mod_unix(f.job.pathfmt.temppath) > 1_700_000_000
		f.close()
	}
}

fn test_manifests() ! {
	access := {
		'_ytdl_manifest_headers': dict({
			'Referer': v('https://example.org/')
		})
		'_ytdl_manifest_cookies': dict({
			'key': v('value')
		})
	}
	for name in modules() {
		for typ, target in {
			'hls':  '/media.m3u8'
			'dash': '/manifest.mpd'
		} {
			expected := if typ == 'hls' {
				segments('0.ts', '1.ts', '2.ts')
			} else {
				segments('init.mp4', '1.m4s', '2.m4s')
			}
			for with_data in [false, true] {
				mut f := new_fixture(name, {
					'progress': v(0)
				}, none)!
				if name == 'yt_dlp' {
					// its progress comes from several threads, then
					config.set(['downloader', 'ytdl'], 'raw-options', dict({
						'fixup':                         v('never')
						'concurrent_fragment_downloads': v(3)
					}))
				}
				mut kwdict := access.clone()
				kwdict['_ytdl_manifest'] = v(typ)
				if with_data {
					kwdict['_ytdl_manifest_data'] = v(if typ == 'hls' {
						media_playlist
					} else {
						mpd.replace('SERVER', f.server.address)
					})
				}
				success := f.download(target, kwdict)!
				if name == 'youtube_dl' && typ == 'hls' && with_data {
					// as upstream: this version has no headers for the segments
					assert !success
					assert f.errors()[0].ends_with("got an unexpected keyword argument 'headers'")
					f.close()
					continue
				}
				assert success, '${name} ${typ} ${with_data}: ${f.log}'
				assert f.errors() == []
				assert f.job.pathfmt.temppath == '${f.dir}/test/file.mp4'
				assert f.content()! == expected, '${name} ${typ} ${with_data}'
				assert f.progress.len > 0
				assert os.ls('${f.dir}/test')! == ['file.mp4']
				f.close()
			}
		}

		// without the header and the cookie
		mut f := new_fixture(name, {
			'retries':     v(0)
			'raw-options': dict({
				'fixup':                      v('never')
				'skip_unavailable_fragments': v(false)
			})
		}, none)!
		assert !f.download('/media.m3u8', {
			'_ytdl_manifest': v('hls')
		})!
		assert f.errors().len > 0
		f.close()
	}
}

fn test_errors() ! {
	for name in modules() {
		mut f := new_fixture(name, {
			'retries': v(1)
		}, none)!
		assert !f.download('/missing.mp4', {})!
		errors := f.errors()
		assert errors.len == 2
		assert errors[0].contains('404') && errors[0].ends_with(' (1/2)'), errors[0]
		assert !errors[0].contains('ERROR:')
		assert errors[1].ends_with(' (2/2)')
		f.close()
	}
}

// What the actions of a log message raise ends a download, and so does a Ctrl+C.
fn test_interrupt() ! {
	for name in modules() {
		mut f := new_fixture(name, {
			'progress': v(0)
		}, none)!
		mut log := (f.dl as YoutubeDLDownloader).log
		log.hook = fn (level int, message string) bool {
			if message.ends_with('(2/5)') {
				interrupt.raise(exception.abort('enough'))
			}
			return false
		}
		f.server.cuts = 9
		mut res := ''
		f.download('/video.mp4', {
			'_ytdl_params': dict({
				'retries': v(0)
			})
		}) or { res = '${exception.name(err)}: ${err.msg()}' }
		log.hook = none
		assert res == 'AbortExtraction: enough', '${name}: ${f.log}'
		assert !interrupt.is_set()
		f.close()

		f = new_fixture(name, {
			'progress': v(0)
		}, none)!
		f.job.out.progress = fn (total i64, done i64, speed i64) ! {
			interrupt.set()
		}
		res = ''
		f.download('/video.mp4', {}) or { res = exception.name(err) }
		assert res == 'KeyboardInterrupt', '${name}: ${f.log}'
		assert f.starts.len == 1
		assert f.errors() == []
		assert interrupt.take()
		interrupt.check()!
		f.close()
	}
}

fn test_extractor() ! {
	for name in modules() {
		config.clear()
		config.set(['extractor', 'ytdl'], 'module', v(name))
		mut server := start_server()!
		mut site := ytdl_extractor.classes[0].from_url('ytdl:http://${server.address}/video.mp4')!
		mut f := new_fixture(name, {}, site)!
		files := value.new_list()
		extractor.run(mut site, fn [mut f, files] (msg extractor.Message, url string, kwdict Value) ! {
			if msg == .url {
				assert f.download_url(url, kwdict)!, f.log.str()
				files.push(kwdict)
			}
		})!
		assert files.len() == 1, '${name}: ${f.log}'
		kwdict := files.idx(0)!
		assert kwdict.get('id') == v('video')
		assert kwdict.get('ext') == v('mp4')
		assert kwdict.get('extractor_key') == v('Generic')
		assert kwdict.get('_filename') == v(f.job.pathfmt.temppath)
		assert !kwdict.has('_ytdl_instance')
		assert f.content()! == video
		assert server.requests.all(it.ends_with('|session=abc')), server.requests.str()
		server.stop()
		f.close()
	}
}

fn test_outcome() ! {
	mut d := &YoutubeDLDownloader{
		DownloaderBase: downloader.DownloaderBase{
			log: logging.get_logger('test')
		}
		retries:        v(2)
	}
	own := &value.PyError{
		name:    'DownloadError'
		package: 'yt_dlp.utils'
	}
	assert d.outcome(none, true, '', 1)! == .success
	assert d.outcome(none, false, '', 2)! == .again
	assert d.outcome(none, false, '', 3)! == .failure
	assert d.outcome(IError(own), true, '', 1)! == .again
	assert d.outcome(value.new_error('KeyError', 'a'), true, '', 1)! == .failure
	d.error_ = ''
	assert d.outcome(none, true, '', 1)! == .again
	d.outcome(value.new_error('KeyboardInterrupt', ''), true, '', 1) or {
		assert value.error_name(err) == 'KeyboardInterrupt'
		return
	}
	assert false
}
