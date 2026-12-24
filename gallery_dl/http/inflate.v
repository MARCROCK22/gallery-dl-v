module http

enum InflateFormat {
	gzip
	deflate // zlib, or without its header
}

enum InflateState {
	header
	block
	stored
	codes
	trailer
	done
}

const window_size = 32768
const length_base = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67,
	83, 99, 115, 131, 163, 195, 227, 258]
const length_extra = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5,
	5, 5, 5, 0]
const distance_base = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513,
	769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577]
const distance_extra = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10,
	11, 11, 12, 12, 13, 13]
const code_length_order = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]

const fixed_literals = fixed_code([[144, 8], [112, 9], [24, 7], [8, 8]])
const fixed_distances = fixed_code([[30, 5]])
const crc_table = []u32{len: 256, init: crc_entry(u32(index))}

fn crc_entry(index u32) u32 {
	mut c := index
	for _ in 0 .. 8 {
		c = if c & 1 == 1 { (c >> 1) ^ 0xedb88320 } else { c >> 1 }
	}
	return c
}

// fixed_code makes a code from pairs of a number of symbols and the length of their codes.
fn fixed_code(runs [][]int) Huffman {
	mut lengths := []u8{}
	for run in runs {
		lengths << []u8{len: run[0], init: u8(run[1])}
	}
	code, _ := new_huffman(lengths)
	return code
}

// Inflate decodes gzip and deflate, with the errors of zlib.
struct Inflate {
	format InflateFormat
mut:
	in        BitReader
	state     InflateState
	raw       bool // no zlib header
	members   int
	window    []u8 = []u8{len: window_size}
	total     u64 // bytes of this member
	last      bool
	stored    int
	literals  Huffman
	distances Huffman
	length    int // still to copy from `distance` bytes back
	distance  int
	check     u32
	written   int
	failed    ?IError
}

fn new_inflate(src ByteReader, format InflateFormat) &Inflate {
	return &Inflate{
		format: format
		in:     BitReader{
			src: src
		}
	}
}

fn zlib_error(message string) IError {
	return broken_data('error', 'Error -3 while decompressing data: ${message}')
}

fn (mut d Inflate) read(mut buf []u8) !int {
	mut n := 0
	for n < buf.len && d.state != .done {
		if err := d.failed {
			if err is CutOff
				|| (err is NetError && err.kind == .decode && d.members > 1) {
				// data after the first member may be garbage
				d.state = .done
				break
			}
			if n == 0 {
				return err
			}
			break
		}
		start := n
		n = d.step(mut buf, n)
		d.update_check(buf[start..n])
	}
	return n
}

// step decodes into `buf` from `start` on, up to the end of a part of the stream, and returns where it
// stopped. An error is kept in `failed`.
@[direct_array_access]
fn (mut d Inflate) step(mut buf []u8, start int) int {
	mut n := start
	match d.state {
		.header {
			d.header() or { d.failed = err }
		}
		.block {
			if d.last {
				d.in.align()
				d.state = .trailer
			} else {
				d.block() or { d.failed = err }
			}
		}
		.stored {
			for n < buf.len && d.stored > 0 {
				b := u8(d.in.take(8) or {
					d.failed = err
					return n
				})
				buf[n] = b
				d.window[d.total & (window_size - 1)] = b
				d.total++
				d.stored--
				n++
			}
			if d.stored == 0 {
				d.state = .block
			}
		}
		.codes {
			return d.codes(mut buf, n) or {
				d.failed = err
				d.written
			}
		}
		.trailer {
			d.trailer() or { d.failed = err }
		}
		.done {}
	}
	return n
}

fn (mut d Inflate) header() ! {
	d.total = 0
	d.last = false
	if d.format == .gzip {
		if !d.in.want(8)! {
			return CutOff{}
		}
		d.members++
		d.gzip_header()!
		d.check = 0xffffffff
	} else {
		if d.in.want(16)! {
			cmf, flags := int(d.in.hold & 0xff), int((d.in.hold >> 8) & 0xff)
			d.raw = (cmf << 8 | flags) % 31 != 0 || cmf & 15 != 8 || cmf >> 4 > 7 || flags & 32 != 0
			if !d.raw {
				d.in.drop(16)
			}
		} else {
			d.raw = true
		}
		d.check = 1
	}
	d.state = .block
}

fn (mut d Inflate) gzip_header() ! {
	if d.in.take(16)! != 0x8b1f {
		return zlib_error('incorrect header check')
	}
	if d.in.take(8)! != 8 {
		return zlib_error('unknown compression method')
	}
	flags := d.in.take(8)!
	if flags & 0xe0 != 0 {
		return zlib_error('unknown header flags set')
	}
	for _ in 0 .. 6 { // time, extra flags, system
		d.in.take(8)!
	}
	if flags & 4 != 0 {
		for _ in 0 .. d.in.take(16)! {
			d.in.take(8)!
		}
	}
	for flag in [8, 16] { // name, comment
		for flags & flag != 0 {
			if d.in.take(8)! == 0 {
				break
			}
		}
	}
	if flags & 2 != 0 {
		d.in.take(16)!
	}
}

fn (mut d Inflate) trailer() ! {
	if d.format == .gzip {
		mut words := [2]u32{}
		for i in 0 .. 2 {
			low := d.in.take(16)!
			words[i] = u32(d.in.take(16)!) << 16 | u32(low)
		}
		if words[0] != ~d.check {
			return zlib_error('incorrect data check')
		}
		if words[1] != u32(d.total) {
			return zlib_error('incorrect length check')
		}
		d.state = .header
		return
	}
	if !d.raw {
		mut sum := u32(0)
		for _ in 0 .. 4 {
			sum = sum << 8 | u32(d.in.take(8)!)
		}
		if sum != d.check {
			return zlib_error('incorrect data check')
		}
	}
	d.state = .done
}

@[direct_array_access]
fn (mut d Inflate) update_check(data []u8) {
	if d.format == .gzip {
		mut c := d.check
		for b in data {
			c = crc_table[(c ^ b) & 0xff] ^ (c >> 8)
		}
		d.check = c
	} else if !d.raw {
		mut a, mut b := d.check & 0xffff, d.check >> 16
		for i, x in data {
			a += x
			b += a
			if i & 0xfff == 0xfff {
				a %= 65521
				b %= 65521
			}
		}
		d.check = (b % 65521) << 16 | (a % 65521)
	}
}

fn (mut d Inflate) block() ! {
	d.last = d.in.take(1)! == 1
	match d.in.take(2)! {
		0 {
			d.in.align()
			length := d.in.take(16)!
			if d.in.take(16)! != length ^ 0xffff {
				return zlib_error('invalid stored block lengths')
			}
			d.stored = length
			d.state = .stored
		}
		1 {
			d.literals = fixed_literals
			d.distances = fixed_distances
			d.state = .codes
		}
		2 {
			d.dynamic_codes()!
			d.state = .codes
		}
		else {
			return zlib_error('invalid block type')
		}
	}
}

fn (mut d Inflate) dynamic_codes() ! {
	literals := d.in.take(5)! + 257
	distances := d.in.take(5)! + 1
	codes := d.in.take(4)! + 4
	if literals > 286 || distances > 30 {
		return zlib_error('too many length or distance symbols')
	}
	mut lengths := []u8{len: 19}
	for i in 0 .. codes {
		lengths[code_length_order[i]] = u8(d.in.take(3)!)
	}
	code, left := new_huffman(lengths)
	if left != 0 {
		return zlib_error('invalid code lengths set')
	}
	lengths = []u8{cap: literals + distances}
	for lengths.len < literals + distances {
		symbol := d.in.symbol(&code)!
		if symbol < 16 {
			lengths << u8(symbol)
			continue
		}
		mut length := u8(0)
		mut repeat := 0
		if symbol == 16 {
			if lengths.len == 0 {
				return zlib_error('invalid bit length repeat')
			}
			length = lengths.last()
			repeat = 3 + d.in.take(2)!
		} else if symbol == 17 {
			repeat = 3 + d.in.take(3)!
		} else {
			repeat = 11 + d.in.take(7)!
		}
		if lengths.len + repeat > literals + distances {
			return zlib_error('invalid bit length repeat')
		}
		for _ in 0 .. repeat {
			lengths << length
		}
	}
	if lengths[256] == 0 {
		return zlib_error('invalid code -- missing end-of-block')
	}
	d.literals = usable_code(lengths[..literals]) or {
		return zlib_error('invalid literal/lengths set')
	}
	d.distances = usable_code(lengths[literals..]) or {
		return zlib_error('invalid distances set')
	}
}

// usable_code lets a code be incomplete only if it has one symbol or none.
fn usable_code(lengths []u8) ?Huffman {
	code, left := new_huffman(lengths)
	if left < 0 || (left > 0 && !code.empty && !(code.symbols.len == 1 && code.count[1] == 1)) {
		return none
	}
	return code
}

// codes decodes symbols. After an error `written` is where it stopped.
@[direct_array_access]
fn (mut d Inflate) codes(mut buf []u8, start int) !int {
	mut n := start
	for n < buf.len {
		if d.length > 0 {
			for d.length > 0 && n < buf.len {
				b := d.window[(d.total - u64(d.distance)) & (window_size - 1)]
				d.window[d.total & (window_size - 1)] = b
				buf[n] = b
				d.total++
				d.length--
				n++
			}
			continue
		}
		d.written = n
		symbol := d.in.symbol(&d.literals)!
		if symbol < 0 || symbol > 285 {
			return zlib_error('invalid literal/length code')
		}
		if symbol < 256 {
			buf[n] = u8(symbol)
			d.window[d.total & (window_size - 1)] = u8(symbol)
			d.total++
			n++
			continue
		}
		if symbol == 256 {
			d.state = .block
			return n
		}
		length := d.in.take(length_extra[symbol - 257])! + length_base[symbol - 257]
		code := d.in.symbol(&d.distances)!
		if code < 0 || code > 29 {
			return zlib_error('invalid distance code')
		}
		distance := d.in.take(distance_extra[code])! + distance_base[code]
		if u64(distance) > d.total {
			return zlib_error('invalid distance too far back')
		}
		d.length = length
		d.distance = distance
	}
	return n
}

fn (mut d Inflate) close() {
	d.in.src.close()
}
