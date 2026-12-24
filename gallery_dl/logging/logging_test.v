module logging

import gallery_dl.value { v }

fn test_logging() {
	lines := value.new_list()
	mut r := root()
	h := &Handler{
		level:  info
		format: fn (r &Record) !string {
			return '[${r.name}][${r.levelname}] ${r.message}'
		}
		write:  fn [lines] (line string) ! {
			lines.push(line)
		}
	}
	r.add_handler(h)
	r.level = debug
	defer {
		r.remove_handler(h)
		r.level = warning
	}
	mut log := get_logger('test')
	log.debug('a')
	log.info('b')
	log.adapter({
		'job': v('x')
	}).error('c')
	assert lines.strings() == ['[test][info] b', '[test][error] c']
	assert get_logger('test') == log
	log.hook = fn (level int, message string) bool {
		return message != 'dropped'
	}
	log.error('dropped')
	log.hook = none
	assert lines.len() == 2
	r.level = error
	log.warning('d')
	assert lines.len() == 2
	assert !log.enabled(warning)
}

fn test_record_attributes() {
	r := Record{
		name:    'n'
		message: 'm'
		extra:   {
			'path': v('p')
		}
	}
	assert (r.attr('name') or { value.none_ }).str() == 'n'
	assert (r.attr('path') or { value.none_ }).str() == 'p'
	assert r.attr('nothing') == none
}

fn test_parse_level() {
	assert parse_level(v('ERROR'))! == error
	assert parse_level(v(15))! == 15
	if _ := parse_level(v('x')) {
		assert false
	}
}
