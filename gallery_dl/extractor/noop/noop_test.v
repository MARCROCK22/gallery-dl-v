module noop

import os
import gallery_dl.config
import gallery_dl.extractor
import gallery_dl.value { Value, dict, v }

fn test_cookies_are_stored() {
	path := os.join_path(os.vtmp_dir(), 'noop_test_${os.getpid()}.txt')
	defer {
		os.rm(path) or {}
	}
	extractor.add(classes)
	config.clear()
	config.set(['extractor'], 'cookies-update', v(path))
	for cookies in ['', 'value'] {
		if cookies != '' {
			config.set(['extractor'], 'cookies', dict({
				'name': v(cookies)
			}))
		}
		mut site := extractor.from_url('NoopExtractor', 'noop')!
		extractor.run(mut site, fn (msg extractor.Message, url string, data Value) ! {
			assert msg == .noop
			assert url == ''
			assert data.is_none()
		})!
		assert os.exists(path) == (cookies != '')
	}
	assert os.read_file(path)! == '# Netscape HTTP Cookie File\n\n\tFALSE\t/\tFALSE\t0\tname\tvalue\n'
}
