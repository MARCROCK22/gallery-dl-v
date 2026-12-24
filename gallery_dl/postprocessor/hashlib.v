module postprocessor

import crypto.blake2b
import crypto.blake2s
import crypto.md5
import crypto.sha1
import crypto.sha256
import crypto.sha3
import crypto.sha512
import gallery_dl.value { new_error }

// Hash is an object of Python's hashlib.
@[heap]
struct Hash {
	update fn (data []u8) ! @[required]
	digest fn () ![]u8      @[required]
}

// hashlib_new is Python's hashlib.new(name), with the algorithms and the names that it has with
// OpenSSL 3.
fn hashlib_new(name string) !&Hash {
	return match algorithm(name) {
		'md5' {
			mut d := md5.new()
			&Hash{
				update: fn [mut d] (data []u8) ! {
					d.write(data)!
				}
				digest: fn [mut d] () ![]u8 {
					return d.sum([])
				}
			}
		}
		'md5-sha1' {
			mut d := md5.new()
			mut e := sha1.new()
			&Hash{
				update: fn [mut d, mut e] (data []u8) ! {
					d.write(data)!
					e.write(data)!
				}
				digest: fn [mut d, mut e] () ![]u8 {
					mut res := d.sum([])
					res << e.sum([])
					return res
				}
			}
		}
		'sha1' {
			mut d := sha1.new()
			&Hash{
				update: fn [mut d] (data []u8) ! {
					d.write(data)!
				}
				digest: fn [mut d] () ![]u8 {
					return d.sum([])
				}
			}
		}
		'sha224' { sha256_hash(sha256.new224()) }
		'sha256' { sha256_hash(sha256.new()) }
		'sha384' { sha512_hash(sha512.new384()) }
		'sha512' { sha512_hash(sha512.new()) }
		'sha512_224' { sha512_hash(sha512.new512_224()) }
		'sha512_256' { sha512_hash(sha512.new512_256()) }
		'sha3_224' { sha3_hash(sha3.new224()!) }
		'sha3_256' { sha3_hash(sha3.new256()!) }
		'sha3_384' { sha3_hash(sha3.new384()!) }
		'sha3_512' { sha3_hash(sha3.new512()!) }
		'blake2b' {
			mut d := blake2b.new512()!
			&Hash{
				update: fn [mut d] (data []u8) ! {
					d.write(data)!
				}
				digest: fn [mut d] () ![]u8 {
					return d.checksum()
				}
			}
		}
		'blake2s' {
			mut d := blake2s.new256()!
			&Hash{
				update: fn [mut d] (data []u8) ! {
					d.write(data)!
				}
				digest: fn [mut d] () ![]u8 {
					return d.checksum()
				}
			}
		}
		'sm3' {
			mut d := new_sm3()
			&Hash{
				update: fn [mut d] (data []u8) ! {
					d.write(data)
				}
				digest: fn [mut d] () ![]u8 {
					return d.checksum()
				}
			}
		}
		'shake' {
			&Hash{
				update: fn (_ []u8) ! {}
				digest: fn () ![]u8 {
					return new_error('TypeError', "hexdigest() missing required argument 'length' (pos 1)")
				}
			}
		}
		'null' {
			&Hash{
				update: fn (_ []u8) ! {}
				digest: fn () ![]u8 {
					return []u8{}
				}
			}
		}
		else {
			return new_error('ValueError', 'unsupported hash type ${name}')
		}
	}
}

fn algorithm(name string) string {
	match name {
		'sha512_224', 'SHA512_224' { return 'sha512_224' }
		'sha512_256', 'SHA512_256' { return 'sha512_256' }
		'sha3_224', 'sha3_256', 'sha3_384', 'sha3_512', 'blake2b', 'blake2s' { return name }
		'shake_128', 'shake_256' { return 'shake' }
		else {}
	}
	return match name.to_lower() {
		'md5', 'ssl3-md5' { 'md5' }
		'md5-sha1' { 'md5-sha1' }
		'sha1', 'sha-1', 'ssl3-sha1' { 'sha1' }
		'sha224', 'sha-224', 'sha2-224' { 'sha224' }
		'sha256', 'sha-256', 'sha2-256' { 'sha256' }
		'sha384', 'sha-384', 'sha2-384' { 'sha384' }
		'sha512', 'sha-512', 'sha2-512' { 'sha512' }
		'sha512-224', 'sha-512/224', 'sha2-512/224' { 'sha512_224' }
		'sha512-256', 'sha-512/256', 'sha2-512/256' { 'sha512_256' }
		'sha3-224' { 'sha3_224' }
		'sha3-256' { 'sha3_256' }
		'sha3-384' { 'sha3_384' }
		'sha3-512' { 'sha3_512' }
		'shake128', 'shake-128', 'shake256', 'shake-256' { 'shake' }
		'blake2b512', 'blake2b-512' { 'blake2b' }
		'blake2s256', 'blake2s-256' { 'blake2s' }
		'sm3' { 'sm3' }
		'null' { 'null' }
		else { '' }
	}
}

fn sha256_hash(digest &sha256.Digest) &Hash {
	mut d := unsafe { digest }
	return &Hash{
		update: fn [mut d] (data []u8) ! {
			d.write(data)!
		}
		digest: fn [mut d] () ![]u8 {
			return d.sum([])
		}
	}
}

fn sha512_hash(digest &sha512.Digest) &Hash {
	mut d := unsafe { digest }
	return &Hash{
		update: fn [mut d] (data []u8) ! {
			d.write(data)!
		}
		digest: fn [mut d] () ![]u8 {
			return d.sum([])
		}
	}
}

fn sha3_hash(digest &sha3.Digest) &Hash {
	mut d := unsafe { digest }
	return &Hash{
		update: fn [mut d] (data []u8) ! {
			d.write(data)!
		}
		digest: fn [mut d] () ![]u8 {
			return d.checksum()
		}
	}
}

// --------------------------------------------------------------------
// SM3 (GB/T 32905-2016), which vlib does not have

@[heap]
struct Sm3 {
mut:
	h      [8]u32
	block  []u8
	length u64
}

fn new_sm3() &Sm3 {
	return &Sm3{
		h: [u32(0x7380166f), 0x4914b2b9, 0x172442d7, 0xda8a0600, 0xa96f30bc, 0x163138aa, 0xe38dee4d,
			0xb0fb0e4e]!
	}
}

fn (mut d Sm3) write(data []u8) {
	d.length += u64(data.len)
	d.block << data
	mut pos := 0
	for d.block.len - pos >= 64 {
		d.compress(d.block[pos..pos + 64])
		pos += 64
	}
	d.block = d.block[pos..].clone()
}

fn (mut d Sm3) checksum() []u8 {
	bits := d.length * 8
	mut end := [u8(0x80)]
	for (d.block.len + end.len) % 64 != 56 {
		end << 0
	}
	for i in 0 .. 8 {
		end << u8(bits >> u64(56 - 8 * i))
	}
	d.write(end)
	mut res := []u8{cap: 32}
	for x in d.h {
		res << [u8(x >> 24), u8(x >> 16), u8(x >> 8), u8(x)]
	}
	return res
}

fn rotl(x u32, n int) u32 {
	bits := u32(n % 32)
	return if bits == 0 { x } else { (x << bits) | (x >> (32 - bits)) }
}

fn (mut d Sm3) compress(block []u8) {
	mut w := []u32{len: 68}
	for i in 0 .. 16 {
		w[i] = (u32(block[4 * i]) << 24) | (u32(block[4 * i + 1]) << 16) | (u32(block[4 * i + 2]) << 8) | u32(block[4 * i + 3])
	}
	for i in 16 .. 68 {
		x := w[i - 16] ^ w[i - 9] ^ rotl(w[i - 3], 15)
		w[i] = (x ^ rotl(x, 15) ^ rotl(x, 23)) ^ rotl(w[i - 13], 7) ^ w[i - 6]
	}

	mut a, mut b, mut c, mut dd := d.h[0], d.h[1], d.h[2], d.h[3]
	mut e, mut f, mut g, mut h := d.h[4], d.h[5], d.h[6], d.h[7]
	for i in 0 .. 64 {
		t := if i < 16 { u32(0x79cc4519) } else { u32(0x7a879d8a) }
		ss1 := rotl(rotl(a, 12) + e + rotl(t, i), 7)
		ss2 := ss1 ^ rotl(a, 12)
		ff := if i < 16 { a ^ b ^ c } else { (a & b) | (a & c) | (b & c) }
		gg := if i < 16 { e ^ f ^ g } else { (e & f) | (~e & g) }
		tt1 := ff + dd + ss2 + (w[i] ^ w[i + 4])
		tt2 := gg + h + ss1 + w[i]
		dd = c
		c = rotl(b, 9)
		b = a
		a = tt1
		h = g
		g = rotl(f, 19)
		f = e
		e = tt2 ^ rotl(tt2, 9) ^ rotl(tt2, 17)
	}
	for i, x in [a, b, c, dd, e, f, g, h] {
		d.h[i] ^= x
	}
}
