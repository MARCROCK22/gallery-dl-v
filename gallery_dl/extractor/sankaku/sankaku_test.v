module sankaku

import gallery_dl.http
import gallery_dl.value { object, v }

fn response(url string, history []&http.Response) &http.Response {
	mut r := http.new_response(&http.Prepared{
		url: url
	}, 200, 'OK', [], [])
	r.history = history
	return r
}

// The replay tests do not call what is in `_http_validate`.
fn test_check_expired() {
	file := 'https://v.example.org/data/a.jpg'
	expired := 'https://example.com/expired.png'
	first := response(file, [])
	assert check_expired([object(first)])! == v(true)
	assert check_expired([object(response(expired, []))])! == v(true)
	assert check_expired([object(response(file, [first]))])! == v(true)
	assert check_expired([object(response(expired, [first]))])! == v(false)
}
