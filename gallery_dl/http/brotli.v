// A decoder for brotli, RFC 7932. brotli_dictionary.bin is its Appendix A; Google's brotli, which this
// format comes from, is under the MIT license.
module http

const brotli_dictionary = $embed_file('brotli_dictionary.bin').to_bytes()

// The words of a length are 1 << dictionary_bits[length] many and start at dictionary_offset[length].
const dictionary_bits = [0, 0, 0, 0, 10, 10, 11, 11, 10, 10, 10, 10, 10, 9, 9, 8, 7, 7, 8, 7, 7,
	6, 6, 5, 5]
const dictionary_offset = [0, 0, 0, 0, 0, 4096, 9216, 21504, 35840, 44032, 53248, 63488, 74752,
	87040, 93696, 100864, 104704, 106752, 108928, 113536, 115968, 118528, 119872, 121280, 122016]

// A transform is a prefix, what it does to the word, and a suffix. 1 to 9 omit that many of the last
// letters, 10 and 11 make the first or all letters uppercase, 12 to 20 omit the first letters.
const brotli_transforms = ['|0|', '|0| ', ' |0| ', '|12|', '|10| ', '|0| the ', ' |0|', 's |0| ',
	'|0| of ', '|10|', '|0| and ', '|13|', '|1|', ', |0| ', '|0|, ', ' |10| ', '|0| in ', '|0| to ',
	'e |0| ', '|0|"', '|0|.', '|0|">', '|0|\n', '|3|', '|0|]', '|0| for ', '|14|', '|2|', '|0| a ',
	'|0| that ', ' |10|', '|0|. ', '.|0|', ' |0|, ', '|15|', '|0| with ', "|0|'", '|0| from ',
	'|0| by ', '|16|', '|17|', ' the |0|', '|4|', '|0|. The ', '|11|', '|0| on ', '|0| as ', '|0| is ',
	'|7|', '|1|ing ', '|0|\n\t', '|0|:', ' |0|. ', '|0|ed ', '|20|', '|18|', '|6|', '|0|(', '|10|, ',
	'|8|', '|0| at ', '|0|ly ', ' the |0| of ', '|5|', '|9|', ' |10|, ', '|10|"', '.|0|(', '|11| ',
	'|10|">', '|0|="', ' |0|.', '.com/|0|', ' the |0| of the ', "|10|'", '|0|. This ', '|0|,',
	'.|0| ', '|10|(', '|10|.', '|0| not ', ' |0|="', '|0|er ', ' |11| ', '|0|al ', ' |11|', "|0|='",
	'|11|"', '|10|. ', ' |0|(', '|0|ful ', ' |10|. ', '|0|ive ', '|0|less ', "|11|'", '|0|est ',
	' |10|.', '|11|">', " |0|='", '|10|,', '|0|ize ', '|11|.', '\u00a0|0|', ' |0|,', '|10|="',
	'|11|="', '|0|ous ', '|11|, ', "|10|='", ' |10|,', ' |11|="', ' |11|, ', '|11|,', '|11|(',
	'|11|. ', ' |11|.', "|11|='", ' |11|. ', ' |10|="', " |11|='", " |10|='"]

const insert_base = [0, 1, 2, 3, 4, 5, 6, 8, 10, 14, 18, 26, 34, 50, 66, 98, 130, 194, 322, 578,
	1090, 2114, 6210, 22594]
const insert_extra = [0, 0, 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 7, 8, 9, 10, 12, 14, 24]
const copy_base = [2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 14, 18, 22, 30, 38, 54, 70, 102, 134, 198, 326,
	582, 1094, 2118]
const copy_extra = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 7, 8, 9, 10, 24]
const count_base = [1, 5, 9, 13, 17, 25, 33, 41, 49, 65, 81, 97, 113, 145, 177, 209, 241, 305,
	369, 497, 753, 1265, 2289, 4337, 8433, 16625]
const count_extra = [2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 6, 6, 7, 8, 9, 10, 11, 12,
	13, 24]

// The first insert and copy code of each 64 insert-and-copy symbols.
const insert_cell = [0, 0, 0, 0, 8, 8, 0, 16, 8, 16, 16]
const copy_cell = [0, 8, 0, 8, 0, 8, 16, 0, 16, 8, 16]

const brotli_length_order = [1, 2, 3, 4, 0, 5, 17, 6, 16, 7, 8, 9, 10, 11, 12, 13, 14, 15]
const brotli_length_bits = [2, 2, 2, 3, 2, 2, 2, 4, 2, 2, 2, 3, 2, 2, 2, 4]
const brotli_length_value = [0, 4, 3, 2, 0, 4, 3, 1, 0, 4, 3, 2, 0, 4, 3, 5]

// The contexts of a literal after text and after signed numbers, by the last byte and the one before.
const utf8_context_last = [u8(0), 0, 0, 0, 0, 0, 0, 0, 0, 4, 4, 0, 0, 4, 0, 0, 0, 0, 0, 0, 0, 0,
	0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 8, 12, 16, 12, 12, 20, 12, 16, 24, 28, 12, 12, 32, 12, 36, 12,
	44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 32, 32, 24, 40, 28, 12, 12, 48, 52, 52, 52, 48, 52,
	52, 52, 48, 52, 52, 52, 52, 52, 48, 52, 52, 52, 52, 52, 48, 52, 52, 52, 52, 52, 24, 12, 28,
	12, 12, 12, 56, 60, 60, 60, 56, 60, 60, 60, 56, 60, 60, 60, 60, 60, 56, 60, 60, 60, 60, 60,
	56, 60, 60, 60, 60, 60, 24, 12, 28, 12, 0]

fn utf8_context(last u8, before u8) int {
	a := if last < 0x80 {
		int(utf8_context_last[last])
	} else {
		int(last >> 6 & 1) << 1 | int(last & 1)
	}
	return a | match before {
		0...32, 127...223 { 0 }
		`0`...`9`, `A`...`Z`, 224...255 { 2 }
		`a`...`z` { 3 }
		else { 1 }
	}
}

fn signed_context(b u8) int {
	return match b {
		0 { 0 }
		1...15 { 1 }
		16...63 { 2 }
		64...127 { 3 }
		128...191 { 4 }
		192...239 { 5 }
		240...254 { 6 }
		255 { 7 }
	}
}

enum BrotliState {
	header
	meta_block
	uncompressed
	command
	literals
	distance
	copy
	word
	done
}

// BlockSplit is the block types and counts of the literals, the commands or the distances.
struct BlockSplit {
mut:
	types    int = 1
	left     int = 1 << 24
	current  int
	previous int = 1
	type_    Huffman
	count    Huffman
}

struct Brotli {
mut:
	in             BitReader
	state          BrotliState
	window         []u8 // grows up to `size`
	size           int
	total          u64
	last           bool
	left           int // bytes of the meta-block
	literals       int // left to insert
	copy           int // length of the copy
	distance       int
	implicit       bool // the command has no distance code
	distances      [4]int = [4, 11, 15, 16]!
	splits         [3]BlockSplit
	postfix        int
	direct         int
	modes          []u8
	literal_map    []u8
	distance_map   []u8
	literal_codes  []Huffman
	command_codes  []Huffman
	distance_codes []Huffman
	word           []u8 // left of a word of the dictionary
	written        int
	failed         ?IError
}

// has_brotli tells if `br` can be decoded.
pub fn has_brotli() bool {
	return true
}

fn new_brotli(src ByteReader) &Brotli {
	return &Brotli{
		in: BitReader{
			src: src
		}
	}
}

fn brotli_error() IError {
	return broken_data('error', 'brotli: decoder failed')
}

fn (mut d Brotli) read(mut buf []u8) !int {
	mut n := 0
	for n < buf.len && d.state != .done {
		if err := d.failed {
			if err is CutOff {
				d.state = .done
			} else if n == 0 {
				return err
			}
			break
		}
		d.written = n
		n = d.step(mut buf, n) or {
			d.failed = err
			d.written
		}
	}
	return n
}

@[direct_array_access; inline]
fn (mut d Brotli) put(b u8) {
	if d.total == u64(d.window.len) && d.window.len < d.size {
		d.window << []u8{len: d.window.len}
	}
	d.window[d.total & u64(d.window.len - 1)] = b
	d.total++
}

@[direct_array_access; inline]
fn (d &Brotli) back(distance int) u8 {
	return if u64(distance) > d.total {
		0
	} else {
		d.window[(d.total - u64(distance)) & u64(d.window.len - 1)]
	}
}

@[direct_array_access]
fn (mut d Brotli) step(mut buf []u8, start int) !int {
	mut n := start
	match d.state {
		.header {
			bits := d.window_bits()!
			d.size = 1 << bits
			d.window = []u8{len: if d.size < 65536 { d.size } else { 65536 }}
			d.state = .meta_block
		}
		.meta_block {
			if d.last {
				d.state = .done
			} else {
				d.meta_block()!
			}
		}
		.uncompressed {
			for n < buf.len && d.left > 0 {
				b := u8(d.in.take(8)!)
				buf[n] = b
				d.put(b)
				d.left--
				n++
				d.written = n
			}
			if d.left == 0 {
				d.state = .meta_block
			}
		}
		.command {
			d.command()!
		}
		.literals {
			for n < buf.len && d.literals > 0 {
				b := d.literal()!
				buf[n] = b
				d.put(b)
				d.literals--
				d.left--
				n++
				d.written = n
			}
			if d.literals == 0 {
				d.state = if d.left == 0 { .meta_block } else { .distance }
			}
		}
		.distance {
			d.read_distance()!
		}
		.copy {
			for n < buf.len && d.copy > 0 {
				b := d.back(d.distance)
				buf[n] = b
				d.put(b)
				d.copy--
				d.left--
				n++
			}
			if d.copy == 0 {
				d.state = if d.left == 0 { .meta_block } else { .command }
			}
		}
		.word {
			for n < buf.len && d.copy < d.word.len {
				buf[n] = d.word[d.copy]
				d.put(d.word[d.copy])
				d.copy++
				d.left--
				n++
			}
			if d.copy == d.word.len {
				d.state = if d.left == 0 { .meta_block } else { .command }
			}
		}
		.done {}
	}
	return n
}

fn (mut d Brotli) window_bits() !int {
	if d.in.take(1)! == 0 {
		return 16
	}
	high := d.in.take(3)!
	if high != 0 {
		return 17 + high
	}
	low := d.in.take(3)!
	if low == 1 {
		return brotli_error()
	}
	return if low == 0 { 17 } else { 8 + low }
}

fn (mut d Brotli) meta_block() ! {
	d.last = d.in.take(1)! == 1
	if d.last && d.in.take(1)! == 1 {
		d.state = .done
		return
	}
	nibbles := d.in.take(2)! + 4
	if nibbles == 7 {
		// metadata, which is skipped
		if d.last || d.in.take(1)! != 0 {
			return brotli_error()
		}
		size := d.in.take(2)!
		mut skip := 0
		for i in 0 .. size {
			b := d.in.take(8)!
			if b == 0 && i == size - 1 && size > 1 {
				return brotli_error()
			}
			skip |= b << (8 * i)
		}
		if d.in.align() != 0 {
			return brotli_error()
		}
		if size > 0 {
			for _ in 0 .. skip + 1 {
				d.in.take(8)!
			}
		}
		return
	}
	mut length := 0
	for i in 0 .. nibbles {
		nibble := d.in.take(4)!
		if nibble == 0 && i == nibbles - 1 && nibbles > 4 {
			return brotli_error()
		}
		length |= nibble << (4 * i)
	}
	d.left = length + 1
	if !d.last && d.in.take(1)! == 1 {
		if d.in.align() != 0 {
			return brotli_error()
		}
		d.state = .uncompressed
		return
	}

	for i in 0 .. 3 {
		d.splits[i] = BlockSplit{}
		types := d.var_length()!
		if types >= 2 {
			d.splits[i].types = types
			d.splits[i].type_ = d.prefix_code(types + 2)!
			d.splits[i].count = d.prefix_code(26)!
			d.splits[i].left = d.block_count(i)!
		}
	}
	d.postfix = d.in.take(2)!
	d.direct = d.in.take(4)! << d.postfix
	d.modes = []u8{}
	for _ in 0 .. d.splits[0].types {
		d.modes << u8(d.in.take(2)!)
	}
	literal_trees := d.var_length()!
	d.literal_map = d.context_map(literal_trees, d.splits[0].types << 6)!
	distance_trees := d.var_length()!
	d.distance_map = d.context_map(distance_trees, d.splits[2].types << 2)!
	d.literal_codes = d.prefix_codes(literal_trees, 256)!
	d.command_codes = d.prefix_codes(d.splits[1].types, 704)!
	d.distance_codes = d.prefix_codes(distance_trees, 16 + d.direct + (48 << d.postfix))!
	d.state = .command
}

// var_length reads a number from 1 to 256.
fn (mut d Brotli) var_length() !int {
	if d.in.take(1)! == 0 {
		return 1
	}
	bits := d.in.take(3)!
	return 1 + (1 << bits) + d.in.take(bits)!
}

fn (mut d Brotli) context_map(trees int, size int) ![]u8 {
	mut context_map := []u8{cap: size}
	if trees < 2 {
		return []u8{len: size}
	}
	max_run := if d.in.take(1)! == 1 { d.in.take(4)! + 1 } else { 0 }
	code := d.prefix_code(trees + max_run)!
	for context_map.len < size {
		symbol := d.symbol(&code)!
		if symbol == 0 {
			context_map << 0
		} else if symbol > max_run {
			context_map << u8(symbol - max_run)
		} else {
			run := (1 << symbol) + d.in.take(symbol)!
			if context_map.len + run > size {
				return brotli_error()
			}
			context_map << []u8{len: run}
		}
	}
	if d.in.take(1)! == 1 {
		// undo the move-to-front transform
		mut front := []u8{len: 256, init: u8(index)}
		for i, position in context_map {
			b := front[position]
			for k := int(position); k > 0; k-- {
				front[k] = front[k - 1]
			}
			front[0] = b
			context_map[i] = b
		}
	}
	return context_map
}

fn (mut d Brotli) prefix_codes(n int, alphabet int) ![]Huffman {
	mut codes := []Huffman{cap: n}
	for _ in 0 .. n {
		codes << d.prefix_code(alphabet)!
	}
	return codes
}

fn (mut d Brotli) prefix_code(alphabet int) !Huffman {
	skip := d.in.take(2)!
	mut lengths := []u8{len: alphabet}
	if skip == 1 {
		mut bits := 0
		for alphabet - 1 >= 1 << bits {
			bits++
		}
		mut symbols := []int{}
		for _ in 0 .. d.in.take(2)! + 1 {
			symbol := d.in.take(bits)!
			if symbol >= alphabet || symbol in symbols {
				return brotli_error()
			}
			symbols << symbol
		}
		if symbols.len == 1 {
			return single_symbol(symbols[0])
		}
		sizes := match symbols.len {
			2 { [1, 1] }
			3 { [1, 2, 2] }
			else {
				if d.in.take(1)! == 0 { [2, 2, 2, 2] } else { [1, 2, 3, 3] }
			}
		}
		for i, symbol in symbols {
			lengths[symbol] = u8(sizes[i])
		}
		code, _ := new_huffman(lengths)
		return code
	}

	mut sizes := []u8{len: 18}
	mut space := 32
	mut used := 0
	for i in skip .. 18 {
		// the code of a length has 4 bits at most, which may be more than what is left
		d.in.want(4)!
		bits := int(d.in.hold & 15)
		size := brotli_length_value[bits]
		d.in.take(brotli_length_bits[bits])!
		sizes[brotli_length_order[i]] = u8(size)
		if size != 0 {
			space -= 32 >> size
			used++
			if space <= 0 {
				break
			}
		}
	}
	if used != 1 && space != 0 {
		return brotli_error()
	}
	size_code := if used == 1 {
		single_symbol(sizes.index(sizes.filter(it != 0)[0]))
	} else {
		code, _ := new_huffman(sizes)
		code
	}

	mut symbol := 0
	mut previous := u8(8)
	mut repeat := 0
	mut repeated := u8(0)
	space = 32768
	for symbol < alphabet && space > 0 {
		size := d.symbol(&size_code)!
		if size < 16 {
			repeat = 0
			lengths[symbol] = u8(size)
			symbol++
			if size != 0 {
				previous = u8(size)
				space -= 32768 >> size
			}
			continue
		}
		bits := if size == 16 { 2 } else { 3 }
		length := if size == 16 { previous } else { u8(0) }
		if repeated != length {
			repeat = 0
			repeated = length
		}
		old := repeat
		if repeat > 0 {
			repeat = (repeat - 2) << bits
		}
		repeat += d.in.take(bits)! + 3
		if symbol + repeat - old > alphabet {
			return brotli_error()
		}
		for _ in old .. repeat {
			lengths[symbol] = length
			symbol++
		}
		if length != 0 {
			space -= (repeat - old) << (15 - length)
		}
	}
	if space != 0 {
		return brotli_error()
	}
	code, _ := new_huffman(lengths)
	return code
}

fn (mut d Brotli) symbol(h &Huffman) !int {
	symbol := d.in.symbol(h)!
	return if symbol < 0 { brotli_error() } else { symbol }
}

fn (mut d Brotli) block_count(kind int) !int {
	symbol := d.symbol(&d.splits[kind].count)!
	return count_base[symbol] + d.in.take(count_extra[symbol])!
}

// next_block counts a symbol of this kind, and starts the next block when the last one has ended.
fn (mut d Brotli) next_block(kind int) ! {
	if d.splits[kind].left == 0 {
		symbol := d.symbol(&d.splits[kind].type_)!
		current, previous := d.splits[kind].current, d.splits[kind].previous
		next := match symbol {
			0 { previous }
			1 { (current + 1) % d.splits[kind].types }
			else { symbol - 2 }
		}
		d.splits[kind].previous = current
		d.splits[kind].current = next
		d.splits[kind].left = d.block_count(kind)!
	}
	d.splits[kind].left--
}

fn (mut d Brotli) command() ! {
	d.next_block(1)!
	symbol := d.symbol(&d.command_codes[d.splits[1].current])!
	insert := insert_cell[symbol >> 6] + (symbol >> 3 & 7)
	copied := copy_cell[symbol >> 6] + (symbol & 7)
	d.literals = insert_base[insert] + d.in.take(insert_extra[insert])!
	d.copy = copy_base[copied] + d.in.take(copy_extra[copied])!
	d.implicit = symbol < 128
	if d.literals > d.left {
		return brotli_error()
	}
	d.state = .literals
}

@[direct_array_access]
fn (mut d Brotli) literal() !u8 {
	d.next_block(0)!
	kind := d.splits[0].current
	last, before := d.back(1), d.back(2)
	context := match d.modes[kind] {
		0 { int(last & 0x3f) }
		1 { int(last >> 2) }
		2 { utf8_context(last, before) }
		else { signed_context(last) << 3 | signed_context(before) }
	}
	return u8(d.symbol(&d.literal_codes[d.literal_map[kind << 6 | context]])!)
}

fn (mut d Brotli) read_distance() ! {
	mut code := 0
	if !d.implicit {
		d.next_block(2)!
		context := if d.copy > 4 { 3 } else { d.copy - 2 }
		tree := d.distance_map[d.splits[2].current << 2 | context]
		code = d.symbol(&d.distance_codes[tree])!
	}
	if code < 16 {
		d.distance = match code {
			0...3 { d.distances[code] }
			4...9 { d.distances[0] + distance_delta(code - 4) }
			else { d.distances[1] + distance_delta(code - 10) }
		}
	} else if code < 16 + d.direct {
		d.distance = code - 15
	} else {
		x := code - d.direct - 16
		bits := 1 + (x >> (d.postfix + 1))
		high := x >> d.postfix
		offset := ((2 + (high & 1)) << bits) - 4
		d.distance = ((offset + d.in.take(bits)!) << d.postfix) + (x & ((1 << d.postfix) - 1)) +
			d.direct + 1
	}
	if d.distance <= 0 {
		return brotli_error()
	}
	max := if d.total < u64(d.size - 16) { int(d.total) } else { d.size - 16 }
	if d.distance > max {
		d.dictionary_word(d.distance - max - 1)!
		return
	}
	if d.copy > d.left {
		return brotli_error()
	}
	if code != 0 {
		d.distances = [d.distance, d.distances[0], d.distances[1], d.distances[2]]!
	}
	d.state = .copy
}

// distance_delta is -1, 1, -2, 2, -3, 3.
fn distance_delta(i int) int {
	return if i & 1 == 0 { -(i / 2 + 1) } else { i / 2 + 1 }
}

fn (mut d Brotli) dictionary_word(address int) ! {
	if d.copy < 4 || d.copy > 24 {
		return brotli_error()
	}
	index := address & ((1 << dictionary_bits[d.copy]) - 1)
	number := address >> dictionary_bits[d.copy]
	if number >= brotli_transforms.len {
		return brotli_error()
	}
	offset := dictionary_offset[d.copy] + index * d.copy
	d.word = transform_word(brotli_dictionary[offset..offset + d.copy], brotli_transforms[number])
	if d.word.len > d.left {
		return brotli_error()
	}
	d.copy = 0
	d.state = .word
}

fn transform_word(word []u8, transform string) []u8 {
	parts := transform.split('|')
	kind := parts[1].int()
	mut w := word.clone()
	if kind >= 12 {
		w = w[if kind - 11 < w.len { kind - 11 } else { w.len }..].clone()
	} else if kind >= 10 {
		for i := 0; i < w.len; {
			// a simple model of uppercase in UTF-8, which works for Latin, Greek and Cyrillic
			if w[i] < 0xc0 {
				if w[i] >= `a` && w[i] <= `z` {
					w[i] ^= 32
				}
				i++
			} else if w[i] < 0xe0 {
				if i + 1 < w.len {
					w[i + 1] ^= 32
				}
				i += 2
			} else {
				if i + 2 < w.len {
					w[i + 2] ^= 5
				}
				i += 3
			}
			if kind == 10 {
				break
			}
		}
	} else {
		w = w[..if kind < w.len { w.len - kind } else { 0 }].clone()
	}
	mut result := parts[0].bytes()
	result << w
	result << parts[2].bytes()
	return result
}

fn (mut d Brotli) close() {
	d.in.src.close()
}
