// Character sets of response bodies, as Python's codecs decode them with errors="replace".
module http

import strings

const replacement = '\ufffd'

// iconv_names are the names Python has for the encodings that iconv decodes.
const iconv_names = {
	'BIG5':         'big5 big5_tw csbig5 x_mac_trad_chinese'
	'BIG5-HKSCS':   'big5hkscs big5_hkscs hkscs'
	'CP1250':       'cp1250 1250 windows_1250'
	'CP1251':       'cp1251 1251 windows_1251'
	'CP1253':       'cp1253 1253 windows_1253'
	'CP1254':       'cp1254 1254 windows_1254'
	'CP1255':       'cp1255 1255 windows_1255'
	'CP1256':       'cp1256 1256 windows_1256'
	'CP1257':       'cp1257 1257 windows_1257'
	'CP1258':       'cp1258 1258 windows_1258'
	'CP437':        'cp437 437 cspc8codepage437 ibm437'
	'CP850':        'cp850 850 cspc850multilingual ibm850'
	'CP852':        'cp852 852 cspcp852 ibm852'
	'CP866':        'cp866 866 csibm866 ibm866'
	'CP874':        'cp874'
	'CP932':        'cp932 932 ms932 ms_kanji mskanji'
	'CP949':        'cp949 949 ms949 uhc'
	'CP950':        'cp950 950 ms950'
	'EUC-JP':       'euc_jp eucjp u_jis ujis'
	'EUC-KR':       'euc_kr euckr korean ks_c_5601 ks_c_5601_1987 ks_x_1001 ksc5601 ksx1001 x_mac_korean'
	'GB18030':      'gb18030 gb18030_2000'
	'GB2312':       'gb2312 chinese csiso58gb231280 euc_cn euccn eucgb2312_cn gb2312_1980 gb2312_80 iso_ir_58 x_mac_simp_chinese'
	'GBK':          'gbk 936 cp936 ms936'
	'ISO-2022-JP':  'iso2022_jp csiso2022jp iso2022jp iso_2022_jp'
	'ISO-2022-KR':  'iso2022_kr csiso2022kr iso2022kr iso_2022_kr'
	'ISO-8859-10':  'iso8859_10 csisolatin6 iso_8859_10 iso_8859_10_1992 iso_ir_157 l6 latin6'
	'ISO-8859-11':  'iso8859_11 iso_8859_11 iso_8859_11_2001 thai'
	'ISO-8859-13':  'iso8859_13 iso_8859_13 l7 latin7'
	'ISO-8859-14':  'iso8859_14 iso_8859_14 iso_8859_14_1998 iso_celtic iso_ir_199 l8 latin8'
	'ISO-8859-15':  'iso8859_15 iso_8859_15 l9 latin9'
	'ISO-8859-16':  'iso8859_16 iso_8859_16 iso_8859_16_2001 iso_ir_226 l10 latin10'
	'ISO-8859-2':   'iso8859_2 csisolatin2 iso_8859_2 iso_8859_2_1987 iso_ir_101 l2 latin2'
	'ISO-8859-3':   'iso8859_3 csisolatin3 iso_8859_3 iso_8859_3_1988 iso_ir_109 l3 latin3'
	'ISO-8859-4':   'iso8859_4 csisolatin4 iso_8859_4 iso_8859_4_1988 iso_ir_110 l4 latin4'
	'ISO-8859-5':   'iso8859_5 csisolatincyrillic cyrillic iso_8859_5 iso_8859_5_1988 iso_ir_144'
	'ISO-8859-6':   'iso8859_6 arabic asmo_708 csisolatinarabic ecma_114 iso_8859_6 iso_8859_6_1987 iso_ir_127'
	'ISO-8859-7':   'iso8859_7 csisolatingreek ecma_118 elot_928 greek greek8 iso_8859_7 iso_8859_7_1987 iso_ir_126'
	'ISO-8859-8':   'iso8859_8 csisolatinhebrew hebrew iso_8859_8 iso_8859_8_1988 iso_ir_138'
	'ISO-8859-9':   'iso8859_9 csisolatin5 iso_8859_9 iso_8859_9_1989 iso_ir_148 l5 latin5'
	'JOHAB':        'johab cp1361 ms1361'
	'KOI8-R':       'koi8_r cskoi8r'
	'KOI8-U':       'koi8_u'
	'MACINTOSH':    'mac_roman macintosh macroman'
	'MAC-CYRILLIC': 'mac_cyrillic maccyrillic'
	'SHIFT_JIS':    'shift_jis csshiftjis s_jis shiftjis sjis x_mac_japanese'
	'TIS-620':      'tis_620 iso_ir_166 tis620 tis_620_0 tis_620_2529_0 tis_620_2529_1'
}

// cp1252 are the characters of 0x80 to 0x9f.
const cp1252 = [u32(0x20ac), 0xfffd, 0x201a, 0x0192, 0x201e, 0x2026, 0x2020, 0x2021, 0x02c6, 0x2030,
	0x0160, 0x2039, 0x0152, 0xfffd, 0x017d, 0xfffd, 0xfffd, 0x2018, 0x2019, 0x201c, 0x201d, 0x2022,
	0x2013, 0x2014, 0x02dc, 0x2122, 0x0161, 0x203a, 0x0153, 0xfffd, 0x017e, 0x0178]

fn normalize_encoding(name string) string {
	mut out := []u8{cap: name.len}
	for c in name.to_lower_ascii() {
		if c.is_letter() || c.is_digit() || c == `.` {
			out << c
		} else if out.len > 0 && out.last() != `_` {
			out << `_`
		}
	}
	return out.bytestr().trim_right('_')
}

// decode_text decodes bytes with the encoding that Python has under this name. The second value tells
// if all of them were valid; what is not becomes U+FFFD. It returns none for an unknown encoding.
pub fn decode_text(data []u8, encoding string) ?(string, bool) {
	name := normalize_encoding(encoding)
	match name {
		'utf_8', 'cp65001', 'u8', 'utf', 'utf8', 'utf8_ucs2', 'utf8_ucs4' {
			return decode_utf8(data), is_utf8(data)
		}
		'utf_8_sig' {
			body := if has_prefix(data, [u8(0xef), 0xbb, 0xbf]) { data[3..] } else { data }
			return decode_utf8(body), is_utf8(body)
		}
		'latin_1', '8859', 'cp819', 'csisolatin1', 'ibm819', 'iso8859', 'iso8859_1', 'iso_8859_1',
		'iso_8859_1_1987', 'iso_ir_100', 'l1', 'latin', 'latin1' {
			return decode_latin1(data), true
		}
		'ascii', '646', 'ansi_x3.4_1968', 'ansi_x3.4_1986', 'ansi_x3_4_1968', 'cp367', 'csascii',
		'ibm367', 'iso646_us', 'iso_646.irv_1991', 'iso_ir_6', 'us', 'us_ascii' {
			mut sb := strings.new_builder(data.len)
			for c in data {
				if c < 0x80 {
					sb.write_u8(c)
				} else {
					sb.write_string(replacement)
				}
			}
			return sb.str(), !data.any(it >= 0x80)
		}
		'cp1252', '1252', 'windows_1252' {
			mut sb := strings.new_builder(data.len)
			mut valid := true
			for c in data {
				if c < 0x80 {
					sb.write_u8(c)
				} else if c < 0xa0 {
					valid = valid && cp1252[c - 0x80] != 0xfffd
					sb.write_rune(rune(cp1252[c - 0x80]))
				} else {
					sb.write_rune(rune(c))
				}
			}
			return sb.str(), valid
		}
		'utf_16', 'u16', 'utf16' {
			if has_prefix(data, [u8(0xfe), 0xff]) {
				return decode_utf16(data[2..], true)
			}
			return decode_utf16(if has_prefix(data, [u8(0xff), 0xfe]) { data[2..] } else { data },
				false)
		}
		'utf_16_le', 'unicodelittleunmarked', 'utf_16le' {
			return decode_utf16(data, false)
		}
		'utf_16_be', 'unicodebigunmarked', 'utf_16be' {
			return decode_utf16(data, true)
		}
		'utf_32', 'u32', 'utf32' {
			if has_prefix(data, [u8(0), 0, 0xfe, 0xff]) {
				return decode_utf32(data[4..], true)
			}
			return decode_utf32(if has_prefix(data, [u8(0xff), 0xfe, 0, 0]) {
				data[4..]
			} else {
				data
			}, false)
		}
		'utf_32_le', 'utf_32le' {
			return decode_utf32(data, false)
		}
		'utf_32_be', 'utf_32be' {
			return decode_utf32(data, true)
		}
		else {
			for iconv_name, names in iconv_names {
				if name in names.split(' ') {
					return iconv_decode(data, iconv_name)
				}
			}
			return none
		}
	}
}

fn has_prefix(data []u8, prefix []u8) bool {
	return data.len >= prefix.len && data[..prefix.len] == prefix
}

// utf8_step returns the length of the character that starts at `i`, and if it is a valid one. For an
// invalid one it is the length of what becomes one U+FFFD.
@[direct_array_access]
fn utf8_step(data []u8, i int) (int, bool) {
	c := data[i]
	mut low := u8(0x80)
	mut high := u8(0xbf)
	mut need := 0
	match c {
		0...0x7f {
			return 1, true
		}
		0xc2...0xdf {
			need = 1
		}
		0xe0 {
			need = 2
			low = 0xa0
		}
		0xed {
			need = 2
			high = 0x9f
		}
		0xe1...0xec, 0xee, 0xef {
			need = 2
		}
		0xf0 {
			need = 3
			low = 0x90
		}
		0xf1...0xf3 {
			need = 3
		}
		0xf4 {
			need = 3
			high = 0x8f
		}
		else {
			return 1, false
		}
	}
	for n in 1 .. need + 1 {
		if i + n >= data.len || data[i + n] < low || data[i + n] > high {
			return n, false
		}
		low = 0x80
		high = 0xbf
	}
	return need + 1, true
}

fn is_utf8(data []u8) bool {
	mut i := 0
	for i < data.len {
		n, ok := utf8_step(data, i)
		if !ok {
			return false
		}
		i += n
	}
	return true
}

fn decode_utf8(data []u8) string {
	mut start := 0
	mut i := 0
	mut out := []u8{}
	for i < data.len {
		n, ok := utf8_step(data, i)
		if !ok {
			out << data[start..i]
			out << replacement.bytes()
			start = i + n
		}
		i += n
	}
	if start == 0 {
		return data.bytestr()
	}
	out << data[start..]
	return out.bytestr()
}

fn decode_latin1(data []u8) string {
	mut high := 0
	for c in data {
		high += c >> 7
	}
	if high == 0 {
		return data.bytestr()
	}
	mut out := []u8{cap: data.len + high}
	for c in data {
		if c < 0x80 {
			out << c
		} else {
			out << 0xc0 | (c >> 6)
			out << 0x80 | (c & 0x3f)
		}
	}
	return out.bytestr()
}

fn decode_utf16(data []u8, big bool) (string, bool) {
	mut sb := strings.new_builder(data.len)
	mut valid := true
	mut i := 0
	unit := fn [data, big] (i int) u32 {
		return if big {
			u32(data[i]) << 8 | data[i + 1]
		} else {
			u32(data[i + 1]) << 8 | data[i]
		}
	}
	for i + 1 < data.len {
		c := unit(i)
		i += 2
		if c < 0xd800 || c > 0xdfff {
			sb.write_rune(rune(c))
			continue
		}
		if c < 0xdc00 && i + 1 < data.len {
			d := unit(i)
			if d >= 0xdc00 && d <= 0xdfff {
				sb.write_rune(rune(0x10000 + ((c - 0xd800) << 10) + (d - 0xdc00)))
				i += 2
				continue
			}
		}
		valid = false
		sb.write_string(replacement)
		if c < 0xdc00 && i >= data.len - 1 {
			// a surrogate pair that is cut off is one error, with what is left of it
			i = data.len
		}
	}
	if i < data.len {
		valid = false
		sb.write_string(replacement)
	}
	return sb.str(), valid
}

fn decode_utf32(data []u8, big bool) (string, bool) {
	mut sb := strings.new_builder(data.len)
	mut valid := data.len % 4 == 0
	for i := 0; i + 3 < data.len; i += 4 {
		a, b, c, d := u32(data[i]), u32(data[i + 1]), u32(data[i + 2]), u32(data[i + 3])
		code := if big {
			// V bug: https://github.com/vlang/v/issues/35885
			(a << 24) | (b << 16) | (c << 8) | d
		} else {
			(d << 24) | (c << 16) | (b << 8) | a
		}
		if code > 0x10ffff || (code >= 0xd800 && code <= 0xdfff) {
			valid = false
			sb.write_string(replacement)
		} else {
			sb.write_rune(rune(code))
		}
	}
	if data.len % 4 != 0 {
		sb.write_string(replacement)
	}
	return sb.str(), valid
}

// encode_latin1 is s.encode('latin-1').
fn encode_latin1(s string) ![]u8 {
	if s.is_ascii() {
		return s.bytes()
	}
	mut out := []u8{cap: s.len}
	runes := s.runes()
	for i, r in runes {
		if r <= 0xff {
			out << u8(r)
			continue
		}
		mut end := i + 1
		for end < runes.len && runes[end] > 0xff {
			end++
		}
		what := if end == i + 1 {
			escape := if r > 0xffff { '\\U${int(r):08x}' } else { '\\u${int(r):04x}' }
			"character '${escape}' in position ${i}"
		} else {
			'characters in position ${i}-${end - 1}'
		}
		return py_error('UnicodeEncodeError', "'latin-1' codec can't encode ${what}: ordinal not in range(256)")
	}
	return out
}

// --------------------------------------------------------------------
// guessing

// guess_encoding stands in for the chardet or charset_normalizer of requests.
fn guess_encoding(data []u8) string {
	if has_prefix(data, [u8(0xef), 0xbb, 0xbf]) {
		return 'utf-8-sig'
	}
	if has_prefix(data, [u8(0xff), 0xfe, 0, 0]) || has_prefix(data, [u8(0), 0, 0xfe, 0xff]) {
		return 'utf-32'
	}
	if has_prefix(data, [u8(0xff), 0xfe]) || has_prefix(data, [u8(0xfe), 0xff]) {
		return 'utf-16'
	}
	mut characters := 0
	mut errors := 0
	mut i := 0
	for i < data.len {
		n, ok := utf8_step(data, i)
		if !ok {
			errors++
		} else if n > 1 {
			characters++
		}
		i += n
	}
	if errors == 0 {
		return 'utf-8'
	}
	if name := declared_encoding(data) {
		if _, valid := decode_text(data, name) {
			if valid {
				return name
			}
		}
	}
	if characters > errors * 10 {
		return 'utf-8'
	}
	for name in ['euc_jp', 'cp932'] {
		if share(data, name, 0x3041, 0x30ff) > 0.2 {
			return name
		}
	}
	if share(data, 'euc_kr', 0xac00, 0xd7a3) > 0.9 {
		return 'euc_kr'
	}
	for name in ['gb2312', 'big5', 'gb18030'] {
		if share(data, name, 0x4e00, 0x9fff) > 0.7 {
			return name
		}
	}
	return 'windows-1252'
}

// share is the part of the characters outside ASCII that lies in a range, or 0 when the data is not
// valid in this encoding.
fn share(data []u8, encoding string, first int, last int) f64 {
	text, valid := decode_text(data, encoding) or { return 0 }
	if !valid {
		return 0
	}
	mut total := 0
	mut inside := 0
	for r in text.runes_iterator() {
		if r >= 0x80 {
			total++
			if r >= first && r <= last {
				inside++
			}
		}
	}
	return if total == 0 { 0.0 } else { f64(inside) / f64(total) }
}

// declared_encoding finds a `charset=...` or `encoding="..."` in the first bytes of a document.
fn declared_encoding(data []u8) ?string {
	head := data[..if data.len > 4096 { 4096 } else { data.len }].bytestr().to_lower_ascii()
	for word in ['charset', 'encoding', 'coding'] {
		mut from := 0
		for {
			at := head.index_after(word, from) or { break }
			from = at + word.len
			rest := head[from..].trim_left(':= ')
			if rest.len == head.len - from {
				continue
			}
			quoted := rest.trim_left('"\'')
			mut end := 0
			for end < quoted.len && (is_word(quoted[end]) || quoted[end] == `-`) {
				end++
			}
			if end > 0 {
				return quoted[..end]
			}
		}
	}
	return none
}
