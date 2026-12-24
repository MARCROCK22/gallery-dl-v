module http

import encoding.base64
import hash.crc32
import gallery_dl.value

// Trickle gives a body in small pieces, as a slow server would.
struct Trickle {
	data []u8
	step int
mut:
	pos int
}

fn (mut t Trickle) read(mut buf []u8) !int {
	mut n := t.data.len - t.pos
	if n > t.step {
		n = t.step
	}
	if n > buf.len {
		n = buf.len
	}
	copy(mut buf, t.data[t.pos..t.pos + n])
	t.pos += n
	return n
}

fn (mut t Trickle) close() {}

fn decoded(encoding string, data []u8, step int, size int) !string {
	mut reader := new_decoder(encoding, &Trickle{
		data: data
		step: step
	})!
	mut out := []u8{}
	mut buf := []u8{len: size}
	for {
		n := reader.read(mut buf)!
		if n == 0 {
			break
		}
		out << buf[..n]
	}
	return out.bytestr()
}

fn decoding_error(encoding string, data []u8) string {
	decoded(encoding, data, 1000, 1000) or {
		return if err is NetError { '${err.kind} ${err.repr}' } else { err.msg() }
	}
	return ''
}

const gzip_text = 'H4sIAAAAAAACA5XU2xXBYBBF4VamAitzDnGpQwNC3PkJQVRPC/t59jx9a6ZaxHLfxr0/rE/RdOV9jW35xLG/3B5RXm0Xz//4vPoOsSm7USTsBXvDfgz7Cexr2E9hP4P9nHpVdIEKJyVOapwUOalyUuakzkmhk0qLSgvfMpUWlRaVFpUWlRaVFpUWlTaVNpU2fttU2lTaVNpU2lTaVNpU+gdsjKESngcAAA=='
const br_text = 'G50HYCyOx/nX4i2pvMPSg2GsdpFkZmwN4jKXN8/w9CrsDXFwADY8SprnIQSKgYdsXWj2oeipqph1i7bJMUP5cp8Cg6SUtIysXHnyb7HwKURJRU1DS5ee/CiHgpKKmoaWLj35UQ0FJRU1DS1devIB'

struct Sample {
	encoding string
	data     string
	expected string
}

fn quick_fox() string {
	mut s := ''
	for i in 0 .. 40 {
		s += '${i}: The quick brown fox jumps over the lazy dog. '
	}
	return s
}

fn test_decoders() ! {
	text := quick_fox()
	html := '<!DOCTYPE html><html><head><title>Welcome</title></head><body>The government of the United States</body></html>'
	for sample in [
		Sample{'gzip', gzip_text, text},
		Sample{'x-gzip', 'H4sIHgAAAAAAAwMAYWJjbmFtZQBjb21tZW50AHlxy0hNTEktUkjLTM1JKQYA6pA4Wg0AAAA=', 'header fields'},
		Sample{'deflate', 'eNqV1NsVwWAQReFWpgIrcw5xqUMDQtz5CUFUTwv7efY8fWumWsRy38a9P6xP0XTlfY1t+cSxv9weUV5tF8//+Lz6DrEpu1Ek7AV7w34M+wnsa9hPYT+D/Zx6VXSBCiclTmqcFDmpclLmpM5JoZNKi0oL3zKVFpUWlRaVFpUWlRaVFpU2lTaVNn7bVNpU2lTaVNpU2lTaVPoHtw+iVw==', text},
		Sample{'deflate', 'ldTbFcFgEEXhVqYCK3MOcalDA0Lc+QlBVE8L+3n2PH1rplrEct/GvT+sT9F05X2NbfnEsb/cHlFebRfP//i8+g6xKbtRJOwFe8N+DPsJ7GvYT2E/g/2celV0gQonJU5qnBQ5qXJS5qTOSaGTSotKC98ylRaVFpUWlRaVFpUWlRaVNpU2lTZ+21TaVNpU2lTaVNpU2lT6Bw==', text},
		Sample{'deflate', 'M7BSCMlIVSgszUzOVkgqyi/PU0jLr1DIKs0tKFbIL0stUigBSuckVlUqpOSn6ykYkqjeiET1xiSqNyFRvSmJ6s1IVG9OonoLEtVbkhpfBqRqIDWGDUmNYkNS49iQ1Eg2JDWWDUmNZkNS49mQ1Ig2JDWmjUiNaSOS8zKpMW1EakwbkRrTRqTGtBGpMW1EakwbkRrTRqTGtDGpMW1Makwbk1xskxrTxqTGtDGpMW1MakwbkxrTxqTGtDGpMQ0A', text},
		Sample{'deflate', 'AQwA8/9zdG9yZWQgYmxvY2s=', 'stored block'},
		Sample{'br', br_text, text},
		Sample{'br', 'G/QA+I3UUY370dRtqY4ulmjpikMQuTDRYK9rzk9bXtWRgkUCEGAaNeQsAzc6irdMUF+o62AS/76tjA==', 'Übergrößen und Füße, größer als je zuvor. '.repeat(5)},
		Sample{'br', 'i84DAICqqqrq/3Tlw8nAmNnMzdwuZztcNrXNzUzdzd18QxXOrczBKR2Ej+pYjBici/6nFeop4HHO3Q3tET87hvjFcm73J+I7HHhNAWvz/6GPYwLedKRjnUwn17noFDqlzlWHkUv8Ep5mxs4hhg6xdIipQ2wdYuwQa4ckJCEJSUhCEpKQhCQkIQtZyEIWspCFLGQhC1k4', text},
		Sample{'br', 'oci2ACAg2Jgpe0Itazt0kvgJsGAHYFNJU348UIyjcE4Cf64+FDqhdqevda79O7bvLz/PcXz5Hdevx+vHePk+vP8G4yvvm/+/sX85TQY7UpmcyblcyKVcyXXLR55KkSJFihQpUqSgUqlUKpVKpVJpNBqNRqPRaLTpTNu23JmeadOmTZvWMlMpUqRIkSJFihRUKpVKpVKpVCqNRqPRaDQajTadaduWO9Mzbdq0adNaZipFihQpUqRIkYJKpVKpVCqVSqXRaDQajUaj0QA=', text.repeat(3)},
		Sample{'br', 'Ow==', ''},
		Sample{'br', 'G24AIIxUtb9+4TF7Ez5OOXApzEIqacc7D+m5KlHsWmWqJZDh7yALVoPj9PhvVCE2', html},
		Sample{'zstd', 'KLUv/QRozQMA4oUVG2BPcx/TeHiwxjBmLwIIwoM2kVImsQNPgiDgAerp6Ht9Hu9cJbSaxzuoElrN451KaDWPZwCiGWy5DBheTGJmTZojj0ajcKUd7KA0huBFIdFAvJjAgRMnpBFQd//v4DWrASUIIQRJj1RWJZRUgeiWHAAC64Mpq8G7fU4=', text},
	] {
		data := base64.decode(sample.data)
		for step in [1, 7, 100000] {
			for size in [1, 100, 100000] {
				assert decoded(sample.encoding, data, step, size)! == sample.expected, '${sample} ${step} ${size}'
			}
		}
	}
	assert crc32.sum(text.bytes()) == 312577132
}

fn test_brotli_signed_contexts() ! {
	// 16 bit numbers, which take the contexts for signed bytes
	numbers := decoded('br', base64.decode('G48B+L8Mb6zgcp2y6xGMNsiCJCTRv3FPwJ1rG5jnYBxEe3op1V5vtX1vjwTTDA+SmxHIZiLJ4LwQ+/A/qQ/xMBsG55WcBl1CenwCBPzHfwBEQPjnv/9CyRRdHDCAIUWthZd5np3vHzea83NFx4KWmAiKmUa+Va2X6tl6OesaMgyS4Ge1lTZHQ8y41ILTkBAp7wcpAxhtIu+ajaJGGDKLyPD7r22fizLOuy7u5/F6/4//409Rq26iPFxyGutbxfpLDA6/RMnxPEq/3C+fV/WKx90PlaS4biqRqzc7+Xa1UoCCtMODBEiCGHjezL5OQatTDRe2WEkI/3clB5prn6sA'), 100, 100)!
	assert numbers.len == 400
	assert crc32.sum(numbers.bytes()) == 1076163000
}

fn test_decoder_ends() ! {
	text := quick_fox()
	one := base64.decode(gzip_text)
	mut two := one.clone()
	two << one
	assert decoded('gzip', two, 100, 100)! == text + text
	mut trailing := one.clone()
	trailing << 'junk'.bytes()
	assert decoded('gzip', trailing, 100, 100)! == text
	// data that ends too early is no error
	part := decoded('gzip', one[..one.len - 30], 100, 100)!
	assert part.len > 0 && text.starts_with(part)
	assert decoded('gzip', one[..5], 100, 100)! == ''
	br := base64.decode(br_text)
	assert decoded('br', br[..60], 100, 100)! == '0: The quick brown fox '
	for encoding in ['gzip', 'deflate', 'br'] {
		assert decoded(encoding, [], 100, 100)! == ''
	}
	// from the last one to the first
	assert has_content_decoder('identity, gzip')
	assert !has_content_decoder('identity')
	assert decoded('deflate, gzip', base64.decode('H4sIAAAAAAACA6uYo6153sePlYGtm0kWADUnLVQNAAAA'), 10, 10)! == 'twice'
}

fn test_decoder_errors() {
	one := base64.decode(gzip_text)
	assert decoding_error('gzip', 'not gzip at all'.bytes()) == "decode error('Error -3 while decompressing data: incorrect header check')"
	mut wrong := one.clone()
	wrong[wrong.len - 6] ^= 1
	assert decoding_error('gzip', wrong) == "decode error('Error -3 while decompressing data: incorrect data check')"
	wrong = one.clone()
	wrong[30] ^= 0xff
	assert decoding_error('gzip', wrong) == "decode error('Error -3 while decompressing data: invalid bit length repeat')"
	assert decoding_error('deflate', [u8(0xff), 0xff, 0xff, 0xff]) == "decode error('Error -3 while decompressing data: invalid block type')"
	assert decoding_error('deflate', 'plain text'.bytes()) == "decode error('Error -3 while decompressing data: invalid stored block lengths')"
	assert decoding_error('br', 'plain text is no brotli'.bytes()).starts_with('decode error(')
	assert decoding_error('zstd', 'plain text is no zstd'.bytes()).starts_with('decode ZstdError(')
}

struct Encoded {
	encoding string
	data     string
	text     string
}

const encodings = [
	Encoded{'shift_jis', 'k/qWe4zqg2WDTINYg2eBQYLQgueCqoLI', '日本語テキスト、ひらがな'},
	Encoded{'euc_jp', 'xvzL3LjspcalraW5pcihoqTSpOmkrKTK', '日本語テキスト、ひらがな'},
	Encoded{'gbk', 'vPLM5dbQzsTOxLG+o6yy4srU', '简体中文文本，测试'},
	Encoded{'gb2312', 'vPLM5dbQzsQ=', '简体中文'},
	Encoded{'gb18030', 'vPLM5aLjlTKCNg==', '简体€𠀀'},
	Encoded{'big5', 'wWPF6aSkpOW0+rjV', '繁體中文測試'},
	Encoded{'euc_kr', 'x9Gxub7uIMXYvbrGrg==', '한국어 텍스트'},
	Encoded{'iso-8859-15', 'pHVybyC4', '€uro ž'},
	Encoded{'koi8-r', '8NLJ18XU', 'Привет'},
	Encoded{'windows-1251', 'z/Do4uXyIOzo8A==', 'Привет мир'},
	Encoded{'cp1252', 'k3F1b3Rlc5QgliCA', '“quotes” – €'},
	Encoded{'utf-16', '//5CAE8ATQAgAOVl', 'BOM 日'},
	Encoded{'utf-16-le', 'bABlACAA5WU92ADe', 'le 日😀'},
	Encoded{'utf-16-be', 'AGIAZQAgZeXYPd4A', 'be 日😀'},
	Encoded{'utf-32', '//4AAHgAAADlZQAA', 'x日'},
	Encoded{'iso-8859-2', 'seqz', 'ąęł'},
	Encoded{'utf-8-sig', '77u/c2lnIMO8', 'sig ü'},
	Encoded{'ascii', 'cGxhaW4=', 'plain'},
	Encoded{'iso-2022-jp', 'GyRCRnxLXBsoQg==', '日本'},
	Encoded{'UTF8', 'w7zml6Xwn5iA', 'ü日😀'},
]

// what is not valid becomes U+FFFD
const damaged = [
	Encoded{'utf-8', 'Yf9i5pfml6Xwn5g=', 'a\ufffdb\ufffd日\ufffd'},
	Encoded{'utf-8', '7aCAwK94', '\ufffd\ufffd\ufffd\ufffd\ufffdx'},
	Encoded{'shift_jis', 'YYH/Yg==', 'a\ufffd\ufffdb'},
	Encoded{'euc_kr', 'Yf9i', 'a\ufffdb'},
	Encoded{'gbk', 'YYE=', 'a\ufffd'},
	Encoded{'ascii', 'Yeli', 'a\ufffdb'},
	Encoded{'cp1252', 'YYFi', 'a\ufffdb'},
	Encoded{'utf-16-le', 'YQAA2GIAYw==', 'a\ufffdb\ufffd'},
]

fn test_decode_text() {
	for e in encodings {
		text, valid := decode_text(base64.decode(e.data), e.encoding) or {
			assert false, e.encoding
			continue
		}
		assert text == e.text, e.encoding
		assert valid, e.encoding
	}
	for e in damaged {
		text, valid := decode_text(base64.decode(e.data), e.encoding) or {
			assert false, e.encoding
			continue
		}
		assert text == e.text, e.encoding
		assert !valid, e.encoding
	}
	latin, _ := decode_text([u8(0x80), 0xff], 'ISO-8859-1') or { '', false }
	assert latin == '\u0080ÿ'
	for name in ['x-sjis', 'unknown-8bit', 'gb-2312', 'none', ''] {
		assert decode_text([], name) == none, name
	}
}

fn test_guess_encoding() {
	for encoding in ['shift_jis', 'euc_jp', 'gbk', 'big5', 'euc_kr', 'cp1252', 'utf-16', 'utf-32',
		'utf-8-sig', 'UTF8'] {
		e := encodings.filter(it.encoding == encoding)[0]
		data := base64.decode(e.data)
		text, _ := decode_text(data, guess_encoding(data)) or { '', false }
		assert text == e.text, encoding
	}
}

fn test_encode_latin1() ! {
	assert encode_latin1('aü')! == [u8(`a`), 0xfc]
	encode_latin1('ab日c') or {
		assert err.msg() == "'latin-1' codec can't encode character '\\u65e5' in position 2: ordinal not in range(256)"
		assert (err as value.PyError).name == 'UnicodeEncodeError'
		return
	}
	assert false
}

fn test_header_bytes() {
	// bytes are sent as they are
	h := HeaderMap(value.dict({
		'Referer': value.bytes([u8(`a`), 0xfc])
	})).headers()
	assert h.get_or('Referer', '') == 'aü'
}
