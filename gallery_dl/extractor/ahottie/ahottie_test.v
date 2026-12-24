module ahottie

import gallery_dl.http
import gallery_dl.value { Value }

fn response(length string, kind string) Value {
	mut headers := http.Headers{}
	headers.set('Content-Length', length)
	headers.set('Content-Type', kind)
	return value.object(&http.Response{
		status:  200
		headers: headers
		request: &http.Prepared{}
	})
}

fn test_validate() {
	assert !validate(response('2421', 'image/jpeg'))
	assert validate(response('2422', 'image/jpeg'))
	assert validate(response('2421', 'image/png'))
	assert validate(value.object(&http.Response{
		request: &http.Prepared{}
	}))
}
