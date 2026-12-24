// Upstream has no tests for aes.py. These check it against the vectors of the standards, which
// upstream's functions agree with, and against what upstream's functions return for other input.
module aes

import encoding.hex
import gallery_dl.value

fn h(s string) []u8 {
	return hex.decode(s.replace(' ', '')) or { panic(err) }
}

fn seq(n int) []u8 {
	return []u8{len: n, init: u8(index)}
}

fn error_of(f fn () ![]u8) string {
	data := f() or { return err.msg() }
	return 'no error: ${data.hex()}'
}

struct Vector {
	key    string
	cipher string
}

const key_128 = '2b7e151628aed2a6abf7158809cf4f3c'
const key_192 = '8e73b0f7da0e6452c810f32b809079e562f8ead2522c6b7b'
const key_256 = '603deb1015ca71be2b73aef0857d77811f352c073b6108d72d9810a30914dff4'

// FIPS-197, appendix A
fn test_key_expansion() {
	expanded := {
		key_128: '2b7e151628aed2a6abf7158809cf4f3c a0fafe1788542cb123a339392a6c7605
			f2c295f27a96b9435935807a7359f67f 3d80477d4716fe3e1e237e446d7a883b
			ef44a541a8525b7fb671253bdb0bad00 d4d1c6f87c839d87caf2b8bc11f915bc
			6d88a37a110b3efddbf98641ca0093fd 4e54f70e5f5fc9f384a64fb24ea6dc4f
			ead27321b58dbad2312bf5607f8d292f ac7766f319fadc2128d12941575c006e
			d014f9a8c9ee2589e13f0cc8b6630ca6'
		key_192: '8e73b0f7da0e6452c810f32b809079e5 62f8ead2522c6b7bfe0c91f72402f5a5
			ec12068e6c827f6b0e7a95b95c56fec2 4db7b4bd69b5411885a74796e92538fd
			e75fad44bb095386485af05721efb14f a448f6d94d6dce24aa326360113b30e6
			a25e7ed583b1cf9a27f939436a94f767 c0a69407d19da4e1ec1786eb6fa64971
			485f703222cb8755e26d135233f0b7b3 40beeb282f18a2596747d26b458c553e
			a7e1466c9411f1df821f750aad07d753 ca4005388fcc5006282d166abc3ce7b5
			e98ba06f448c773c8ecc720401002202'
		key_256: '603deb1015ca71be2b73aef0857d7781 1f352c073b6108d72d9810a30914dff4
			9ba354118e6925afa51a8b5f2067fcde a8b09c1a93d194cdbe49846eb75d5b9a
			d59aecb85bf3c917fee94248de8ebe96 b5a9328a2678a647983122292f6c79b3
			812c81addadf48ba24360af2fab8b464 98c5bfc9bebd198e268c3ba709e04214
			68007bacb2df331696e939e46c518d80 c814e20476a9fb8a5025c02d59c58239
			de1369676ccc5a71fa2563959674ee15 5886ca5d2e2f31d77e0af1fa27cf73c3
			749c47ab18501ddae2757e4f7401905a cafaaae3e4d59b349adf6acebd10190d
			fe4890d1e6188d0b046df344706c631e'
	}
	for key, want in expanded {
		assert key_expansion(h(key))! == h(want.replace('\n', '').replace('\t', ''))
	}
}

// Keys of any size have a result or an error in upstream.
fn test_key_expansion_of_other_sizes() {
	// the length and the last block of the expanded key of 00 01 02 03 ...
	expanded := {
		5:  '128 91b1ed45aa44df418dee9b9ecc637505'
		6:  '128 abe32ceb5886c289689a9a0faa13f295'
		7:  '128 dc9ecdea98c4791a827b6d8246027700'
		8:  '144 105a9dca050c2795f596b7a1f09a9034'
		9:  '144 e8e134a113875d0b48bfca66b6ac4d3b'
		10: '144 911493b8771253a81343486989553f7b'
		11: '144 eb63161a2a58b41ad7bf01fe6b6ab8d4'
		12: '160 30c4fc733ec1b083dd7b907d27a403b2'
		13: '160 61d3344585e66e85d29749b8e56cbfed'
		14: '160 81691d3640eacf568874f3d6378841f3'
		15: '160 4394a10ed5bc78714c219aa3c97d26a8'
		16: '176 13111d7fe3944a17f307a78b4d2b30c5'
		17: '176 d6dfb1956a9184875c85cdd328c3aaac'
		18: '176 b1977957f82b4ae10c6bdccd1b9d2ad8'
		19: '176 af665ddd167c32898fa47c895eb3006f'
		24: '208 a4970a331a78dc09c418c271e3a41d5d'
		32: '240 24fc79ccbf0979e9371ac23c6d68de36'
	}
	assert error_of(fn () ![]u8 {
		return key_expansion([])
	}) == 'list index out of range'
	for size in 1 .. 41 {
		if want := expanded[size] {
			key := key_expansion(seq(size))!
			assert '${key.len} ${key#[-16..].hex()}' == want
		} else {
			assert error_of(fn [size] () ![]u8 {
				return key_expansion(seq(size))
			}) == 'tuple index out of range'
		}
	}
}

// FIPS-197, appendix B and C
fn test_aes_encrypt_and_decrypt() {
	assert aes_encrypt(h('3243f6a8885a308d313198a2e0370734'), key_expansion(h(key_128))!)! == h('3925841d02dc09fbdc118597196a0b32')

	plain := h('00112233445566778899aabbccddeeff')
	for size, cipher in {
		16: '69c4e0d86a7b0430d8cdb78070b4c55a'
		24: 'dda97ca4864cdfe06eaf70a0ec0d7191'
		32: '8ea2b7ca516745bfeafc49904b496089'
	} {
		expanded_key := key_expansion(seq(size))!
		assert aes_encrypt(plain, expanded_key)! == h(cipher)
		assert aes_decrypt(h(cipher), expanded_key)! == plain
	}

	assert error_of(fn () ![]u8 {
		return aes_encrypt(seq(15), key_expansion(seq(16))!)
	}) == 'list index out of range'
	assert error_of(fn () ![]u8 {
		return aes_decrypt(seq(15), key_expansion(seq(16))!)
	}) == 'list index out of range'
}

// NIST SP 800-38A, appendix F
const plaintext = '6bc1bee22e409f96e93d7e117393172a ae2d8a571e03ac9c9eb76fac45af8e51 30c81c46a35ce411e5fbc1191a0a52ef f69f2445df4f9b17ad2b417be66c3710'

fn test_ecb() {
	for vector in [
		Vector{key_128, '3ad77bb40d7a3660a89ecaf32466ef97 f5d3d58503b9699de785895a96fdbaaf 43b1cd7f598ece23881b00e3ed030688 7b0c785e27e8ad3f8223207104725dd4'},
		Vector{key_192, 'bd334f1d6e45f25ff712a214571fa5cc 974104846d0ad3ad7734ecb3ecee4eef ef7afd2270e2e60adce0ba2face6444e 9a4b41ba738d6c72fb16691603c18e0e'},
		Vector{key_256, 'f3eed1bdb5d2a03c064b5a7e3db181f8 591ccb10d410ed26dc5ba74a31362870 b6ed21b99ca6f4f9f153e7b1beafed1d 23304b7a39f9f3ff067d8d8f9e24ecc7'},
	] {
		assert aes_ecb_encrypt(h(plaintext), h(vector.key))! == h(vector.cipher)
		assert aes_ecb_decrypt(h(vector.cipher), h(vector.key))! == h(plaintext)
	}
	assert aes_ecb_encrypt([], h(key_128))! == []
	assert aes_ecb_decrypt([], h(key_128))! == []
	assert error_of(fn () ![]u8 {
		return aes_ecb_encrypt(seq(24), h(key_128))
	}) == 'list index out of range'
	assert error_of(fn () ![]u8 {
		return aes_ecb_decrypt(seq(20), h(key_128))
	}) == 'list index out of range'
}

fn test_cbc() {
	iv := seq(16)
	for vector in [
		Vector{key_128, '7649abac8119b246cee98e9b12e9197d 5086cb9b507219ee95db113a917678b2 73bed6b8e3c1743b7116e69e22229516 3ff1caa1681fac09120eca307586e1a7'},
		Vector{key_192, '4f021db243bc633d7178183a9fa071e8 b4d9ada9ad7dedf4e5e738763f69145a 571b242012fb7ae07fa9baac3df102e0 08b0e27988598881d920a9e64f5615cd'},
		Vector{key_256, 'f58c4c04d6e5f1ba779eabfb5f7bfbd6 9cfc4e967edb808d679f777bc6702c7d 39f23369a9d9bacfa530e26304231461 b2eb05e2c39be9fcda6c19078c6a9d1b'},
	] {
		assert aes_cbc_encrypt(h(plaintext), h(vector.key), iv)! == h(vector.cipher)
		assert aes_cbc_decrypt(h(vector.cipher), h(vector.key), iv)! == h(plaintext)
		assert aes_cbc_decrypt_bytes(h(vector.cipher), h(vector.key), iv)! == h(plaintext)
	}
}

fn test_ctr() {
	iv := h('f0f1f2f3f4f5f6f7f8f9fafbfcfdfeff')
	for vector in [
		Vector{key_128, '874d6191b620e3261bef6864990db6ce 9806f66b7970fdff8617187bb9fffdff 5ae4df3edbd5d35e5b4f09020db03eab 1e031dda2fbe03d1792170a0f3009cee'},
		Vector{key_192, '1abc932417521ca24f2b0459fe7e6e0b 090339ec0aa6faefd5ccc2c6f4ce8e94 1e36b26bd1ebc670d1bd1d665620abf7 4f78a7f6d29809585a97daec58c6b050'},
		Vector{key_256, '601ec313775789a5b7a7f504bbf3d228 f443e3ca4d62b59aca84e990cacaf5c5 2b0930daa23de94ce87017ba2d84988d dfc9c58db67aada613c2dd08457941a6'},
	] {
		assert aes_ctr_encrypt(h(plaintext), h(vector.key), iv)! == h(vector.cipher)
		assert aes_ctr_decrypt(h(vector.cipher), h(vector.key), iv)! == h(plaintext)
	}
}

// The key and the IV of the tests of yt-dlp's aes module. Everything from here on is what
// upstream's functions return.
const msg_key = [u8(0x20), 0x15, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
const msg_iv = msg_key
const secret_msg = 'Secret message goes here'

fn test_cbc_padding() {
	for msg, cipher in {
		'':                 ''
		'a':                '988fb73c3dc3342237a8f0ba6448321d'
		secret_msg:         '97922be50bc318916b79396d26b3b540e627c2962ec87588ab392d5b9e7cf1cd'
		'0123456789abcdef': '351a8e4482a712f51dd18495d92b452a'
	} {
		assert aes_cbc_encrypt(msg.bytes(), msg_key, msg_iv)! == h(cipher)
	}
	assert aes_cbc_decrypt_bytes([], msg_key, msg_iv)! == []
	assert aes_cbc_decrypt_bytes(h('988fb73c3dc3342237a8f0ba6448321d'), msg_key, msg_iv)!.hex() == '610f0f0f0f0f0f0f0f0f0f0f0f0f0f0f'

	cipher := h('97922be50bc318916b79396d26b3b540e627c2962ec87588ab392d5b9e7cf1cd')
	padded := aes_cbc_decrypt_bytes(cipher, msg_key, msg_iv)!
	assert padded.hex() == '536563726574206d65737361676520676f657320686572650808080808080808'
	assert unpad_pkcs7(padded)!.bytestr() == secret_msg

	// a block that is not complete, and an IV that is too short
	assert aes_cbc_decrypt(cipher[..20], msg_key, msg_iv)!.hex() == '536563726574206d6573736167652067ba8a5e65'
	assert aes_cbc_decrypt(cipher, msg_key, msg_iv[..12])!.hex() == '536563726574206d657373616f657320686572650808080808080808'
	assert error_of(fn () ![]u8 {
		return aes_cbc_encrypt('Secret'.bytes(), msg_key, msg_iv[..12])
	}) == 'list index out of range'

	// the wrong key: the padding is wrong, too, and removes everything
	mut wrong_key := msg_key.clone()
	wrong_key[15] = 1
	garbage := aes_cbc_decrypt(cipher, wrong_key, msg_iv)!
	assert garbage.hex() == 'e0706d2e5df69d0719e59b2e1df728ca4821d91eef0c9ed1f49fc75d4bdd6c72'
	assert unpad_pkcs7(garbage)! == []

	assert error_of(fn [cipher] () ![]u8 {
		return aes_cbc_decrypt(cipher, seq(20), msg_iv)
	}) == 'tuple index out of range'
	assert error_of(fn [cipher] () ![]u8 {
		return aes_cbc_decrypt(cipher, [], msg_iv)
	}) == 'list index out of range'
}

fn test_unpad_pkcs7() {
	assert unpad_pkcs7('abc\x01'.bytes())!.bytestr() == 'abc'
	assert unpad_pkcs7('abc\x02'.bytes())!.bytestr() == 'ab'
	assert unpad_pkcs7('abc\x04'.bytes())! == []
	assert unpad_pkcs7('abc\x05'.bytes())! == []
	assert unpad_pkcs7([u8(`a`), 0])! == []
	assert unpad_pkcs7([u8(0)])! == []
	assert unpad_pkcs7([]u8{len: 16, init: 16})! == []
	assert unpad_pkcs7('abcdefgh'.bytes())! == []
	assert error_of(fn () ![]u8 {
		return unpad_pkcs7([])
	}) == 'index out of range'
}

fn test_ctr_of_other_sizes() {
	assert aes_ctr_encrypt(secret_msg.bytes(), msg_key, msg_iv)!.hex() == '03c7ddd48eb3bc1a2a4fdc31122b3841696fd17ab523af08'
	assert aes_ctr_encrypt([], msg_key, msg_iv)! == []
	// the counter starts again at 0
	assert aes_ctr_encrypt([]u8{len: 40}, msg_key, []u8{len: 16, init: 255})!.hex() == '4985433829240c53387bc4fc75500b8324f21ddecfa0a636b61167a7074f5afb2a2285752bf5e75f'
	assert error_of(fn () ![]u8 {
		return aes_ctr_encrypt([u8(1)], msg_key, msg_iv[..12])
	}) == 'list index out of range'
}

struct GcmVector {
	key    string
	plain  string
	nonce  string
	cipher string
	tag    string
}

const gcm_key = 'feffe9928665731c6d6a8f9467308308'
const gcm_plain = 'd9313225f88406e5a55909c5aff5269a86a7a9531534f7da2e4c303d8a318a721c3c0c95956809532fcf0e2449a6b525b16aedf5aa0de657ba637b391aafd255'
const gcm_nonce = 'cafebabefacedbaddecaf888'

fn test_gcm() {
	zeros := '00'.repeat(32)
	for vector in [
		// the test cases of the specification without additional data: 1, 2, 3, 7, 8, 9, 13, 14, 15
		GcmVector{zeros[..32], '', zeros[..24], '', '58e2fccefa7e3061367f1d57a4e7455a'},
		GcmVector{zeros[..32], zeros[..32], zeros[..24], '0388dace60b6a392f328c2b971b2fe78', 'ab6e47d42cec13bdf53a67b21257bddf'},
		GcmVector{gcm_key, gcm_plain, gcm_nonce, '42831ec2217774244b7221b784d0d49ce3aa212f2c02a4e035c17e2329aca12e21d514b25466931c7d8f6a5aac84aa051ba30b396a0aac973d58e091473f5985', '4d5c2af327cd64a62cf35abd2ba6fab4'},
		GcmVector{zeros[..48], '', zeros[..24], '', 'cd33b28ac773f74ba00ed1f312572435'},
		GcmVector{zeros[..48], zeros[..32], zeros[..24], '98e7247c07f0fe411c267e4384b0f600', '2ff58d80033927ab8ef4d4587514f0fb'},
		GcmVector{gcm_key + gcm_key[..16], gcm_plain, gcm_nonce, '3980ca0b3c00e841eb06fac4872a2757859e1ceaa6efd984628593b40ca1e19c7d773d00c144c525ac619d18c84a3f4718e2448b2fe324d9ccda2710acade256', '9924a7c8587336bfb118024db8674a14'},
		GcmVector{zeros, '', zeros[..24], '', '530f8afbc74536b9a963b4f1c4cb738b'},
		GcmVector{zeros, zeros[..32], zeros[..24], 'cea7403d4d606b6e074ec5d3baf39d18', 'd0d1c8a799996bf0265b98b5d48ab919'},
		GcmVector{gcm_key + gcm_key, gcm_plain, gcm_nonce, '522dc1f099567d07f47f37a32a84427d643a8cdcbfe5c0c97598a2bd2555d1aa8cb08e48590dbb3da7b08b1056828838c5f61e6393ba7a0abcc9f662898015ad', 'b094dac5d93471bdec1a502270e3cc6c'},
		// and nonces that do not have 12 bytes, with data that does not fill its last block
		GcmVector{gcm_key, gcm_plain[..120], 'cafebabefacedbad', '61353b4c2806934a777ff51fa22a4755699b2a714fcdc6f83766e5f97b6c742373806900e49f24b22b097544d4896b424989b5e1ebac0f07c23f4598', 'a1ce3697b50bc30ed84aa356f34b4a09'},
		GcmVector{gcm_key, gcm_plain[..120], '9313225df88406e555909c5aff5269aa6a7a9538534f7da1e4c303d2a318a728c3c0c95156809539fcf0e2429a6b525416aedbf5a0de6a57a637b39b', '8ce24998625615b603a033aca13fb894be9112a5c3a211a8ba262a3cca7e2ca701e4a9a4fba43c90ccdcb281d48c7c6fd62875d2aca417034c34aee5', 'f64021ded4cecf71c87bb62049706692'},
		GcmVector{gcm_key, gcm_plain[..120], '000102030405060708090a0b0c0d0e0f', '9333269f7190747c0c40f4e68b264bccb425eb7f01668da81e32f7c519b375249297ea2dc3f88c3a2b1c70373831df37959db053642fb009a4710555', '7544c8fbb3cd11612988b735cf312149'},
		GcmVector{gcm_key, gcm_plain[..120], '', 'a723d12b3ebff37b882445224ee18ad9cc171db1314486055084ad999f2979dfddc8a9273f05dda9df081b0ab170b5189f3727bafc8c1035a6ff3fe5', '6672fbec055ee1c4e039931d20327355'},
	] {
		assert aes_gcm_decrypt_and_verify_bytes(h(vector.cipher), h(vector.key), h(vector.tag),
			h(vector.nonce))!.hex() == vector.plain
	}
}

fn test_gcm_failures() {
	cipher := h('42831ec2217774244b7221b784d0d49ce3aa212f2c02a4e035c17e2329aca12e21d514b25466931c7d8f6a5aac84aa051ba30b396a0aac973d58e091473f5985')
	tag := h('4d5c2af327cd64a62cf35abd2ba6fab4')
	changed := fn (data []u8) []u8 {
		mut other := data.clone()
		other[other.len - 1] ^= 1
		return other
	}
	gcm := fn (data []u8, key []u8, tag []u8, nonce []u8) string {
		return error_of(fn [data, key, tag, nonce] () ![]u8 {
			return aes_gcm_decrypt_and_verify_bytes(data, key, tag, nonce)
		})
	}
	mismatch := 'Mismatching authentication tag'
	assert gcm(cipher, h(gcm_key), tag, h(gcm_nonce)) == 'no error: ${gcm_plain}'
	assert gcm(cipher, h(gcm_key), changed(tag), h(gcm_nonce)) == mismatch
	assert gcm(cipher, h(gcm_key), tag[..15], h(gcm_nonce)) == mismatch
	assert gcm(cipher, h(gcm_key), []u8{}, h(gcm_nonce)) == mismatch
	assert gcm(changed(cipher), h(gcm_key), tag, h(gcm_nonce)) == mismatch
	assert gcm(cipher, changed(h(gcm_key)), tag, h(gcm_nonce)) == mismatch
	assert gcm(cipher, h(gcm_key), tag, changed(h(gcm_nonce))) == mismatch
	assert gcm(cipher, seq(20), tag, h(gcm_nonce)) == 'tuple index out of range'
}

fn test_aes_decrypt_text() {
	long := 'Secret p\u00e4ssword, which is longer than 32 bytes'
	for password, texts in {
		long:    {
			16: 'IBUBAgMEBQYrjH462EIGX/vRA61NXdjXumKVbuxwRRI='
			24: 'IBUBAgMEBQZThqRafQe2/U/6k6cvfjrBfEPsdw6k/vY='
			32: 'IBUBAgMEBQbm7Rm1D55nLzVS/Sv/c2/hxPIb+nY3t2M='
		}
		'short': {
			16: 'IBUBAgMEBQZ+C35vB/GLGAPDQLNP1LuOn6LlzVYaocg='
			24: 'IBUBAgMEBQbuX289B0ZsjuW6eH4lx3lh5XYlYrYVzHU='
			32: 'IBUBAgMEBQb5u9Cs1BLx35t54k3QNZU3FqF3SP4vjuI='
		}
		'':      {
			16: 'IBUBAgMEBQY7kU12y4zR3PFqEL4qfNXQpZCPU5v5KKw='
			24: 'IBUBAgMEBQbYgcm0NbHKzx9+kbSRgmjfa4fu7EfC9yw='
			32: 'IBUBAgMEBQZETpZQ8TumpEz7aXcyO0TXpvTOCuX4MxM='
		}
	} {
		for key_size_bytes, data in texts {
			assert aes_decrypt_text(data, password, key_size_bytes)!.bytestr() == secret_msg
		}
	}
	assert aes_decrypt_text('', 'short', 16)! == []
	assert aes_decrypt_text('IBU=', 'short', 16)! == []
	assert error_of(fn () ![]u8 {
		return aes_decrypt_text('IBUB', 'short', 8)
	}) == 'list index out of range'
	assert error_of(fn () ![]u8 {
		return aes_decrypt_text('IBUBAgMEBQb', 'short', 16)
	}) == 'Incorrect padding'
}

fn test_a2b_base64() {
	for data, want in {
		'':         ''
		'SGk=':     '4869'
		'SGk==':    '4869'
		'SGkh':     '486921'
		'SG k\n=':  '4869'
		'SGk=SGk=': '4869'
		'S=Gk=':    '4869'
		'=':        ''
		'SG==':     '48'
		'_-S-G_k=': '4869'
		'SG=x=':    '486c'
	} {
		assert a2b_base64(data)!.hex() == want
	}
	for data, want in {
		'SGk':           'Incorrect padding'
		'SG=':           'Incorrect padding'
		'SG=k':          'Incorrect padding'
		'S':             'Invalid base64-encoded string: number of data characters (1) cannot be 1 more than a multiple of 4'
		'SGkhS':         'Invalid base64-encoded string: number of data characters (5) cannot be 1 more than a multiple of 4'
		'SGkhSGkhSGkhS': 'Invalid base64-encoded string: number of data characters (13) cannot be 1 more than a multiple of 4'
		'\u00e9':        'string argument should contain only ASCII characters'
	} {
		assert error_of(fn [data] () ![]u8 {
			return a2b_base64(data)
		}) == want
	}
	for data, want in {
		'SGk':    'Error'
		'S':      'Error'
		'\u00e9': 'ValueError'
	} {
		mut name := ''
		a2b_base64(data) or { name = value.error_name(err) }
		assert name == want
	}
}

fn test_parts() {
	index_error := 'list index out of range'
	block := seq(16)

	assert inc([u8(255), 255, 255]) == [u8(0), 0, 0]
	assert inc([u8(1), 255]) == [u8(2), 0]
	assert inc([]) == []
	assert rotate([u8(1), 2, 3, 4])! == [u8(2), 3, 4, 1]
	assert error_of(fn () ![]u8 {
		return rotate([])
	}) == index_error
	assert key_schedule_core(seq(4), 1)!.hex() == '7d777b63'
	assert error_of(fn () ![]u8 {
		return key_schedule_core(seq(4), 11)
	}) == 'tuple index out of range'
	assert xor([u8(1), 2, 3], [u8(255), 1]) == [u8(254), 3]
	assert sub_bytes(block).hex() == '637c777bf26b6fc53001672bfed7ab76'
	assert sub_bytes_inv(block).hex() == '52096ad53036a538bf40a39e81f3d7fb'
	for f, want in {
		'shift_rows':           '00050a0f04090e03080d02070c01060b'
		'shift_rows_inv':       '000d0a0704010e0b0805020f0c090603'
		'iter_mix_columns':     '02070005060304010a0f080d0e0b0c09'
		'iter_mix_columns_inv': '0a0f080d0e0b0c090207000506030401'
	} {
		call := fn [f] (data []u8) ![]u8 {
			return match f {
				'shift_rows' { shift_rows(data)! }
				'shift_rows_inv' { shift_rows_inv(data)! }
				'iter_mix_columns' { iter_mix_columns(data, mix_column_matrix)! }
				else { iter_mix_columns(data, mix_column_matrix_inv)! }
			}
		}
		assert call(block)!.hex() == want
		assert error_of(fn [call] () ![]u8 {
			return call(seq(15))
		}) == index_error
	}

	assert shift_block([u8(1), 2, 3, 255]) == [u8(0), 0x81, 0x01, 0xff]
	assert block_product(block, seq(32)[16..])!.hex() == '1bc91888448608ef543b5852045c4835'
	assert ghash(block, seq(48))!.hex() == 'f2bbe85ac55630bdf2574f7608a4a7cf'
	assert error_of(fn [block] () ![]u8 {
		return block_product(block, seq(15))
	}) == 'Length of blocks need to be 16 bytes'
	assert error_of(fn [block] () ![]u8 {
		return block_product(seq(15), block)
	}) == 'Length of blocks need to be 16 bytes'
	assert error_of(fn [block] () ![]u8 {
		return ghash(block, seq(17))
	}) == 'Length of data should be 16 bytes'
}
