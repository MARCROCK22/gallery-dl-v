module newgrounds

import gallery_dl.value

// The replay tests read a generator to its end before the extractor does.
fn test_extract_images_multi() ! {
	images := extract_images_multi('[{"image": "1"}, {"image": "2"}, {"image": "3"}\n').iter()!
	assert images.map(it.at('image')!.str()) == ['2', '3']
	assert extract_images_multi('[{"image": "1"}').iter()!.len == 0

	// data that is not valid is an error when it is read, not before
	invalid := extract_images_multi('[{"image": ')
	if _ := invalid.iter() {
		assert false
	} else {
		assert value.error_name(err) == 'JSONDecodeError'
	}
}
