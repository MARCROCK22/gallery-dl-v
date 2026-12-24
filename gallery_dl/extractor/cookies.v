module extractor

import math
import gallery_dl.random
import gallery_dl.dt
import os
import time
import gallery_dl.cookies
import gallery_dl.exception
import gallery_dl.http
import gallery_dl.util
import gallery_dl.value { Value, v }

// init_cookies populates the session's cookiejar.
fn (mut x Extractor) init_cookies() {
	mut source := x.config('cookies')
	if !source.truthy() {
		return
	}
	select_ := x.config('cookies-select')
	if select_.truthy() {
		choices := source.arr()
		if choices.len > 0 {
			if select_.is_str() && select_.s == 'rotate' {
				mut shared := shared_state()
				source = choices[shared.cookies_index % choices.len]
				shared.cookies_index++
			} else {
				source = random.choice(choices)
			}
		}
	}
	x.cookies_load(source)
}

// cookies_load loads the cookies of a dict, of a cookies.txt file, or of a browser: a list like
// ['firefox'].
pub fn (mut x Extractor) cookies_load(source Value) {
	if source.kind == .dict {
		x.cookies_update_dict(source, x.cookies_domain)
	} else if source.is_str() {
		path := util.expand_path(source.s)
		list := util.cookiestxt_load_file(path) or {
			name := exception.name(err)
			x.log.warning(if name == 'ValueError' {
				"cookies: Invalid Netscape cookies.txt file '${source.s}' (${name}: ${err.msg()})"
			} else {
				"cookies: Failed to load '${source.s}' (${name}: ${err.msg()})"
			})
			return
		}
		x.log.debug("cookies: Loading cookies from '${source.s}'")
		x.set_cookies(list)
		x.cookies_file = path
	} else if source.kind == .list {
		key := source.repr()
		mut shared := shared_state()
		mut list := []http.Cookie{}
		if known := shared.cache_cookies[key] {
			x.log.debug('cookies: Using cached cookies from ${key}')
			list = known.clone()
		} else {
			loaded := cookies.load_cookies(source) or {
				x.log.warning('cookies: ${err.msg()}')
				return
			}
			shared.cache_cookies[key] = loaded
			list = loaded.clone()
		}
		x.set_cookies(list)
	} else {
		x.log.error("cookies: Expected 'dict', 'list', or 'str' value for 'cookies' option, got '${source.type_name()}' instead (${source.repr()})")
	}
}

// set_cookies puts cookies into the session's cookiejar.
pub fn (mut x Extractor) set_cookies(list []http.Cookie) {
	for cookie in list {
		x.cookies.set_cookie(cookie)
	}
}

// cookies_store stores the session's cookies in a cookies.txt file.
pub fn (mut x Extractor) cookies_store() {
	export := x.config('cookies-update', v(true))
	if !export.truthy() {
		return
	}
	path := if export.is_str() { util.expand_path(export.s) } else { x.cookies_file }
	if path == '' {
		return
	}
	path_tmp := path + '.tmp'
	replace_file(path_tmp, path, util.cookiestxt_store(x.cookies.all())) or {
		x.log.error("cookies: Failed to write to '${path}' (${exception.name(err)}: ${err.msg()})")
	}
}

fn replace_file(path_tmp string, path string, content string) ! {
	os.write_file(path_tmp, content)!
	os.rename(path_tmp, path)!
}

// cookies_update updates the session's cookiejar with name-value pairs from a dict, or with the cookies
// of a cookie_list().
pub fn (mut x Extractor) cookies_update(pairs Value, domain ...string) {
	if pairs.is_list() {
		for c in pairs.arr() {
			expires := c.get('expires')
			x.cookies.set_cookie(http.new_cookie(c.get('name').str(), c.get('value').str(),
				domain:  c.get('domain').str()
				path:    c.get('path').str()
				secure:  c.get('secure').truthy()
				expires: if expires.is_none() { ?i64(none) } else { ?i64(expires.int()) }
			))
		}
		return
	}
	x.cookies_update_dict(pairs, domain[0] or { x.cookies_domain })
}

fn (mut x Extractor) cookies_update_dict(pairs Value, domain string) {
	for name, val in pairs.items() {
		x.cookies.set(name, val.str(), domain)
	}
}

@[params]
pub struct CookiesCheckArgs {
pub:
	domain     ?string // cookies_domain if not given
	subdomains bool
}

// cookies_check checks if all of the names are in the session's cookiejar.
pub fn (mut x Extractor) cookies_check(names []string, a CookiesCheckArgs) bool {
	domain := a.domain or { x.cookies_domain }
	mut missing := names.clone()
	current := dt.time()
	for cookie in x.cookies.all() {
		if cookie.name !in missing {
			continue
		}
		if domain != '' && cookie.domain != domain
			&& (!a.subdomains || !cookie.domain.ends_with(domain)) {
			continue
		}

		expires := cookie.expires or { 0 }
		if expires != 0 {
			diff := i64(math.trunc(f64(expires) - current))
			label := '${cookie.domain.trim_left('.')}/${cookie.name}'
			if diff <= 0 {
				date := time.unix(expires).local().custom_format('YYYY-MM-DD HH:mm:ss')
				x.log.warning('cookies: ${label} expired at ${date}')
				continue
			} else if diff <= 86400 {
				hours := diff / 3600
				x.log.warning('cookies: ${label} will expire in less than ${hours + 1} hour${if hours != 0 {
					's'
				} else {
					''
				}}')
			}
		}

		missing = missing.filter(it != cookie.name)
		if missing.len == 0 {
			return true
		}
	}
	return false
}

// cookie_dict makes a dict of cookies, to cache them.
pub fn cookie_dict(jar &http.CookieJar) Value {
	d := value.new_dict()
	for cookie in jar.all() {
		d.set(cookie.name, cookie.value)
	}
	return d
}

// cookie_list makes a list of cookies with their domains and all else, to cache a cookiejar.
pub fn cookie_list(jar &http.CookieJar) Value {
	return value.list(jar.all().map(value.dict({
		'name':    v(it.name)
		'value':   v(it.value)
		'domain':  v(it.domain)
		'path':    v(it.path)
		'secure':  v(it.secure)
		'expires': if expires := it.expires { v(expires) } else { value.none_ }
	})))
}
