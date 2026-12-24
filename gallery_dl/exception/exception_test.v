module exception

fn fails(err IError) ! {
	return err
}

fn test_messages() {
	assert not_found('').msg() == 'Requested resource (gallery/image) could not be found'
	assert not_found('user').msg() == 'Requested user could not be found'
	assert authentication().msg() == 'Invalid login credentials'
	assert authorization('Login required').msg() == 'Login required'
	assert new(.filename_format, "KeyError: 'id'").msg() == "Applying filename format string failed (KeyError: 'id')"
	assert raw(.filter, 'x').msg() == 'x'
	assert new(.http, '').msg() == 'HTTP request failed'
	assert from(.filter, error('x')).msg().ends_with(': x)')
	assert from(.input, not_found('a')).msg() == 'NotFoundError: Requested a could not be found'
}

fn test_auth_required() {
	assert auth_required([]).msg() == 'Account credentials required'
	assert auth_required([], message: 'NSFW Tweet').msg() == 'NSFW Tweet'
	assert auth_required(['username & password']).msg() == 'username & password needed to access this resource'
	assert auth_required(['Age Verification'], resource: 'gallery').msg() == 'Age Verification needed to access this gallery'
	assert auth_required(['a', 'b'], resource: 'these posts', message: 'c').msg() == "a or b needed to access these posts ('c')"
	assert auth_required(['a'], resource: '').msg() == 'a needed'
}

fn test_hierarchy() {
	assert Kind.challenge.is_a(.http)
	assert Kind.challenge.is_a(.extraction)
	assert Kind.challenge.is_a(.gallery_dl)
	assert !Kind.challenge.is_a(.control)
	assert Kind.abort.is_a(.extraction)
	assert Kind.abort.is_a(.control)
	assert !Kind.stop.is_a(.extraction)
	assert Kind.stop.is_a(.control)
	assert Kind.directory_format.is_a(.input)
	assert !Kind.input.is_a(.format)
}

fn test_codes() {
	codes := {
		Kind.gallery_dl:   1
		.extraction:       4
		.http:             4
		.challenge:        8
		.authentication:   16
		.authorization:    16
		.auth_required:    16
		.not_found:        4
		.input:            32
		.filename_format:  32
		.no_extractor:     32
		.stop:             0
		.abort:            4
		.terminate:        0
		.restart:          0
		.stop_download:    0
		.directory_format: 32
	}
	for kind, code in codes {
		assert kind.code() == code, kind.str()
		assert new(kind, '').code() == code
	}
}

fn test_stop() {
	assert get(stop())?.depth == 1
	assert get(stop('3'))?.depth == 3
	assert get(stop('3'))?.target == ''
	assert get(stop('danbooru'))?.depth == 128
	assert get(stop('danbooru'))?.target == 'danbooru'
}

fn test_caught() {
	fails(abort('x')) or {
		assert is_a(err, .abort)
		assert is_a(err, .control)
		assert !is_a(err, .stop)
		assert name(err) == 'AbortExtraction'
		assert err.msg() == 'x'
	}
	fails(abort()) or { assert err.msg() == 'None' }
	fails(error('x')) or {
		assert !is_a(err, .gallery_dl)
		assert get(err) == none
	}
	fails(exit(2)) or {
		assert err is Exit
		assert err.code() == 2
	}
}

fn test_exit() {
	for err, expected in {
		'3':       exit(3)
		'message': exit_message('message')
	} {
		assert expected.msg() == err
		assert name(expected) == 'Exit'
	}
	assert exit(3).code() == 3
	e := exit_message('')
	assert e.code() == 1
	if e is Exit {
		assert e.message or { 'none' } == ''
	}
}
