module nsfwalbum

import gallery_dl.http
import gallery_dl.value { Value }

fn valid(url string) !Value {
	response := http.new_response(&http.Prepared{ url: url }, 200, 'OK', [], []u8{})
	return validate_response([value.object(response)])!
}

fn test_validate_response() ! {
	assert valid('https://img.example.net/a/101.jpg')!.truthy()
	assert valid('https://img.example.net/error.jpg.png')!.truthy()
	assert !valid('https://img.example.net/no_image.jpg')!.truthy()
	assert !valid('https://img.example.net/a/placeholder.png')!.truthy()
	assert !valid('https://img.example.net/error.jpg')!.truthy()
}
