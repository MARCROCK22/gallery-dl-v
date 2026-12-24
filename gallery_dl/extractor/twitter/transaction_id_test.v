module twitter

// Only the first keys of a process are ever used, so the replays see one animation. The values here
// are what upstream returns.

fn cubic_is(curve []f64, t f64, want f64) bool {
	return cubic_value(curve, t) or { return false } == want
}

fn cubic_fails(curve []f64, t f64) bool {
	cubic_value(curve, t) or { return err.msg().contains('list index out of range') }
	return false
}

fn test_cubic_value() {
	assert cubic_is([0.5, 0.25, 0.5, 0.5], 0.0, 0.0)
	assert cubic_is([0.5, 0.25], -1.0, -0.5)
	assert cubic_is([0.0, 0.0, 0.5, 0.25], -0.5, -0.25)
	assert cubic_is([0.0, 0.5, 0.5, 0.25], -0.5, 0.0)
	assert cubic_is([0.1, 0.2, 0.5, 0.25], 2.0, 2.5)
	assert cubic_is([0.5, 0.25, 1.0, 0.5], 3.0, 4.0)
	assert cubic_is([1.0, 0.25, 1.0, 0.5], 3.0, 1.0)
	assert cubic_is([0.25, 0.1, 0.25, 1.0], 0.5, 0.8024002076969768)
	assert cubic_is([0.17, -0.67, 0.83, 0.67], 0.0625, -0.1411030055052006)
	assert cubic_is([0.42, 0.0, 0.58, 1.0], 0.999, 0.9999981122768986)

	assert cubic_fails([], 0.5)
	assert cubic_fails([0.5], 0.0)
	assert cubic_fails([0.0, 0.0], 0.0)
	assert cubic_fails([0.1, 0.2, 0.5], 1.0)
}

fn test_float_to_hex() {
	assert float_to_hex(0.0) == '0'
	assert float_to_hex(1.0) == '1'
	assert float_to_hex(0.5) == '0.8'
	assert float_to_hex(0.99) == '0.fd70a3d70a3d7'
	assert float_to_hex(0.07) == '0.11eb851eb851ec'
	assert float_to_hex(12.34) == 'c.570a3d70a3d7'
	assert float_to_hex(0.1) == '0.1999999999999a'
}

fn test_round_js() {
	assert [0.1, 0.5, 1.4, 1.5, 2.5, 97.5].map(round_js(it)) == [0.0, 1, 1, 2, 3, 98]
}

fn test_animate() {
	assert animate([10.0, 200, 30, 250, 40, 90, 128, 20, 100, 200, 255], 0.25)! == '32ad280d1eb851eb851e8091eb851eb851e8091eb851eb851e80d1eb851eb851e800'
	assert animate([0.0, 0, 0, 255, 255, 255, 0, 10, 250, 30, 40], 0.0)! == '000100100'
	assert animate([5.0, 77, 200, 8, 99, 1, 255, 60, 70, 80, 90], 1.5)! == 'b7800eb851eb851eb880666666666666680666666666666680eb851eb851eb8800'
	assert animate([255.0, 0, 128, 0, 255, 64, 33, 0, 0, 0, 0], 0.0048828125)! == 'ff09b0c28f5c28f5c290a8f5c28f5c28f80a8f5c28f5c28f80c28f5c28f5c2900'
	assert animate([5.0, 77, 200, 8, 99, 1, 255, 60, 70], 0.0)! == '54dc8100100'
	animate([5.0, 77, 200], 0.5) or { return }
	assert false
}

fn test_generate_2d_array() {
	assert generate_2d_array('1"><g></path><path d="M 10,30 C 1,2 3 h 4C5,,6 C"') == [
		[1.0, 2, 3, 4],
		[5.0, 6],
		[]f64{},
	]
	assert generate_2d_array('x') == [[]f64{}]
}

fn test_a2b_base64() {
	assert a2b_base64('')! == []
	assert a2b_base64('=')! == []
	assert a2b_base64('aGk=')! == 'hi'.bytes()
	assert a2b_base64('aG k=')! == 'hi'.bytes()
	assert a2b_base64('aGk=aGk=')! == 'hi'.bytes()
	assert a2b_base64('ab=cd')! == [u8(`i`), 0xb7, 0x1d]
	mut errors := []string{}
	for s in ['aGk', 'abcde'] {
		a2b_base64(s) or { errors << err.msg() }
	}
	assert errors.len == 2
	assert errors[0].contains('Incorrect padding')
	assert errors[1].contains('number of data characters (5)')
}

fn test_extract_verification_key() {
	name := 'name="twitter-site-verification"'
	assert extract_verification_key('<a><meta ${name} content="abc"/>') == 'abc'
	assert extract_verification_key('<meta content="xyz" ${name}>') == 'xyz'
	assert extract_verification_key('<meta content="xyz">') == 'xyz'
	assert extract_verification_key('') == ''
	assert extract_verification_key(name) == ''
	assert extract_verification_key('<meta ${name} content="abc"') == ''
}
