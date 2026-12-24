module oauth

import net
import os
import time
import gallery_dl.config
import gallery_dl.exception
import gallery_dl.extractor
import gallery_dl.interrupt
import gallery_dl.logging
import gallery_dl.output
import gallery_dl.value { v }

const dir = os.join_path(os.vtmp_dir(), 'oauth_test_${os.getpid()}')

fn testsuite_begin() {
	os.mkdir_all(dir)!
	extractor.add(classes)
	mut streams := output.streams()
	streams.stdout = fn (s string) ! {}
}

fn testsuite_end() {
	os.rmdir_all(dir)!
}

@[heap]
struct Lines {
mut:
	a []string
}

fn catch_log() &Lines {
	mut lines := &Lines{}
	mut root := logging.root()
	root.level = logging.info
	root.handlers = [
		&logging.Handler{
			write: fn [mut lines] (line string) ! {
				lines.a << line
			}
		},
	]
	return lines
}

fn setup_config() {
	config.clear()
	config.set(['cache'], 'file', v(':memory:'))
}

fn new_oauth() !&OAuthReddit {
	mut site := extractor.from_url('OAuthReddit', 'oauth:reddit')!
	extractor.prepare(mut site)!
	if mut site is OAuthReddit {
		return site
	}
	return error('not a OAuthReddit')
}

// program makes a shell script, which writes its arguments to a file.
fn program(name string, status int) string {
	path := os.join_path(dir, name)
	os.write_file(path, '#!/bin/sh\nprintf "%s\\n" "$*" >> ${path}.args\nexit ${status}\n') or { panic(err) }
	os.chmod(path, 0o755) or { panic(err) }
	return path
}

fn arguments(name string) string {
	return os.read_file(os.join_path(dir, name + '.args')) or { return '' }.trim_space()
}

fn set_environment(browser string) {
	for name in ['DISPLAY', 'WAYLAND_DISPLAY', 'TERM', 'XDG_CURRENT_DESKTOP', 'BROWSER',
		'KDE_FULL_SESSION', 'GNOME_DESKTOP_SESSION_ID'] {
		os.unsetenv(name)
	}
	if browser != '' {
		os.setenv('BROWSER', browser, true)
	}
}

// test_cache_is_not_writeable comes first: the cache does not try to open its file again.
fn test_cache_is_not_writeable() {
	config.clear()
	config.set(['cache'], 'file', v(os.join_path(program('file', 0), 'cache.sqlite3')))
	log := catch_log()
	x := new_oauth()!
	assert !x.use_cache
	assert log.a == ['cache file is not writeable']
}

fn test_open() {
	setup_config()
	url := 'https://example.org/authorize'
	params := value.dict({
		'a': v('b c')
		'd': v('%s')
	})
	full_url := url + '?a=b%20c&d=%25s'
	mut x := new_oauth()!

	set_environment('/missing/browser:' + program('first', 0) + ':' + program('second', 0))
	mut log := catch_log()
	x.open(url, params)!
	// Python only tries the first one, too
	assert log.a == ['Please open this URL in your browser:']

	set_environment(program('first', 0) + ':' + program('second', 0))
	log = catch_log()
	x.open(url, params)!
	assert log.a == ['Opening URL with ${os.join_path(dir, 'first').to_lower()}:']
	assert arguments('first') == full_url
	assert arguments('second') == ''

	set_environment(program('failing', 3) + ' -x "a b" %s')
	log = catch_log()
	x.open(url, params)!
	assert log.a == ['Please open this URL in your browser:']
	assert arguments('failing') == '-x a b ' + full_url

	set_environment('')
	log = catch_log()
	x.open(url, params)!
	assert log.a == ['Please open this URL in your browser:']

	set_environment(program('unused', 0))
	config.set(['extractor', 'oauth'], 'browser', v(false))
	log = catch_log()
	x.open(url, params)!
	assert log.a == ['Please open this URL in your browser:']
	assert arguments('unused') == ''
}

fn test_find_browser() {
	path := os.getenv('PATH')
	defer {
		os.setenv('PATH', path, true)
	}
	bin := os.join_path(dir, 'bin')
	os.mkdir_all(bin)!
	os.setenv('PATH', bin, true)
	for name in ['xdg-open', 'firefox', 'epiphany', 'konqueror', 'lynx', 'elinks'] {
		program('bin/' + name, 0)
	}

	set_environment('')
	assert find_browser() == none
	os.setenv('TERM', 'xterm', true)
	assert find_browser()?.name == 'elinks'
	os.setenv('DISPLAY', ':0', true)
	assert find_browser()?.kind == .background
	assert find_browser()?.name == 'xdg-open'
	os.setenv('BROWSER', 'firefox', true)
	assert find_browser()?.kind == .unix
	assert find_browser()?.name == 'firefox'
	os.setenv('BROWSER', os.join_path(bin, 'epiphany'), true)
	assert find_browser()?.remote_args == ['-n', '%s']
	assert find_browser()?.name == os.join_path(bin, 'epiphany')
	os.setenv('BROWSER', 'other', true)
	assert find_browser()?.kind == .generic
	os.setenv('BROWSER', "other --a='b c' %s &", true)
	assert find_browser()?.kind == .background
	assert find_browser()?.args == ['--a=b c', '%s']

	os.setenv('PATH', bin + ':/usr/bin:/bin', true)
	// this one has to be running still when open() looks
	os.write_file(os.join_path(bin, 'konqueror'), '#!/bin/sh\nexec sleep 5\n')!
	for name in ['firefox', 'epiphany', 'konqueror'] {
		os.setenv('BROWSER', name, true)
		browser := find_browser()?
		assert browser.open('https://example.org/')
	}
	assert arguments('bin/firefox') == 'https://example.org/'
	assert arguments('bin/epiphany') == '-n https://example.org/'
}

fn test_split_command() {
	assert split_command('a  b\tc') == ['a', 'b', 'c']
	assert split_command('\'a b\'"c d" e\\ f "g\\"h\\i" \'\'') == ['a bc d', 'e f', 'g"h\\i', '']
	assert split_command('') == []string{}
}

fn test_port_in_use() {
	setup_config()
	mut server := net.listen_tcp(.ip, '127.0.0.1:0')!
	defer {
		server.close() or {}
	}
	config.set(['extractor', 'oauth'], 'port', v(int(server.addr()!.port()!)))
	mut x := new_oauth()!
	x.recv() or {
		assert '${exception.name(err)}: ${err.msg()}' == 'OSError: [Errno 98] Address already in use'
		return
	}
	assert false
}

// Ctrl+C ends the wait for a connection, and for what comes over it.
fn test_cancel() {
	setup_config()
	mut server := net.listen_tcp(.ip, '127.0.0.1:0')!
	port := server.addr()!.port()!
	server.close()!
	config.set(['extractor', 'oauth'], 'host', v('127.0.0.1'))
	config.set(['extractor', 'oauth'], 'port', v(int(port)))
	for connect in [false, true] {
		mut x := new_oauth()!
		if !connect {
			interrupt.set()
		}
		done := chan bool{cap: 1}
		client := spawn fn [connect, port, done] () {
			for _ in 0 .. if connect { 200 } else { 0 } {
				mut conn := net.dial_tcp('127.0.0.1:${port}') or {
					time.sleep(20 * time.millisecond)
					continue
				}
				interrupt.set()
				_ := <-done
				conn.close() or {}
				break
			}
		}()
		mut res := ''
		x.recv() or { res = exception.name(err) }
		done <- true
		client.wait()
		assert res == 'KeyboardInterrupt', connect.str()
		assert interrupt.take()
		assert isnil(x.client) != connect
	}
}

fn test_unknown_host() {
	setup_config()
	config.set(['extractor', 'oauth'], 'host', v('host.invalid'))
	mut x := new_oauth()!
	x.recv() or {
		assert exception.name(err) == 'gaierror'
		assert err.msg() in ['[Errno -2] Name or service not known',
			'[Errno -3] Temporary failure in name resolution']
		return
	}
	assert false
}
