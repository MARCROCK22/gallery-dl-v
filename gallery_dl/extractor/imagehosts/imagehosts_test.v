module imagehosts

import gallery_dl.http
import gallery_dl.value

fn validate(content_length string) !bool {
	response := http.new_response(&http.Prepared{}, 200, 'OK', [
		http.Header{
			name: 'Content-Length'
			val:  content_length
		},
		http.Header{
			name: 'Content-Type'
			val:  'image/jpeg'
		},
		http.Header{
			name: 'Last-Modified'
			val:  'Mon, 04 May 2020 07:19:52 GMT'
		},
	], []u8{})
	mut x := &ImagevenueImage{}
	return x.validator().call(value.object(response))!.truthy()
}

fn test_imagevenue_validate() ! {
	assert !validate('14396')!
	assert validate('14397')!
}
