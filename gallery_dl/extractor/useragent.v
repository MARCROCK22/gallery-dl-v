module extractor

import net
import os
import gallery_dl.cache
import gallery_dl.value { Value, v }

// --------------------------------------------------------------------
// the browser's own User-Agent

fn browser_useragent_cached(browser string) !string {
	return cache.memo('gallery_dl.extractor.common._browser_useragent-${if browser == '' {
		'None'
	} else {
		browser
	}}', fn [browser] () !Value {
		return v(browser_useragent(browser)!)
	}, exp: 86400, mem: false)!.str()
}

// browser_useragent gets the User-Agent header from the default browser, or from another one: it
// opens a page of a local server with it.
fn browser_useragent(browser string) !string {
	mut listener := net.listen_tcp(.ip, '127.0.0.1:0')!
	defer {
		listener.close() or {}
	}
	port := listener.addr()!.port()!
	url := 'http://127.0.0.1:${port}/user-agent'
	if browser == '' {
		os.open_uri(url)!
	} else {
		path := os.find_abs_path_of_executable(browser) or {
			return value.new_error('Error', 'could not locate runnable browser')
		}
		mut process := os.new_process(path)
		process.use_pgroup = true
		process.set_args([url])
		process.run()
	}

	mut client := listener.accept()!
	defer {
		client.close() or {}
	}
	mut buf := []u8{len: 1024}
	n := client.read(mut buf)!
	mut useragent := ''
	for line in buf[..n].bytestr().split('\r\n') {
		if line.all_before(':').trim_space().to_lower() == 'user-agent' {
			useragent = line.all_after(':').trim_space()
			break
		}
	}
	client.write_string('HTTP/1.1 200 OK\r\n\r\n' + useragent)!
	return useragent
}
