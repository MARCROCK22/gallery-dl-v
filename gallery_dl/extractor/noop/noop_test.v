module noop

import os
import gallery_dl.config
import gallery_dl.extractor
import gallery_dl.value { Value, v }

fn test_cookies_are_stored() {
	path := os.join_path(os.vtmp_dir(), 'noop_test_${os.getpid()}.txt')
	defer {
		os.rm(path) or {}
		os.rm(path + '.source') or {}
	}
	extractor.add(classes)
	config.clear()
	config.set(['extractor'], 'cookies-update', v(path))
	source := path + '.source'
	cookies := '# Netscape HTTP Cookie File\n\n.example.org\tTRUE\t/\tFALSE\t0\tname\tvalue\n'
	os.write_file(source, cookies)!
	for file in ['', source] {
		if file != '' {
			config.set(['extractor'], 'cookies', v(file))
		}
		mut site := extractor.from_url('NoopExtractor', 'noop')!
		extractor.run(mut site, fn (msg extractor.Message, url string, data Value) ! {
			assert msg == .noop
			assert url == ''
			assert data.is_none()
		})!
		assert os.exists(path) == (file != '')
	}
	assert os.read_file(path)! == cookies
}
