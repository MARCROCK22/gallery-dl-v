// Copyright 2014-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Downloader module for http:// and https:// URLs
module downloader

import math
import os
import time
import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.hooks
import gallery_dl.http
import gallery_dl.interrupt
import gallery_dl.output
import gallery_dl.path
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value }

const default_chunk_size = 32768
const max_chunk_size = 1 << 30

@[heap]
pub struct HttpDownloader {
	DownloaderBase
pub mut:
	downloading      bool
	adjust_extension bool
	chunk_size       Value
	metadata         Value // the key for the HTTP headers
	progress         ?f64
	validate         bool
	validate_html    bool
	headers          Value
	minsize          i64
	maxsize          i64
	retries          f64
	retry_codes      Value
	timeout          Value
	verify           Value
	mtime            bool
	rate             util.Selection
	interval_retry   util.Backoff
	interval_429     util.Backoff
	consume_content  bool
mut:
	response &http.Response = unsafe { nil } // the one that is not closed yet
}

fn new_http_downloader(mut job hooks.Job) !Downloader {
	extr := job.extractor
	mut d := &HttpDownloader{
		DownloaderBase: new_base('http', mut job)!
	}

	d.adjust_extension = d.config('adjust-extensions', value.v(true)).truthy()
	d.chunk_size = d.config('chunk-size', value.v(default_chunk_size))
	d.metadata = extr.config('http-metadata')
	progress := d.config('progress', value.v(3.0))
	d.validate = d.config('validate', value.v(true)).truthy()
	d.validate_html = d.config('validate-html', value.v(true)).truthy()
	d.headers = d.config('headers')
	minsize := d.config('filesize-min')
	maxsize := d.config('filesize-max')
	d.retries = number(d.config('retries', if extr.retries == max_i64 {
		value.v(-1)
	} else {
		value.v(extr.retries)
	}), 'int')!
	d.timeout = d.config('timeout', extr.timeout)
	d.verify = d.config('verify', extr.verify)
	d.mtime = d.config('mtime', value.v(true)).truthy()
	rate := d.config('rate')
	retry_codes := d.config('retry-codes')
	interval_429 := d.config('sleep-429')
	interval_retry := d.config('sleep-retries')

	// Without it, the underlying TCP connection is reset, and therefore
	// if the program makes another request to the same domain,
	// a new connection (either TLS or plain TCP) must be made
	d.consume_content = d.config('consume-content', value.v(false)).truthy()

	if d.retries < 0 {
		d.retries = math.inf(1)
	}
	if minsize.truthy() {
		d.minsize = text.parse_bytes(minsize)
		if d.minsize == 0 {
			d.log.warning('Invalid minimum file size (${minsize.repr()})')
		}
	}
	if maxsize.truthy() {
		d.maxsize = text.parse_bytes(maxsize)
		if d.maxsize == 0 {
			d.log.warning('Invalid maximum file size (${maxsize.repr()})')
		}
	}
	if d.chunk_size.is_str() {
		mut chunk_size := text.parse_bytes(d.chunk_size)
		if chunk_size == 0 {
			d.log.warning('Invalid chunk size (${d.chunk_size.repr()})')
			chunk_size = default_chunk_size
		}
		d.chunk_size = value.v(chunk_size)
	}
	if rate.truthy() {
		func := util.build_selection_func(rate, bytes: true)!
		rmax := i64(func.upper or { func.lower })
		if rmax != 0 {
			if f64(rmax) < number(d.chunk_size, 'int', true)! {
				// reduce chunk_size to allow for one iteration each second
				d.chunk_size = value.v(rmax)
			}
			d.rate = func
		} else {
			d.log.warning('Invalid rate limit (${rate.repr()})')
		}
	}
	if !progress.is_none() {
		d.progress = math.max(number(progress, 'float')!, 0.0)
	}
	d.interval_retry = extr.interval_retry
	if !interval_retry.is_none() && !interval_retry.truthy() {
		// upstream has None here, and fails when it calls it
		d.interval_retry = util.no_wait
	} else if !interval_retry.is_none() {
		d.interval_retry = util.build_duration_func_ex(interval_retry) or {
			d.log.error("Invalid 'sleep-retries' value: '${interval_retry}' (${exception.name(err)}: ${err.msg()})")
			extr.interval_retry
		}
	}
	d.interval_429 = extr.interval_429
	if !interval_429.is_none() {
		d.interval_429 = util.build_duration_func_ex(interval_429) or {
			d.log.error("Invalid 'sleep-429' value: '${interval_429}' (${exception.name(err)}: ${err.msg()})")
			extr.interval_429
		}
	}
	if retry_codes.is_none() {
		mut codes := extr.retry_codes.clone()
		if d.interval_429.set && 429 !in codes {
			codes << 429
		}
		d.retry_codes = value.list(codes.map(value.v(it)))
	} else {
		d.retry_codes = retry_codes
	}
	return d
}

// number is an option that Python compares with a number of the given type, which can be on the left
// side.
fn number(x Value, typ string, left ...bool) !f64 {
	if !x.is_number() {
		types := if left.len > 0 { [typ, x.type_name()] } else { [x.type_name(), typ] }
		return value.new_error('TypeError', "'<' not supported between instances of '${types[0]}' and '${types[1]}'")
	}
	return x.to_f64()!
}

// chunk is the size of the pieces in which files are read. With None or a negative number, Python
// reads a file as a whole, which gives the same file.
fn (d &HttpDownloader) chunk() !int {
	if !d.chunk_size.is_none() && !d.chunk_size.is_int() {
		return value.new_error('TypeError', "chunk_size must be an int, it is instead a <class '${d.chunk_size.type_name()}'>.")
	}
	size := d.chunk_size.int()
	return if size <= 0 {
		default_chunk_size
	} else if size > max_chunk_size {
		max_chunk_size
	} else {
		int(size)
	}
}

pub fn (mut d HttpDownloader) download(url string, mut pathfmt path.PathFormat) !bool {
	defer {
		d.forget_response()
		// remove file from incomplete downloads
		if d.downloading && !d.part {
			util.remove_file(pathfmt.temppath)
		}
	}
	return d.download_impl(url, mut pathfmt) or {
		if err is exception.Exit || value.error_name(err) == 'KeyboardInterrupt' {
			return err
		}
		if d.downloading {
			output.stderr_write('\n')!
		}
		d.log.traceback(err)
		return err
	}
}

// forget_response ends a response that nothing refers to anymore.
fn (mut d HttpDownloader) forget_response() {
	if !isnil(d.response) {
		d.response.abandon()
		d.response = unsafe { nil }
	}
}

fn (mut d HttpDownloader) download_impl(first_url string, mut pathfmt path.PathFormat) !bool {
	mut url := first_url
	mut tries := 0
	mut code := 0
	mut msg := ''

	mut metadata := d.metadata
	kwdict := pathfmt.kwdict
	expected_status := kwdict.get_or('_http_expected_status', value.new_list())
	adjust_extension := kwdict.get_or('_http_adjust_extension', d.adjust_extension).truthy()

	if d.part && !metadata.truthy() {
		pathfmt.part_enable(d.partdir)!
	}

	for {
		if flagged()! {
			return true
		}

		if tries > 0 {
			if !isnil(d.response) && d.response.ok() {
				// bool(response) is False for an error, which is only forgotten
				d.release_conn()!
			}
			d.forget_response()

			d.log.warning('${msg} (${tries}/${count(d.retries + 1)})')
			if tries > d.retries {
				return false
			}

			mut seconds := if d.interval_retry.set {
				d.interval_retry.get(tries)
			} else {
				f64(tries)
			}
			mut reason := 'retry'
			if code == 429 && d.interval_429.set {
				seconds = math.max(d.interval_429.get(tries), seconds)
				reason = '429 Too Many Requests'
			}
			if seconds > 0 {
				d.log.debug('Sleeping ${seconds:.2f} seconds (${reason})')
				dt.sleep(seconds)
				interrupt.check()!
			}
			code = 0
		}

		tries++
		mut file_header := []u8{}

		// collect HTTP headers
		mut headers := http.new_headers({
			'Accept': '*/*'
		})
		//   file-specific headers
		update_headers(mut headers, kwdict.get('_http_headers'))!
		//   general headers
		update_headers(mut headers, d.headers)!
		//   partial content
		file_size := pathfmt.part_size()
		if file_size > 0 {
			headers.set('Range', 'bytes=${file_size}-')
		}

		// connect to (remote) source
		d.forget_response()
		mut response := d.session.request(kwdict.get_or('_http_method', 'GET').str(), url,
			stream:  true
			headers: headers
			data:    kwdict.get('_http_data')
			timeout: d.timeout
			proxies: d.proxies
			verify:  d.verify
		) or {
			if err is http.HttpError {
				if err.is_connection_error() {
					msg = err.msg()
					if err.cause != '' {
						pre, _, rest := text.partition(err.reason, ':')
						msg = '${err.cause}: ${text.lstrip(if rest != '' { rest } else { pre })}'
					}
					continue
				}
				if err.is_timeout() {
					msg = err.msg()
					continue
				}
			}
			d.log.warning(err.msg())
			return false
		}
		d.response = response

		// check response
		mut offset := i64(0)
		mut content_length := ''
		code = response.status
		if code == 200 || contains(expected_status, code)! { // OK
			content_length = response.headers.get_or('Content-Length', '')
		} else if code == 206 { // Partial Content
			offset = file_size
			content_range := response.headers.get('Content-Range') or {
				return value.new_error('KeyError', "'content-range'")
			}
			_, _, content_length = text.rpartition(content_range, '/')
		} else if code == 416 && file_size > 0 { // Range Not Satisfiable
			d.consume(response)!
			break
		} else {
			msg = "'${code} ${response.reason}' for '${url}'"

			challenge := util.detect_challenge(mut response)!
			if challenge != '' {
				d.log.warning(challenge)
			}

			if contains(d.retry_codes, code)! || (500 <= code && code < 600) {
				continue
			}
			retry := kwdict.get('_http_retry')
			if retry.truthy() && retry.call(value.object(response))!.truthy() {
				continue
			}
			d.release_conn()!
			d.log.warning(msg)
			return false
		}

		// check for invalid responses
		validate := kwdict.get('_http_validate')
		if d.validate && !validate.is_none() {
			result := validate.call(value.object(response)) or {
				d.release_conn()!
				return err
			}
			if result.is_str() {
				url = result.s
				tries--
				continue
			}
			if !result.truthy() {
				d.release_conn()!
				d.log.warning('Invalid response')
				return false
			}
		}
		if d.validate_html
			&& response.headers.get_or('content-type', '').starts_with('text/html')
			&& pathfmt.extension !in ['html', 'htm'] {
			if response.history.len > 0 {
				d.log.warning("HTTP redirect to '${response.url}'")
			} else {
				d.log.warning('HTML response')
			}
			return false
		}

		// check file size
		size := text.parse_int(content_length, -1)
		if size == 0 {
			d.release_conn()!
			d.log.warning('Empty file')
			return false
		}
		if size > 0 {
			if d.minsize != 0 && size < d.minsize {
				d.release_conn()!
				d.log.warning('File size smaller than allowed minimum (${size} < ${d.minsize})')
				pathfmt.temppath = ''
				return true
			}
			if d.maxsize != 0 && size > d.maxsize {
				d.release_conn()!
				d.log.warning('File size larger than allowed maximum (${size} > ${d.maxsize})')
				pathfmt.temppath = ''
				return true
			}
		}

		mut build_path := false

		// set missing filename extension from MIME type
		if pathfmt.extension == '' {
			pathfmt.set_extension(d.find_extension(response))
			build_path = true
		}

		// set metadata from HTTP headers
		if metadata.truthy() {
			kwdict.set_key(metadata, util.extract_headers(response))!
			build_path = true
		}

		// build and check file path
		if build_path {
			pathfmt.build_path()!
			if pathfmt.exists()! {
				pathfmt.temppath = ''
				// release the connection back to pool by explicitly
				// calling .close()
				// see https://requests.readthedocs.io/en/latest/user
				// /advanced/#body-content-workflow
				// when the image size is on the order of megabytes,
				// re-establishing a TLS connection will typically be faster
				// than consuming the whole response
				d.response.close()
				return true
			}
			if d.part && metadata.truthy() {
				pathfmt.part_enable(d.partdir)!
			}
			metadata = value.none_
		}

		chunk_size := d.chunk()!

		validate_sig := kwdict.get('_http_signature')
		validate_ext := adjust_extension && pathfmt.extension in signature_checks

		// check filename extension against file header
		if offset == 0 && (validate_ext || validate_sig.truthy()) {
			file_header = response.first_content(if response.chunked { chunk_size } else { 16 }) or {
				if err !is http.HttpError {
					return err
				}
				msg = err.msg()
				continue
			}
			if validate_sig.truthy() {
				result := validate_sig.call(value.bytes(file_header))!
				if !result.is_bool() || !result.truthy() {
					d.release_conn()!
					d.log.warning(result.or_(value.v('Invalid file signature bytes')).str())
					return false
				}
			}
			if validate_ext {
				adjusted := d.adjust_file_extension(mut pathfmt, file_header)!
				if adjusted == .html {
					return false
				}
				if adjusted == .changed && pathfmt.exists()! {
					pathfmt.temppath = ''
					d.response.close()
					return true
				}
			}
		}

		// set open mode
		mut mode := 'r+b'
		if offset == 0 {
			mode = 'w+b'
			if file_size > 0 {
				d.log.debug('Unable to resume partial download')
			}
		} else {
			d.log.debug('Resuming download at byte ${offset}')
		}

		// download content
		d.downloading = true
		mut fp, opened := open(pathfmt, mode)!
		if !opened {
			// '.part' file no longer exists
			break
		}
		if file_header.len == 0 && offset > 0 && adjust_extension
			&& pathfmt.extension in signature_checks {
			mut header := []u8{len: 16}
			n := fp.read(mut header) or { 0 }
			adjusted := d.adjust_file_extension(mut pathfmt, header[..n]) or {
				fp.close()
				return err
			}
			if adjusted == .html {
				fp.close()
				return false
			}
		}
		fsize, received := d.write_content(mut fp, pathfmt.path, file_header, size, offset) or {
			fp.close()
			if err is http.HttpError {
				msg = err.msg()
				output.stderr_write('\n')!
				continue
			}
			if exception.is_a(err, .stop) {
				d.response.close()
				return false
			}
			if exception.is_a(err, .control) {
				d.response.close()
			}
			return err
		}
		fp.close()

		// check file size
		if size < 0 {
			// upstream does not count the first bytes, which it has used to check the signature: a small
			// file of unknown size fails, too
			if received == 0 {
				msg = 'No data received'
				output.stderr_write('\n')!
				continue
			}
		} else if fsize < size {
			segmented := kwdict.get('_http_segmented')
			if (segmented.is_bool() && segmented.truthy()) || segmented == value.v(fsize) {
				tries--
				msg = 'Resuming segmented download'
				output.stdout_write('\r')!
			} else {
				msg = 'file size mismatch (${fsize} < ${size})'
				output.stderr_write('\n')!
			}
			continue
		}

		break
	}

	d.downloading = false
	mut mtime := value.none_
	if d.mtime {
		if kwdict.has('_http_lastmodified') {
			mtime = kwdict.get('_http_lastmodified')
		} else if last_modified := d.response.headers.get('Last-Modified') {
			mtime = value.v(last_modified)
		}
	}
	kwdict.set('_mtime_http', mtime)

	return true
}

// flagged does what the flag for downloads says, if it is set. That is an error, unless there was a
// pause: then it returns true, and the file is left as it is, as upstream does. It also returns what a
// Ctrl+C or the actions of a log message have raised.
pub fn flagged() !bool {
	interrupt.check()!
	mut flags := util.flags()
	if flags.download.is_none() {
		return false
	}
	flags.process('download')!
	return true
}

// count is a number of tries: an integer, or 'inf'.
fn count(n f64) string {
	return if n == math.trunc(n) && !math.is_inf(n, 0) { i64(n).str() } else { value.float_repr(n) }
}

// contains is Python's `code in codes`.
fn contains(codes Value, code int) !bool {
	if codes.kind !in [.list, .tuple, .set, .dict] {
		return value.new_error('TypeError', if codes.is_str() {
			"'in <string>' requires string as left operand, not int"
		} else {
			"argument of type '${codes.type_name()}' is not iterable"
		})
	}
	return codes.contains(code)
}

// update_headers is `headers.update(x)`, with a dict or pairs of keys and values.
fn update_headers(mut headers http.Headers, x Value) ! {
	if !x.truthy() {
		return
	}
	if x.is_dict() {
		headers.update(http.HeaderMap(x).headers())
		return
	}
	mut pairs := value.new_dict()
	for i, pair in x.iter()! {
		items := pair.iter() or {
			return value.new_error('TypeError', 'cannot convert dictionary update sequence element #${i} to a sequence')
		}
		if items.len != 2 {
			return value.new_error('ValueError', 'dictionary update sequence element #${i} has length ${items.len}; 2 is required')
		}
		pairs.set(items[0].str(), items[1])
	}
	headers.update(http.HeaderMap(pairs).headers())
}

// release_conn lets go of the connection of a response that is not wanted.
fn (mut d HttpDownloader) release_conn() ! {
	if d.consume_content {
		d.consume(d.response)!
	} else {
		d.response.close()
	}
}

// consume releases the connection back to the pool by consuming the response body.
fn (mut d HttpDownloader) consume(response &http.Response) ! {
	response.iter_content(d.chunk()!, fn (data []u8) ! {}) or {
		if err !is http.HttpError {
			return err
		}
		output.stderr_write('\n')!
		d.log.debug('Unable to consume response body (${exception.name(err)}: ${err.msg()}); closing the connection anyway')
		response.close()
	}
}

// Transfer is the state of a download in progress.
@[heap]
struct Transfer {
	rate        ?f64
	bytes_total i64 // -1 if it is not known
	bytes_start i64
	time_start  u64 = time.sys_mono_now()
mut:
	fp               os.File
	bytes_downloaded i64
}

// write_content writes the header and the rest of a file from an offset on, and returns the size that
// the file has then, and how many bytes came after the header.
fn (mut d HttpDownloader) write_content(mut fp os.File, name string, file_header []u8, size i64, offset i64) !(i64, i64) {
	d.out.start(name)!
	mut start := offset
	if file_header.len > 0 {
		write(mut fp, file_header)!
		start += file_header.len
	} else if offset > 0 {
		fp.seek(offset, .start)!
	}
	mut t := &Transfer{
		fp:          fp
		rate:        if d.rate.set { ?f64(d.rate.get()) } else { ?f64(none) }
		bytes_total: size
		bytes_start: start
	}
	d.response.iter_content(d.chunk()!, fn [mut d, mut t] (data []u8) ! {
		if flagged()! {
			return value.stop_iteration()
		}
		d.receive(mut t, data)!
	}) or { value.stopped(err)! }
	return start + t.bytes_downloaded, t.bytes_downloaded
}

// receive writes a piece of a file, shows the progress, and waits if it came too fast.
fn (mut d HttpDownloader) receive(mut t Transfer, data []u8) ! {
	time_elapsed := f64(time.sys_mono_now() - t.time_start) / 1e9
	t.bytes_downloaded += data.len

	write(mut t.fp, data)!

	if progress := d.progress {
		if time_elapsed > progress {
			d.out.progress(t.bytes_total, t.bytes_start + t.bytes_downloaded, i64(f64(t.bytes_downloaded) / time_elapsed))!
		}
	}

	if rate := t.rate {
		if rate == 0 {
			return value.new_error('ZeroDivisionError', 'division by zero')
		}
		time_expected := f64(t.bytes_downloaded) / rate
		if time_expected > time_elapsed {
			dt.sleep(time_expected - time_elapsed)
		}
	}
}

// find_extension gets the filename extension from the MIME type.
fn (d &HttpDownloader) find_extension(response &http.Response) string {
	mut mtype := response.headers.get_or('Content-Type', 'image/jpeg').all_before(';').to_lower()

	if !mtype.contains('/') {
		mtype = 'image/' + mtype
	}

	if ext := mime_types[mtype] {
		return ext
	}

	if ext := guess_extension(mtype) {
		return ext
	}

	d.log.warning("Unknown MIME type '${mtype}'")
	return 'bin'
}

enum Adjusted {
	unchanged
	changed
	html // the file is a page
}

// adjust_file_extension checks the filename extension against the file header.
fn (d &HttpDownloader) adjust_file_extension(mut pathfmt path.PathFormat, file_header []u8) !Adjusted {
	if signature_matches(pathfmt.extension, file_header) {
		return .unchanged
	}
	for ext in signature_checks {
		if signature_matches(ext, file_header) {
			if ext == 'html' {
				d.log.warning('HTML response')
				return .html
			}
			d.log.debug("Adjusting filename extension of '${pathfmt.filename}' to '${ext}'")
			pathfmt.set_extension(ext)
			pathfmt.build_path()!
			return .changed
		}
	}
	d.log.debug("Unable to determine correct filename extension of '${pathfmt.filename}'")
	return .unchanged
}

pub const mime_types = {
	'image/jpeg':                    'jpg'
	'image/jpg':                     'jpg'
	'image/png':                     'png'
	'image/gif':                     'gif'
	'image/bmp':                     'bmp'
	'image/x-bmp':                   'bmp'
	'image/x-ms-bmp':                'bmp'
	'image/webp':                    'webp'
	'image/avif':                    'avif'
	'image/heic':                    'heic'
	'image/heif':                    'heif'
	'image/svg+xml':                 'svg'
	'image/ico':                     'ico'
	'image/icon':                    'ico'
	'image/x-icon':                  'ico'
	'image/vnd.microsoft.icon':      'ico'
	'image/x-photoshop':             'psd'
	'application/x-photoshop':       'psd'
	'image/vnd.adobe.photoshop':     'psd'
	'video/webm':                    'webm'
	'video/ogg':                     'ogg'
	'video/mp4':                     'mp4'
	'video/m4v':                     'm4v'
	'video/x-m4v':                   'm4v'
	'video/quicktime':               'mov'
	'audio/wav':                     'wav'
	'audio/x-wav':                   'wav'
	'audio/webm':                    'webm'
	'audio/ogg':                     'ogg'
	'audio/mpeg':                    'mp3'
	'audio/aac':                     'aac'
	'audio/x-aac':                   'aac'
	'application/vnd.apple.mpegurl': 'm3u8'
	'application/x-mpegurl':         'm3u8'
	'application/dash+xml':          'mpd'
	'application/zip':               'zip'
	'application/x-zip':             'zip'
	'application/x-zip-compressed':  'zip'
	'application/rar':               'rar'
	'application/x-rar':             'rar'
	'application/x-rar-compressed':  'rar'
	'application/x-7z-compressed':   '7z'
	'application/pdf':               'pdf'
	'application/x-pdf':             'pdf'
	'application/x-shockwave-flash': 'swf'
	'text/html':                     'html'
	'application/ogg':               'ogg'
	// https://www.iana.org/assignments/media-types/model/obj
	'model/obj':                     'obj'
	'application/octet-stream':      'bin'
}

// signature_checks are the extensions whose files have a signature, in the order in which they are
// tried.
const signature_checks = ['jpg', 'png', 'gif', 'bmp', 'webp', 'avif', 'heic', 'svg', 'ico', 'cur',
	'psd', 'mp4', 'm4v', 'mov', 'webm', 'ogg', 'wav', 'mp3', 'aac', 'm3u8', 'mpd', 'zip', 'rar',
	'7z', 'pdf', 'swf', 'html', 'htm', 'blend', 'obj', 'clip', 'bin']

// signature_matches tells whether the first bytes of a file are those of its extension.
// https://en.wikipedia.org/wiki/List_of_file_signatures
fn signature_matches(ext string, s []u8) bool {
	return match ext {
		'jpg' {
			has_at(s, 0, '\xFF\xD8\xFF')
		}
		'png' {
			has_at(s, 0, '\x89PNG\r\n\x1A\n')
		}
		'gif' {
			has_at(s, 0, 'GIF87a', 'GIF89a')
		}
		'bmp' {
			has_at(s, 0, 'BM')
		}
		'webp' {
			has_at(s, 0, 'RIFF') && has_at(s, 8, 'WEBP')
		}
		'avif' {
			has_at(s, 4, 'ftypavif', 'ftypavis')
		}
		'heic' {
			has_at(s, 4, 'ftyphe') && has_at(s, 10, 'ic', 'im', 'is', 'ix', 'vc', 'vm', 'vs')
		}
		'svg' {
			has_at(s, 0, '<?xml')
		}
		'ico' {
			has_at(s, 0, '\x00\x00\x01\x00')
		}
		'cur' {
			has_at(s, 0, '\x00\x00\x02\x00')
		}
		'psd' {
			has_at(s, 0, '8BPS')
		}
		'mp4' {
			has_at(s, 4, 'ftyp') && has_at(s, 8, 'mp4', 'avc', 'iso')
		}
		'm4v' {
			has_at(s, 4, 'ftypM4V')
		}
		'mov' {
			has_at(s, 4, 'ftypqt  ')
		}
		'webm' {
			has_at(s, 0, '\x1A\x45\xDF\xA3')
		}
		'ogg' {
			has_at(s, 0, 'OggS')
		}
		'wav' {
			has_at(s, 0, 'RIFF') && has_at(s, 8, 'WAVE')
		}
		'mp3' {
			has_at(s, 0, 'ID3', '\xFF\xFB', '\xFF\xF3', '\xFF\xF2')
		}
		'aac' {
			has_at(s, 0, '\xFF\xF9', '\xFF\xF1')
		}
		'm3u8' {
			has_at(s, 0, '#EXTM3U')
		}
		'mpd' {
			s.bytestr().contains('<MPD')
		}
		'zip' {
			has_at(s, 0, 'PK\x03\x04', 'PK\x05\x06', 'PK\x07\x08')
		}
		'rar' {
			has_at(s, 0, 'Rar!\x1A\x07')
		}
		'7z' {
			has_at(s, 0, '\x37\x7A\xBC\xAF\x27\x1C')
		}
		'pdf' {
			has_at(s, 0, '%PDF-')
		}
		'swf' {
			has_at(s, 0, 'CWS', 'FWS')
		}
		'html', 'htm' {
			start := s.bytestr().trim_left(' \t\n\r\v\f')
			start != '' && '<!doctype html'.starts_with(start#[..14].to_lower_ascii())
		}
		'blend' {
			has_at(s, 0, 'BLENDER')
		}
		// unfortunately the Wavefront .obj format doesn't have a signature,
		// so we check for the existence of Blender's comment
		'obj' {
			has_at(s, 0, '# Blender v')
		}
		// Celsys Clip Studio Paint format
		// https://github.com/rasensuihei/cliputils/blob/master/README.md
		'clip' {
			has_at(s, 0, 'CSFCHUNK')
		}
		// check 'bin' files against all other file signatures
		else {
			false
		}
	}
}

// has_at tells whether one of the texts is at a position of the data.
fn has_at(s []u8, pos int, texts ...string) bool {
	for t in texts {
		if s.len >= pos + t.len && unsafe { vmemcmp(&u8(s.data) + pos, t.str, t.len) } == 0 {
			return true
		}
	}
	return false
}
