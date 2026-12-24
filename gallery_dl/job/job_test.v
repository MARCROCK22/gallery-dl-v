module job

import gallery_dl.config
import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor
import gallery_dl.interrupt
import gallery_dl.output
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, v }

// --------------------------------------------------------------------
// extractors

const bio = '
Site 1:
* https://example1.org/content/abc
Site 2:
* https://example2.org/content?query=123

<a href="https://example3.org/content/#frag">Site 3</a>
'

struct TestExtractor {
	extractor.Extractor
mut:
	user Value
}

fn (mut x TestExtractor) setup() ! {
	x.user = value.dict({
		'id':   v(123)
		'name': v('test')
	})
	if x.group(0) == 'self' {
		x.user.set('self', x.user)
	} else if x.group(0) == 'urls' {
		x.user.set('bio', bio)
	}
}

fn (mut x TestExtractor) items() ! {
	root := 'https://example.org'
	x.yield_directory(value.dict({
		'user':   x.user
		'author': x.user
	}))!

	for i in 1 .. 4 {
		url := '${root}/${i}.jpg'
		data := value.dict({
			'num':       v(i)
			'tags':      v(['foo', 'bar', 'テスト'])
			'user':      x.user
			'author':    x.user
			'_fallback': value.tuple([v('${root}/alt/${i}.jpg')])
		})
		text.nameext_from_url(url, data)
		x.yield_url(url, data)!
	}
}

struct TestExtractorParent {
	extractor.Extractor
}

fn (mut x TestExtractorParent) items() ! {
	level := x.group(0)
	mut url := 'test:child'
	mut name := 'TestExtractor'
	if level !in ['', ':0'] {
		url = 'test:parent:${level[1..].int() - 1}'
		name = 'TestExtractorParent'
	}

	for i in 11 .. 14 {
		x.yield_queue(url, value.dict({
			'num':        v(i)
			'tags':       v(['abc', 'def'])
			'_extractor': v(name)
		}))!
	}
}

struct TestExtractorException {
	extractor.Extractor
}

fn (mut x TestExtractorException) items() ! {
	return value.new_error('ZeroDivisionError', 'division by zero')
}

struct TestExtractorNoop {
	extractor.Extractor
}

fn (mut x TestExtractorNoop) items() ! {}

// TestExtractorError sends a file, and fails then in the way that its URL says.
struct TestExtractorError {
	extractor.Extractor
}

fn (mut x TestExtractorError) items() ! {
	x.yield_directory(value.new_dict())!
	return match x.group(0) {
		'stop' { exception.stop() }
		'abort' { exception.abort('reason') }
		'terminate' { exception.terminate() }
		'notfound' { exception.not_found('image') }
		'os' { value.new_error('FileNotFoundError', "[Errno 2] No such file or directory: 'x'") }
		'json' { value.new_error('JSONDecodeError', 'Expecting value: line 1 column 1 (char 0)') }
		'exit' { exception.exit(7) }
		else { value.new_error('KeyError', "'id'") }
	}
}

const test_category = 'test_category'

fn testsuite_begin() {
	extractor.add([
		extractor.Class{
			name:          'TestExtractor'
			category:      test_category
			subcategory:   'test_subcategory'
			directory_fmt: ['{category}']
			filename_fmt:  'test_{filename}.{extension}'
			pattern:       r'test:(child|self|urls)?$'
			new:           fn () extractor.Site {
				return &TestExtractor{}
			}
		},
		extractor.Class{
			name:        'TestExtractorParent'
			category:    test_category
			subcategory: 'test_subcategory_parent'
			pattern:     r'test:parent(:\d+)?'
			new:         fn () extractor.Site {
				return &TestExtractorParent{}
			}
		},
		extractor.Class{
			name:        'TestExtractorException'
			category:    test_category
			subcategory: 'test_subcategory_exception'
			pattern:     r'test:exception$'
			new:         fn () extractor.Site {
				return &TestExtractorException{}
			}
		},
		extractor.Class{
			name:        'TestExtractorNoop'
			category:    'test_category_alt'
			subcategory: 'test_subcategory'
			pattern:     r'test:noop'
			new:         fn () extractor.Site {
				return &TestExtractorNoop{}
			}
		},
		extractor.Class{
			name:        'TestExtractorError'
			category:    test_category
			subcategory: 'test_subcategory_error'
			pattern:     r'test:error:(\w+)'
			new:         fn () extractor.Site {
				return &TestExtractorError{}
			}
		},
	])
}

fn testsuite_end() {
	config.clear()
}

fn before_each() {
	config.clear()
}

fn after_each() {
	config.clear()
}

fn site(url string) extractor.Site {
	return extractor.find(url) or { panic(err) }
}

fn names(url string) util.Names {
	mut s := site(url)
	return s.base().names()
}

// Buffer collects what is written.
@[heap]
struct Buffer {
mut:
	text string
}

fn (mut b Buffer) write(s string) ! {
	b.text += s
}

// capture runs a job, and returns what it writes to stdout.
fn capture(mut r Runner) !string {
	mut buffer := &Buffer{}
	mut s := output.streams()
	original := s.stdout
	s.stdout = buffer.write
	defer {
		s.stdout = original
	}
	r.run()!
	return buffer.text
}

fn set(key string, val Value) {
	config.set([]string{}, key, val)
}

// --------------------------------------------------------------------
// DownloadJob

fn test_download_extractor_filter() {
	before_each()
	mut j := new_download_job('test:')!

	mut func := j.build_extractor_filter()
	assert !func(names('test:'))
	assert !func(names('test:parent'))
	assert func(names('test:noop'))

	set('blacklist', v(':test_subcategory'))
	func = j.build_extractor_filter()
	assert !func(names('test:'))
	assert func(names('test:parent'))
	assert !func(names('test:noop'))

	set('whitelist', v('test_category:test_subcategory'))
	func = j.build_extractor_filter()
	assert func(names('test:'))
	assert !func(names('test:parent'))
	assert !func(names('test:noop'))
}

fn test_download_opt_init() {
	before_each()
	set('init', v(true))
	set('archive', v(':memory:'))
	set('postprocessors', v('directory'))

	mut j := new_download_job('test:noop')!
	j.init(mut j)!
	assert !isnil(j.pathfmt)
	assert !isnil(j.archive)
	assert j.ctx.hooks.len > 0
}

fn test_download_opt_init_false() {
	before_each()
	set('init', v(false))
	set('archive', v(':memory:'))
	set('postprocessors', v('directory'))

	mut j := new_download_job('test:noop')!
	j.init(mut j)!
	assert isnil(j.pathfmt)
	assert isnil(j.archive)
	assert j.ctx.hooks.len == 0
}

fn test_download_parent_metadata_extractor() {
	before_each()
	set('parent-metadata', v(true))
	config.set(['output'], 'mode', v(false))
	set('download', v(false))
	set('postprocessors', v([value.dict({
		'name':   v('metadata/print@init')
		'format': v('{num}')
	})]))

	mut j := new_download_job('test:parent:3')!
	// no output if '_extractor' is overwritten (#8958)
	assert capture(mut j)! == '11\n'
}

fn test_download_opt_children() {
	before_each()
	config.set(['output'], 'mode', v('pipe'))
	set('download', v(false))
	mut j := new_download_job('test:parent')!
	assert capture(mut j)!.count('\n') == 3

	// upstream reads the option when it prepares the first file, unless 'init' says to do that before
	set('children', v(false))
	j = new_download_job('test:parent')!
	assert capture(mut j)!.count('\n') == 3
	set('init', v(true))
	j = new_download_job('test:parent')!
	assert capture(mut j)! == ''
}

fn test_download_interval() {
	before_each()
	set('init', v(true))
	mut j := new_download_job('test:noop')!
	j.extractor.download_interval = '5.0'
	j.init(mut j)!
	assert j.sleep.get() == 5.0

	set('sleep', v(2))
	j = new_download_job('test:noop')!
	j.extractor.download_interval = '5.0'
	j.init(mut j)!
	assert j.sleep.get() == 2.0
}

// --------------------------------------------------------------------
// errors: the exit status, and what goes on to the caller

fn test_status() {
	before_each()
	for kind, status in {
		'stop':     0
		'abort':    4
		'notfound': 4
		'os':       128
		'json':     1
		'other':    1
	} {
		mut j := new_url_job('test:error:${kind}')!
		assert j.run()! == status, kind
	}

	mut stopped := new_url_job('test:error:terminate')!
	if _ := stopped.run() {
		assert false
	} else {
		assert exception.is_a(err, .terminate)
	}

	mut exited := new_url_job('test:error:exit')!
	if _ := exited.run() {
		assert false
	} else {
		assert is_exit(err)
		assert exited.status == 1
	}
}

fn test_interrupt() {
	before_each()
	mut j := new_url_job('test:')!
	interrupt.set()
	if _ := j.run() {
		assert false
	} else {
		assert exception.name(err) == 'KeyboardInterrupt'
	}
	assert interrupt.take()

	assert capture(mut new_url_job('test:')!)!.count('\n') == 3
}

// --------------------------------------------------------------------
// options for categories: Job._build_config_path()

fn test_config_path() {
	before_each()
	config.set(['extractor'], 'option', v('global'))
	config.set(['extractor', test_category], 'option', v('category'))

	mut parent := new_url_job('test:noop')!
	mut child := url_job(site('test:'), &parent.Job)!
	assert child.parents == ['test_category_alt']
	assert child.extractor.config('option') == v('category')

	config.set(['extractor', 'test_category_alt>*'], 'option', v('any'))
	assert child.extractor.config('option') == v('any')
	config.set(['extractor', 'test_category_alt>test_category'], 'option', v('pair'))
	assert child.extractor.config('option') == v('pair')
	config.set(['extractor', 'test_category_alt>test_category', 'test_subcategory'], 'option',
		v('sub'))
	assert child.extractor.config('option') == v('sub')
	assert parent.extractor.config('option') == v('global')

	// a child of the same category has the usual options
	mut same := url_job(site('test:parent'), &child.Job)!
	assert same.parents == ['test_category_alt']
	mut first := url_job(site('test:'), &new_url_job('test:parent')!.Job)!
	assert first.parents == []
	assert first.extractor.config('option') == v('category')
}

fn test_category_transfer() {
	before_each()
	set('category-transfer', v(true))
	parent := new_url_job('test:noop')!
	child := url_job(site('test:'), &parent.Job)!
	assert child.extractor.category == 'test_category_alt'
	assert child.extractor.subcategory == 'test_subcategory'
	assert child.extractor.cfgpath == ['extractor', 'test_category_alt', 'test_subcategory']
}

// --------------------------------------------------------------------
// KeywordJob

fn test_keyword_default() {
	before_each()
	mut j := new_keyword_job('test:self')!
	assert capture(mut j)! == "Keywords for directory names:
-----------------------------
author['id']
  123
author['name']
  test
author['self']
  <circular reference>
category
  test_category
subcategory
  test_subcategory
user['id']
  123
user['name']
  test
user['self']
  <circular reference>

Keywords for filenames and --filter:
------------------------------------
author['id']
  123
author['name']
  test
author['self']
  <circular reference>
category
  test_category
extension
  jpg
filename
  1
num
  1
subcategory
  test_subcategory
tags[N]
  0 foo
  1 bar
  2 テスト
user['id']
  123
user['name']
  test
user['self']
  <circular reference>
"
}

fn test_keyword_opt_init() {
	before_each()
	set('init', v(true))
	mut j := new_keyword_job('test:noop')!
	j.init(mut j)!
}

fn test_keyword_queue() {
	before_each()
	mut j := new_keyword_job('test:parent')!
	out := capture(mut j)!
	assert out.starts_with('Keywords for --child-filter:
----------------------------
category
  test_category
num
  11
subcategory
  test_subcategory_parent
tags[N]
  0 abc
  1 def

Keywords for directory names:
'), out
}

// --------------------------------------------------------------------
// UrlJob

fn test_url_default() {
	before_each()
	mut j := new_url_job('test:')!
	assert capture(mut j)! == 'https://example.org/1.jpg
https://example.org/2.jpg
https://example.org/3.jpg
'
}

fn test_url_fallback() {
	before_each()
	mut j := new_url_job('test:', fallback: true)!
	assert capture(mut j)! == 'https://example.org/1.jpg
| https://example.org/alt/1.jpg
https://example.org/2.jpg
| https://example.org/alt/2.jpg
https://example.org/3.jpg
| https://example.org/alt/3.jpg
'
}

fn test_url_parent() {
	before_each()
	mut j := new_url_job('test:parent')!
	assert capture(mut j)! == 'test:child
test:child
test:child
'
}

fn test_url_child() {
	before_each()
	mut j := new_url_job('test:parent', depth: 0)!
	assert capture(mut j)! == 'https://example.org/1.jpg
https://example.org/2.jpg
https://example.org/3.jpg
'.repeat(3)
}

fn test_url_opt_init() {
	before_each()
	set('init', v(true))
	mut j := new_url_job('test:noop')!
	j.init(mut j)!
}

fn test_url_opt_follow() {
	before_each()
	set('follow', v('{user[bio]}'))
	mut j := new_url_job('test:urls')!
	assert capture(mut j)! == 'https://example.org/1.jpg
https://example.org/2.jpg
https://example.org/3.jpg
https://example1.org/content/abc
https://example2.org/content?query=123
https://example3.org/content/#frag
'
}

fn test_url_predicates() {
	before_each()
	set('image-range', v('2-'))
	set('image-filter', v('num != 3'))
	mut j := new_url_job('test:')!
	assert capture(mut j)! == 'https://example.org/2.jpg\n'
	set('file-filter', v('num == 3'))
	j = new_url_job('test:')!
	assert capture(mut j)! == ''
	config.unset([]string{}, 'image-range')
	j = new_url_job('test:')!
	assert capture(mut j)! == 'https://example.org/3.jpg\n'
}

// --------------------------------------------------------------------
// InfoJob

fn test_info_default() {
	before_each()
	mut j := new_info_job('test:')!
	assert capture(mut j)! == 'Category / Subcategory
  "test_category" / "test_subcategory"

Filename format (default):
  "test_{filename}.{extension}"

Directory format (default):
  ["{category}"]

'
}

fn test_info_custom() {
	before_each()
	set('filename', v('custom'))
	set('directory', value.tuple([v('custom')]))
	set('sleep-request', v(321))
	mut s := site('test:')
	s.base().request_interval = '123.456'

	mut j := info_job(s)!
	assert capture(mut j)! == 'Category / Subcategory
  "test_category" / "test_subcategory"

Filename format (custom):
  "custom"
Filename format (default):
  "test_{filename}.{extension}"

Directory format (custom):
  ["custom"]
Directory format (default):
  ["{category}"]

Request interval (custom):
  321
Request interval (default):
  123.456

'
}

fn test_info_base_category() {
	before_each()
	mut s := site('test:')
	s.base().basecategory = 'test_basecategory'
	s.base().basesubcategory = 'test_basesubcategory'

	mut j := info_job(s)!
	assert capture(mut j)! == 'Category / Subcategory / Basecategory
  "test_category" / "test_subcategory" / "test_basecategory"

Filename format (default):
  "test_{filename}.{extension}"

Directory format (default):
  ["{category}"]

'
}

// --------------------------------------------------------------------
// DataJob

fn ignore(s string) ! {}

fn file_message(i int, user Value) Value {
	return value.tuple([v(3), v('https://example.org/${i}.jpg'), value.dict({
		'category':    v(test_category)
		'subcategory': v('test_subcategory')
		'filename':    v(i.str())
		'extension':   v('jpg')
		'num':         v(i)
		'tags':        v(['foo', 'bar', 'テスト'])
		'user':        user
		'author':      user
	})])
}

fn test_data_default() {
	before_each()
	user := value.dict({
		'id':   v(123)
		'name': v('test')
	})
	mut j := new_data_job('test:', file: ignore)!
	assert j.run()! == 0
	assert j.data == v([
		value.tuple([v(2), value.dict({
			'category':    v(test_category)
			'subcategory': v('test_subcategory')
			'user':        user
			'author':      user
		})]),
		file_message(1, user),
		file_message(2, user),
		file_message(3, user),
	])
}

fn test_data_exception() {
	before_each()
	mut j := new_data_job('test:exception', file: ignore)!
	assert j.run()! == 0
	assert j.data.idx(-1)! == value.tuple([v(-1), value.dict({
		'error':   v('ZeroDivisionError')
		'message': v('division by zero')
	})])
}

fn test_data_private() {
	before_each()
	config.set(['output'], 'private', v(true))
	mut j := new_data_job('test:', file: ignore)!
	j.run()!
	for i in 1 .. 4 {
		assert j.data.idx(i)!.idx(2)!.get('_fallback') == value.tuple([
			v('https://example.org/alt/${i}.jpg'),
		])
	}
}

fn test_data_sleep() {
	before_each()
	dt.freeze(1_000_000)
	defer {
		dt.unfreeze()
	}
	set('sleep-extractor', v(123))
	mut j := new_data_job('test:', file: ignore)!
	j.run()!
	assert dt.slept() == [123.0]

	dt.freeze(1_000_000)
	set('sleep-extractor', v(0))
	j = new_data_job('test:', file: ignore)!
	j.run()!
	assert dt.slept() == []
}

fn test_data_ascii() {
	before_each()
	mut buffer := &Buffer{}
	mut j := new_data_job('test:', file: buffer.write)!
	j.run()!
	assert buffer.text.contains('
      "tags": [
        "foo",
        "bar",
        "\\u30c6\\u30b9\\u30c8"
      ],
')
	assert buffer.text.ends_with('\n]\n')

	buffer.text = ''
	j = new_data_job('test:', file: buffer.write, ensure_ascii: false)!
	j.run()!
	assert buffer.text.contains('
      "tags": [
        "foo",
        "bar",
        "テスト"
      ],
')
}

fn test_data_num_string() {
	before_each()
	config.set(['output'], 'num-to-str', v(true))
	mut j := new_data_job('test:', file: ignore)!
	j.run()!
	last := j.data.idx(-1)!
	assert last.idx(0)! == v(3)
	assert last.idx(2)!.get('num') == v('3')
	assert last.idx(2)!.get('user').get('id') == v('123')
}

fn test_data_jsonl() {
	before_each()
	config.set(['output'], 'jsonl', v(true))
	mut buffer := &Buffer{}
	mut j := new_data_job('test:', file: buffer.write)!
	j.run()!
	lines := buffer.text.split_into_lines()
	assert lines.len == 4
	assert lines[0].starts_with('[2,{"')
	for line in lines[1..] {
		assert line.starts_with('[3,"https://example.org/'), line
		assert line.ends_with('}]'), line
	}
}

fn test_data_jsonl_resolve() {
	before_each()
	config.set(['output'], 'jsonl', v(true))
	mut buffer := &Buffer{}
	mut j := new_data_job('test:parent:3', file: buffer.write, resolve: 1)!
	j.run()!
	lines := buffer.text.split_into_lines()
	assert lines.len == j.data.len()
	assert lines.filter(it.starts_with('[6,"test:parent:1"')).len == 9
}

fn test_data_jsonl_exception() {
	before_each()
	config.set(['output'], 'jsonl', v(true))
	mut buffer := &Buffer{}
	mut j := new_data_job('test:exception', file: buffer.write)!
	j.run()!
	assert j.data.idx(0)! == value.tuple([v(-1), value.dict({
		'error':   v('ZeroDivisionError')
		'message': v('division by zero')
	})])
	assert buffer.text == '[-1,{"error":"ZeroDivisionError","message":"division by zero"}]\n'
}

fn test_data_opt_init() {
	before_each()
	set('init', v(true))
	mut j := new_data_job('test:noop')!
	j.init(mut j)!
}

fn test_data_opt_follow() {
	before_each()
	set('follow', v('{user[bio]!R}'))
	mut j := new_data_job('test:urls', file: none)!
	j.run()!
	assert j.data_urls == v([
		'https://example.org/1.jpg',
		'https://example.org/2.jpg',
		'https://example.org/3.jpg',
		'https://example1.org/content/abc',
		'https://example2.org/content?query=123',
		'https://example3.org/content/#frag',
	])
}

fn test_data_opt_follow_list() {
	before_each()
	set('follow', v(['{foo}', '{user[bio]!R}', '+++ http://bar.baz/{user[id]} +++']))
	mut j := new_data_job('test:urls', file: none)!
	j.run()!
	assert j.data_urls == v([
		'https://example.org/1.jpg',
		'https://example.org/2.jpg',
		'https://example.org/3.jpg',
		'https://example1.org/content/abc',
		'https://example2.org/content?query=123',
		'https://example3.org/content/#frag',
		'http://bar.baz/123',
	])
}

fn resolved(url string, levels int, again int) ![]string {
	mut j := new_data_job(url, file: none, resolve: levels, resolve_again: again)!
	j.run()!
	return j.data_urls.strings()
}

fn test_data_resolve() {
	before_each()
	assert resolved('test:parent:3', 0, 0)! == []string{len: 3, init: 'test:parent:2'}
	assert resolved('test:parent:3', 1, 0)! == []string{len: 9, init: 'test:parent:1'}

	urls := resolved('test:parent', 64, 0)!
	assert urls.len == 9
	assert urls.all(it.starts_with('https://example.org/') && it.ends_with('.jpg'))

	assert resolved('test:parent:1', 64, 0)!.len == 27
	assert resolved('test:parent:2', 64, 0)!.len == 81
	// upstream's `-jj`: DataJob.resolve is 1, and 0 levels are that again
	assert resolved('test:parent:2', 1, 1)!.len == 81
}
