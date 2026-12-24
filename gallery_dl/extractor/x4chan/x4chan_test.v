module x4chan

import gallery_dl.value { v }

// The replay tests do not call what is in `_http_signature`.
fn test_detect_null_byte() {
	message := v('File data consists of null bytes')
	assert detect_null_byte([u8(0x89), 0x50, 0]) == v(true)
	assert detect_null_byte([u8(0), 0, 1]) == v(true)
	assert detect_null_byte([u8(0), 0, 0]) == message
	assert detect_null_byte([]) == message
}
