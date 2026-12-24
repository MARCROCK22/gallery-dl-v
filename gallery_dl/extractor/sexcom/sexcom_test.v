module sexcom

import gallery_dl.http
import gallery_dl.value { Value }

// The replay tests do not call what is in `_http_validate`.
fn response(headers []http.Header) Value {
	return value.object(http.new_response(&http.Prepared{}, 200, 'OK', headers, []u8{}))
}

fn test_check_empty() ! {
	assert !check_empty(response([http.Header{
		name: 'Content-Length'
		val:  '0'
	}]))!
	assert check_empty(response([http.Header{
		name: 'Content-Length'
		val:  '10'
	}]))!
	assert check_empty(response([]))!
}
