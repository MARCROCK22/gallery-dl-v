module output

import os
import time
import gallery_dl.config
import gallery_dl.logging
import gallery_dl.value { new_list, v }

fn test_shorten_noop() {
	assert shorten_string('', 10) == ''
	assert shorten_string('foobar', 10) == 'foobar'
}

fn test_shorten() {
	// string of length 20
	s := '01234567890123456789'
	assert shorten_string(s, 30) == s
	assert shorten_string(s, 25) == s
	assert shorten_string(s, 20) == s
	assert shorten_string(s, 19) == '012345678…123456789'
	assert shorten_string(s, 18) == '01234567…123456789'
	assert shorten_string(s, 17) == '01234567…23456789'
	assert shorten_string(s, 16) == '0123456…23456789'
	assert shorten_string(s, 15) == '0123456…3456789'
	assert shorten_string(s, 14) == '012345…3456789'
	assert shorten_string(s, 13) == '012345…456789'
	assert shorten_string(s, 12) == '01234…456789'
	assert shorten_string(s, 11) == '01234…56789'
	assert shorten_string(s, 10) == '0123…56789'
	assert shorten_string(s, 9) == '0123…6789'
	assert shorten_string(s, 3) == '0…9'
	assert shorten_string(s, 2) == '…9'
}

fn test_shorten_separator() {
	// string of length 20
	s := '01234567890123456789'
	assert shorten_string(s, 20, '|---|') == s
	assert shorten_string(s, 19, '|---|') == '0123456|---|3456789'
	assert shorten_string(s, 15, '|---|') == '01234|---|56789'
	assert shorten_string(s, 10, '|---|') == '01|---|789'
	assert shorten_string(s, 19, '...') == '01234567...23456789'
	assert shorten_string(s, 19, '..') == '01234567..123456789'
	assert shorten_string(s, 19, '.') == '012345678.123456789'
	assert shorten_string(s, 19, '') == '0123456780123456789'
}

fn test_shorten_eaw_noop() {
	assert shorten_string_eaw('', 10) == ''
	assert shorten_string_eaw('foobar', 10) == 'foobar'
}

fn test_shorten_eaw() {
	// 20 ascii characters
	s := '01234567890123456789'
	assert shorten_string_eaw(s, 30) == s
	assert shorten_string_eaw(s, 25) == s
	assert shorten_string_eaw(s, 20) == s
	assert shorten_string_eaw(s, 19) == '012345678…123456789'
	assert shorten_string_eaw(s, 18) == '01234567…123456789'
	assert shorten_string_eaw(s, 17) == '01234567…23456789'
	assert shorten_string_eaw(s, 16) == '0123456…23456789'
	assert shorten_string_eaw(s, 15) == '0123456…3456789'
	assert shorten_string_eaw(s, 14) == '012345…3456789'
	assert shorten_string_eaw(s, 13) == '012345…456789'
	assert shorten_string_eaw(s, 12) == '01234…456789'
	assert shorten_string_eaw(s, 11) == '01234…56789'
	assert shorten_string_eaw(s, 10) == '0123…56789'
	assert shorten_string_eaw(s, 9) == '0123…6789'
	assert shorten_string_eaw(s, 3) == '0…9'
	assert shorten_string_eaw(s, 2) == '…9'
}

fn test_shorten_eaw_wide() {
	// 12 wide characters
	s := '幻想郷幻想郷幻想郷幻想郷'
	assert shorten_string_eaw(s, 30) == s
	assert shorten_string_eaw(s, 25) == s
	assert shorten_string_eaw(s, 20) == '幻想郷幻…想郷幻想郷'
	assert shorten_string_eaw(s, 19) == '幻想郷幻…想郷幻想郷'
	assert shorten_string_eaw(s, 18) == '幻想郷幻…郷幻想郷'
	assert shorten_string_eaw(s, 17) == '幻想郷幻…郷幻想郷'
	assert shorten_string_eaw(s, 16) == '幻想郷…郷幻想郷'
	assert shorten_string_eaw(s, 15) == '幻想郷…郷幻想郷'
	assert shorten_string_eaw(s, 14) == '幻想郷…幻想郷'
	assert shorten_string_eaw(s, 13) == '幻想郷…幻想郷'
	assert shorten_string_eaw(s, 12) == '幻想…幻想郷'
	assert shorten_string_eaw(s, 11) == '幻想…幻想郷'
	assert shorten_string_eaw(s, 10) == '幻想…想郷'
	assert shorten_string_eaw(s, 9) == '幻想…想郷'
	assert shorten_string_eaw(s, 3) == '…郷'
}

fn test_shorten_eaw_mix() {
	// mixed characters
	s := '幻-想-郷##幻-想-郷##幻-想-郷'
	assert shorten_string_eaw(s, 28) == s
	assert shorten_string_eaw(s, 25) == '幻-想-郷##幻…郷##幻-想-郷'
	assert shorten_string_eaw(s, 20) == '幻-想-郷#…##幻-想-郷'
	assert shorten_string_eaw(s, 19) == '幻-想-郷#…#幻-想-郷'
	assert shorten_string_eaw(s, 18) == '幻-想-郷…#幻-想-郷'
	assert shorten_string_eaw(s, 17) == '幻-想-郷…幻-想-郷'
	assert shorten_string_eaw(s, 16) == '幻-想-…#幻-想-郷'
	assert shorten_string_eaw(s, 15) == '幻-想-…幻-想-郷'
	assert shorten_string_eaw(s, 14) == '幻-想-…-想-郷'
	assert shorten_string_eaw(s, 13) == '幻-想-…-想-郷'
	assert shorten_string_eaw(s, 12) == '幻-想…-想-郷'
	assert shorten_string_eaw(s, 11) == '幻-想…想-郷'
	assert shorten_string_eaw(s, 10) == '幻-…-想-郷'
	assert shorten_string_eaw(s, 9) == '幻-…想-郷'
	assert shorten_string_eaw(s, 3) == '…郷'
}

fn test_shorten_eaw_separator() {
	// 20 ascii characters
	s := '01234567890123456789'
	assert shorten_string_eaw(s, 20, '|---|') == s
	assert shorten_string_eaw(s, 19, '|---|') == '0123456|---|3456789'
	assert shorten_string_eaw(s, 15, '|---|') == '01234|---|56789'
	assert shorten_string_eaw(s, 10, '|---|') == '01|---|789'
	assert shorten_string_eaw(s, 19, '...') == '01234567...23456789'
	assert shorten_string_eaw(s, 19, '..') == '01234567..123456789'
	assert shorten_string_eaw(s, 19, '.') == '012345678.123456789'
	assert shorten_string_eaw(s, 19, '') == '0123456780123456789'
}

fn test_shorten_eaw_separator_wide() {
	// 12 wide characters
	s := '幻想郷幻想郷幻想郷幻想郷'
	assert shorten_string_eaw(s, 24, '|---|') == s
	assert shorten_string_eaw(s, 19, '|---|') == '幻想郷|---|郷幻想郷'
	assert shorten_string_eaw(s, 15, '|---|') == '幻想|---|幻想郷'
	assert shorten_string_eaw(s, 10, '|---|') == '幻|---|郷'
	assert shorten_string_eaw(s, 19, '...') == '幻想郷幻...郷幻想郷'
	assert shorten_string_eaw(s, 19, '..') == '幻想郷幻..郷幻想郷'
	assert shorten_string_eaw(s, 19, '.') == '幻想郷幻.想郷幻想郷'
	assert shorten_string_eaw(s, 19, '') == '幻想郷幻想郷幻想郷'
}

fn test_shorten_eaw_separator_mix() {
	// mixed characters
	s := '幻-想-郷##幻-想-郷##幻-想-郷'
	assert shorten_string_eaw(s, 30, '|---|') == s
	assert shorten_string_eaw(s, 19, '|---|') == '幻-想-|---|幻-想-郷'
	assert shorten_string_eaw(s, 15, '|---|') == '幻-想|---|想-郷'
	assert shorten_string_eaw(s, 10, '|---|') == '幻|---|-郷'
	assert shorten_string_eaw(s, 19, '...') == '幻-想-郷...幻-想-郷'
	assert shorten_string_eaw(s, 19, '..') == '幻-想-郷..#幻-想-郷'
	assert shorten_string_eaw(s, 19, '.') == '幻-想-郷#.#幻-想-郷'
	assert shorten_string_eaw(s, 19, '') == '幻-想-郷###幻-想-郷'
}

// text collects what is written to the standard streams.
fn text_of(run fn () !) !string {
	mut lines := new_list()
	mut s := streams()
	before := *s
	s.stdout = fn [lines] (text string) ! {
		lines.push(text)
	}
	s.stderr = fn [lines] (text string) ! {
		lines.push('E' + text)
	}
	defer {
		s.stdout = before.stdout
		s.stderr = before.stderr
	}
	run()!
	return lines.join('')
}

fn messages(out &Output) !string {
	return text_of(fn [out] () ! {
		out.start('dir/file.jpg')!
		out.progress(-1, 5000, 2000)!
		out.progress(20000, 5000, 1_500_000)!
		out.success('dir/file.jpg')!
		out.skip('dir/file.jpg')!
	})!
}

fn test_modes() {
	config.clear()
	os.setenv('COLUMNS', '80', true)
	defer {
		config.clear()
		os.unsetenv('COLUMNS')
	}
	for mode, expected in {
		'null':     ''
		'pipe':     'dir/file.jpg\n# dir/file.jpg\n'
		'Default':  'dir/file.jpg\n# dir/file.jpg\n'
		'terminal': '  dir/file.jpgE\r  5.00KB   2.00KB/s E\r 25%   5.00KB   1.50MB/s \r${char_success}dir/file.jpg\n# dir/file.jpg\n'
		'color':    'dir/file.jpgE\r  5.00KB   2.00KB/s E\r 25%   5.00KB   1.50MB/s \r\x1b[1;32mdir/file.jpg\x1b[0m\n\x1b[2mdir/file.jpg\x1b[0m\n'
	} {
		config.set(['output'], 'mode', v(mode))
		assert messages(select_()!)! == expected, mode
	}

	for units_, expected in {
		'binary':  '  dir/file.jpgE\r  4.88KiB   1.95KiB/s E\r 25%   4.88KiB   1.43MiB/s \r${char_success}dir/file.jpg\n# dir/file.jpg\n'
		'decimal': '  dir/file.jpgE\r  5.00KB   2.00KB/s E\r 25%   5.00KB   1.50MB/s \r${char_success}dir/file.jpg\n# dir/file.jpg\n'
	} {
		config.set(['output'], 'mode', v('terminal'))
		config.set(['output'], 'units', v(units_))
		configure_units()
		assert messages(select_()!)! == expected, units_
	}

	config.set(['output'], 'mode', v(false))
	assert messages(select_()!)! == ''
	config.set(['output'], 'mode', v('wrong'))
	select_() or { assert err.msg() == "'wrong'" }
	config.set(['output'], 'mode', v('pipe'))
	config.set(['output'], 'skip', v(false))
	assert messages(select_()!)! == 'dir/file.jpg\n'
}

fn test_custom_mode() {
	config.clear()
	os.setenv('COLUMNS', '10', true)
	defer {
		config.clear()
		os.unsetenv('COLUMNS')
	}
	mode := value.json_loads('{"start": "<{}", "success": [2, "\\r+{}\\n"], "skip": [0, "-{0}\\n"], "progress-total": "{0} {1} {2} {3}"}')!
	config.set(['output'], 'mode', mode)
	sep := char_ellipsies
	expected := if sep.len_utf8() == 1 {
		'<dir/${sep}e.jpgE\r  5.00KB   2.00KB/s E5.00K 1.50M 20.00K 25\r+dir${sep}.jpg\n-dir/${sep}e.jpg\n'
	} else {
		''
	}
	if expected != '' {
		assert messages(select_()!)! == expected
	}
	config.set(['output'], 'shorten', v(false))
	assert messages(select_()!)! == '<dir/file.jpgE\r  5.00KB   2.00KB/s E5.00K 1.50M 20.00K 25\r+dir/file.jpg\n-dir/file.jpg\n'

	config.set(['output'], 'units', v('binary'))
	configure_units()
	defer {
		configure_units()
	}
	assert messages(select_()!)! == '<dir/file.jpgE\r 4.88KiB  1.95KiB/s E4.88Ki 1.43Mi 19.53Ki 25\r+dir/file.jpg\n-dir/file.jpg\n'

	config.set(['output'], 'mode', value.json_loads('{"start": "a"}')!)
	select_() or {
		assert err.msg() == "'NoneType' object has no attribute 'format'"
		return
	}
	assert false
}

fn test_encodings() {
	config.clear()
	mut s := streams()
	before := *s
	defer {
		config.clear()
		s.stdout = before.stdout
		s.stdin_encoding = before.stdin_encoding
		s.stdin_errors = before.stdin_errors
	}
	config.set(['output'], 'stdin', v('latin-1'))
	configure_standard_streams()
	assert s.stdin_encoding == 'latin-1'
	assert s.stdin_errors == 'replace'
}

// record_lines is what handlers write for a message of each level.
fn log_lines(fmt value.Value) ![]string {
	f := new_formatter(fmt, '%Y')!
	mut lines := []string{}
	for level in [logging.debug, logging.info, logging.warning, logging.error] {
		lines << f.format(&logging.Record{
			name:      'test'
			level:     level
			levelname: logging.level_name(level)
			message:   'a message'
			extra:     {
				'extra': v('more')
			}
		})!
	}
	return lines
}

fn test_log_format() {
	assert log_lines(v(log_format))! == [
		'[test][debug] a message',
		'[test][info] a message',
		'[test][warning] a message',
		'[test][error] a message',
	]
	assert log_lines(v('{levelname!u} {message:Ra/A/} {extra} {missing}'))! == [
		'DEBUG A messAge more None',
		'INFO A messAge more None',
		'WARNING A messAge more None',
		'ERROR A messAge more None',
	]
	assert log_lines(value.dict({
		'info': v('{message}')
	}))! == ['[test][debug] a message', 'a message', '[test][warning] a message',
		'[test][error] a message']
	year := time.now().year.str()
	assert log_lines(v('{asctime}'))![0] == year
}

fn test_logfile() {
	config.clear()
	dir := os.join_path(os.temp_dir(), 'gallery-dl-output-test-${os.getpid()}')
	defer {
		config.clear()
		os.rmdir_all(dir) or {}
	}
	file := os.join_path(dir, 'sub', 'log.txt')
	config.set(['output'], 'logfile', v(file))
	handler, found := setup_logging_handler('logfile')!
	assert found
	assert handler.level == logging.info
	record := &logging.Record{
		name:      'test'
		level:     logging.info
		levelname: 'info'
		message:   'ä message'
		exc_text:  'Error: text'
	}
	handler.emit(record)
	handler.emit(record)
	assert os.read_file(file)! == '[test][info] ä message\nError: text\n'.repeat(2)
	handler.close()

	config.set(['output'], 'logfile', value.dict({
		'path':     v(file)
		'mode':     v('a')
		'level':    v('error')
		'format':   v('{message}')
		'encoding': v('latin-1')
	}))
	other, _ := setup_logging_handler('logfile', defer_: true)!
	assert other.level == logging.error
	other.emit(record)
	other.close()
	mut expected := '[test][info] ä message\nError: text\n'.repeat(2).bytes()
	expected << 0xe4
	expected << ' message\nError: text\n'.bytes()
	assert os.read_bytes(file)! == expected

	// an option without a path, and one that is not set
	config.set(['output'], 'logfile', value.dict({
		'mode': v('a')
	}))
	_, without_path := setup_logging_handler('logfile')!
	assert !without_path
	_, unset := setup_logging_handler('unsupportedfile')!
	assert !unset
}

fn test_configure_logging() {
	config.clear()
	mut root := logging.root()
	handlers := root.handlers.clone()
	root.handlers = []
	defer {
		config.clear()
		root.handlers = handlers
	}
	log := initialize_logging(logging.info)
	assert log.name == 'gallery-dl'
	assert root.level == 0
	assert text_of(fn [log] () ! {
		log.info('first')
		log.debug('hidden')
	})! == 'E[gallery-dl][info] first\n'

	config.set(['output'], 'log', value.dict({
		'level':  v('debug')
		'format': v('{levelname}: {message}')
	}))
	config.set(['output'], 'colors', value.dict({
		'info': v('1;37')
	}))
	configure_logging(logging.info)!
	assert root.level == logging.debug
	assert text_of(fn [log] () ! {
		log.info('second')
		log.debug('third')
	})! == 'E\x1b[1;37minfo: second\x1b[0m\nEdebug: third\n'
}
