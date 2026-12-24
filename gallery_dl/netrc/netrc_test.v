// Python's Lib/test/test_netrc.py
module netrc

import os
import gallery_dl.value

const dir = os.join_path(os.temp_dir(), 'gallery-dl-netrc-${os.getpid()}')
const test_file = os.join_path(dir, 'file')
const test_home = os.getenv('HOME')

fn testsuite_begin() {
	os.mkdir_all(dir)!
}

fn testsuite_end() {
	os.setenv('HOME', test_home, true)
	os.rmdir_all(dir)!
}

fn make_nrc(text string) &Netrc {
	os.write_file(test_file, text) or { panic(err) }
	return netrc(test_file) or { panic('${text}: ${err.msg()}') }
}

// failure is the error for a text, with FILE as its name.
fn failure(text string) string {
	os.write_file(test_file, text) or { panic(err) }
	n := netrc(test_file) or { return '${value.error_name(err)}: ${err.msg().replace(test_file, 'FILE')}' }
	return '${n.hosts}'
}

fn test_toplevel_non_ordered_tokens() {
	nrc := make_nrc('machine host.domain.com password pass1 login log1 account acct1
default login log2 password pass2 account acct2
')
	assert nrc.hosts['host.domain.com'] == Info{'log1', 'acct1', 'pass1'}
	assert nrc.hosts['default'] == Info{'log2', 'acct2', 'pass2'}
}

fn test_toplevel_tokens() {
	nrc := make_nrc('machine host.domain.com login log1 password pass1 account acct1
default login log2 password pass2 account acct2
')
	assert nrc.hosts['host.domain.com'] == Info{'log1', 'acct1', 'pass1'}
	assert nrc.hosts['default'] == Info{'log2', 'acct2', 'pass2'}
}

fn test_macros() {
	data := 'macdef macro1
line1
line2

macdef macro2
line3
line4

'
	nrc := make_nrc(data)
	assert nrc.macros == {
		'macro1': ['line1\n', 'line2\n']
		'macro2': ['line3\n', 'line4\n']
	}
	// strip the last \n
	assert failure(data[..data.len - 1]) == 'NetrcParseError: Macro definition missing null line terminator. (FILE, line 3)'
}

fn test_optional_tokens() {
	for rest in ['', ' login', ' account', ' password', ' login ""', ' account ""', ' password ""',
		' login "" account', ' login "" password', ' account "" password'] {
		assert make_nrc('machine host.domain.com${rest}').hosts == {
			'host.domain.com': Info{}
		}
		assert make_nrc('default${rest}').hosts == {
			'default': Info{}
		}
	}
}

fn test_errors() {
	for text, message in {
		// test_empty_quoted_token_is_not_eof
		'"" invalid':                                                           "bad toplevel token '' (FILE, line 1)"
		'machine host.domain.com "" invalid':                                   "bad follower token '' (FILE, line 1)"
		// test_invalid_tokens
		'invalid host.domain.com':                                              "bad toplevel token 'invalid' (FILE, line 1)"
		'machine host.domain.com invalid':                                      "bad follower token 'invalid' (FILE, line 1)"
		'machine host.domain.com login log password pass account acct invalid': "bad follower token 'invalid' (FILE, line 1)"
		'default host.domain.com invalid':                                      "bad follower token 'host.domain.com' (FILE, line 1)"
		'default host.domain.com login log password pass account acct invalid': "bad follower token 'host.domain.com' (FILE, line 1)"
		// not in Python's tests
		'\n\nmachine h\n login l\n bad':                                        "bad follower token 'bad' (FILE, line 5)"
		'machine':                                                              "missing 'machine' name (FILE, line 1)"
		'machine ""':                                                           "missing 'machine' name (FILE, line 1)"
		'macdef':                                                               'Macro definition missing null line terminator. (FILE, line 1)'
		'macdef m\nx\n':                                                        'Macro definition missing null line terminator. (FILE, line 2)'
		'macdef m\nx\n\n\nbad':                                                 "bad toplevel token 'bad' (FILE, line 3)"
		'#a b\nmachine h':                                                      "bad toplevel token 'b' (FILE, line 2)"
		'machine h\'s\n x\'"y':                                                 'bad follower token \'x\\\'"y\' (FILE, line 2)'
		'machine h login a"b c"d':                                              'bad follower token \'c"d\' (FILE, line 1)'
		'machine h login "a"b password c':                                      "bad follower token 'b' (FILE, line 1)"
	} {
		assert failure(text) == 'NetrcParseError: ${message}'
	}
}

fn token_x(nrc string, token string, val string) {
	hosts := make_nrc(nrc).hosts.clone()
	assert hosts['host.domain.com'] == match token {
		'login' { Info{val, 'acct', 'pass'} }
		'account' { Info{'log', val, 'pass'} }
		else { Info{'log', 'acct', val} }
	}
}

fn test_token_value_quotes() {
	token_x('machine host.domain.com login "log" password pass account acct', 'login', 'log')
	token_x('machine host.domain.com login log password pass account "acct"', 'account', 'acct')
	token_x('machine host.domain.com login log password "pass" account acct', 'password', 'pass')
}

fn test_token_value_escape() {
	token_x('machine host.domain.com login \\"log password pass account acct', 'login', '"log')
	token_x('machine host.domain.com login "\\"log" password pass account acct', 'login', '"log')
	token_x('machine host.domain.com login log password pass account \\"acct', 'account', '"acct')
	token_x('machine host.domain.com login log password pass account "\\"acct"', 'account', '"acct')
	token_x('machine host.domain.com login log password \\"pass account acct', 'password', '"pass')
	token_x('machine host.domain.com login log password "\\"pass" account acct', 'password', '"pass')
}

fn test_token_value_whitespace() {
	token_x('machine host.domain.com login "lo g" password pass account acct', 'login', 'lo g')
	token_x('machine host.domain.com login log password "pas s" account acct', 'password', 'pas s')
	token_x('machine host.domain.com login log password pass account "acc t"', 'account', 'acc t')
}

fn test_token_value_non_ascii() {
	token_x('machine host.domain.com login ¡¢ password pass account acct', 'login', '¡¢')
	token_x('machine host.domain.com login log password pass account ¡¢', 'account', '¡¢')
	token_x('machine host.domain.com login log password ¡¢ account acct', 'password', '¡¢')
}

fn test_token_value_leading_hash() {
	token_x('machine host.domain.com login #log password pass account acct', 'login', '#log')
	token_x('machine host.domain.com login log password pass account #acct', 'account', '#acct')
	token_x('machine host.domain.com login log password #pass account acct', 'password', '#pass')
}

fn test_token_value_trailing_hash() {
	token_x('machine host.domain.com login log# password pass account acct', 'login', 'log#')
	token_x('machine host.domain.com login log password pass account acct#', 'account', 'acct#')
	token_x('machine host.domain.com login log password pass# account acct', 'password', 'pass#')
}

fn test_token_value_internal_hash() {
	token_x('machine host.domain.com login lo#g password pass account acct', 'login', 'lo#g')
	token_x('machine host.domain.com login log password pass account ac#ct', 'account', 'ac#ct')
	token_x('machine host.domain.com login log password pa#ss account acct', 'password', 'pa#ss')
}

fn comment(text string, passwd string) {
	nrc := make_nrc(text)
	assert nrc.hosts['foo.domain.com'] == Info{'bar', '', passwd}, text
	assert nrc.hosts['bar.domain.com'] == Info{'foo', '', 'pass'}, text
}

fn test_comments() {
	foo := 'machine foo.domain.com login bar password pass\n'
	bar := 'machine bar.domain.com login foo password pass\n'
	for c in ['# comment\n', '#comment\n', '#\n'] {
		comment(c + foo + bar, 'pass') // before the machine line
		comment(foo + c + bar, 'pass') // after it
		comment(foo + bar + c, 'pass')
	}
	comment('machine foo.domain.com login bar password pass # comment\n' + bar, 'pass')
	comment('machine foo.domain.com login bar password pass #comment\n' + bar, 'pass')
	comment('machine foo.domain.com login bar password #pass #comment\n' + bar, '#pass')
}

fn test_security() {
	fn_ := os.join_path(dir, '.netrc')
	os.setenv('HOME', dir, true)
	os.write_file(fn_, 'machine foo.domain.com login bar password pass
default login foo password pass
')!
	os.chmod(fn_, 0o600)!
	assert netrc()!.hosts['foo.domain.com'] == Info{'bar', '', 'pass'}
	for mode in [0o622, 0o604, 0o660] {
		os.chmod(fn_, mode)!
		if _ := netrc() {
			assert false
		} else {
			assert value.error_name(err) == 'NetrcParseError'
			assert err.msg() == '~/.netrc access too permissive: access permissions must restrict access to only the owner (None, line None)'
		}
		// only the default file is checked
		assert netrc(fn_)!.hosts['foo.domain.com'] == Info{'bar', '', 'pass'}
	}
	os.write_file(fn_, 'machine foo.domain.com login anonymous password pass')!
	assert netrc()!.hosts['foo.domain.com'] == Info{'anonymous', '', 'pass'}
	os.write_file(fn_, '')!
	assert netrc()!.hosts.len == 0
	assert netrc()!.authenticators('foo.domain.com') == none
	os.rm(fn_)!
	if _ := netrc() {
		assert false
	} else {
		assert value.error_name(err) == 'FileNotFoundError'
		assert err.msg() == "[Errno 2] No such file or directory: '${fn_}'"
	}
}

// --------------------------------------------------------------------
// not in Python's tests

fn test_authenticators() {
	nrc := make_nrc('machine a login b account c password d default login e machine f')
	assert nrc.authenticators('a')? == Info{'b', 'c', 'd'}
	assert nrc.authenticators('f')? == Info{}
	assert nrc.authenticators('x')? == Info{
		login: 'e'
	}
	assert make_nrc('machine a').authenticators('x') == none
}

fn test_tokens() {
	for text, expected in {
		'machine h login l #x y\npassword p':              Info{'l', '', 'p'}
		'machine h login l # x y\npassword p':             Info{'l', '', 'p'}
		'machine h login l\r\npassword p\rmachine i':      Info{'l', '', 'p'}
		'machine h login "a\\\\b\\"c" password d\\ e\\\\': Info{'a\\b"c', '', 'd e\\'}
		'machine h login "a\nb" password \\':              Info{'a\nb', '', ''}
		'machine h login \x00a user "b':                   Info{'b', '', ''}
	} {
		assert make_nrc(text).hosts['h'] == expected, text
	}
	nrc := make_nrc('macdef m x\n\nmachine a')
	assert nrc.macros == {
		'm': ['x\n']
	}
	assert nrc.hosts == {
		'a': Info{}
	}
}

fn test_not_utf8() {
	for text, message in {
		'machine \xff':                   'byte 0xff in position 8: invalid start byte'
		'ab\xc3':                         'byte 0xc3 in position 0: unexpected end of data'
		'ab\xc3(':                        'byte 0xc3 in position 2: invalid continuation byte'
		'\xe2\x82':                       'bytes in position 0-1: unexpected end of data'
		'\xe2\x82(':                      'bytes in position 0-1: invalid continuation byte'
		'\xe0\x80\x80':                   'byte 0xe0 in position 0: invalid continuation byte'
		'\xed\xa0\x80':                   'byte 0xed in position 0: invalid continuation byte'
		'\xf4\x90\x80\x80':               'byte 0xf4 in position 0: invalid continuation byte'
		'\xf0\x9f\x98':                   'bytes in position 0-2: unexpected end of data'
		'\xc0\x80':                       'byte 0xc0 in position 0: invalid start byte'
		'\xf5':                           'byte 0xf5 in position 0: invalid start byte'
		'\x80':                           'byte 0x80 in position 0: invalid start byte'
		'x\xf0\x9f\x98\x80\xf1\x80\x80x': 'bytes in position 5-7: invalid continuation byte'
	} {
		assert failure(text) == "UnicodeDecodeError: 'utf-8' codec can't decode ${message}"
	}
	if _ := netrc(dir) {
		assert false
	} else {
		assert err.msg() == "[Errno 21] Is a directory: '${dir}'"
	}
}
