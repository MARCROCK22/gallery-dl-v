module zipfile

import compress.bzip2
import compress.deflate
import dl
import gallery_dl.value

// zlib, libbz2 and liblzma are loaded when they are needed, and work on a file piece by piece. Without
// the first two, the functions of V do the same with all the data at once. There is no other LZMA.

const zlib_names = $if windows {
	[]string{}
} $else $if macos {
	['libz.1.dylib', '/usr/lib/libz.1.dylib']
} $else {
	['libz.so.1', 'libz.so']
}

const bz2_names = $if windows {
	[]string{}
} $else $if macos {
	['libbz2.1.0.dylib', '/usr/lib/libbz2.1.0.dylib']
} $else {
	['libbz2.so.1.0', 'libbz2.so.1', 'libbz2.so']
}

const lzma_names = $if windows {
	['liblzma.dll', 'liblzma-5.dll']
} $else $if macos {
	['liblzma.5.dylib', '/opt/homebrew/lib/liblzma.5.dylib', '/usr/local/lib/liblzma.5.dylib']
} $else {
	['liblzma.so.5', 'liblzma.so']
}

type Zfunc = fn (strm voidptr, flush i32) i32

type Zinit = fn (strm voidptr, level i32, method i32, window_bits i32, mem_level i32, strategy i32, version &char, size i32) i32

type ZinflateInit = fn (strm voidptr, window_bits i32, version &char, size i32) i32

type StreamFunc = fn (strm voidptr) i32

type StreamEnd = fn (strm voidptr)

type Bzinit = fn (strm voidptr, block_size i32, verbosity i32, work_factor i32) i32

type BzDecompressInit = fn (strm voidptr, verbosity i32, small i32) i32

type LzmaInit = fn (strm voidptr, filters voidptr) i32

type LzmaPreset = fn (options voidptr, preset u32) u8

type LzmaPropsEncode = fn (filter voidptr, props &u8) i32

type LzmaPropsDecode = fn (filter voidptr, allocator voidptr, props &u8, size uint) i32

@[heap]
struct Zlib {
	deflate_init Zinit        = unsafe { nil }
	deflate      Zfunc        = unsafe { nil }
	deflate_end  StreamFunc   = unsafe { nil }
	inflate_init ZinflateInit = unsafe { nil }
	inflate      Zfunc        = unsafe { nil }
	inflate_end  StreamFunc   = unsafe { nil }
}

@[heap]
struct Bz2 {
	compress_init   Bzinit           = unsafe { nil }
	compress        Zfunc            = unsafe { nil }
	compress_end    StreamFunc       = unsafe { nil }
	decompress_init BzDecompressInit = unsafe { nil }
	decompress      StreamFunc       = unsafe { nil }
	decompress_end  StreamFunc       = unsafe { nil }
}

@[heap]
struct Lzma {
	raw_encoder  LzmaInit        = unsafe { nil }
	raw_decoder  LzmaInit        = unsafe { nil }
	code         Zfunc           = unsafe { nil }
	end          StreamEnd       = unsafe { nil }
	preset       LzmaPreset      = unsafe { nil }
	props_encode LzmaPropsEncode = unsafe { nil }
	props_decode LzmaPropsDecode = unsafe { nil }
}

// Libraries are the libraries that were loaded; nil for those that were not found.
@[heap]
struct Libraries {
mut:
	loaded bool
	zlib   &Zlib = unsafe { nil }
	bz2    &Bz2  = unsafe { nil }
	lzma   &Lzma = unsafe { nil }
}

const the_libraries = &Libraries{}

fn libraries() &Libraries {
	mut l := unsafe { the_libraries }
	if !l.loaded {
		l.loaded = true
		l.zlib = load_zlib() or { unsafe { nil } }
		l.bz2 = load_bz2() or { unsafe { nil } }
		l.lzma = load_lzma() or { unsafe { nil } }
	}
	return l
}

fn load(names []string) !voidptr {
	for name in names {
		lib := dl.open(name, dl.rtld_now)
		if !isnil(lib) {
			return lib
		}
	}
	return error('not found')
}

fn load_zlib() !&Zlib {
	lib := load(zlib_names)!
	return &Zlib{
		deflate_init: Zinit(dl.sym_opt(lib, 'deflateInit2_')!)
		deflate:      Zfunc(dl.sym_opt(lib, 'deflate')!)
		deflate_end:  StreamFunc(dl.sym_opt(lib, 'deflateEnd')!)
		inflate_init: ZinflateInit(dl.sym_opt(lib, 'inflateInit2_')!)
		inflate:      Zfunc(dl.sym_opt(lib, 'inflate')!)
		inflate_end:  StreamFunc(dl.sym_opt(lib, 'inflateEnd')!)
	}
}

fn load_bz2() !&Bz2 {
	lib := load(bz2_names)!
	return &Bz2{
		compress_init:   Bzinit(dl.sym_opt(lib, 'BZ2_bzCompressInit')!)
		compress:        Zfunc(dl.sym_opt(lib, 'BZ2_bzCompress')!)
		compress_end:    StreamFunc(dl.sym_opt(lib, 'BZ2_bzCompressEnd')!)
		decompress_init: BzDecompressInit(dl.sym_opt(lib, 'BZ2_bzDecompressInit')!)
		decompress:      StreamFunc(dl.sym_opt(lib, 'BZ2_bzDecompress')!)
		decompress_end:  StreamFunc(dl.sym_opt(lib, 'BZ2_bzDecompressEnd')!)
	}
}

fn load_lzma() !&Lzma {
	lib := load(lzma_names)!
	return &Lzma{
		raw_encoder:  LzmaInit(dl.sym_opt(lib, 'lzma_raw_encoder')!)
		raw_decoder:  LzmaInit(dl.sym_opt(lib, 'lzma_raw_decoder')!)
		code:         Zfunc(dl.sym_opt(lib, 'lzma_code')!)
		end:          StreamEnd(dl.sym_opt(lib, 'lzma_end')!)
		preset:       LzmaPreset(dl.sym_opt(lib, 'lzma_lzma_preset')!)
		props_encode: LzmaPropsEncode(dl.sym_opt(lib, 'lzma_properties_encode')!)
		props_decode: LzmaPropsDecode(dl.sym_opt(lib, 'lzma_properties_decode')!)
	}
}

// --------------------------------------------------------------------

// Codec compresses or decompresses the data of a file.
interface Codec {
	// ended tells whether decompressed data is complete
	ended() bool
mut:
	update(data []u8) ![]u8
	finish() ![]u8
	close()
}

// Step is what a call of a library has done.
struct Step {
	used int
	made int
	end  bool
}

// Engine is a stream of a library.
interface Engine {
mut:
	step(src []u8, mut dst []u8, finish bool) !Step
	end()
}

const buffer_size = 65536

// Stream is the Codec that works piece by piece.
struct Stream {
mut:
	engine Engine
	eof    bool
	closed bool
}

fn (s &Stream) ended() bool {
	return s.eof
}

fn (mut s Stream) update(data []u8) ![]u8 {
	mut out := []u8{}
	mut buf := []u8{len: buffer_size}
	mut pos := 0
	for pos < data.len && !s.eof {
		step := s.engine.step(data[pos..], mut buf, false)!
		pos += step.used
		out << buf[..step.made]
		s.eof = step.end
	}
	return out
}

fn (mut s Stream) finish() ![]u8 {
	mut out := []u8{}
	mut buf := []u8{len: buffer_size}
	for !s.eof {
		step := s.engine.step([]u8{}, mut buf, true)!
		out << buf[..step.made]
		s.eof = step.end
		if step.made == 0 {
			break
		}
	}
	return out
}

fn (mut s Stream) close() {
	if !s.closed {
		s.closed = true
		s.engine.end()
	}
}

// Whole is the Codec that needs all the data.
struct Whole {
	func fn (data []u8) ![]u8 = unsafe { nil }
mut:
	data []u8
}

fn (w &Whole) ended() bool {
	return false
}

fn (mut w Whole) update(data []u8) ![]u8 {
	w.data << data
	return []u8{}
}

fn (mut w Whole) finish() ![]u8 {
	return w.func(w.data)!
}

fn (mut w Whole) close() {}

// --------------------------------------------------------------------
// zlib

struct ZStream {
mut:
	next_in   &u8 = unsafe { nil }
	avail_in  u32
	total_in  uint
	next_out  &u8 = unsafe { nil }
	avail_out u32
	total_out uint
	msg       &char   = unsafe { nil }
	state     voidptr = unsafe { nil }
	zalloc    voidptr = unsafe { nil }
	zfree     voidptr = unsafe { nil }
	opaque    voidptr = unsafe { nil }
	data_type i32
	adler     uint
	reserved  uint
}

@[heap]
struct ZlibEngine {
	lib      &Zlib = unsafe { nil }
	compress bool
mut:
	s ZStream
}

fn new_zlib_engine(lib &Zlib, compress bool) !&ZlibEngine {
	mut e := &ZlibEngine{
		lib:      lib
		compress: compress
	}
	code := if compress {
		lib.deflate_init(&e.s, -1, 8, -15, 8, 0, c'1.2.11', i32(sizeof(ZStream)))
	} else {
		lib.inflate_init(&e.s, -15, c'1.2.11', i32(sizeof(ZStream)))
	}
	if code != 0 {
		return e.error(code, if compress {
			'while creating compression object'
		} else {
			'while creating decompression object'
		})
	}
	return e
}

fn (e &ZlibEngine) error(code i32, doing string) IError {
	mut message := 'Error ${code} ${doing}'
	if !isnil(e.s.msg) {
		message += ': ' + unsafe { cstring_to_vstring(e.s.msg) }
	}
	return value.new_error('error', message)
}

fn (mut e ZlibEngine) step(src []u8, mut dst []u8, finish bool) !Step {
	e.s.next_in = unsafe { &u8(src.data) }
	e.s.avail_in = u32(src.len)
	e.s.next_out = unsafe { &u8(dst.data) }
	e.s.avail_out = u32(dst.len)
	// Z_FINISH, Z_NO_FLUSH, Z_SYNC_FLUSH
	code := if e.compress {
		e.lib.deflate(&e.s, if finish { 4 } else { 0 })
	} else {
		e.lib.inflate(&e.s, 2)
	}
	// Z_OK, Z_STREAM_END, Z_BUF_ERROR
	if code !in [i32(0), 1, -5] {
		return e.error(code, if e.compress {
			'while compressing data'
		} else {
			'while decompressing data'
		})
	}
	return Step{
		used: src.len - int(e.s.avail_in)
		made: dst.len - int(e.s.avail_out)
		end:  code == 1
	}
}

fn (mut e ZlibEngine) end() {
	if e.compress {
		e.lib.deflate_end(&e.s)
	} else {
		e.lib.inflate_end(&e.s)
	}
}

// --------------------------------------------------------------------
// libbz2

struct BzStream {
mut:
	next_in        &u8 = unsafe { nil }
	avail_in       u32
	total_in_lo32  u32
	total_in_hi32  u32
	next_out       &u8 = unsafe { nil }
	avail_out      u32
	total_out_lo32 u32
	total_out_hi32 u32
	state          voidptr = unsafe { nil }
	bzalloc        voidptr = unsafe { nil }
	bzfree         voidptr = unsafe { nil }
	opaque         voidptr = unsafe { nil }
}

@[heap]
struct Bz2Engine {
	lib      &Bz2 = unsafe { nil }
	compress bool
mut:
	s BzStream
}

fn new_bz2_engine(lib &Bz2, compress bool) !&Bz2Engine {
	mut e := &Bz2Engine{
		lib:      lib
		compress: compress
	}
	code := if compress {
		lib.compress_init(&e.s, 9, 0, 0)
	} else {
		lib.decompress_init(&e.s, 0, 0)
	}
	if code != 0 {
		return bz2_error(code)
	}
	return e
}

fn bz2_error(code i32) IError {
	return match code {
		-3 { value.new_error('MemoryError', '') }
		-4, -5 { value.new_error('OSError', 'Invalid data stream') }
		else { value.new_error('SystemError', 'Unrecognized error from libbzip2: ${code}') }
	}
}

fn (mut e Bz2Engine) step(src []u8, mut dst []u8, finish bool) !Step {
	e.s.next_in = unsafe { &u8(src.data) }
	e.s.avail_in = u32(src.len)
	e.s.next_out = unsafe { &u8(dst.data) }
	e.s.avail_out = u32(dst.len)
	// BZ_FINISH, BZ_RUN
	code := if e.compress {
		e.lib.compress(&e.s, if finish { 2 } else { 0 })
	} else {
		e.lib.decompress(&e.s)
	}
	if code < 0 {
		return bz2_error(code)
	}
	return Step{
		used: src.len - int(e.s.avail_in)
		made: dst.len - int(e.s.avail_out)
		end:  code == 4 // BZ_STREAM_END
	}
}

fn (mut e Bz2Engine) end() {
	if e.compress {
		e.lib.compress_end(&e.s)
	} else {
		e.lib.decompress_end(&e.s)
	}
}

// --------------------------------------------------------------------
// liblzma

struct LzmaStream {
mut:
	next_in   &u8 = unsafe { nil }
	avail_in  uint
	total_in  u64
	next_out  &u8 = unsafe { nil }
	avail_out uint
	total_out u64
	allocator voidptr = unsafe { nil }
	internal  voidptr = unsafe { nil }
	// what later versions use
	reserved [12]u64
}

struct LzmaFilter {
mut:
	id      u64
	options voidptr = unsafe { nil }
}

const lzma_filter_lzma1 = u64(0x4000000000000001)

@[heap]
struct LzmaEngine {
	lib      &Lzma = unsafe { nil }
	compress bool
mut:
	s       LzmaStream
	options [64]u64 // a lzma_options_lzma, which has 112 bytes
	filters [2]LzmaFilter
	started bool
	header  []u8
}

fn new_lzma_engine(lib &Lzma, compress bool) &LzmaEngine {
	mut e := &LzmaEngine{
		lib:      lib
		compress: compress
	}
	e.filters[0].id = lzma_filter_lzma1
	e.filters[1].id = max_u64 // LZMA_VLI_UNKNOWN
	return e
}

fn lzma_error(code i32) IError {
	return match code {
		5 { value.new_error('MemoryError', '') }
		6 { value.new_error('LZMAError', 'Memory usage limit exceeded') }
		7 { value.new_error('LZMAError', 'Input format not supported by decoder') }
		8 { value.new_error('LZMAError', 'Invalid or unsupported options') }
		9 { value.new_error('LZMAError', 'Corrupt input data') }
		10 { value.new_error('LZMAError', 'Insufficient buffer space') }
		else { value.new_error('LZMAError', 'Unrecognized error from liblzma: ${code}') }
	}
}

fn lzma_check(code i32) ! {
	if code != 0 {
		return lzma_error(code)
	}
}

fn (mut e LzmaEngine) step(src []u8, mut dst []u8, finish bool) !Step {
	if !e.started {
		if e.compress {
			return e.start_encoder(mut dst)!
		}
		return e.start_decoder(src)!
	}
	e.s.next_in = unsafe { &u8(src.data) }
	e.s.avail_in = uint(src.len)
	e.s.next_out = unsafe { &u8(dst.data) }
	e.s.avail_out = uint(dst.len)
	// LZMA_FINISH, LZMA_RUN
	code := e.lib.code(&e.s, if e.compress && finish { 3 } else { 0 })
	// LZMA_OK, LZMA_STREAM_END, LZMA_BUF_ERROR
	if code !in [i32(0), 1, 10] {
		return lzma_error(code)
	}
	return Step{
		used: src.len - int(e.s.avail_in)
		made: dst.len - int(e.s.avail_out)
		end:  code == 1
	}
}

// start_encoder writes the version of LZMA, and the properties that a decoder needs.
fn (mut e LzmaEngine) start_encoder(mut dst []u8) !Step {
	e.started = true
	// LZMA_PRESET_DEFAULT
	if e.lib.preset(&e.options[0], 6) != 0 {
		return value.new_error('LZMAError', 'Invalid compression preset: 6')
	}
	e.filters[0].options = &e.options[0]
	mut props := []u8{len: 5}
	lzma_check(e.lib.props_encode(&e.filters[0], props.data))!
	lzma_check(e.lib.raw_encoder(&e.s, &e.filters[0]))!
	for i, c in [u8(9), 4, 5, 0] {
		dst[i] = c
	}
	for i, c in props {
		dst[4 + i] = c
	}
	return Step{
		made: 9
	}
}

fn (mut e LzmaEngine) start_decoder(src []u8) !Step {
	e.header << src
	if e.header.len <= 4 {
		return Step{
			used: src.len
		}
	}
	size := int(e.header[2]) | int(e.header[3]) << 8
	if e.header.len <= 4 + size {
		return Step{
			used: src.len
		}
	}
	e.started = true
	lzma_check(e.lib.props_decode(&e.filters[0], unsafe { nil }, unsafe { &u8(e.header.data) + 4 },
		uint(size)))!
	lzma_check(e.lib.raw_decoder(&e.s, &e.filters[0]))!
	return Step{
		used: src.len - (e.header.len - 4 - size)
	}
}

fn (mut e LzmaEngine) end() {
	e.lib.end(&e.s)
}

// --------------------------------------------------------------------

fn check_compression(compression int) ! {
	match compression {
		zip_stored, zip_deflated, zip_bzip2 {}
		zip_lzma {
			if isnil(libraries().lzma) {
				return value.new_error('RuntimeError', 'Compression requires the (missing) lzma module')
			}
		}
		else {
			return value.new_error('NotImplementedError', 'That compression method is not supported')
		}
	}
}

fn get_compressor(compress_type int) !Codec {
	l := libraries()
	return match compress_type {
		zip_deflated {
			if isnil(l.zlib) {
				Codec(&Whole{
					func: fn (data []u8) ![]u8 {
						return deflate.compress(data, format: .raw_deflate)!
					}
				})
			} else {
				Codec(&Stream{
					engine: new_zlib_engine(l.zlib, true)!
				})
			}
		}
		zip_bzip2 {
			if isnil(l.bz2) {
				Codec(&Whole{
					func: fn (data []u8) ![]u8 {
						return bzip2.compress(data)!
					}
				})
			} else {
				Codec(&Stream{
					engine: new_bz2_engine(l.bz2, true)!
				})
			}
		}
		else {
			Codec(&Stream{
				engine: new_lzma_engine(l.lzma, true)
			})
		}
	}
}

fn get_decompressor(compress_type int, size i64) !Codec {
	check_compression(compress_type)!
	l := libraries()
	return match compress_type {
		zip_deflated {
			if isnil(l.zlib) {
				Codec(&Whole{
					func: fn [size] (data []u8) ![]u8 {
						return (deflate.decompress_raw_bounded(data, int(size)) or {
							return value.new_error('error', 'Error -3 while decompressing data: ${err.msg()}')
						}).decoded
					}
				})
			} else {
				Codec(&Stream{
					engine: new_zlib_engine(l.zlib, false)!
				})
			}
		}
		zip_bzip2 {
			if isnil(l.bz2) {
				Codec(&Whole{
					func: fn (data []u8) ![]u8 {
						return bzip2.decompress(data) or { return bz2_error(-4) }
					}
				})
			} else {
				Codec(&Stream{
					engine: new_bz2_engine(l.bz2, false)!
				})
			}
		}
		else {
			Codec(&Stream{
				engine: new_lzma_engine(l.lzma, false)
			})
		}
	}
}
