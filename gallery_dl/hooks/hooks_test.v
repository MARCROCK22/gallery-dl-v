module hooks

import gallery_dl.extractor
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
