module hooks

import gallery_dl.extractor
import gallery_dl.interrupt
import gallery_dl.path
import gallery_dl.re
import gallery_dl.value { v }

fn test_hooks() {
	cls := &extractor.Class{
		name:     'NoopExtractor'
		category: 'noop'
		pattern:  'noop'
	}
	mut site := cls.make(re.re('noop').match_('noop') or { panic('no match') })!
	mut p := path.new_path_format(site.base())!
	p.kwdict = value.dict({
		'id': v(5)
	})
	mut job := &Job{
		extractor: site.base()
		pathfmt:   p
	}
	assert job.get_logger('downloader.http').name == 'downloader.http'

	seen := value.new_list()
	call := fn [seen] (name string) Callback {
		return fn [seen, name] (mut pathfmt path.PathFormat) ! {
			seen.push('${name}${pathfmt.kwdict.get('id')}')
			pathfmt.prefix += name
		}
	}
	job.register_hooks({
		'file': call('a')
		'post': call('b')
	})!
	job.register_hooks({
		'file': call('c')
	}, value.dict({
		'filter': v('id > 5')
	}))!
	job.register_hooks({
		'file': call('d')
	}, value.dict({
		'filter': v('id == 5')
	}))!
	job.hooks['finalize'] << call('e')
	job.hooks['finalize'] << fn (mut pathfmt path.PathFormat) ! {
		return value.new_error('OSError', 'no space left')
	}
	job.hooks['finalize'] << call('f')

	job.run('prepare')!
	job.run('file')!
	assert seen.repr() == "['a5', 'd5']"
	job.run('post')!
	job.run('finalize') or { assert err.msg() == 'no space left' }
	assert seen.repr() == "['a5', 'd5', 'b5', 'e5']"
	assert p.prefix == 'adbe'

	job.register_hooks({
		'file': call('g')
	}, value.dict({
		'filter': v('id =')
	})) or {
		assert value.error_name(err) == 'SyntaxError'
		return
	}
	assert false
}

fn test_status() {
	mut status := &Status{}
	mut job := &Job{
		status: &status.value
	}
	unsafe {
		*job.status = 4
	}
	assert status.value == 4
	other := &Job{}
	assert *other.status == 0
	assert other.kwdict.repr() == '{}'
}

// What the actions of a log message have raised comes before anything else.
fn test_raised() {
	seen := value.new_list()
	mut job := &Job{
		pathfmt: &path.PathFormat{}
	}
	job.hooks['raise'] << fn (mut _ path.PathFormat) ! {
		interrupt.raise(error('raised'))
	}
	job.hooks['raise'] << fn [seen] (mut _ path.PathFormat) ! {
		seen.push('second')
	}
	job.hooks['both'] << fn (mut _ path.PathFormat) ! {
		interrupt.raise(error('raised'))
		return error('returned')
	}
	mut errors := []string{}
	job.run('raise') or { errors << err.msg() }
	job.run('both') or { errors << err.msg() }
	interrupt.raise(error('before'))
	job.run('none') or { errors << err.msg() }
	job.run('none')!
	assert errors == ['raised', 'raised', 'before']
	assert seen.len() == 0
}
