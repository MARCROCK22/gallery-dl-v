module http

import compress.zstd

// Zstd decodes zstd with the library that comes with V.
@[heap]
struct Zstd {
mut:
	src   ByteReader
	ctx   &zstd.DCtx
	buf   []u8 = []u8{len: 16384}
	input zstd.InBuffer
	// a frame has started and not ended yet
	inside bool
	ended  bool
}

// has_zstd tells if `zstd` can be decoded.
pub fn has_zstd() bool {
	return true
}

fn new_zstd(src ByteReader) !&Zstd {
	return &Zstd{
		src: src
		ctx: zstd.new_dctx()!
	}
}

fn (mut d Zstd) read(mut buf []u8) !int {
	if d.ended {
		return 0
	}
	mut output := zstd.OutBuffer{
		dst:  buf.data
		size: uint(buf.len)
	}
	for output.pos == 0 {
		if d.input.pos == d.input.size {
			n := d.src.read(mut d.buf)!
			if n == 0 && !d.inside {
				d.free()
				return 0
			}
			d.input = zstd.InBuffer{
				src:  d.buf.data
				size: uint(n)
			}
			if n == 0 {
				// the decoder may still hold a part of its output
				d.decompress(mut output)!
				if output.pos == 0 {
					d.free()
					return decode_error('Zstandard data is incomplete')
				}
				break
			}
		}
		d.decompress(mut output)!
	}
	return int(output.pos)
}

fn (mut d Zstd) decompress(mut output zstd.OutBuffer) ! {
	left := d.ctx.decompress_stream(&output, &d.input) or {
		d.free()
		return broken_data('ZstdError', 'zstd decompressor error: ${err.msg()}')
	}
	d.inside = left != 0
}

fn (mut d Zstd) free() {
	if !d.ended {
		d.ended = true
		d.ctx.free_dctx()
	}
}

fn (mut d Zstd) close() {
	d.free()
	d.src.close()
}
