module facebook

// What Python 3.10 makes of the same strings.
fn test_decode_unicode_escape() {
	for txt, expected in {
		'':                          ''
		'plain':                     'plain'
		r'\ud83d\ude00!':            '😀!'
		r'\U0001F600x':              '😀x'
		r'é\u00e9':                  'Ã©é'
		r'\/x\q\n\' + "\\'" + r'\"': '\\/x\\q\n\'"'.replace('\n\'"', '\n\\\'"')
		r'\101\8\1010\777':          'A\\8A0ǿ'
		'\\\nx':                     'x'
		r'\x41\t\a\b\f\v\r':         'A\t\a\b\f\v\r'
	} {
		assert decode_unicode_escape(txt)! == expected
	}
}

fn test_decode_unicode_escape_errors() {
	for txt, expected in {
		r'He said \':     r"'unicodeescape' codec can't decode byte 0x5c in position 8: \ at end of string"
		r'ab\u12zz':      r"'unicodeescape' codec can't decode bytes in position 2-5: truncated \uXXXX escape"
		r'ab\u12':        r"'unicodeescape' codec can't decode bytes in position 2-5: truncated \uXXXX escape"
		r'\x4':           r"'unicodeescape' codec can't decode bytes in position 0-2: truncated \xXX escape"
		r'\xzz':          r"'unicodeescape' codec can't decode bytes in position 0-1: truncated \xXX escape"
		r'\U0011ffff':    r"'unicodeescape' codec can't decode bytes in position 0-9: illegal Unicode character"
		r'\Nx':           r"'unicodeescape' codec can't decode bytes in position 0-1: malformed \N character escape"
		r'\N{':           r"'unicodeescape' codec can't decode bytes in position 0-2: malformed \N character escape"
		r'\N{}':          r"'unicodeescape' codec can't decode bytes in position 0-2: malformed \N character escape"
		r'\N{nope nope}': r"'unicodeescape' codec can't decode bytes in position 0-12: unknown Unicode character name"
		r'a\ud83d':       r"'utf-16-le' codec can't decode bytes in position 4-5: unexpected end of data"
		r'a\ud83dbc':     r"'utf-16-le' codec can't decode bytes in position 4-5: illegal UTF-16 surrogate"
		r'a\ude00b':      r"'utf-16-le' codec can't decode bytes in position 4-5: illegal encoding"
		r'😀\ud83dx':     r"'utf-16-le' codec can't decode bytes in position 10-11: illegal UTF-16 surrogate"
	} {
		if res := decode_unicode_escape(txt) {
			assert false, '${txt} -> ${res}'
		} else {
			assert err.msg() == expected
		}
	}
}
