module zipfile

import os
import gallery_dl.value

const tmp = os.join_path(os.temp_dir(), 'gdl_zipfile_${os.getpid()}')

fn testsuite_begin() {
	os.mkdir_all(tmp)!
	os.write_file(path('small.txt'), 'Foo Bar\n')!
	os.write_file(path('empty'), '')!
	mut data := []u8{cap: 700_000}
	mut x := u32(1)
	for i in 0 .. 100_000 {
		x = x * 1664525 + 1013904223
		data << 'line '.bytes()
		data << u8(x >> 24)
		data << u8(i / 256)
	}
	os.write_file_array(path('large.bin'), data)!
	os.chmod(path('small.txt'), 0o640)!
	for name in ['small.txt', 'empty', 'large.bin'] {
		os.utime(path(name), 1_600_000_001, 1_600_000_001)!
	}
	os.mkdir_all(path('folder'))!
}

fn testsuite_end() {
	os.rmdir_all(tmp) or {}
}

fn path(name string) string {
	return os.join_path(tmp, name)
}

// python runs a script in the temporary directory, and returns its output.
fn python(script string) string {
	os.write_file(path('script.py'), 'import os, zipfile\nos.chdir(${value.str_repr(tmp)})\n' + script) or {
		panic(err)
	}
	res := os.exec(['python3', '-I', path('script.py')])
	assert res.exit_code == 0, res.output
	return res.output
}

fn message(err IError) string {
	return '${value.error_name(err)}: ${err.msg()}'
}

fn open_error(name string, a OpenArgs) string {
	mut z := open(path(name), a) or { return message(err) }
	z.close() or { return message(err) }
	return ''
}

fn make(name string, compression int) ! {
	// as the postprocessor does: a new file is opened to append, too
	for source, arcname in {
		'small.txt': 'small.txt'
		'large.bin': 'ä/large.bin'
		'empty':     '/x/../empty'
	} {
		mut z := open(path(name), mode: 'a', compression: compression)!
		z.write(path(source), arcname)!
		z.close()!
	}
	mut z := open(path(name), mode: 'a')!
	z.write(path('folder'), 'folder')!
	assert z.infolist().map(it.filename) == ['small.txt', 'ä/large.bin', 'empty', 'folder/']
	assert z.getinfo('empty')!.file_size == 0
	z.close()!
	z.close()!
}

fn set_folder_time() ! {
	os.utime(path('folder'), 1_600_000_001, 1_600_000_001)!
}

const python_make = "
def make(name, compression):
    for source, arcname in (('small.txt', 'small.txt'), ('large.bin', 'ä/large.bin'), ('empty', '/x/../empty')):
        with zipfile.ZipFile(name, 'a', compression, True) as z:
            z.write(source, arcname)
    with zipfile.ZipFile(name, 'a') as z:
        z.write('folder', 'folder')
"

// The files are the same that Python writes, byte by byte.
fn test_same_as_python() {
	set_folder_time()!
	for compression in [zip_stored, zip_deflated, zip_bzip2, zip_lzma] {
		make('v${compression}.zip', compression)!
		python(python_make + "make('py${compression}.zip', ${compression})")
		ours := os.read_bytes(path('v${compression}.zip'))!
		theirs := os.read_bytes(path('py${compression}.zip'))!
		assert ours.len == theirs.len, 'compression ${compression}'
		assert ours == theirs, 'compression ${compression}'
		check_contents('v${compression}.zip')!
	}
}

fn check_contents(name string) ! {
	mut z := open(path(name))!
	assert z.read('small.txt')! == 'Foo Bar\n'.bytes()
	assert z.read('ä/large.bin')! == os.read_bytes(path('large.bin'))!
	assert z.read('empty')! == []u8{}
	info := z.getinfo('small.txt')!
	assert info.external_attr >> 16 == 0o100640
	assert info.date_time[0] == 2020
	z.close()!
	assert python("
z = zipfile.ZipFile('${name}')
print(z.testzip(), z.namelist(), z.read('ä/large.bin') == open('large.bin', 'rb').read())
").trim_space() == "None ['small.txt', 'ä/large.bin', 'empty', 'folder/'] True"
}

fn test_without_libraries() {
	set_folder_time()!
	mut l := libraries()
	zlib, bz2, lzma := l.zlib, l.bz2, l.lzma
	assert !isnil(zlib) && !isnil(bz2) && !isnil(lzma)
	l.zlib, l.bz2, l.lzma = unsafe { nil }, unsafe { nil }, unsafe { nil }
	defer {
		l.zlib, l.bz2, l.lzma = zlib, bz2, lzma
	}
	for compression in [zip_deflated, zip_bzip2] {
		make('w${compression}.zip', compression)!
		check_contents('w${compression}.zip')!
	}
	assert open_error('l.zip', mode: 'a', compression: zip_lzma) == 'RuntimeError: Compression requires the (missing) lzma module'
	assert !os.exists(path('l.zip'))
	assert open_error('l.zip', mode: 'a', compression: 9) == 'NotImplementedError: That compression method is not supported'
}

fn test_create() {
	mut z := open(path('c.zip'), mode: 'w')!
	mut zinfo := new_info('animation.json')!
	zinfo.date_time = [2021, 2, 3, 4, 5, 7]
	mut fp := z.create(zinfo)!
	for call in ['create', 'write', 'close', 'read'] {
		match call {
			'create' {
				z.create(new_info('x')!) or { assert message(err).contains("Can't write to the ZIP file while") }
			}
			'write' {
				z.write(path('empty'), 'x') or { assert message(err).contains("Can't write to ZIP archive") }
			}
			'close' { z.close() or { assert message(err).contains("Can't close the ZIP file") } }
			else { z.read('x') or { assert message(err).contains('There is no item named') } }
		}
	}
	fp.write('[1,'.bytes())!
	fp.write('2]'.bytes())!
	fp.close()!
	fp.close()!
	// a size that needs ZIP64, which then turns out to be smaller
	mut large := new_info('large')!
	large.file_size = i64(1) << 31
	fp = z.create(large)!
	fp.write('abc'.bytes())!
	fp.close()!
	z.close()!
	python("
with zipfile.ZipFile('cp.zip', 'w') as z:
    zinfo = zipfile.ZipInfo('animation.json')
    zinfo.date_time = (2021, 2, 3, 4, 5, 7)
    with z.open(zinfo, 'w') as fp:
        fp.write(b'[1,2]')
    zinfo = zipfile.ZipInfo('large')
    zinfo.file_size = 1 << 31
    with z.open(zinfo, 'w') as fp:
        fp.write(b'abc')
")
	assert os.read_bytes(path('c.zip'))! == os.read_bytes(path('cp.zip'))!

	for call in ['write', 'create'] {
		match call {
			'write' {
				z.write(path('empty'), 'x') or { assert message(err) == 'ValueError: Attempt to write to ZIP archive that was already closed' }
			}
			else {
				z.create(new_info('x')!) or { assert message(err) == 'ValueError: Attempt to use ZIP archive that was already closed' }
			}
		}
	}
	new_info('x', 1979, 12, 31, 0, 0, 0) or {
		assert message(err) == 'ValueError: ZIP does not support timestamps before 1980'
		return
	}
	assert false
}

fn test_many_files() {
	mut z := open(path('m.zip'), mode: 'w')!
	for i in 0 .. 65537 {
		mut fp := z.create(new_info('f${i}')!)!
		fp.close()!
	}
	z.close()!
	python("
with zipfile.ZipFile('mp.zip', 'w') as z:
    for i in range(65537):
        with z.open(zipfile.ZipInfo(f'f{i}'), 'w'):
            pass
")
	assert os.read_bytes(path('m.zip'))! == os.read_bytes(path('mp.zip'))!
	z = open(path('m.zip'))!
	assert z.infolist().len == 65537
	assert z.infolist().last().filename == 'f65536'
	z.close()!
}

// Archives with a comment, with something before them, and with names in the old encoding.
fn test_append() {
	python("
import shutil
with zipfile.ZipFile('a.zip', 'w', 8) as z:
    z.comment = b'a comment'
    z.writestr('caf\\u00e9.txt', 'x' * 100)
    z.writestr('abc.txt', 'y' * 100)
data = open('a.zip', 'rb').read()
data = data.replace('caf\\u00e9'.encode(), b'caf\\x82\\x82').replace(b'\\x00\\x08\\x08\\x00', b'\\x00\\x00\\x08\\x00')
open('a.zip', 'wb').write(b'prepended' + data)
shutil.copy('a.zip', 'ap.zip')
with zipfile.ZipFile('ap.zip', 'a') as z:
    z.write('small.txt', 'small.txt')
print(z.namelist())
")
	mut z := open(path('a.zip'), mode: 'a')!
	assert z.comment.bytestr() == 'a comment'
	assert z.infolist().map(it.filename) == ['caféé.txt', 'abc.txt']
	assert z.read('caféé.txt')! == 'x'.repeat(100).bytes()
	z.write(path('small.txt'), 'small.txt')!
	z.close()!
	assert os.read_bytes(path('a.zip'))! == os.read_bytes(path('ap.zip'))!

	// what is no ZIP file stays in front of the archive
	os.write_file(path('n.zip'), 'no zip file')!
	z = open(path('n.zip'), mode: 'a')!
	z.write(path('small.txt'), 'small.txt')!
	z.close()!
	assert os.read_file(path('n.zip'))!.starts_with('no zip file')
	assert python("print(zipfile.ZipFile('n.zip').read('small.txt'))").trim_space() == r"b'Foo Bar\n'"

	// nothing is written when nothing changes
	os.utime(path('n.zip'), 1_600_000_001, 1_600_000_001)!
	z = open(path('n.zip'), mode: 'a')!
	z.close()!
	assert os.file_last_mod_unix(path('n.zip')) == 1_600_000_001

	// an empty archive
	z = open(path('e.zip'), mode: 'a')!
	z.close()!
	python("zipfile.ZipFile('ep.zip', 'a').close()")
	assert os.read_bytes(path('e.zip'))! == os.read_bytes(path('ep.zip'))!
}

fn test_extractall() {
	python("
with zipfile.ZipFile('x.zip', 'w', 8) as z:
    z.writestr('000000.jpg', 'a')
    z.writestr('../../evil.txt', 'b')
    z.writestr('/abs/./file', 'c')
    z.writestr('folder/', '')
    z.writestr('folder/x', 'd' * 200000, 0)
")
	mut z := open(path('x.zip'))!
	z.extractall(path('out/dir'))!
	z.close()!
	mut files := os.walk_ext(path('out'), '').map(it.all_after('out/dir/'))
	files.sort()
	assert files == ['000000.jpg', 'abs/file', 'evil.txt', 'folder/x']
	assert os.read_file(path('out/dir/evil.txt'))! == 'b'
	assert os.file_size(path('out/dir/folder/x')) == 200000
	assert os.is_dir(path('out/dir/folder'))
}

fn test_errors() {
	assert open_error('missing.zip') == "FileNotFoundError: [Errno 2] No such file or directory: '${path('missing.zip')}'"
	assert open_error('missing/file.zip', mode: 'a') == "FileNotFoundError: [Errno 2] No such file or directory: '${path('missing/file.zip')}'"
	assert open_error('small.txt') == 'BadZipFile: File is not a zip file'
	assert open_error('large.bin') == 'BadZipFile: File is not a zip file'
	assert open_error('empty') == 'BadZipFile: File is not a zip file'
	assert open_error('empty', mode: 'x') == "FileExistsError: [Errno 17] File exists: '${path('empty')}'"
	assert open_error('empty', mode: 'b') == "ValueError: ZipFile requires mode 'r', 'w', 'x', or 'a'"
	assert open_error('new.zip', mode: 'x') == ''
	assert os.file_size(path('new.zip')) == 22

	python("
def change(name, compression, func):
    with zipfile.ZipFile(name, 'w', compression) as z:
        z.writestr('f', bytes(range(256)) * 20)
    data = bytearray(open(name, 'rb').read())
    func(data)
    open(name, 'wb').write(data)
    try:
        zipfile.ZipFile(name).read('f')
    except Exception as exc:
        print(f'{exc.__class__.__name__}: {exc}')

def set(i, x):
    def func(data):
        data[i] = x
    return func

change('e0.zip', 0, set(50, 0))
change('e1.zip', 8, set(31, 0xff))
change('e2.zip', 12, set(40, 0))
change('e3.zip', 14, set(45, 0xff))
change('e4.zip', 0, set(0, 0))
change('e5.zip', 0, set(30, 65))
change('e6.zip', 0, set(-22 - 47, 0))
change('e7.zip', 0, set(-22 - 47 + 8, 1))
change('e8.zip', 0, set(-22 - 47 + 6, 99))
change('e9.zip', 0, set(-22 - 47 + 10, 9))
change('e10.zip', 0, set(-22 - 47 + 20, 0xff))
change('e11.zip', 0, set(-22 - 47 + 8, 0x20))
change('e12.zip', 0, set(-22 + 16, 0xff))
")
	theirs := os.exec(['python3', '-I', path('script.py')]).output.split_into_lines()
	for i, line in theirs {
		mut ours := ''
		if mut z := open(path('e${i}.zip')) {
			z.read('f') or { ours = message(err) }
			z.close()!
		} else {
			ours = message(err)
		}
		// the message about an encrypted file has the name of the member object
		assert ours == line, 'e${i}.zip'
	}
	assert theirs.len == 13
}
