module http

import encoding.iconv

// iconv_decode decodes bytes. Windows replaces the invalid ones itself.
fn iconv_decode(data []u8, encoding string) ?(string, bool) {
	name := if encoding == 'SHIFT_JIS' { 'CP932' } else { encoding }
	text := iconv.encoding_to_vstring(data, name) or { return none }
	return text, !text.contains(replacement)
}
