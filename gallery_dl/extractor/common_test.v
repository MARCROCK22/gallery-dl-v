module extractor

import gallery_dl.config
import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.http
import gallery_dl.interrupt
import gallery_dl.logging
import gallery_dl.re
import gallery_dl.value { Value, new_dict, new_list, v }

// TestSite logs a warning before one of its messages, and goes on after errors.
struct TestSite {
	Extractor
mut:
	steps Value = new_list()
	at    string
}

fn (mut s TestSite) step(name string) {
	s.steps.push(name)
	if s.at == name {
		s.log.warning(name)
	}
}

fn (mut s TestSite) init() ! {
	s.step('init')
}

fn (mut s TestSite) items() ! {
	s.step('items')
	s.yield_url('text:a', new_dict()) or {}
	s.step('request')
	s.request('https://example.org/') or { s.steps.push(message(err)) }
	s.step('wait')
	s.wait(seconds: 1, reason: 'test') or { s.steps.push(message(err)) }
	s.step('last')
}

fn message(err IError) string {
	return '${exception.name(err)}: ${err.msg()}'
}

struct Result {
	steps    string
	messages int
	err      string
}

// run_site runs the site with a logger whose handler does what the action 'abort' does.
fn run_site(at string) Result {
	config.clear()
	mut s := &TestSite{
		at: at
	}
	cls := &Class{
		name:     'TestExtractor'
		category: 'test'
		pattern:  'test'
	}
	s.bind(cls, re.re('test').match_('test') or { panic('no match') })
	s.log = &logging.Logger{
		name:      'test'
		level:     logging.debug
		propagate: false
		handlers:  [
			&logging.Handler{
				format: fn (r &logging.Record) !string {
					return r.message
				}
				write:  fn [at] (line string) ! {
					if line == at || (at == 'waiting' && line.starts_with('Waiting for')) {
						interrupt.raise(exception.stop('test'))
					}
				}
			},
		]
	}
	s.on_request = fn (url string, a RequestArgs) !&http.Response {
		return http.null_response(url, '')
	}
	messages := new_list()
	mut res := ''
	run(mut s, fn [messages] (msg Message, url string, data Value) ! {
		messages.push(url)
	}) or { res = message(err) }
	return Result{s.steps.strings().join(' '), int(messages.len()), res}
}

// What the actions of a log message raise ends an extractor, whatever its code does with errors.
fn test_log_actions() {
	dt.freeze(1_600_000_000)
	defer {
		dt.unfreeze()
	}
	stop := message(exception.stop('test'))
	assert run_site('') == Result{'init items request wait last', 1, ''}
	assert run_site('init') == Result{'init', 0, stop}
	assert run_site('items') == Result{'init items request ${stop} wait ${stop} last', 0, stop}
	assert run_site('request') == Result{'init items request ${stop} wait ${stop} last', 1, stop}
	assert run_site('wait') == Result{'init items request wait ${stop} last', 1, stop}
	assert run_site('waiting') == Result{'init items request wait ${stop} last', 1, stop}
	assert run_site('last') == Result{'init items request wait last', 1, stop}
	interrupt.check()!
}

// JsonSite sends JSON to a port where nothing listens.
struct JsonSite {
	Extractor
	headers Value
}

// HeaderSite keeps the headers of its request.
struct HeaderSite {
	Extractor
	headers Value
}

fn (mut s HeaderSite) items() ! {
	s.request_json('https://example.org/', headers: s.headers)!
}

fn (mut s JsonSite) items() ! {
	s.request_json('http://127.0.0.1:1/',
		method:  'POST'
		headers: s.headers
		json:    v({
			'id': '1'
		})
		retries: 0
	)!
}

// The headers of a request end up in the dict of an extractor, which can use it again.
fn test_request_json_changes_headers() {
	config.clear()
	headers := v({
		'Referer': 'https://example.org/'
	})
	mut s := &JsonSite{
		headers: headers
	}
	cls := &Class{
		name:     'TestExtractor'
		category: 'test'
		root:     'https://test.example.org'
		pattern:  'test'
	}
	s.bind(cls, re.re('test').match_('test') or { panic('no match') })
	mut failed := false
	run(mut s, fn (msg Message, url string, data Value) ! {}) or { failed = true }
	assert failed
	assert headers == v({
		'Referer':        'https://example.org/'
		'Origin':         'https://test.example.org'
		'Sec-Fetch-Dest': 'empty'
		'Sec-Fetch-Mode': 'cors'
		'Sec-Fetch-Site': 'same-site'
		'Content-Type':   'application/json'
	})
}

// None is as good as no headers, and an empty dict means none at all.
fn test_request_json_default_headers() {
	config.clear()
	for headers, expected in {
		'null': 'Referer Origin Sec-Fetch-Dest Sec-Fetch-Mode Sec-Fetch-Site'
		'{}':   ''
	} {
		mut s := &HeaderSite{
			headers: value.json_loads(headers)!
		}
		cls := &Class{
			name:     'TestExtractor'
			category: 'test'
			root:     'https://test.example.org'
			pattern:  'test'
		}
		s.bind(cls, re.re('test').match_('test') or { panic('no match') })
		sent := new_list()
		s.on_request = fn [sent] (url string, a RequestArgs) !&http.Response {
			for name in a.headers.headers().keys() {
				sent.push(name)
			}
			return http.null_response(url, '')
		}
		run(mut s, fn (msg Message, url string, data Value) ! {}) or {}
		assert sent.strings().join(' ') == expected
	}
}
