module actions

import os
import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.interrupt
import gallery_dl.logging
import gallery_dl.output
import gallery_dl.util
import gallery_dl.value { Value, new_dict, new_list, v }

fn message(err IError) string {
	return '${exception.name(err)}: ${err.msg()}'
}

@[heap]
struct Status {
mut:
	n int
}

// Result is what a job sees of its actions after three messages were logged.
struct Result {
	log    string
	stdout string
	status int
	kwdict string
	err    string
}

fn run_actions(spec string) Result {
	actionspec := value.json_loads(spec) or { panic(err) }
	actions := parse_logging(actionspec) or { return Result{ err: message(err) } }

	log_lines, stdout := new_list(), new_list()
	mut streams := output.streams()
	original := streams.stdout
	streams.stdout = fn [stdout] (s string) ! {
		stdout.push(s)
	}
	defer {
		streams.stdout = original
	}

	mut status := &Status{
		n: 5
	}
	kwdict := new_dict()
	mut logger := &logging.Logger{
		name:      'x'
		level:     logging.debug
		propagate: false
		handlers:  [
			&logging.Handler{
				format: fn (r &logging.Record) !string {
					return '${r.levelname}:${r.message}:${r.extra['a'] or { v('') }}'
				}
				write:  fn [log_lines] (line string) ! {
					log_lines.push(line)
				}
			},
		]
	}
	log := adapter(logger, {
		'a': v('b')
	}, actions, &status.n, kwdict)
	log.info('info')
	log.warning('warn a1')
	log.error('err')
	mut err_ := ''
	interrupt.check() or { err_ = message(err) }
	return Result{log_lines.strings().join(' ').replace(':b', ''), stdout.strings().join(''), status.n, kwdict.repr(), err_}
}

const all = 'info:info warning:warn a1 error:err'

fn test_status() {
	for op, expected in {
		'|= 8':  13
		'= 100': 100
		'& 4':   4
		'^=4':   1
	} {
		assert run_actions('{"error": "status ${op}"}') == Result{all, '', expected, '{}', ''}
	}
	for op in ['+ 4', '', '=x'] {
		assert run_actions('{"error": "status ${op}"}').err == "AttributeError: 'NoneType' object has no attribute 'groups'"
	}
}

fn test_level() {
	assert run_actions(r'{"warning:a\\d": "level = debug"}').log == 'info:info debug:warn a1 error:err'
	assert run_actions(r'{"warning:a\\d$": "level 0"}').log == 'info:info error:err'
	assert run_actions('{"warning": "level ~ 25"}').log == 'info:info Level 25:warn a1 error:err'
	assert run_actions('{"warning": "level x"}').err == "ValueError: invalid literal for int() with base 10: 'x'"
	assert run_actions('{"warning": "level"}').err == "ValueError: invalid literal for int() with base 10: ''"
}

fn test_patterns() {
	assert run_actions('{"*:n": "print hi there"}') == Result{all, 'hi there\nhi there\n', 5, '{}', ''}
	assert run_actions('{":n": ["print 1", "level = error", "print 2"]}') == Result{'error:info error:warn a1 error:err', '1\n2\n1\n2\n', 5, '{}', ''}
	assert run_actions('{"": "print"}').stdout == '\n\n\n'
	for level in [' info ', 'INFO', '20', '-20'] {
		assert run_actions('{"${level}": "print x"}') == Result{all, 'x\n', 5, '{}', ''}
	}
	assert run_actions('{"-20": "level 40"}').log == all
	assert run_actions('{"info": []}').log == all
	assert run_actions('{"info": {"print 1": 2}}').stdout == '1\n'
	assert run_actions('[["info", "print x"], ["info:q", "print y"], ["info", "print z"]]').stdout == 'x\nz\n'
	assert run_actions('{}').log == all
}

fn test_parse_errors() {
	for spec, expected in {
		'{"25": "print x"}':     'KeyError: 25'
		'{"0": "level 1"}':      'KeyError: 0'
		'{"25": []}':            'KeyError: -25'
		'{"foo": "print x"}':    "ValueError: invalid literal for int() with base 10: 'foo'"
		'{"info:(": "print x"}': 'error: missing ), unterminated subpattern at position 0'
		'{"info": "foo x"}':     "KeyError: 'foo'"
		'{"info": null}':        "TypeError: 'NoneType' object is not iterable"
		'{"info": [1]}':         "AttributeError: 'int' object has no attribute 'partition'"
		'{"info": 5}':           "TypeError: 'int' object is not iterable"
		'[["info"]]':            'ValueError: not enough values to unpack (expected 2, got 1)'
		'[["info", "a", "b"]]':  'ValueError: too many values to unpack (expected 2)'
		'["ab"]':                "KeyError: 'b'"
		'[5]':                   'TypeError: cannot unpack non-iterable int object'
		'5':                     "TypeError: 'int' object is not iterable"
		'[[1, "print x"]]':      "AttributeError: 'int' object has no attribute 'partition'"
		'{"info": "flag x"}':    "AttributeError: 'NoneType' object has no attribute 'groups'"
		'{"info": "wait x"}':    "ValueError: could not convert string to float: 'x'"
	} {
		assert run_actions(spec) == Result{
			err: expected
		}, spec
	}
}

fn test_flag() {
	mut flags := util.flags()
	for spec, expected in {
		'file':              "'stop'"
		'POST = Terminate':  "'terminate'"
		'child=restart':     "'restart'"
		'download abort':    "'abort'"
		'download  =  skip': 'False'
		'file clear':        'None'
		'post toggle':       "'stop'"
		'files':             "'stop'"
	} {
		run_actions('{"info": "flag ${spec}"}')
		name := spec.to_lower().split_any(' =')[0].trim_right('s')
		assert flags.get(name)!.repr() == expected, spec
		flags.set(name, value.none_)
	}

	flags.post = v('abort')
	run_actions('{"info": "flag post toggle"}')
	assert flags.post.is_none()
	flags.post = v('abort')
	run_actions('{"info": "flag post clear"}')
	assert flags.post.is_none()
	flags.post = v('abort')
	flags.child = v('stop')
	run_actions('{"info": "flag clear"}')
	assert flags.post.is_none() && flags.child.is_none()
}

fn test_keyword() {
	for spec, expected in {
		'a 1':             "{'a': 1}"
		'a  x y ':         "{'a': 'x y'}"
		'a [1, 2':         "{'a': '[1, 2'}"
		r'a {\"b\": 2.5}': "{'a': {'b': 2.5}}"
		'a':               "{'a': ''}"
		'':                "{'': ''}"
	} {
		assert run_actions('{"info": "keyword ${spec}"}') == Result{all, '', 5, expected, ''}
	}
}

fn test_control() {
	for spec, expected in {
		'abort':            'StopExtraction: '
		'abort 3':          'StopExtraction: '
		'abort foo bar':    'StopExtraction: '
		'terminate':        'TerminateExtraction: '
		'terminate x y':    'TerminateExtraction: x y'
		'restart':          'RestartExtraction: '
		'restart a':        'RestartExtraction: a'
		'raise ValueError': 'ValueError: '
	} {
		// nothing is logged after it
		assert run_actions('{"info": "${spec}"}') == Result{'info:info', '', 5, '{}', expected}
	}
	assert run_actions('{"info": ["print 1", "abort", "print 2"]}') == Result{'info:info', '1\n', 5, '{}', 'StopExtraction: '}
	assert run_actions('{"warning": "abort", "info": "print x"}') == Result{'info:info warning:warn a1', 'x\n', 5, '{}', 'StopExtraction: '}
	assert run_actions('{"warning": ["abort", "level error", "status = 1"]}') == Result{'info:info error:warn a1', '', 1, '{}', 'StopExtraction: '}
}

fn perform(spec Value) ! {
	mut args := Args{}
	action := parse(spec)!
	action(mut args)!
}

fn test_stop() {
	for spec, expected in {
		'abort':                      '1'
		'abort 3':                    '3'
		'abort foo bar':              '128 foo bar'
		'raise StopExtraction':       '1'
		'raise StopExtraction pixiv': '128 pixiv'
		'raise StopExtraction 2':     '2'
	} {
		perform(v(spec)) or {
			e := exception.get(err) or { panic(err) }
			assert '${e.depth} ${e.target}'.trim_space() == expected
			continue
		}
		assert false
	}
}

fn test_exit() {
	for spec, expected in {
		'exit 12':               exception.Exit{12, none}
		'exit  -3 ':             exception.Exit{-3, none}
		'exit':                  exception.Exit{1, ''}
		'exit bye bye':          exception.Exit{1, 'bye bye'}
		'raise SystemExit':      exception.Exit{0, none}
		'raise SystemExit 1 2 ': exception.Exit{1, '1 2 '}
	} {
		perform(v(spec)) or {
			if err is exception.Exit {
				assert err.status == expected.status, spec
				assert err.message or { '-' } == expected.message or { '-' }, spec
				assert err.code() == expected.status
				continue
			}
		}
		assert false, spec
	}
}

fn test_raise() {
	for spec, expected in {
		'':                                 'Exception: '
		' some arg':                        'Exception: some arg'
		'foo':                              'Exception: '
		'foo some arg':                     'Exception: some arg'
		'ValueError some arg':              'ValueError: some arg'
		'KeyError':                         'KeyError: '
		'KeyError some arg':                "KeyError: 'some arg'"
		'OSError some arg':                 'OSError: some arg'
		'IOError':                          'OSError: '
		'ZeroDivisionError':                'ZeroDivisionError: '
		'KeyboardInterrupt':                'KeyboardInterrupt: '
		'SyntaxError':                      'SyntaxError: None'
		'SyntaxError some arg':             'SyntaxError: some arg'
		'UnicodeDecodeError':               'TypeError: function takes exactly 5 arguments (0 given)'
		'UnicodeTranslateError some arg':   'TypeError: function takes exactly 4 arguments (1 given)'
		'print':                            'TypeError: exceptions must derive from BaseException'
		'HttpError':                        'HttpError: HTTP request failed'
		'HttpError some arg':               'HttpError: some arg'
		'ChallengeError':                   "TypeError: ChallengeError.__init__() missing 2 required positional arguments: 'challenge' and 'response'"
		'ChallengeError some arg':          "TypeError: ChallengeError.__init__() missing 1 required positional argument: 'response'"
		'AuthRequired':                     'AuthRequired: Account credentials required'
		'AuthRequired some arg':            'AuthRequired: some arg needed to access this resource'
		'AuthorizationError':               'AuthorizationError: Insufficient privileges to access this resource'
		'AuthorizationError some arg':      'AuthorizationError: some arg'
		'NotFoundError':                    'NotFoundError: Requested resource (gallery/image) could not be found'
		'NotFoundError some arg':           'NotFoundError: Requested some arg could not be found'
		'AbortExtraction':                  'AbortExtraction: None'
		'AbortExtraction an error occured': 'AbortExtraction: an error occured'
		'FilterError':                      'TypeError: replace() argument 2 must be str, not None'
		'FilterError some arg':             'FilterError: Evaluating filter expression failed (some arg)'
		'FormatError':                      'FormatError: None'
		'FormatError some arg':             'FormatError: some arg'
		'GalleryDLException some arg':      'GalleryDLException: some arg'
		'StopDownload':                     'StopDownload: '
		'TerminateExtraction some arg':     'TerminateExtraction: some arg'
	} {
		perform(v('raise ' + spec)) or {
			assert message(err) == expected
			continue
		}
		assert false, spec
	}
}

fn test_parse() {
	stdout := new_list()
	mut streams := output.streams()
	original := streams.stdout
	streams.stdout = fn [stdout] (s string) ! {
		stdout.push(s)
	}
	defer {
		streams.stdout = original
	}
	perform(v('print a'))!
	perform(v([]string{}))!
	perform(v(['print b', 'level 5', 'print c']))!
	assert stdout.strings() == ['a\n', 'b\n', 'c\n']

	// there is no job, and what happens before a message is logged comes first
	for spec, expected in {
		'null':                       "TypeError: 'NoneType' object is not iterable"
		'5':                          "TypeError: 'int' object is not iterable"
		'""':                         "KeyError: ''"
		'"foo"':                      "KeyError: 'foo'"
		'["print z", "status = 3"]':  "KeyError: 'job'"
		'["print z", "keyword a b"]': "KeyError: 'job'"
	} {
		perform(value.json_loads(spec)!) or {
			assert message(err) == expected
			continue
		}
		assert false, spec
	}
	assert stdout.len() == 3
}

fn test_wait() {
	dt.freeze(0)
	defer {
		dt.unfreeze()
	}
	for spec in ['wait 1.5', 'wait 0', 'wait 3-3'] {
		perform(v(spec))!
	}
	assert dt.slept() == [1.5, 0, 3]

	// Python's time.sleep() raises this
	interrupt.set()
	perform(v(['wait 5', 'print x'])) or {
		assert message(err) == 'KeyboardInterrupt: '
		assert interrupt.take()
		return
	}
	assert false
}

fn test_exec() {
	if util.windows {
		return
	}
	path := os.join_path(os.temp_dir(), 'gdl_actions_${os.getpid()}')
	defer {
		os.rm(path) or {}
	}
	perform(v("exec echo 'a  b' > ${path}; exit 3"))!
	assert os.read_file(path)! == 'a  b\n'
}

fn test_signals() {
	if util.windows {
		return
	}
	lines := new_list()
	mut root := logging.root()
	handler := &logging.Handler{
		write: fn [lines] (line string) ! {
			lines.push(line)
		}
	}
	root.add_handler(handler)
	defer {
		root.remove_handler(handler)
	}
	parse_signals(value.json_loads('{"SIGFOO": "abort", "SIGUSR1": "flag download = stop", "SIGUSR2": ["flag post", "exit 127"], "SIGURG": "status = 1"}')!)!
	assert lines.strings() == ["signal 'SIGFOO' is not defined"]

	mut flags := util.flags()
	C.kill(i32(os.getpid()), i32(interrupt.signal_number('SIGUSR1') or { 0 }))
	interrupt.check()!
	assert flags.get('download')! == v('stop')
	C.kill(i32(os.getpid()), i32(interrupt.signal_number('SIGUSR2') or { 0 }))
	mut errors := []string{}
	interrupt.check() or { errors << message(err) }
	assert flags.get('post')! == v('stop')
	C.kill(i32(os.getpid()), i32(interrupt.signal_number('SIGURG') or { 0 }))
	interrupt.check() or { errors << message(err) }
	assert errors == ['Exit: 127', "KeyError: 'job'"]
	flags.set('download', value.none_)
	flags.set('post', value.none_)

	parse_signals(value.json_loads('[["SIGKILL", "abort"]]')!) or {
		assert message(err) == 'OSError: [Errno 22] Invalid argument'
		return
	}
	assert false
}

fn test_traceback() {
	// the actions do not see it
	actions := parse_logging(value.json_loads('{"": "abort"}')!)!
	lines := new_list()
	logger := &logging.Logger{
		name:      'y'
		level:     logging.debug
		propagate: false
		handlers:  [
			&logging.Handler{
				write: fn [lines] (line string) ! {
					lines.push(line)
				}
			},
		]
	}
	mut status := &Status{}
	log := adapter(logger, map[string]Value{}, actions, &status.n, new_dict())
	log.traceback(value.new_error('ValueError', 'x'))
	assert lines.len() == 1
	interrupt.check()!
}
