module sites

import os
import gallery_dl.config
import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.http
import gallery_dl.logging
import gallery_dl.re
import gallery_dl.util
import gallery_dl.value { Value, v }

const testdata = os.join_path(os.dir(@FILE), 'testdata')

fn testsuite_begin() {
	config.set(['cache'], 'file', v(':memory:'))
	load()
}

fn setup_config() {
	config.clear()
	config.set(['cache'], 'file', v(':memory:'))
}

fn rows(name string) []Value {
	return value.json_loads(os.read_file(os.join_path(testdata, name)) or { panic(err) }) or {
		panic(err)
	}.arr()
}

// --------------------------------------------------------------------
// the same classes as upstream

fn attributes(c &Class) Value {
	mut useragent := c.useragent
	if useragent == '' {
		useragent = util.useragent_firefox
	}
	return value.dict({
		'name':                 v(c.name)
		'category':             v(c.category)
		'subcategory':          v(c.subcategory)
		'basecategory':         v(c.basecategory)
		'basesubcategory':      v(c.basesubcategory)
		'categorytransfer':     v(c.categorytransfer)
		'parent':               v(c.parent)
		'directory_fmt':        v(c.directory_fmt)
		'filename_fmt':         v(c.filename_fmt)
		'archive_fmt':          v(c.archive_fmt)
		'root':                 v(c.root)
		'cookies_domain':       if c.no_cookies { value.none_ } else { v(c.cookies_domain) }
		'referer':              v(c.referer)
		'ciphers':              v(c.ciphers)
		'tls12':                v(c.tls12)
		'browser':              v(c.browser)
		'useragent':            v(re.re(r'(rv:|Firefox/|Chrome/)\d+').sub(r'\1N', useragent))
		'geobypass':            v(c.geobypass)
		'request_interval':     v(c.request_interval)
		'request_interval_min': v(c.request_interval_min)
		'request_interval_429': v(c.request_interval_429)
		'download_interval':    v(c.download_interval)
		'async_mode':           v(c.async_mode)
		'pattern':              v(c.full_pattern())
		'example':              v(c.example)
		'dispatch':             v(c.dispatch)
	})
}

fn test_classes() {
	expected := rows('classes.json')
	classes := extractor.classes()
	assert classes.len == expected.len
	mut wrong := 0
	for i, e in expected {
		a := attributes(classes[i])
		for key, val in e.items() {
			if key == 'instances' {
				// classes with a pattern of their own do not need the family
				if isnil(classes[i].family) {
					continue
				}
				names := classes[i].family.instances.map(it.category)
				if names != val.strings() {
					eprintln('${e.get('name')}: instances ${names}, not ${val}')
					wrong++
				}
			} else if a.get(key).repr() != val.repr() {
				eprintln('${e.get('name')}: ${key} is ${a.get(key).repr()}, not ${val.repr()}')
				wrong++
			}
		}
	}
	assert wrong == 0
}

fn test_modules() {
	assert v(extractor.modules()).repr() == v(rows('modules.json')).repr()
	mut seen := map[string]string{}
	for name, doc in docs {
		assert extractor.class_named(name) != none, name
		// Ensure docstring uniqueness
		assert doc !in seen, '${name} <-> ${seen[doc]}'
		seen[doc] = name
	}
}

fn test_urls() {
	setup_config()
	mut wrong := 0
	for e in rows('urls.json') {
		url := e.idx(0)!.str()
		mut cls := &Class(unsafe { nil })
		mut groups := []Value{}
		for c in extractor.classes() {
			if m := c.match_(url) {
				cls = unsafe { c }
				for i in 1 .. m.groups().len + 1 {
					groups << if m.has(i) { v(m.group(i)) } else { value.none_ }
				}
				break
			}
		}
		name := e.idx(1)!
		if name.is_none() {
			if !isnil(cls) {
				eprintln('${url}: found ${cls.name}, not nothing')
				wrong++
			}
			continue
		}
		if isnil(cls) || cls.name != name.str() {
			eprintln('${url}: found ${if isnil(cls) { 'nothing' } else { cls.name }}, not ${name}')
			wrong++
			continue
		}
		if v(groups).repr() != e.idx(3)!.repr() {
			eprintln('${url}: groups ${groups}, not ${e.idx(3)!}')
			wrong++
		}

		names := e.idx(2)!.strings()
		if names.len < 3 {
			continue
		}
		mut site := extractor.find(url) or {
			eprintln('${url}: ${err.msg()}')
			wrong++
			continue
		}
		x := site.base()
		if [x.basecategory, x.category, x.subcategory] != names {
			if !is_unported(cls) {
				eprintln('${url}: ${[x.basecategory, x.category, x.subcategory]}, not ${names}')
				wrong++
			}
		}
	}
	assert wrong == 0
}

fn is_unported(c &Class) bool {
	return voidptr(c.new) == voidptr(extractor.unported)
}

// --------------------------------------------------------------------
// test_extractor.py

const valid_uris = [
	'https://example.org/file.jpg',
	'tumblr:foobar',
	'oauth:flickr',
	'generic:https://example.org/',
	'recursive:https://example.org/document.html',
]

fn test_find() {
	for uri in valid_uris {
		extractor.find(uri)!
	}
	for not_found in ['', '/tmp/file.ext'] {
		if _ := extractor.find(not_found) {
			assert false, not_found
		} else {
			assert exception.is_a(err, .no_extractor)
		}
	}
}

struct FakeExtractor {
	extractor.Extractor
}

fn (mut x FakeExtractor) items() ! {
	x.yield_url('text:foobar', value.new_dict())!
}

fn test_from_url_and_add() {
	for uri in valid_uris {
		mut site := extractor.find(uri)!
		name := site.base().name
		mut extr := extractor.from_url(name, uri)!
		assert extr.base().name == name
	}

	uri := 'fake:foobar'
	if _ := extractor.find(uri) {
		assert false
	}
	extractor.add([
		Class{
			name:        'FakeExtractor'
			category:    'fake'
			subcategory: 'test'
			pattern:     'fake:'
			new:         fn () Site {
				return &FakeExtractor{}
			}
		},
	])
	mut fake := extractor.find(uri)!
	assert fake is FakeExtractor
	mut urls := []string{}
	mut ref := &urls
	extractor.run(mut fake, fn [mut ref] (msg extractor.Message, url string, data Value) ! {
		ref << url
	})!
	assert urls == ['text:foobar']
	for not_found in ['', '/tmp/file.ext'] {
		if _ := extractor.from_url('FakeExtractor', not_found) {
			assert false
		}
	}
}

struct NoNetwork {}

fn (mut n NoNetwork) send(req &http.Prepared) !&http.Response {
	panic("called 'request() during initialization")
}

// Test for errors in the initialization and finalize()
fn test_init() {
	setup_config()
	extractor.set_transport(&NoNetwork{})
	for cls in extractor.classes() {
		if cls.category == 'ytdl' || cls.category == 'fake' {
			continue
		}
		mut site := cls.from_url(cls.example) or {
			if cls.basecategory != '' && !isnil(cls.family) && cls.family.instances.len == 0 {
				continue
			}
			assert false, "${cls.name} pattern does not match example URL '${cls.example}'"
			continue
		}
		mut found := extractor.find(cls.example)!
		assert found.base().name == cls.name
		extractor.prepare(mut site)!
		site.finalize(0)!
	}
}

// Ensure extractor classes are named CategorySubcategoryExtractor
fn test_names() {
	for cls in extractor.classes() {
		if cls.category in ['', 'oauth', 'ytdl', 'fake'] {
			continue
		}
		mut expected := '${capitalize(cls.category)}${capitalize(cls.subcategory)}Extractor'
		if expected[0].is_digit() {
			expected = '_' + expected
		}
		assert expected == cls.name
	}
}

fn capitalize(c string) string {
	return c.split('-').map(it.to_lower().capitalize()).join('')
}

// --------------------------------------------------------------------
// wait()

@[heap]
struct Log {
mut:
	lines []string
}

fn catch_log() &Log {
	mut log := &Log{}
	mut root := logging.root()
	root.level = logging.debug
	root.handlers = [
		&logging.Handler{
			format: fn (r &logging.Record) !string {
				return '${r.levelname}:${r.name}:${r.message}'
			}
			write:  fn [mut log] (line string) ! {
				log.lines << line
			}
		},
	]
	return log
}

fn generic_site() Site {
	return extractor.find('generic:https://example.org/') or { panic(err) }
}

fn test_wait() {
	os.setenv('TZ', 'UTC', true)
	setup_config()
	dt.freeze(1768478400.5)
	defer {
		dt.unfreeze()
	}
	mut site := generic_site()
	mut x := site.base()

	mut log := catch_log()
	x.wait(seconds: 5)!
	assert dt.slept() == [6.0]
	assert log.lines == ['info:generic:Waiting for 6 seconds until 12:00:05 (rate limit)']

	dt.freeze(1768478400.5)
	log = catch_log()
	x.wait(seconds: 5000)!
	assert dt.slept() == [5001.0]
	assert log.lines == ['info:generic:Waiting for 1h 23min until 13:23:20 (rate limit)']

	dt.freeze(1768478400.5)
	log = catch_log()
	x.wait(until: v(1768478405.5))!
	assert dt.slept() == [6.0]
	assert log.lines == ['info:generic:Waiting for 6 seconds until 12:00:05 (rate limit)']

	dt.freeze(1768478400.5)
	log = catch_log()
	x.wait(until: v(dt.from_ts(1768478405)!), reason: 'test')!
	assert dt.slept() == [5.5]
	assert log.lines == ['info:generic:Waiting for 5 seconds until 12:00:05 (test)']
}

// --------------------------------------------------------------------
// get_date_min_max()

fn test_date_min_max() {
	setup_config()
	mut site := generic_site()
	mut x := site.base()

	mut dmin, mut dmax := x.get_date_min_max(value.none_, value.none_)
	assert dmin.is_none() && dmax.is_none()
	dmin, dmax = x.get_date_min_max(v('default'), v(-1))
	assert dmin == v('default') && dmax == v(-1)

	for c in [
		[v(1262304000), v(1262304000.123), v(1262304000), v(1262304000.123)],
		[v('2010-01-01'), v('2010-01-01T00:01:03'), v(1262304000), v(1262304063)],
		[v('2010-01-01'), v('2022-08-18'), v(1262304000), v(1660780800)],
		[v('2010-01-01'), v(1262304061), v(1262304000), v(1262304061)],
	] {
		config.set([], 'date-min', c[0])
		config.set([], 'date-max', c[1])
		dmin, dmax = x.get_date_min_max(value.none_, value.none_)
		assert dmin == c[2]
		assert dmax == c[3]
	}

	config.set([], 'date-min', v('2010-01-01'))
	config.set([], 'date-max', v('2010-01'))
	log := catch_log()
	dmin, dmax = x.get_date_min_max(value.none_, value.none_)
	assert dmin == v(1262304000)
	assert dmax.is_none()
	assert log.lines == [
		"warning:generic:Unable to parse 'date-max': Invalid ISO 8601 date/time value '2010-01'",
	]
}

// This has to be the last test: the other extractors are gone after it.
fn test_set_modules() {
	extractor.set_modules(['recursive', 'directlink'])!
	assert extractor.modules() == ['recursive', 'directlink']
	assert extractor.classes().map(it.name) == ['RecursiveExtractor', 'DirectlinkExtractor']
	if _ := extractor.set_modules(['nothing']) {
		assert false
	} else {
		assert err.msg() == "No module named 'gallery_dl.extractor.nothing'"
	}
	extractor.set_modules([])!
	assert extractor.classes() == []
}
