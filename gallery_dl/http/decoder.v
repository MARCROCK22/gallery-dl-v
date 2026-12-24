// Content-Encoding: decoders that read a compressed body as it arrives.
module http

import gallery_dl.value

// ByteReader gives the bytes of a body. It returns 0 at the end.
interface ByteReader {
mut:
	read(mut buf []u8) !int
	close()
}

// CutOff is the end of the input in the middle of the data. As in urllib3 this is no error for gzip,
// deflate and br: what came so far is the result.
struct CutOff {
	Error
}

fn (e &CutOff) msg() string {
	return 'the data ends too early'
}

// decode_error is urllib3's DecodeError.
fn decode_error(message string) IError {
	return net_error(.decode, message, '')
}

// broken_data is an exception of a decoder. The response makes a DecodeError of it, with the name of
// its Content-Encoding.
fn broken_data(name string, message string) IError {
	return net_error(.decode, message, '${name}(${value.str_repr(message)})')
}

// BitReader reads the bits of a ByteReader, the least significant ones first.
struct BitReader {
mut:
	src  ByteReader
	buf  []u8 = []u8{len: 16384}
	pos  int
	end  int
	hold u64
	bits int // in `hold`
}

// want loads bits until there are `n`. It returns false if the input ends before that.
@[direct_array_access]
fn (mut r BitReader) want(n int) !bool {
	for r.bits < n {
		if r.pos == r.end {
			r.end = r.src.read(mut r.buf)!
			r.pos = 0
			if r.end == 0 {
				return false
			}
		}
		r.hold |= u64(r.buf[r.pos]) << r.bits
		r.pos++
		r.bits += 8
	}
	return true
}

fn (mut r BitReader) drop(n int) {
	r.hold >>= u64(n)
	r.bits -= n
}

// take returns the next `n` bits, 24 at most.
fn (mut r BitReader) take(n int) !int {
	if r.bits < n && !r.want(n)! {
		return CutOff{}
	}
	x := int(r.hold & ((u64(1) << n) - 1))
	r.drop(n)
	return x
}

fn (mut r BitReader) align() int {
	n := r.bits & 7
	x := int(r.hold & ((u64(1) << n) - 1))
	r.drop(n)
	return x
}

const max_code_length = 15
const fast_bits = 10

// Huffman is a canonical prefix code, as deflate and brotli use them.
struct Huffman {
mut:
	fast    []u16 // the symbol << 4 | the length of its code, for codes of up to 10 bits
	count   []int
	symbols []u16
	single  bool // the only symbol has a code of 0 bits
	empty   bool
}

// new_huffman makes the code from the lengths of the codes of all symbols. The second value is
// negative if there are too many codes, and positive if some are missing.
fn new_huffman(lengths []u8) (Huffman, int) {
	mut h := Huffman{
		fast:  []u16{len: 1 << fast_bits}
		count: []int{len: max_code_length + 1}
	}
	for length in lengths {
		h.count[length]++
	}
	h.empty = h.count[0] == lengths.len
	h.count[0] = 0
	mut left := 1
	mut offsets := []int{len: max_code_length + 2}
	mut next := []int{len: max_code_length + 2}
	for n in 1 .. max_code_length + 1 {
		left = left * 2 - h.count[n]
		if left < 0 {
			return h, left
		}
		offsets[n + 1] = offsets[n] + h.count[n]
		next[n + 1] = (next[n] + h.count[n]) << 1
	}
	h.symbols = []u16{len: offsets[max_code_length + 1]}
	for symbol, length in lengths {
		if length == 0 {
			continue
		}
		h.symbols[offsets[length]] = u16(symbol)
		offsets[length]++
		code := next[length]
		next[length]++
		if length > fast_bits {
			continue
		}
		mut reversed := 0
		for i in 0 .. length {
			reversed |= ((code >> i) & 1) << (length - 1 - i)
		}
		for i := reversed; i < h.fast.len; i += 1 << length {
			h.fast[i] = u16(symbol << 4 | length)
		}
	}
	return h, left
}

// single_symbol is a code that needs no bits.
fn single_symbol(symbol int) Huffman {
	return Huffman{
		symbols: [u16(symbol)]
		single:  true
	}
}

// symbol decodes the next symbol. It returns -1 if the bits are no code.
@[direct_array_access]
fn (mut r BitReader) symbol(h &Huffman) !int {
	if h.single {
		return int(h.symbols[0])
	}
	if r.bits < max_code_length {
		// less is left at the end of the input
		r.want(max_code_length)!
	}
	entry := h.fast[r.hold & ((1 << fast_bits) - 1)]
	if entry != 0 {
		length := int(entry & 15)
		if length > r.bits {
			return CutOff{}
		}
		r.drop(length)
		return int(entry >> 4)
	}
	mut code := 0
	mut first := 0
	mut index := 0
	for length in 1 .. max_code_length + 1 {
		if length > r.bits {
			return CutOff{}
		}
		code |= int((r.hold >> (length - 1)) & 1)
		count := h.count[length]
		if code - count < first {
			r.drop(length)
			return int(h.symbols[index + code - first])
		}
		index += count
		first = (first + count) << 1
		code <<= 1
	}
	return -1
}

// --------------------------------------------------------------------

// new_decoder returns a reader of the decoded body, like urllib3's _get_decoder().
fn new_decoder(encoding string, src ByteReader) !ByteReader {
	if encoding.contains_u8(`,`) {
		mut reader := src
		names := encoding.split(',').map(it.trim_space())
		if names.len > 5 {
			return decode_error('Too many content encodings in the chain: ${names.len} > 5')
		}
		for i := names.len - 1; i >= 0; i-- {
			reader = new_decoder(names[i], reader)!
		}
		return reader
	}
	match encoding {
		'gzip', 'x-gzip' {
			return new_inflate(src, .gzip)
		}
		'br' {
			return new_brotli(src)
		}
		'zstd' {
			return new_zstd(src)!
		}
		else {
			return new_inflate(src, .deflate)
		}
	}
}

const content_decoders = ['gzip', 'x-gzip', 'deflate', 'br', 'zstd']

// has_content_decoder tells if a body with this Content-Encoding is decoded. A list is if it has a
// known name.
fn has_content_decoder(encoding string) bool {
	return encoding in content_decoders
		|| (encoding.contains_u8(`,`) && encoding.split(',').any(it.trim_space() in content_decoders))
}
