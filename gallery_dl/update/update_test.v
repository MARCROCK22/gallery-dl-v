module update

import os
import gallery_dl.config
import gallery_dl.dt
import gallery_dl.extractor
import gallery_dl.value { v }

fn updated(local string, tag string, exact bool) !string {
	update, new := is_update(local, tag, exact)!
	return if update { new } else { 'no' }
}

fn test_is_update() {
	assert updated('1.32.23', 'v1.32.24', false)! == '1.32.24'
	assert updated('1.32.23', 'v1.33.0', false)! == '1.33.0'
	assert updated('1.32.23', 'v1.32.23', false)! == 'no'
	assert updated('1.32.23', 'v1.32.3', false)! == 'no'
	assert updated('1.32.23', 'v1.32', false)! == 'no'
	assert updated('1.32.23', 'v1.32.23.1', false)! == '1.32.23.1'
	// a development version comes before the release
	assert updated('1.32.23-dev', 'v1.32.23', false)! == '1.32.23'
	assert updated('1.32.23-dev', 'v1.32.22', false)! == 'no'
	assert updated('1.32.23-dev:2024.05.28', '2024.05.28', false)! == 'no'
	assert updated('1.32.23-dev:2024.05.28', '2024.05.29', false)! == '2024.05.29'
	assert updated('1.32.23', 'v1.0.0', true)! == 'v1.0.0'
}

fn test_replace_program() {
	directory := os.join_path(os.temp_dir(), 'update_${os.getpid()}')
	os.mkdir_all(directory)!
	defer {
		os.rmdir_all(directory) or {}
	}
	config.set(['output'], 'mode', v(false))
	program := os.join_path(directory, 'program')
	os.write_file(program, 'old')!
	os.chmod(program, 0o750)!

	mut j := new_job('latest')!
	extractor.prepare(mut j.site)!
	j.initialize(value.new_dict())!
	// there is no server
	config.set([]string{}, 'retries', v(0))
	dt.freeze(1_000_000)
	defer {
		dt.unfreeze()
	}
	j.replace_program(program, 'http://127.0.0.1:9/a/new')!
	assert j.status == 5
	assert os.read_file(program)! == 'old'
	assert os.ls(directory)! == ['program']
}
