module fs

import os
import gallery_dl.value

// failure is what an operation raises, without the name of the directory of the test.
fn failure(base string, operation fn () !) string {
	operation() or { return '${value.error_name(err)}: ${err.msg().replace(base + '/', '')}' }
	return ''
}

// The errors are those of Python 3 on Linux.
fn test_errors() {
	base := os.join_path(os.temp_dir(), 'fs_${os.getpid()}')
	os.mkdir_all(base + '/d')!
	defer {
		os.rmdir_all(base) or {}
	}
	os.write_file(base + '/f', '')!
	os.write_file(base + '/d/g', '')!

	for path, expected in {
		'f':           "FileExistsError: [Errno 17] File exists: 'f'"
		'f/x':         "NotADirectoryError: [Errno 20] Not a directory: 'f/x'"
		'f/x/y':       "NotADirectoryError: [Errno 20] Not a directory: 'f/x'"
		'd/':          "FileExistsError: [Errno 17] File exists: 'd/'"
		'n/./m/':      ''
		'q/.':         ''
		'r//s':        ''
		'n/m/../../t': ''
	} {
		assert failure(base, fn [base, path] () ! {
			makedirs(base + '/' + path)!
		}) == expected, path
	}
	for path in ['n/m', 'q', 'r/s', 't'] {
		assert os.is_dir(base + '/' + path), path
	}
	assert failure(base, fn () ! {
		makedirs('')!
	}) == "FileNotFoundError: [Errno 2] No such file or directory: ''"
	assert failure(base, fn [base] () ! {
		makedirs_exist_ok(base + '/d')!
		makedirs_exist_ok(base + '/f')!
	}) == "FileExistsError: [Errno 17] File exists: 'f'"

	assert failure(base, fn [base] () ! {
		replace(base + '/a', base + '/b')!
	}) == "FileNotFoundError: [Errno 2] No such file or directory: 'a' -> 'b'"
	$if linux {
		assert failure(base, fn [base] () ! {
			unlink(base + '/q')!
		}) == "IsADirectoryError: [Errno 21] Is a directory: 'q'"
		assert failure(base, fn [base] () ! {
			rmdir(base + '/d')!
		}) == "OSError: [Errno 39] Directory not empty: 'd'"
	}
	assert os.is_dir(base + '/q')
	assert failure(base, fn [base] () ! {
		listdir(base + '/f')!
	}) == "NotADirectoryError: [Errno 20] Not a directory: 'f'"
	assert failure(base, fn [base] () ! {
		stat(base + '/none')!
	}) == "FileNotFoundError: [Errno 2] No such file or directory: 'none'"

	replace(base + '/f', base + '/d/g')!
	unlink(base + '/d/g')!
	rmdir(base + '/d')!
	assert !os.exists(base + '/d')
	assert listdir(base)!.sorted() == ['n', 'q', 'r', 't']
}

fn test_split() {
	for path, expected in {
		'/a/b':  ['/a', 'b']
		'/a/b/': ['/a/b', '']
		'/a':    ['/', 'a']
		'//a':   ['//', 'a']
		'a':     ['', 'a']
		'a//b':  ['a', 'b']
		'':      ['', '']
	} {
		head, tail := split(path)
		assert [head, tail] == expected, path
	}
}
