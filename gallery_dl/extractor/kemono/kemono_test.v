module kemono

import gallery_dl.http
import gallery_dl.value { Value }

// The replay tests do not call what is in `_http_validate`.
fn response(length string, body string) Value {
	return value.object(http.new_response(&http.Prepared{}, 200, 'OK', [
		http.Header{
			name: 'Content-Length'
			val:  length
		},
	], body.bytes()))
}

fn test_validate() ! {
	assert !validate(response('9', 'not found'))!
	assert validate(response('9', 'some text'))!
	assert validate(response('10', 'not found\n'))!

	if _ := validate(value.object(&http.Response{
		request: &http.Prepared{}
	}))
	{
		assert false
	} else {
		assert value.error_name(err) == 'KeyError'
	}
}
