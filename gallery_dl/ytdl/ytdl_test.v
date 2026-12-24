// The port of upstream's test/test_ytdl.py, and tests of the way of options, cookies and metadata to
// youtube-dl
module ytdl

import math
import os
import gallery_dl.exception
import gallery_dl.http
import gallery_dl.logging
import gallery_dl.python
import gallery_dl.util
import gallery_dl.value { Value, dict, new_dict, v }

const fake_module = os.join_path(os.dir(@FILE), 'testdata', 'fake_ytdl.py')

// helpers are functions for what is not worth a way to V.
const helpers = '
def header(module, name):
    try:
        headers = module.utils.networking.std_headers
    except AttributeError:
        headers = module.std_headers
    return headers.get(name)

def has(module, name):
    return hasattr(module, name)

def to_action(module, f):
    return module.MetadataFromFieldPP.to_action(f)


class YoutubeDLError(Exception):
    pass


class MockYtdlInstance():

    def __init__(self, ignoreerrors, error):
        self.params = {"ignoreerrors": ignoreerrors}
        self.error = error

    def extract_info(self, url, download, ie_key):
        if self.error == "restart":
            raise exception.RestartExtraction()
        raise YoutubeDLError(self.error)

def param(ytdl, name):
    return ytdl.params.get(name)

def text(x):
    return str(x)

def log(ytdl):
    logger = ytdl.params["logger"]
    logger.debug("debug %s", 1)
    logger.info("info 100%")
    logger.warning("warning")
    logger.error("error %s %s", "a", "b")

def cookies(ytdl):
    return [{key: value for key, value in vars(cookie).items()}
            for cookie in ytdl.cookiejar]

def new_info(data):
    from _gallery_dl_ytdl import InfoDict
    global DATA
    DATA = data
    data["iterator"] = iter((1, 2))
    return InfoDict(data)

def data():
    return DATA

def change_data(func):
    DATA["added"] = [1]
    DATA["formats"].append({"ext": "webm"})
    del DATA["removed"]
'

fn helper(name string, args ...Value) Value {
	m := python.import_file('_test_helpers') or {
		python.load('_test_helpers', helpers) or { panic(err) }
	}
	return m.call(name, args) or { panic('${name}: ${err}') }
}

fn message(err IError) string {
	return '${exception.name(err)}: ${err.msg()}'
}

// --------------------------------------------------------------------
// command line

// Arguments is Test_CommandlineArguments for one module.
struct Arguments {
	module_ python.Module
	ytdlp   bool
}

fn new_arguments(name string) ?Arguments {
	module_ := import_module(v(name)) or {
		eprintln("skipped: cannot import module '${name}'")
		return none
	}
	return Arguments{
		module_: module_
		ytdlp:   module_.has('cookies')
	}
}

fn (a Arguments) parse(cmdline ...string) !Value {
	return script()!.call('parse_command_line', [a.module_.object, v(cmdline)])!
}

fn (a Arguments) postprocessor(i int, cmdline ...string) !Value {
	return a.parse(...cmdline)!.get('postprocessors').idx(i)!
}

fn (a Arguments) check(cmdline []string, option string, expected Value) ! {
	result := a.parse(...cmdline)!
	assert result.has(option), option
	assert result.get(option).repr() == expected.repr(), '${cmdline} ${option}'
}

fn (a Arguments) test() ! {
	inf := v(math.inf(1))

	// ignore errors
	a.check(['--ignore-errors'], 'ignoreerrors', v(true))!
	a.check(['--abort-on-error'], 'ignoreerrors', v(false))!

	// default search
	a.check(['--default-search', 'foo'], 'default_search', v('foo'))!

	// mark watched
	a.check(['--mark-watched'], 'mark_watched', v(true))!
	a.check(['--no-mark-watched'], 'mark_watched', v(false))!

	// proxy
	a.check(['--proxy', 'socks5://127.0.0.1:1080/'], 'proxy', v('socks5://127.0.0.1:1080/'))!
	a.check(['--geo-verification-proxy', '127.0.0.1'], 'geo_verification_proxy', v('127.0.0.1'))!

	// network options
	a.check(['--socket-timeout', '3.5'], 'socket_timeout', v(3.5))!
	a.check(['--source-address', '127.0.0.1'], 'source_address', v('127.0.0.1'))!
	a.check(['-4'], 'source_address', v('0.0.0.0'))!
	a.check(['--force-ipv4'], 'source_address', v('0.0.0.0'))!
	a.check(['-6'], 'source_address', v('::'))!
	a.check(['--force-ipv6'], 'source_address', v('::'))!

	// thumbnail options
	a.check(['--write-thumbnail'], 'writethumbnail', v(true))!
	a.check(['--write-all-thumbnails'], 'write_all_thumbnails', v(true))!

	// authentication options
	a.check(['-u', 'foo'], 'username', v('foo'))!
	a.check(['--username', 'foo'], 'username', v('foo'))!
	a.check(['-p', 'bar'], 'password', v('bar'))!
	a.check(['--password', 'bar'], 'password', v('bar'))!
	a.check(['--ap-mso', 'mso'], 'ap_mso', v('mso'))!
	a.check(['--ap-username', 'foo'], 'ap_username', v('foo'))!
	a.check(['--ap-password', 'bar'], 'ap_password', v('bar'))!
	a.check(['-2', 'pass'], 'twofactor', v('pass'))!
	a.check(['--twofactor', 'pass'], 'twofactor', v('pass'))!
	a.check(['--video-password', 'pass'], 'videopassword', v('pass'))!
	a.check(['-n'], 'usenetrc', v(true))!
	a.check(['--netrc'], 'usenetrc', v(true))!

	// subtitle options
	a.check(['--write-sub'], 'writesubtitles', v(true))!
	a.check(['--write-auto-sub'], 'writeautomaticsub', v(true))!
	a.check(['--sub-format', 'best'], 'subtitlesformat', v('best'))!
	a.check(['--sub-langs', 'en,ru'], 'subtitleslangs', v(['en', 'ru']))!

	// retries
	a.check(['--retries', '5'], 'retries', v(5))!
	a.check(['--retries', 'inf'], 'retries', inf)!
	a.check(['--retries', 'infinite'], 'retries', inf)!
	a.check(['--fragment-retries', '8'], 'fragment_retries', v(8))!
	a.check(['--fragment-retries', 'inf'], 'fragment_retries', inf)!
	a.check(['--fragment-retries', 'infinite'], 'fragment_retries', inf)!

	a.test_headers()!
	a.test_postprocessors()!
	a.test_noop()!
	if a.ytdlp {
		a.test_ytdlp()!
	} else {
		a.test_geo_bypass()!
		assert a.postprocessor(0, '--add-metadata')!.repr() == "{'key': 'FFmpegMetadata'}"
		assert a.postprocessor(0, '--metadata-from-title', '%(artist)s - %(title)s')! == dict({
			'key':         v('MetadataFromTitle')
			'titleformat': v('%(artist)s - %(title)s')
		})
	}
}

fn (a Arguments) test_headers() ! {
	header := fn [a] (name string) Value {
		return helper('header', a.module_.object, v(name))
	}
	assert header('User-Agent') != v('Foo/1.0')
	a.parse('--user-agent', 'Foo/1.0')!
	assert header('User-Agent') == v('Foo/1.0')

	assert header('Referer').is_none()
	a.parse('--referer', 'http://example.org/')!
	assert header('Referer') == v('http://example.org/')

	assert header('Accept') != v('*/*')
	assert header('DNT').is_none()
	a.parse('--add-header', 'accept:*/*', '--add-header', 'dnt:1')!
	assert header('accept') == v('*/*')
	assert header('dnt') == v('1')
}

fn (a Arguments) test_postprocessors() ! {
	// extract audio
	assert a.postprocessor(0, '--extract-audio')! == dict({
		'key':              v('FFmpegExtractAudio')
		'preferredcodec':   v('best')
		'preferredquality': v('5')
		'nopostoverwrites': v(false)
	})
	assert a.postprocessor(0, '--extract-audio', '--audio-format', 'opus', '--audio-quality', '9',
		'--no-post-overwrites')! == dict({
		'key':              v('FFmpegExtractAudio')
		'preferredcodec':   v('opus')
		'preferredquality': v('9')
		'nopostoverwrites': v(true)
	})

	// recode video
	assert a.postprocessor(0, '--recode-video', ' mkv ')! == dict({
		'key':            v('FFmpegVideoConvertor')
		'preferedformat': v('mkv')
	})

	// subs
	conv := dict({
		'key':    v('FFmpegSubtitlesConvertor')
		'format': v('srt')
	})
	if a.ytdlp {
		conv.set('when', 'before_dl')
	}
	assert a.postprocessor(0, '--convert-subs', 'srt')! == conv

	// embed
	subs := dict({
		'key': v('FFmpegEmbedSubtitle')
	})
	thumb := dict({
		'key':                    v('EmbedThumbnail')
		'already_have_thumbnail': v(false)
	})
	if a.ytdlp {
		subs.set('already_have_subtitle', false)
	}
	assert a.postprocessor(0, '--embed-subs', '--embed-thumbnail')! == subs
	assert a.postprocessor(1, '--embed-subs', '--embed-thumbnail')! == thumb

	thumb.set('already_have_thumbnail', true)
	if a.ytdlp {
		subs.set('already_have_subtitle', true)
		thumb.set('already_have_thumbnail', 'all')
	}
	cmdline := ['--embed-thumbnail', '--embed-subs', '--write-sub', '--write-all-thumbnails']
	assert a.postprocessor(0, ...cmdline)! == subs
	assert a.postprocessor(1, ...cmdline)! == thumb

	// xattr
	assert a.postprocessor(0, '--xattrs')!.repr() == "{'key': 'XAttrMetadata'}"
}

fn (a Arguments) test_noop() ! {
	mut cmdline := ['--update', '--dump-user-agent', '-F', '--list-formats', '--list-extractors',
		'--list-thumbnails', '--list-subs', '--ap-list-mso', '--extractor-descriptions',
		'--ignore-config']
	if !a.ytdlp {
		cmdline << ['--dump-json', '--dump-single-json', '--config-location', '~']
	}
	default := a.parse()!
	result := a.parse(...cmdline)!
	assert default.len() > 100
	assert result.keys() == default.keys()
	for key, x in result.items() {
		if key != 'daterange' {
			assert x == default.get(key), key
		}
	}
}

fn (a Arguments) test_geo_bypass() ! {
	a.check(['--geo-bypass'], 'geo_bypass', v(true))!
	a.check(['--no-geo-bypass'], 'geo_bypass', v(false))!
	a.check(['--geo-bypass-country', 'EN'], 'geo_bypass_country', v('EN'))!
	a.check(['--geo-bypass-ip-block', '198.51.100.14/24'], 'geo_bypass_ip_block', v('198.51.100.14/24'))!
}

// test_ytdlp is Test_CommandlineArguments_YtDlp.
fn (a Arguments) test_ytdlp() ! {
	inf := v(math.inf(1))

	// retries of extractors
	a.check(['--extractor-retries', '5'], 'extractor_retries', v(5))!
	a.check(['--extractor-retries', 'inf'], 'extractor_retries', inf)!
	a.check(['--extractor-retries', 'infinite'], 'extractor_retries', inf)!

	// remux video
	assert a.postprocessor(0, '--remux-video', ' mkv ')! == dict({
		'key':            v('FFmpegVideoRemuxer')
		'preferedformat': v('mkv')
	})

	// metadata
	assert a.postprocessor(0, '--embed-metadata', '--no-embed-chapters', '--embed-info-json')! == dict({
		'key':          v('FFmpegMetadata')
		'add_chapters': v(false)
		'add_metadata': v(true)
		'add_infojson': v(true)
	})

	// metadata from title
	action := helper('to_action', a.module_.object, v('title:%(artist)s - %(title)s'))
	assert a.postprocessor(0, '--metadata-from-title', '%(artist)s - %(title)s')! == dict({
		'key':     v('MetadataParser')
		'when':    v('pre_process')
		'actions': v([action])
	})

	// geo bypass
	a.check(['--xff', 'default'], 'geo_bypass', v('default'))!
	a.check(['--xff', 'never'], 'geo_bypass', v('never'))!
	a.check(['--xff', 'EN'], 'geo_bypass', v('EN'))!
	a.check(['--xff', '198.51.100.14/24'], 'geo_bypass', v('198.51.100.14/24'))!
	a.check(['--geo-bypass'], 'geo_bypass', v('default'))!
	a.check(['--no-geo-bypass'], 'geo_bypass', v('never'))!
	a.check(['--geo-bypass-country', 'EN'], 'geo_bypass', v('EN'))!
	a.check(['--geo-bypass-ip-block', '198.51.100.14/24'], 'geo_bypass', v('198.51.100.14/24'))!

	// cookies from browser
	for spec, expected in {
		'firefox':                            "('firefox', None, None, None)"
		'firefox:profile':                    "('firefox', 'profile', None, None)"
		'firefox+keyring':                    "('firefox', None, 'KEYRING', None)"
		'firefox::container':                 "('firefox', None, None, 'container')"
		'firefox+keyring:profile::container': "('firefox', 'profile', 'KEYRING', 'container')"
	} {
		assert a.parse('--cookies-from-browser', spec)!.get('cookiesfrombrowser').repr() == expected
	}
}

fn test_commandline_arguments_youtube_dl() {
	new_arguments('youtube_dl') or { return }.test()!
}

fn test_commandline_arguments_yt_dlp() {
	new_arguments('yt_dlp') or { return }.test()!
}

// --------------------------------------------------------------------
// Test_YoutubeDLExtractor

fn process_entries(ignoreerrors bool, error_ string, count int) !Value {
	entries := v([]Value{len: count, init: dict({
		'_type': v('url')
		'url':   v('test_url${index}')
	})})
	instance := helper('MockYtdlInstance', v(ignoreerrors), v(error_))
	return script()!.call('process_entries', [instance, entries])!.next()!
}

fn test_process_entries() {
	for ignoreerrors, expected in {
		'restart': 'RestartExtraction: '
		'true':    'StopIteration: StopIteration'
		'false':   'AbortExtraction: Failed to extract playlist entry (YoutubeDLError: Some Error)'
	} {
		process_entries(ignoreerrors == 'true', if ignoreerrors == 'restart' {
			'restart'
		} else {
			'Some Error'
		}, 2) or {
			assert message(err) == expected
			continue
		}
		assert false, ignoreerrors
	}
}

// --------------------------------------------------------------------
// the ways to youtube-dl and back

fn fake(options map[string]Value, log &logging.Logger, user_opts Value) !&YoutubeDL {
	return construct(import_module(v(fake_module))!,
		config:      fn [options] (key string) ?Value {
			return options[key] or { return none }
		}
		log:         log
		user_opts:   user_opts
		system_opts: value.none_
	)!
}

@[heap]
struct Lines {
mut:
	a []string
}

fn test_logger() {
	mut lines := &Lines{}
	log := &logging.Logger{
		name:      'ytdl'
		level:     logging.debug
		propagate: false
		handlers:  [
			&logging.Handler{
				write:  fn [mut lines] (line string) ! {
					lines.a << line
				}
				format: fn (r &logging.Record) !string {
					return '${r.levelname}: ${r.message}'
				}
			},
		]
	}
	instance := fake({}, log, new_dict())!
	assert lines.a == ['debug: [debug] created', 'warning: a warning']
	lines.a.clear()
	helper('log', instance.object)
	assert lines.a == ['debug: debug 1', 'info: info 100%', 'warning: warning', 'error: error a b']

	lines.a.clear()
	fake({
		'logging': v(false)
	}, log, new_dict())!
	assert lines.a == []
}

fn test_rate() {
	log := logging.get_logger('ytdl')
	for rate, limit in {
		'500':   '500'
		'2k':    '2048'
		'0':     'None'
		'1k-2k': 'None'
	} {
		instance := fake({
			'rate': v(rate)
		}, log, new_dict())!
		assert helper('param', instance.object, v('ratelimit')).repr() == limit
		if selection := instance.rate {
			assert rate == '1k-2k'
			assert selection.lower == 1024 && selection.upper or { 0 } == 2048
		} else {
			assert rate != '1k-2k'
		}
	}
}

fn test_password() {
	assert password(util.secret('pass')) == v('pass')
	ask := python.keep(value.func('ask', fn (_ []Value) !Value {
		return v('typed')
	}))
	instance := fake({}, logging.get_logger('ytdl'), dict({
		'password': ask
	}))!
	secret := helper('param', instance.object, v('password'))
	assert secret.type_name() == 'LazyPrompt'
	assert helper('text', secret) == v('typed')
}

fn test_cookies() {
	instance := fake({}, logging.get_logger('ytdl'), new_dict())!
	instance.set_cookies([
		http.Cookie{
			name:               'a'
			value:              'ü'
			domain:             '.example.org'
			domain_specified:   true
			domain_initial_dot: true
			path_specified:     true
			secure:             true
			expires:            4102444800
		},
		http.Cookie{
			name:     'b'
			no_value: true
			port:     '80'
			path:     '/dir'
			discard:  true
		},
	])!
	cookies := helper('cookies', instance.object)
	assert cookies.len() == 2
	for key, expected in {
		'version':            ['0', '0']
		'name':               ["'a'", "'b'"]
		'value':              ["'ü'", 'None']
		'port':               ['None', "'80'"]
		'port_specified':     ['False', 'False']
		'domain':             ["'.example.org'", "''"]
		'domain_specified':   ['True', 'False']
		'domain_initial_dot': ['True', 'False']
		'path':               ["'/'", "'/dir'"]
		'path_specified':     ['True', 'False']
		'secure':             ['True', 'False']
		'expires':            ['4102444800', 'None']
		'discard':            ['False', 'True']
	} {
		for i, x in cookies.arr() {
			index := if x.get('name') == v('a') { 0 } else { 1 }
			assert x.get(key).repr() == expected[index], '${key} ${i}'
		}
	}
}

fn test_info_dict() {
	object := helper('new_info', dict({
		'title':   v('Title')
		'removed': v(1)
		'formats': v([dict({
			'ext': v('mp4')
		})])
	}))
	mut info := new_info_dict(object)!
	assert info.data.keys() == ['title', 'removed', 'formats', 'iterator']
	wrapped := value.native(info)
	assert wrapped.type_name() == 'dict'

	// youtube-dl's changes, of which this side has not seen any
	info.data.set('title', 'New')
	helper('change_data', value.none_)
	info.pull()!
	assert info.data.get('title') == v('New')
	assert info.data.get('added').repr() == '[1]'
	assert info.data.get('formats').repr() == "[{'ext': 'mp4'}, {'ext': 'webm'}]"
	assert !info.data.has('removed')

	// and those of gallery-dl
	info.data.set('_ytdl_info_dict', wrapped)
	info.data.get('formats').idx(0)!.set('ext', 'ogg')
	info.data.delete('added')
	info.data.set('num', 5)
	info.push()!
	data := helper('data')
	assert data.get('title') == v('New')
	assert data.get('formats').repr() == "[{'ext': 'ogg'}, {'ext': 'webm'}]"
	assert data.get('num') == v(5)
	assert !data.has('added') && !data.has('_ytdl_info_dict')
	// the object that is only a copy here is still there
	assert data.get('iterator').next()! == v(1)

	info.release()!
}

fn test_import_module() {
	import_module(v('missing_module')) or {
		assert message(err) == "ModuleNotFoundError: No module named 'missing_module'"
		return
	}
	assert false
}
