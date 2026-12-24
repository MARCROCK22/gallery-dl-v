// ZIP files: what gallery-dl uses of Python's module zipfile.
module zipfile

import hash.crc32
import os
import time
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value

// The compression methods.
pub const zip_stored = 0
pub const zip_deflated = 8
pub const zip_bzip2 = 12
pub const zip_lzma = 14

const zip64_limit = i64(0x7fffffff)
const zip_filecount_limit = 0xffff

const default_version = 20
const zip64_version = 45
const bzip2_version = 46
const lzma_version = 63
// we recognize (but not necessarily support) all features up to that version
const max_extract_version = 63

const size_end_cent_dir = 22
const size_end_cent_dir64_locator = 20
const size_end_cent_dir64 = 56
const size_central_dir = 46
const size_file_header = 30

const string_end_archive = 'PK\x05\x06'.bytes()
const string_end_archive64_locator = 'PK\x06\x07'.bytes()
const string_end_archive64 = 'PK\x06\x06'.bytes()
const string_central_dir = 'PK\x01\x02'.bytes()
const string_file_header = 'PK\x03\x04'.bytes()

const cp437 = 'ÇüéâäàåçêëèïîìÄÅÉæÆôöòûùÿÖÜ¢£¥₧ƒáíóúñÑªº¿⌐¬½¼¡«»░▒▓│┤╡╢╖╕╣║╗╝╜╛┐└┴┬├─┼╞╟╚╔╩╦╠═╬╧╨╤╥╙╘╒╓╫╪┘┌█▄▌▐▀αßΓπΣσµτΦΘΩδ∞φε∩≡±≥≤⌠⌡÷≈°∙·√ⁿ²■\u00a0'.runes()

const crc_table = crc32.new(crc32.ieee)

fn bad_zip_file(message string) IError {
	return value.new_error('BadZipFile', message)
}

fn io_error() IError {
	code := C.errno
	return value.new_error('OSError', '[Errno ${code}] ${os.posix_get_error_msg(code)}')
}

// --------------------------------------------------------------------
// struct

fn put16(mut b []u8, x int) ! {
	if x < 0 || x > 0xffff {
		return value.new_error('error', "'H' format requires 0 <= number <= 65535")
	}
	b << u8(x)
	b << u8(x >> 8)
}

fn put32(mut b []u8, x u32) {
	for shift := 0; shift < 32; shift += 8 {
		b << u8(x >> shift)
	}
}

fn put64(mut b []u8, x u64) {
	put32(mut b, u32(x))
	put32(mut b, u32(x >> 32))
}

fn get16(b []u8, i int) int {
	return int(b[i]) | int(b[i + 1]) << 8
}

fn get32(b []u8, i int) u32 {
	return u32(get16(b, i)) | u32(get16(b, i + 2)) << 16
}

fn get64(b []u8, i int) u64 {
	return u64(get32(b, i)) | u64(get32(b, i + 4)) << 32
}

// --------------------------------------------------------------------

// ZipInfo describes a file in the archive.
@[heap]
pub struct ZipInfo {
pub mut:
	orig_filename   string // original file name in archive
	filename        string // normalized file name
	date_time       []int  // year, month, day, hour, min, sec
	compress_type   int
	comment         []u8
	extra           []u8
	create_system   int = if util.windows { 0 } else { 3 }
	create_version  int = default_version
	extract_version int = default_version
	reserved        int
	flag_bits       int
	volume          int
	internal_attr   int
	external_attr   u32
	header_offset   i64
	crc             u32
	compress_size   i64
	file_size       i64
mut:
	end_offset i64 = -1 // start of the next local header or central directory
}

// new_info is ZipInfo(filename, date_time).
pub fn new_info(filename string, date_time ...int) !&ZipInfo {
	date := if date_time.len == 0 { [1980, 1, 1, 0, 0, 0] } else { date_time }
	// Terminate the file name at the first null byte.  Null bytes in file
	// names are used as tricks by viruses in archives.
	mut name := filename.all_before('\0')
	// This is used to ensure paths in generated ZIP files always use
	// forward slashes as the directory separator, as required by the
	// ZIP format specification.
	if os.path_separator != '/' {
		name = name.replace(os.path_separator, '/')
	}
	if date[0] < 1980 {
		return value.new_error('ValueError', 'ZIP does not support timestamps before 1980')
	}
	return &ZipInfo{
		orig_filename: filename
		filename:      name
		date_time:     date.clone()
	}
}

// from_file constructs an appropriate ZipInfo for a file on the filesystem, whose name in the archive
// is `arcname`.
pub fn from_file(filename string, arcname string) !&ZipInfo {
	st := os.stat(filename) or { return value.os_error(err.code(), filename) }
	isdir := st.mode & 0xf000 == 0x4000
	mtime := time.unix(st.mtime).local()

	mut name := os.norm_path(split_drive(arcname))
	name = name.trim_left(if util.windows { '\\/' } else { '/' })
	if isdir {
		name += '/'
	}
	mut zinfo := new_info(name, mtime.year, mtime.month, mtime.day, mtime.hour, mtime.minute,
		mtime.second)!
	zinfo.external_attr = (st.mode & 0xffff) << 16 // Unix attributes
	if isdir {
		zinfo.external_attr |= 0x10 // MS-DOS directory flag
	} else {
		zinfo.file_size = i64(st.size)
	}
	return zinfo
}

// split_drive removes the drive letter of a path.
fn split_drive(path string) string {
	return if util.windows && path.len > 1 && path[1] == `:` { path[2..] } else { path }
}

// is_dir returns true if this archive member is a directory.
pub fn (z &ZipInfo) is_dir() bool {
	return z.filename.ends_with('/')
}

fn (z &ZipInfo) dos_time() (int, int) {
	dt := z.date_time
	return dt[3] << 11 | dt[4] << 5 | (dt[5] / 2), (dt[0] - 1980) << 9 | dt[1] << 5 | dt[2]
}

fn (z &ZipInfo) min_version(zip64 bool) int {
	return match z.compress_type {
		zip_bzip2 { bzip2_version }
		zip_lzma { lzma_version }
		else {
			if zip64 { zip64_version } else { 0 }
		}
	}
}

// file_header returns the per-file header.
fn (mut z ZipInfo) file_header(zip64 bool) ![]u8 {
	mut file_size, mut compress_size := u32(z.file_size), u32(z.compress_size)
	mut extra := z.extra.clone()
	if zip64 {
		put16(mut extra, 1)!
		put16(mut extra, 16)!
		put64(mut extra, u64(z.file_size))
		put64(mut extra, u64(z.compress_size))
	}
	large := z.file_size > zip64_limit || z.compress_size > zip64_limit
	if large {
		if !zip64 {
			return value.new_error('LargeZipFile', 'Filesize would require ZIP64 extensions')
		}
		// File is larger than what fits into a 4 byte integer,
		// fall back to the ZIP64 extension
		file_size, compress_size = max_u32, max_u32
	}

	min_version := z.min_version(large)
	z.extract_version = if min_version > z.extract_version {
		min_version
	} else {
		z.extract_version
	}
	z.create_version = if min_version > z.create_version { min_version } else { z.create_version }

	dostime, dosdate := z.dos_time()
	mut b := string_file_header.clone()
	b << u8(z.extract_version)
	b << u8(z.reserved)
	put16(mut b, z.encoded_flags())!
	put16(mut b, z.compress_type)!
	put16(mut b, dostime)!
	put16(mut b, dosdate)!
	put32(mut b, z.crc)
	put32(mut b, compress_size)
	put32(mut b, file_size)
	put16(mut b, z.filename.len)!
	put16(mut b, extra.len)!
	b << z.filename.bytes()
	b << extra
	return b
}

fn (z &ZipInfo) encoded_flags() int {
	return if z.filename.is_ascii() { z.flag_bits } else { z.flag_bits | 0x800 }
}

fn (mut z ZipInfo) decode_extra() ! {
	// Try to decode the extra field.
	mut extra := z.extra.clone()
	for extra.len >= 4 {
		tp, ln := get16(extra, 0), get16(extra, 2)
		if ln + 4 > extra.len {
			return bad_zip_file('Corrupt extra field ${tp:04x} (size=${ln})')
		}
		if tp == 1 {
			mut data := extra[4..ln + 4].clone()
			// ZIP64 extension (large files and/or large archives)
			if z.file_size == max_u32 {
				z.file_size, data = zip64_field(data, 'File size')!
			}
			if z.compress_size == max_u32 {
				z.compress_size, data = zip64_field(data, 'Compress size')!
			}
			if z.header_offset == max_u32 {
				z.header_offset, data = zip64_field(data, 'Header offset')!
			}
		}
		extra = extra[ln + 4..].clone()
	}
}

fn zip64_field(data []u8, field string) !(i64, []u8) {
	if data.len < 8 {
		return bad_zip_file('Corrupt zip64 extra field. ${field} not found.')
	}
	return i64(get64(data, 0)), data[8..].clone()
}

// strip_extra removes the extra fields of an ID.
fn strip_extra(extra []u8, id int) []u8 {
	mut res := []u8{}
	mut i := 0
	for i + 4 <= extra.len {
		end := i + 4 + get16(extra, i + 2)
		j := if end > extra.len { extra.len } else { end }
		if get16(extra, i) != id {
			res << extra[i..j]
		}
		i = j
	}
	res << extra[i..]
	return res
}

fn decode_name(name []u8, flags int) !string {
	if flags & 0x800 != 0 {
		// UTF-8 file names extension
		return text.decode_utf8(name)!
	}
	// Historical ZIP filename encoding
	mut res := []u8{cap: name.len}
	for c in name {
		if c < 0x80 {
			res << c
		} else {
			res << cp437[c - 0x80].str().bytes()
		}
	}
	return res.bytestr()
}

// --------------------------------------------------------------------

// ZipFile is an open archive.
@[heap]
pub struct ZipFile {
pub:
	filename    string
	mode        string
	compression int
pub mut:
	name_to_info map[string]&ZipInfo // NameToInfo
	filelist     []&ZipInfo
	comment      []u8
mut:
	fp         os.File
	is_open    bool
	did_modify bool
	start_dir  i64
	writing    bool
}

@[params]
pub struct OpenArgs {
pub:
	mode        string = 'r' // or 'w', 'x', 'a'
	compression int
}

const next_mode = {
	'r+b': 'w+b'
	'w+b': 'wb'
	'x+b': 'xb'
}

// open is ZipFile(file, mode, compression).
pub fn open(file string, a OpenArgs) !&ZipFile {
	mut filemode := match a.mode {
		'r' { 'rb' }
		'w' { 'w+b' }
		'x' { 'x+b' }
		'a' { 'r+b' }
		else { return value.new_error('ValueError', "ZipFile requires mode 'r', 'w', 'x', or 'a'") }
	}
	check_compression(a.compression)!

	mut fp := os.File{}
	for {
		fp = util.open_file(file, filemode) or {
			filemode = next_mode[filemode] or { return err }
			continue
		}
		break
	}
	mut z := &ZipFile{
		filename:    file
		mode:        a.mode
		compression: a.compression
		fp:          fp
		is_open:     true
	}
	z.start() or {
		z.is_open = false
		z.fp.close()
		return err
	}
	return z
}

fn (mut z ZipFile) start() ! {
	match z.mode {
		'r' {
			z.real_get_contents()!
		}
		'a' {
			// See if file is a zip file
			z.real_get_contents() or {
				if value.error_name(err) != 'BadZipFile' {
					return err
				}
				// file is not a zip file, just append
				z.start_dir = z.size()!

				// set the modified flag so central directory gets written
				// even if no files are added to the archive
				z.did_modify = true
			}
		}
		else {
			// set the modified flag so central directory gets written
			// even if no files are added to the archive
			z.did_modify = true
		}
	}
}

fn (mut z ZipFile) size() !i64 {
	z.fp.seek(0, .end)!
	return z.fp.tell()!
}

// read_at reads up to n bytes from a position.
fn (mut z ZipFile) read_at(pos i64, n i64) ![]u8 {
	z.fp.seek(pos, .start) or { return io_error() }
	mut buf := []u8{len: int(n)}
	mut len := 0
	for len < buf.len {
		count := z.fp.read(mut buf[len..]) or { break }
		if count <= 0 {
			break
		}
		len += count
	}
	return buf[..len].clone()
}

fn (mut z ZipFile) put(data []u8) ! {
	n := z.fp.write(data) or { return io_error() }
	if n < data.len {
		return io_error()
	}
}

fn (mut z ZipFile) seek(pos i64) ! {
	// this also writes what is still in the buffer
	z.fp.seek(pos, .start) or { return io_error() }
}

// EndRecord is the 'End of Central Directory' record.
struct EndRecord {
	size    i64 // of the central directory
	offset  i64 // of the central directory
	comment []u8
	// location is where the record is in the file
	location i64
}

fn (mut z ZipFile) end_rec_data() !EndRecord {
	not_zip := bad_zip_file('File is not a zip file')
	// Determine file size
	filesize := z.size() or { return not_zip }

	// Check to see if this is ZIP file with no archive comment (the
	// "end of central directory" structure should be the last item in the
	// file if this is the case).
	if filesize < size_end_cent_dir {
		return not_zip
	}
	mut data := z.read_at(filesize - size_end_cent_dir, size_end_cent_dir)!
	if data.len == size_end_cent_dir && data[..4] == string_end_archive && get16(data, 20) == 0 {
		return z.end_rec_data64(EndRecord{
			size:     get32(data, 12)
			offset:   get32(data, 16)
			location: filesize - size_end_cent_dir
		})!
	}

	// Either this is not a ZIP file, or it is a ZIP file with an archive
	// comment.  Search the end of the file for the "end of central directory"
	// record signature. The comment is the last item in the ZIP file and may be
	// up to 64K long.  It is assumed that the "end of central directory" magic
	// number does not appear in the comment.
	mut max_comment_start := filesize - (1 << 16) - size_end_cent_dir
	if max_comment_start < 0 {
		max_comment_start = 0
	}
	data = z.read_at(max_comment_start, filesize - max_comment_start)!
	mut start := data.len - 4
	for start >= 0 && data[start..start + 4] != string_end_archive {
		start--
	}
	if start < 0 || start + size_end_cent_dir > data.len {
		return not_zip
	}
	comment := data[start + size_end_cent_dir..]
	size := get16(data, start + 20)
	return z.end_rec_data64(EndRecord{
		size:     get32(data, start + 12)
		offset:   get32(data, start + 16)
		comment:  if size < comment.len { comment[..size].clone() } else { comment.clone() }
		location: max_comment_start + start
	})!
}

// end_rec_data64 reads the ZIP64 end-of-archive records.
fn (mut z ZipFile) end_rec_data64(endrec EndRecord) !EndRecord {
	mut offset := endrec.location - size_end_cent_dir64_locator
	if offset < 0 {
		// The file is not large enough to contain a ZIP64
		// end-of-archive record, so just return the end record we were given.
		return endrec
	}
	not_zip := bad_zip_file('File is not a zip file')
	locator := z.read_at(offset, size_end_cent_dir64_locator)!
	if locator.len != size_end_cent_dir64_locator {
		return not_zip
	}
	if locator[..4] != string_end_archive64_locator {
		return endrec
	}
	if get32(locator, 4) != 0 || get32(locator, 16) > 1 {
		return bad_zip_file('zipfiles that span multiple disks are not supported')
	}

	offset -= size_end_cent_dir64
	reloff := i64(get64(locator, 8))
	if reloff > offset || reloff < 0 {
		return bad_zip_file('Corrupt zip64 end of central directory locator')
	}
	// First, check the assumption that there is no prepended data.
	mut extrasz := offset - reloff
	mut data := z.read_at(reloff, size_end_cent_dir64)!
	if data.len != size_end_cent_dir64 {
		return not_zip
	}
	if data[..4] != string_end_archive64 && reloff != offset {
		// Since we already have seen the Zip64 EOCD Locator, it's
		// possible we got here because there is prepended data.
		// Assume no 'zip64 extensible data'
		extrasz = 0
		data = z.read_at(offset, size_end_cent_dir64)!
		if data.len != size_end_cent_dir64 {
			return not_zip
		}
	}
	if data[..4] != string_end_archive64 {
		return bad_zip_file('Zip64 end of central directory record not found')
	}
	dirsize, diroffset := i64(get64(data, 40)), i64(get64(data, 48))
	if diroffset + dirsize != reloff || i64(get64(data, 4)) + 12 != size_end_cent_dir64 + extrasz {
		return bad_zip_file('Corrupt zip64 end of central directory record')
	}
	return EndRecord{
		...endrec
		size:     dirsize
		offset:   diroffset
		location: offset - extrasz
	}
}

// real_get_contents reads in the table of contents for the ZIP file.
fn (mut z ZipFile) real_get_contents() ! {
	endrec := z.end_rec_data()!
	z.comment = endrec.comment

	// "concat" is zero, unless zip was concatenated to another file
	concat := endrec.location - endrec.size - endrec.offset

	// start_dir: position of start of central directory
	z.start_dir = endrec.offset + concat
	if z.start_dir < 0 {
		return bad_zip_file('Bad offset for central directory')
	}
	data := z.read_at(z.start_dir, endrec.size)!
	mut pos := 0
	for pos < endrec.size {
		if pos + size_central_dir > data.len {
			return bad_zip_file('Truncated central directory')
		}
		c := data[pos..pos + size_central_dir]
		if c[..4] != string_central_dir {
			return bad_zip_file('Bad magic number for central directory')
		}
		name_end := bounded(pos + size_central_dir + get16(c, 28), data.len)
		extra_end := bounded(name_end + get16(c, 30), data.len)
		comment_end := bounded(extra_end + get16(c, 32), data.len)

		// Create ZipInfo instance to store file information
		flags := get16(c, 8)
		mut x := new_info(decode_name(data[pos + size_central_dir..name_end], flags)!)!
		x.extra = data[name_end..extra_end].clone()
		x.comment = data[extra_end..comment_end].clone()
		x.header_offset = get32(c, 42)
		x.create_version = c[4]
		x.create_system = c[5]
		x.extract_version = c[6]
		x.reserved = c[7]
		x.flag_bits = flags
		x.compress_type = get16(c, 10)
		x.crc = get32(c, 16)
		x.compress_size = get32(c, 20)
		x.file_size = get32(c, 24)
		if x.extract_version > max_extract_version {
			return value.new_error('NotImplementedError', 'zip file version ${x.extract_version / 10}.${x.extract_version % 10}')
		}
		x.volume = get16(c, 34)
		x.internal_attr = get16(c, 36)
		x.external_attr = get32(c, 38)
		// Convert date/time code to (year, month, day, hour, min, sec)
		t, d := get16(c, 12), get16(c, 14)
		x.date_time = [(d >> 9) + 1980, (d >> 5) & 0xF, d & 0x1F, t >> 11, (t >> 5) & 0x3F,
			(t & 0x1F) * 2]

		x.decode_extra()!
		x.header_offset += concat
		z.filelist << x
		z.name_to_info[x.filename] = x

		pos += size_central_dir + get16(c, 28) + get16(c, 30) + get16(c, 32)
	}

	mut end_offset := z.start_dir
	mut sorted := z.filelist.clone()
	sorted.sort_with_compare(fn (a &&ZipInfo, b &&ZipInfo) int {
		return if a.header_offset > b.header_offset {
			-1
		} else if a.header_offset < b.header_offset {
			1
		} else {
			0
		}
	})
	for mut zinfo in sorted {
		zinfo.end_offset = end_offset
		end_offset = zinfo.header_offset
	}
}

fn bounded(x int, max int) int {
	return if x > max { max } else { x }
}

// infolist returns a list of ZipInfo instances for files in the archive.
pub fn (z &ZipFile) infolist() []&ZipInfo {
	return z.filelist
}

// getinfo returns the instance of ZipInfo given 'name'.
pub fn (z &ZipFile) getinfo(name string) !&ZipInfo {
	return z.name_to_info[name] or {
		return value.new_error('KeyError', value.str_repr('There is no item named ${value.str_repr(name)} in the archive'))
	}
}

// read returns file bytes for name.
pub fn (mut z ZipFile) read(name string) ![]u8 {
	mut res := []u8{}
	mut out := &res
	z.each_chunk(z.getinfo(name)!, fn [mut out] (data []u8) ! {
		out << data
	})!
	return res
}

// each_chunk is `with zfile.open(zinfo) as fp`: it reads the file, and calls `sink` with its data.
fn (mut z ZipFile) each_chunk(zinfo &ZipInfo, sink fn (data []u8) !) ! {
	if !z.is_open {
		return value.new_error('ValueError', 'Attempt to use ZIP archive that was already closed')
	}
	if z.writing {
		return value.new_error('ValueError', "Can't read from the ZIP file while there is an open writing handle on it. Close the writing handle before trying to read.")
	}
	// Skip the file header:
	header := z.read_at(zinfo.header_offset, size_file_header)!
	if header.len != size_file_header {
		return bad_zip_file('Truncated file header')
	}
	if header[..4] != string_file_header {
		return bad_zip_file('Bad magic number for file header')
	}
	name_len, extra_len := get16(header, 26), get16(header, 28)
	name := z.read_at(zinfo.header_offset + size_file_header, name_len)!
	mut pos := zinfo.header_offset + size_file_header + name_len + extra_len

	if zinfo.flag_bits & 0x20 != 0 {
		// Zip 2.7: compressed patched data
		return value.new_error('NotImplementedError', 'compressed patched data (flag bit 5)')
	}
	if zinfo.flag_bits & 0x40 != 0 {
		// strong encryption
		return value.new_error('NotImplementedError', 'strong encryption (flag bit 6)')
	}
	if decode_name(name, get16(header, 6))! != zinfo.orig_filename {
		return bad_zip_file('File name in directory ${value.str_repr(zinfo.orig_filename)} and header ${value.bytes(name).repr()} differ.')
	}
	if zinfo.end_offset >= 0 && pos + zinfo.compress_size > zinfo.end_offset {
		return bad_zip_file('Overlapped entries: ${value.str_repr(zinfo.orig_filename)} (possible zip bomb)')
	}
	// check for encrypted flag
	if zinfo.flag_bits & 0x1 != 0 {
		return value.new_error('RuntimeError', 'File ${value.str_repr(zinfo.orig_filename)} is encrypted, password required for extraction')
	}

	mut compress_left := zinfo.compress_size
	mut left := zinfo.file_size
	mut crc := u32(0)
	if zinfo.compress_type == zip_stored {
		for compress_left > 0 && left > 0 {
			data := z.read_member(pos, compress_left)!
			pos += data.len
			compress_left -= data.len
			part := if data.len > left { data[..int(left)] } else { data }
			left -= part.len
			crc = crc_table.update(crc, part)
			sink(part)!
		}
	} else {
		mut codec := get_decompressor(zinfo.compress_type, zinfo.file_size)!
		defer {
			codec.close()
		}
		mut finished := false
		for !finished && left > 0 {
			mut data := []u8{}
			if compress_left > 0 && !codec.ended() {
				raw := z.read_member(pos, compress_left)!
				pos += raw.len
				compress_left -= raw.len
				data = codec.update(raw)!
			} else {
				finished = true
				if !codec.ended() {
					data = codec.finish()!
				}
			}
			if data.len > left {
				data = data[..int(left)].clone()
			}
			left -= data.len
			crc = crc_table.update(crc, data)
			sink(data)!
		}
	}
	if crc != zinfo.crc {
		return bad_zip_file('Bad CRC-32 for file ${value.str_repr(zinfo.filename)}')
	}
}

fn (mut z ZipFile) read_member(pos i64, left i64) ![]u8 {
	data := z.read_at(pos, if left > buffer_size { i64(buffer_size) } else { left })!
	if data.len == 0 {
		return value.new_error('EOFError', '')
	}
	return data
}

// extractall extracts all members from the archive to a directory.
pub fn (mut z ZipFile) extractall(path string) ! {
	for zinfo in z.filelist {
		// as Python, which looks the names up
		z.extract_member(z.getinfo(zinfo.filename)!, path)!
	}
}

fn (mut z ZipFile) extract_member(member &ZipInfo, path string) ! {
	// interpret absolute pathname as relative, remove drive letter or
	// UNC path, redundant separators, "." and ".." components.
	sep := os.path_separator
	mut parts := []string{}
	for part in split_drive(member.filename.replace('/', sep)).split(sep) {
		if part !in ['', '.', '..'] {
			parts << part
		}
	}
	if util.windows {
		// filter illegal characters on Windows
		for mut part in parts {
			for c in [':', '<', '>', '|', '"', '?', '*'] {
				part = part.replace(c, '_')
			}
			// remove trailing dots
			part = part.trim_right('.')
		}
		parts = parts.filter(it != '')
	}
	targetpath := os.norm_path(util.join_path(path, parts.join(sep)))

	// Create all upper directories if necessary.
	upperdirs := util.dirname(targetpath)
	if upperdirs != '' && !os.exists(upperdirs) {
		util.makedirs(upperdirs)!
	}
	if member.is_dir() {
		if !os.is_dir(targetpath) {
			util.makedirs(targetpath)!
		}
		return
	}

	mut target := util.open_file(targetpath, 'wb')!
	defer {
		target.close()
	}
	mut out := &target
	z.each_chunk(member, fn [mut out] (data []u8) ! {
		n := out.write(data) or { return io_error() }
		if n < data.len {
			return io_error()
		}
	})!
	target.seek(0, .current) or { return io_error() }
}

// --------------------------------------------------------------------
// writing

// WriteFile writes a file of the archive.
@[heap]
pub struct WriteFile {
	zip64 bool
mut:
	zfile         &ZipFile = unsafe { nil }
	zinfo         &ZipInfo = unsafe { nil }
	compressor    ?Codec
	file_size     i64
	compress_size i64
	crc           u32
	closed        bool
}

pub fn (mut w WriteFile) write(data []u8) ! {
	if w.closed {
		return value.new_error('ValueError', 'I/O operation on closed file.')
	}
	w.file_size += data.len
	w.crc = crc_table.update(w.crc, data)
	if mut compressor := w.compressor {
		out := compressor.update(data)!
		w.compress_size += out.len
		w.zfile.put(out)!
	} else {
		w.zfile.put(data)!
	}
}

// close flushes any data from the compressor, and updates header info.
pub fn (mut w WriteFile) close() ! {
	if w.closed {
		return
	}
	w.closed = true
	defer {
		w.zfile.writing = false
	}
	if mut compressor := w.compressor {
		defer {
			compressor.close()
		}
		out := compressor.finish()!
		w.compress_size += out.len
		w.zfile.put(out)!
	} else {
		w.compress_size = w.file_size
	}
	w.zinfo.compress_size = w.compress_size
	w.zinfo.crc = w.crc
	w.zinfo.file_size = w.file_size

	if !w.zip64 {
		if w.file_size > zip64_limit {
			return value.new_error('RuntimeError', 'File size unexpectedly exceeded ZIP64 limit')
		}
		if w.compress_size > zip64_limit {
			return value.new_error('RuntimeError', 'Compressed size unexpectedly exceeded ZIP64 limit')
		}
	}
	// Seek backwards and write file header (which will now include
	// correct CRC and file sizes)

	// Preserve current position in file
	w.zfile.start_dir = w.zfile.fp.tell()!
	w.zfile.seek(w.zinfo.header_offset)!
	w.zfile.put(w.zinfo.file_header(w.zip64)!)!
	w.zfile.seek(w.zfile.start_dir)!

	// Successfully written: Add file to our caches
	w.zfile.filelist << w.zinfo
	w.zfile.name_to_info[w.zinfo.filename] = w.zinfo
}

// create is `zfile.open(zinfo, "w")`.
pub fn (mut z ZipFile) create(info &ZipInfo) !&WriteFile {
	mut zinfo := unsafe { info }
	if !z.is_open {
		return value.new_error('ValueError', 'Attempt to use ZIP archive that was already closed')
	}
	if z.writing {
		return value.new_error('ValueError', "Can't write to the ZIP file while there is another write handle open on it. Close the first handle before opening another.")
	}

	// Size and CRC are overwritten with correct data after processing the file
	zinfo.compress_size = 0
	zinfo.crc = 0

	zinfo.flag_bits = 0
	if zinfo.compress_type == zip_lzma {
		// Compressed data includes an end-of-stream (EOS) marker
		zinfo.flag_bits |= 0x02
	}
	if zinfo.external_attr == 0 {
		zinfo.external_attr = u32(0o600) << 16 // permissions: ?rw-------
	}

	// Compressed size can be larger than uncompressed size
	zip64 := f64(zinfo.file_size) * 1.05 > f64(zip64_limit)

	zinfo.header_offset = z.start_dir
	z.writecheck(zinfo)!
	compressor := if zinfo.compress_type == zip_stored {
		?Codec(none)
	} else {
		?Codec(get_compressor(zinfo.compress_type)!)
	}
	z.did_modify = true

	z.seek(z.start_dir)!
	z.put(zinfo.file_header(zip64)!)!

	z.writing = true
	return &WriteFile{
		zfile:      z
		zinfo:      zinfo
		zip64:      zip64
		compressor: compressor
	}
}

// writecheck checks for errors before writing a file to the archive.
fn (z &ZipFile) writecheck(zinfo &ZipInfo) ! {
	if zinfo.filename in z.name_to_info {
		eprintln('UserWarning: Duplicate name: ${value.str_repr(zinfo.filename)}')
	}
	if z.mode !in ['w', 'x', 'a'] {
		return value.new_error('ValueError', "write() requires mode 'w', 'x', or 'a'")
	}
	check_compression(zinfo.compress_type)!
}

// write puts the bytes from filename into the archive under the name arcname.
pub fn (mut z ZipFile) write(filename string, arcname string) ! {
	if !z.is_open {
		return value.new_error('ValueError', 'Attempt to write to ZIP archive that was already closed')
	}
	if z.writing {
		return value.new_error('ValueError', "Can't write to ZIP archive while an open writing handle exists")
	}

	mut zinfo := from_file(filename, arcname)!
	if zinfo.is_dir() {
		zinfo.header_offset = z.start_dir // Start of header bytes
		z.writecheck(zinfo)!
		z.did_modify = true

		z.seek(z.start_dir)!
		z.filelist << zinfo
		z.name_to_info[zinfo.filename] = zinfo
		z.put(zinfo.file_header(false)!)!
		z.start_dir = z.fp.tell()!
		return
	}
	zinfo.compress_type = z.compression

	mut src := util.open_file(filename, 'rb')!
	defer {
		src.close()
	}
	mut dest := z.create(zinfo)!
	copyfileobj(mut src, mut dest) or {
		dest.close() or {}
		return err
	}
	dest.close()!
}

// copyfileobj copies the rest of a file into the archive.
pub fn copyfileobj(mut src os.File, mut dest WriteFile) ! {
	mut buf := []u8{len: buffer_size}
	for {
		n := src.read(mut buf) or {
			if err is os.Eof {
				break
			}
			return io_error()
		}
		if n <= 0 {
			break
		}
		dest.write(buf[..n])!
	}
}

// close closes the file, and for mode 'w', 'x' and 'a' writes the ending records.
pub fn (mut z ZipFile) close() ! {
	if !z.is_open {
		return
	}
	if z.writing {
		return value.new_error('ValueError', "Can't close the ZIP file while there is an open writing handle on it. Close the writing handle before closing the zip.")
	}
	defer {
		z.is_open = false
		z.fp.close()
	}
	if z.mode != 'r' && z.did_modify { // write ending records
		z.seek(z.start_dir)!
		z.write_end_record()!
		z.fp.seek(0, .current) or { return io_error() }
	}
}

fn (mut z ZipFile) write_end_record() ! {
	for zinfo in z.filelist { // write central directory
		mut large := []i64{}
		mut file_size, mut compress_size := u32(zinfo.file_size), u32(zinfo.compress_size)
		mut header_offset := u32(zinfo.header_offset)
		if zinfo.file_size > zip64_limit || zinfo.compress_size > zip64_limit {
			large << zinfo.file_size
			large << zinfo.compress_size
			file_size, compress_size = max_u32, max_u32
		}
		if zinfo.header_offset > zip64_limit {
			large << zinfo.header_offset
			header_offset = max_u32
		}

		mut extra_data := []u8{}
		if large.len > 0 {
			// Append a ZIP64 field to the extra's
			put16(mut extra_data, 1)!
			put16(mut extra_data, 8 * large.len)!
			for x in large {
				put64(mut extra_data, u64(x))
			}
			extra_data << strip_extra(zinfo.extra, 1)
		} else {
			extra_data << zinfo.extra
		}

		min_version := zinfo.min_version(large.len > 0)
		dostime, dosdate := zinfo.dos_time()
		mut b := string_central_dir.clone()
		b << u8(if min_version > zinfo.create_version { min_version } else { zinfo.create_version })
		b << u8(zinfo.create_system)
		b << u8(if min_version > zinfo.extract_version {
			min_version
		} else {
			zinfo.extract_version
		})
		b << u8(zinfo.reserved)
		put16(mut b, zinfo.encoded_flags())!
		put16(mut b, zinfo.compress_type)!
		put16(mut b, dostime)!
		put16(mut b, dosdate)!
		put32(mut b, zinfo.crc)
		put32(mut b, compress_size)
		put32(mut b, file_size)
		put16(mut b, zinfo.filename.len)!
		put16(mut b, extra_data.len)!
		put16(mut b, zinfo.comment.len)!
		put16(mut b, 0)!
		put16(mut b, zinfo.internal_attr)!
		put32(mut b, zinfo.external_attr)
		put32(mut b, header_offset)
		b << zinfo.filename.bytes()
		b << extra_data
		b << zinfo.comment
		z.put(b)!
	}

	pos2 := z.fp.tell()!
	// Write end-of-zip-archive record
	count := z.filelist.len
	size := pos2 - z.start_dir
	offset := z.start_dir
	mut b := []u8{}
	if count > zip_filecount_limit || offset > zip64_limit || size > zip64_limit {
		// Need to write the ZIP64 end-of-archive records
		b << string_end_archive64
		put64(mut b, size_end_cent_dir64 - 12)
		put16(mut b, 45)!
		put16(mut b, 45)!
		put32(mut b, 0)
		put32(mut b, 0)
		put64(mut b, u64(count))
		put64(mut b, u64(count))
		put64(mut b, u64(size))
		put64(mut b, u64(offset))

		b << string_end_archive64_locator
		put32(mut b, 0)
		put64(mut b, u64(pos2))
		put32(mut b, 1)
	}
	b << string_end_archive
	put16(mut b, 0)!
	put16(mut b, 0)!
	put16(mut b, bounded(count, 0xffff))!
	put16(mut b, bounded(count, 0xffff))!
	put32(mut b, if size > max_u32 { max_u32 } else { u32(size) })
	put32(mut b, if offset > max_u32 { max_u32 } else { u32(offset) })
	put16(mut b, z.comment.len)!
	b << z.comment
	z.put(b)!
}
