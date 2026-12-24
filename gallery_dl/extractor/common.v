module extractor

import math
import os
import time
import gallery_dl.config
import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor.geo
import gallery_dl.extractor.nuxt
import gallery_dl.http
import gallery_dl.interrupt
import gallery_dl.logging
import gallery_dl.netrc
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { DateTime, Value, new_dict, v }

// Message is what an extractor sends to its job.
pub enum Message {
	noop      = -1 // nothing: that there are no other messages is what the extractor wants
	directory = 2 // sets the target directory for all following files, with a dict of general metadata
	url       = 3 // a file's URL and a dict of its metadata
	queue     = 6 // a URL for another extractor, and a dict of metadata for it
}

// Sink receives the messages of an extractor.
pub type Sink = fn (msg Message, url string, data value.Value) !

fn no_sink(msg Message, url string, data Value) ! {}

// Extractor is the state that all sites have. Its attributes start as those of its Class.
@[heap]
pub struct Extractor {
	Class
pub mut:
	cls &Class = unsafe { nil }
	url string // the URL as given
	// groups are the groups of the match, '' for those that did not take part. See also has_group().
	groups  []string
	matched []bool
	kwdict  Value
	log     &logging.Logger = unsafe { nil }
	session &http.Session   = unsafe { nil }
	cookies &http.CookieJar = unsafe { nil }
	// status has the exit codes of the errors.
	status       int
	cookies_file string
	cfgpath      []string
	// cfgpaths are several paths instead of cfgpath, those of a child of other categories first.
	cfgpaths      [][]string
	parentdir     string
	instance_info Value // of the instance of a family
	// on_request replaces request(), and calls base_request().
	on_request ?fn (url string, a RequestArgs) !&http.Response
	// handle_429 waits after a '429 Too Many Requests', and tells whether to try again right away.
	handle_429 ?fn (mut response http.Response) !bool
	// sink receives the messages.
	sink Sink = no_sink
	// options, which are also the defaults of the downloaders
	retry_codes []int
	retries     i64 // how often a request is tried again, max_i64 for no limit
	timeout     Value
	verify      Value
	proxies     map[string]string
	// interval_429 is how long to wait after a '429 Too Many Requests'.
	interval_429 util.Backoff
	// interval_retry is how long to wait before a request is tried again. If it is not set, this is one
	// more second every time.
	interval_retry util.Backoff
mut:
	initialized bool
	fault       IError = none // of the sink
	broken      bool

	write_pages      Value
	interval_request util.Selection
}

// Shared is what upstream keeps in the class Extractor itself.
@[heap]
struct Shared {
mut:
	request_timestamp f64
	cookies_index     int
	dump_index        int
	cache_cookies     map[string][]http.Cookie
	category_map      map[string][]string
}

const shared_ = &Shared{}

fn shared_state() &Shared {
	return unsafe { shared_ }
}

// set_category_map sets the categories that get another name: 'category' or 'category:subcategory'
// to [category] or [category, subcategory].
pub fn set_category_map(m map[string][]string) {
	mut s := shared_state()
	s.category_map = m.clone()
}

pub fn (mut x Extractor) base() &Extractor {
	return unsafe { &x }
}

// bind is Extractor.__init__().
fn (mut x Extractor) bind(cls &Class, m re.Match) {
	x.Class = *cls
	x.cls = unsafe { cls }
	if !isnil(cls.family) {
		x.init_category(m)
	}
	x.url = m.s
	x.groups = m.groups()
	x.matched = []bool{len: x.groups.len, init: m.has(index + 1)}
	x.kwdict = new_dict()
	x.set_category(x.category, x.subcategory)
}

// set_category is for the setup() of a site that sets its category or subcategory before it calls
// upstream's Extractor.__init__().
pub fn (mut x Extractor) set_category(category string, subcategory string) {
	x.log = logging.get_logger(category)
	x.category, x.subcategory = category, subcategory

	category_map := shared_state().category_map
	if new := category_map[category] {
		if pair := category_map['${category}:${subcategory}'] {
			x.category, x.subcategory = pair[0], pair[1]
		} else {
			x.category = new[0]
		}
	}

	x.cfgpath = ['extractor', x.category, x.subcategory]
}

// str is str(extractor).
pub fn (x &Extractor) str() string {
	return '${x.name} <${x.url}>'
}

// group is self.groups[i]; a negative index counts from the end.
pub fn (x &Extractor) group(i int) string {
	return x.groups[if i < 0 { x.groups.len + i } else { i }] or { '' }
}

// has_group tells whether self.groups[i] is not None.
pub fn (x &Extractor) has_group(i int) bool {
	return x.matched[if i < 0 { x.matched.len + i } else { i }] or { false }
}

pub fn (mut x Extractor) setup() ! {}

pub fn (mut x Extractor) init() ! {}

pub fn (mut x Extractor) login() ! {}

pub fn (mut x Extractor) items() ! {}

pub fn (mut x Extractor) finalize(status int) ! {}

pub fn (mut x Extractor) skip_files(num int) !int {
	return 0
}

pub fn (mut x Extractor) skip_posts(num int) !int {
	return 0
}

pub fn (mut x Extractor) skip_children(num int) !int {
	return 0
}

pub fn (mut x Extractor) skip_date(date DateTime) !bool {
	return false
}

pub fn (mut x Extractor) import_blacklist() !Value {
	return value.none_
}

// initialize is for what a site does before the options are read. initialize() below calls it.
pub fn (mut x Extractor) initialize() ! {}

// unported makes an extractor of a class that has no code yet.
pub fn unported() Site {
	return &UnportedExtractor{}
}

struct UnportedExtractor {
	Extractor
}

fn (mut x UnportedExtractor) items() ! {
	return exception.abort('${x.name} is not part of this port yet')
}

fn exception_no_extractor(url string) IError {
	return exception.new(.no_extractor, url)
}

// prepare is Extractor.initialize(): it reads the options, and makes the session.
pub fn prepare(mut s Site) ! {
	mut x := s.base()
	if x.initialized || x.dispatch {
		return
	}
	s.initialize()!
	x.init_options()
	if isnil(x.session) {
		x.init_session()!
		x.cookies = x.session.cookies
		if !x.no_cookies {
			x.init_cookies()
		}
	} else {
		x.cookies = x.session.cookies
	}
	x.check()!
	s.init()!
	x.check()!
	x.initialized = true
}

// run is `for message in extractor: ...`: it sends all messages to `sink`.
pub fn run(mut s Site, sink Sink) ! {
	mut x := s.base()
	x.sink = sink
	x.broken = false
	prepare(mut s)!
	s.items() or {
		// what a log message has raised came first
		x.check()!
		return err
	}
	x.check()!
}

// check returns what has ended the extractor. The errors of interrupt.check() do that too: the code of
// a site cannot ignore them, as it could with those of a request.
fn (mut x Extractor) check() ! {
	if x.broken {
		return x.fault
	}
	interrupt.check() or {
		x.broken = true
		x.fault = err
		return err
	}
}

// send hands a message over. What the sink returns ends the extractor, even if the code of a site
// goes on after an error: in Python, the exceptions of a loop do not get into its generator.
fn (mut x Extractor) send(msg Message, url string, data Value) ! {
	x.check()!
	x.sink(msg, url, data) or {
		x.broken = true
		x.fault = err
		return err
	}
	x.check()!
}

// yield_directory is `yield Message.Directory, "", data`.
pub fn (mut x Extractor) yield_directory(data Value) ! {
	x.send(.directory, '', data)!
}

// yield_url is `yield Message.Url, url, data`.
pub fn (mut x Extractor) yield_url(url string, data Value) ! {
	x.send(.url, url, data)!
}

// yield_queue is `yield Message.Queue, url, data`. The value of '_extractor' in `data` is the name
// of a class: 'DanbooruPostExtractor'.
pub fn (mut x Extractor) yield_queue(url string, data Value) ! {
	x.send(.queue, url, data)!
}

// yield_noop is `yield -1, "", None`.
pub fn (mut x Extractor) yield_noop() ! {
	x.send(.noop, '', value.none_)!
}

// --------------------------------------------------------------------
// options

// config is the value of an option, or the default, or None: `x.config('videos', v(true))`.
pub fn (x &Extractor) config(key string, default ...Value) Value {
	return x.config_opt(key) or { default[0] or { value.none_ } }
}

// config_opt is the value of an option; none if it is not set.
pub fn (x &Extractor) config_opt(key string) ?Value {
	return if x.cfgpaths.len > 0 {
		config.interpolate_common_opt(['extractor'], x.cfgpaths, key)
	} else {
		config.interpolate_opt(x.cfgpath, key)
	}
}

// config2 is the value of one of two options, or the default.
pub fn (x &Extractor) config2(key string, key2 string, default ...Value) Value {
	return x.config_opt(key) or { x.config(key2, ...default) }
}

// config_accumulate are the values of an option from all levels.
pub fn (x &Extractor) config_accumulate(key string) []Value {
	if x.cfgpaths.len == 0 {
		return config.accumulate(x.cfgpath, key)
	}
	mut res := []Value{}
	for i, path in x.cfgpaths {
		if i == 0 {
			mut full := ['extractor']
			full << path
			res = config.accumulate(full, key)
			continue
		}
		conf := config.get(['extractor'], path[0])
		if conf.truthy() {
			mut values := config.accumulate_in(conf, [x.subcategory], key)
			values << res
			res = values.clone()
		}
	}
	return res
}

// config_instance is an attribute of the instance of a family.
pub fn (x &Extractor) config_instance(key string, default ...Value) Value {
	if x.instance_info.has(key) {
		return x.instance_info.get(key)
	}
	return default[0] or { value.none_ }
}

fn (mut x Extractor) init_options() {
	x.write_pages = x.config('write-pages', v(false))
	x.retry_codes = x.config('retry-codes').arr().map(int(text.parse_int(it)))
	x.retries = text.parse_int(x.config('retries', v(4)))
	x.timeout = x.config('timeout', v(30))
	x.verify = x.config('verify', v(true))
	x.proxies = proxies_of(util.build_proxy_map(x.config('proxy'), x.log))

	if x.retries < 0 {
		x.retries = max_i64
	}

	x.interval_request = util.build_duration_func(x.config('sleep-request', v(x.request_interval)),
		x.request_interval_min) or {
		x.log.error("Invalid 'sleep-request' value (${exception.name(err)}: ${err.msg()})")
		util.Selection{}
	}

	sleep_retries := x.config('sleep-retries')
	x.interval_retry = util.Backoff{}
	if !sleep_retries.is_none() && !sleep_retries.truthy() {
		// upstream has None here, and fails when it calls it
		x.interval_retry = util.no_wait
	} else if !sleep_retries.is_none() {
		x.interval_retry = util.build_duration_func_ex(sleep_retries) or {
			x.log.error("Invalid 'sleep-retries' value: '${sleep_retries}' (${exception.name(err)}: ${err.msg()})")
			util.Backoff{}
		}
	}

	sleep_429 := x.config('sleep-429').or_none(v(x.request_interval_429))
	x.interval_429 = util.build_duration_func_ex(sleep_429) or {
		x.log.error("Invalid 'sleep-429' value: '${sleep_429}' (${exception.name(err)}: ${err.msg()})")
		util.build_duration_func_ex(v(x.request_interval_429)) or { util.Backoff{} }
	}
}

// proxies_of makes the proxies of a request out of build_proxy_map().
pub fn proxies_of(m Value) map[string]string {
	mut res := map[string]string{}
	for scheme, proxy in m.items() {
		res[scheme] = proxy.str()
	}
	return res
}

fn (mut x Extractor) init_session() ! {
	mut session := http.new_session()
	x.session = session
	mut headers := http.Headers{}

	// .netrc Authorization headers are always disabled
	session.trust_env = x.config('proxy-env', v(true)).truthy()

	mut tls12 := true
	browser_option := x.config('browser').or_none(v(x.browser))
	if browser_option.is_str() && browser_option.s != '' {
		mut browser, _, mut platform := text.partition(browser_option.s.to_lower(), ':')

		if platform in ['', 'auto'] {
			platform = if util.windows {
				'Windows NT 10.0; Win64; x64'
			} else {
				'X11; Linux x86_64'
			}
		} else if platform == 'windows' {
			platform = 'Windows NT 10.0; Win64; x64'
		} else if platform == 'linux' {
			platform = 'X11; Linux x86_64'
		} else if platform == 'macos' {
			platform = 'Macintosh; Intel Mac OS X 15.5'
		}

		if browser.starts_with('chrome') && platform.starts_with('Macintosh') {
			platform = platform.replace('.', '_')
		}

		if browser !in header_presets {
			x.log.warning("Unsupported browser ${value.str_repr(browser)}. Falling back to 'firefox'")
			browser = 'firefox'
		}

		for header in header_presets[browser] {
			if header[1] == '' {
				headers.set_none(header[0])
			} else {
				headers.set(header[0], header[1].replace('{}', platform))
			}
		}
		session.ciphers = cipher_presets[browser]
	} else {
		headers.set('User-Agent', x.useragent)
		headers.set('Accept', '*/*')
		headers.set('Accept-Language', 'en-US,en;q=0.5')

		session.ciphers = cipher_presets[x.ciphers] or { x.ciphers }
	}

	mut encodings := 'gzip, deflate'
	if http.has_brotli() {
		encodings += ', br'
	}
	if http.has_zstd() {
		encodings += ', zstd'
	}
	headers.set('Accept-Encoding', encodings)

	referer := x.config('referer', v(x.referer))
	if referer.truthy() {
		if referer.is_str() {
			headers.set('Referer', referer.s)
		} else if x.root != '' {
			headers.set('Referer', x.root + '/')
		}
	}

	custom_ua := x.config('user-agent')
	ua := custom_ua.str()
	if !custom_ua.truthy() || ua == 'auto' {
	} else if ua == 'browser' {
		headers.set('User-Agent', browser_useragent_cached('')!)
	} else if ua.starts_with('@') {
		headers.set('User-Agent', browser_useragent_cached(ua[1..])!)
	} else if ua.starts_with('+') {
		match ua[1..].to_lower() {
			'firefox', 'ff' {
				headers.set('User-Agent', util.useragent_firefox)
			}
			'chrome', 'cr' {
				headers.set('User-Agent', util.useragent_chrome)
			}
			'gallery-dl', 'gallerydl', 'gdl' {
				headers.set('User-Agent', util.useragent_gallerydl)
			}
			'google-bot', 'googlebot', 'bot' {
				headers.set('User-Agent', 'Googlebot-Image/1.0')
			}
			else {
				x.log.warning("Unsupported User-Agent preset '${ua[1..].to_lower()}'")
			}
		}
	} else if (x.useragent == util.useragent_firefox && x.browser == '')
		|| !custom_ua.same(config.get(['extractor'], 'user-agent')) {
		headers.set('User-Agent', ua)
	}

	custom_xff := x.config('geo-bypass')
	country := if custom_xff.is_none() || (custom_xff.is_str() && custom_xff.s == 'auto') {
		x.geobypass
	} else {
		custom_xff.str()
	}
	if country != '' {
		ip := geo.random_ipv4(country)
		if ip != '' {
			headers.set('X-Forwarded-For', ip)
			x.log.debug("Using fake IP ${ip} as 'X-Forwarded-For'")
		} else {
			x.log.warning("xff: Invalid ISO 3166 country code '${country}'")
		}
	}

	custom_headers := x.config('headers')
	if custom_headers.is_str() && custom_headers.s != '' {
		if preset := header_presets[custom_headers.s] {
			for header in preset {
				if header[1] == '' {
					headers.set_none(header[0])
				} else {
					headers.set(header[0], header[1])
				}
			}
		} else {
			x.log.error("Invalid 'headers' value '${custom_headers.s}'")
		}
	} else if custom_headers.kind == .dict {
		for name, val in custom_headers.items() {
			if val.is_none() {
				headers.set_none(name)
			} else {
				headers.set(name, val.str())
			}
		}
	}
	session.headers = headers

	custom_ciphers := x.config('ciphers')
	if custom_ciphers.truthy() {
		session.ciphers = if custom_ciphers.kind == .list {
			custom_ciphers.strings().join(':')
		} else {
			cipher_presets[custom_ciphers.str()] or { custom_ciphers.str() }
		}
	}

	source_address := x.config('source-address')
	if source_address.truthy() {
		if source_address.is_str() {
			session.source_address = source_address.s
		} else {
			session.source_address = source_address.idx(0)!.str()
			session.source_port = int(text.parse_int(source_address.idx(1)!))
		}
	}

	tls12 = x.config('tls12').or_none(v(x.tls12)).truthy()
	if !tls12 {
		session.tls12 = false
		x.log.debug('TLS 1.2 disabled.')
	}

	if transport := transport_hook() {
		session.transport = transport
	} else {
		session.adapter = shared_adapter()
	}
}

// --------------------------------------------------------------------
// waiting

@[params]
pub struct WaitArgs {
pub:
	seconds f64
	until   Value // a DateTime, or a timestamp as number or string
	adjust  f64    = 1.0
	reason  string = 'rate limit' // '' for no message
}

// wait waits for a number of seconds, or until a time.
pub fn (mut x Extractor) wait(a WaitArgs) ! {
	mut seconds := a.seconds
	mut until := dt.time() + seconds
	if seconds == 0 {
		if !a.until.truthy() {
			return value.new_error('ValueError', "Either 'seconds' or 'until' is required")
		}
		until = if a.until.kind == .datetime {
			// convert to UTC timestamp
			dt.to_ts(a.until.datetime())
		} else {
			a.until.to_f64()!
		}
		seconds = until - dt.time()
	}

	seconds += a.adjust
	if seconds <= 0.0 {
		return
	}

	if a.reason != '' {
		duration := if seconds >= 3600.0 {
			'${int(seconds / 3600.0)}h ${int(math.fmod(seconds, 3600.0) / 60.0)}min'
		} else if seconds >= 60.0 {
			'${int(seconds / 60.0)} minutes'
		} else {
			'${int(seconds)} seconds'
		}
		t := time.unix(i64(until)).local()
		x.log.info('Waiting for ${duration} until ${t.hour:02}:${t.minute:02}:${t.second:02} (${a.reason})')
		x.check()!
	}
	dt.sleep(seconds)
	x.check()!
}

// sleep waits for a number of seconds, but not after an error that the next request or message returns.
pub fn (mut x Extractor) sleep(seconds f64, reason string) {
	x.log.debug('Sleeping ${seconds:.2f} seconds (${reason})')
	dt.sleep(seconds)
}

// --------------------------------------------------------------------
// login

// input asks the user for a line of text; '' at the end of the input.
pub fn (mut x Extractor) input(prompt string) !string {
	return x.input_value(prompt)!.s
}

// input_value is input() where it matters that upstream returns None at the end of the input.
pub fn (mut x Extractor) input_value(prompt string) !Value {
	x.check_input_allowed(prompt)!
	line := os.input_opt(prompt) or { return value.none_ }
	return v(line)
}

// input_password asks the user for a line without showing it.
pub fn (mut x Extractor) input_password(prompt string) !string {
	x.check_input_allowed(prompt)!
	return util.getpass(prompt)
}

fn (mut x Extractor) check_input_allowed(prompt string) ! {
	allowed := x.config('input')
	if !(if allowed.is_none() { os.is_atty(0) > 0 } else { allowed.truthy() }) {
		return exception.abort('User input required (${prompt.trim(' :')})')
	}
}

@[params]
pub struct AuthInfoArgs {
pub:
	password bool // there is only a password, without a username
}

// get_auth_info returns the username and password of the options. The password is one that the user
// is asked for when it is needed, if there is a username without one.
pub fn (mut x Extractor) get_auth_info(a AuthInfoArgs) !(string, util.Secret) {
	username := x.config('username')
	if username.truthy() || a.password {
		name := if username.truthy() { username.str() } else { '' }
		password := x.config('password')
		if password.truthy() {
			return name, util.secret(password.str())
		}
		x.check_input_allowed('password')!
		return name, util.lazy_prompt()
	}
	if x.config('netrc', v(false)).truthy() {
		file := netrc.netrc() or {
			x.log.error('netrc: ${err.msg()}')
			return '', util.secret('')
		}
		if info := file.authenticators(x.category) {
			return info.login, util.secret(info.password)
		}
		x.log.warning('netrc: No authentication info')
	}
	return '', util.secret('')
}

// get_date_min_max retrieves and parses the 'date-min' and 'date-max' options: timestamps, or the
// defaults.
pub fn (mut x Extractor) get_date_min_max(dmin Value, dmax Value) (Value, Value) {
	if x.config('date-format').truthy() {
		x.log.error("'date-format' is no longer supported. Use ISO 8601 date/time values instead.")
	}
	return x.date_option('date-min', dmin), x.date_option('date-max', dmax)
}

fn (mut x Extractor) date_option(key string, default Value) Value {
	ts := x.config(key, default)
	if !ts.is_str() {
		return ts
	}
	date := dt.parse_iso(ts.s)
	if date.invalid {
		x.log.warning("Unable to parse '${key}': Invalid ISO 8601 date/time value '${ts.s}'")
		return default
	}
	return v(i64(dt.to_ts(date)))
}

// extract_jsonld is the data of a page's <script type="application/ld+json">.
pub fn (x &Extractor) extract_jsonld(page string) !Value {
	return util.json_loads(script(page, 'type="application/ld+json"'))
}

// script is the text of the first <script> with an attribute, which can have single quotes instead.
fn script(page string, attribute string) string {
	pos := page.index(' ' + attribute) or {
		page.index(' ' + attribute.replace('"', "'")) or {
			// upstream looks for the ends of the tags from the last character on
			return if page.ends_with('>') { '' } else { page#[..-1] }
		}
	}
	start := if i := page.index_after('>', pos) { i + 1 } else { 0 }
	return page#[start..page.index_after('</script>', pos) or { -1 }]
}

// extract_nextdata is the data that a page of Next.js has in __NEXT_DATA__.
pub fn (x &Extractor) extract_nextdata(page string) !Value {
	return util.json_loads(script(page, 'id="__NEXT_DATA__"'))
}

// extract_nuxtdata is the data that a page of Nuxt has in __NUXT_DATA__.
pub fn (x &Extractor) extract_nuxtdata(page string) !Value {
	return nuxt.resolve(util.json_loads(script(page, 'id="__NUXT_DATA__"'))!)!
}
