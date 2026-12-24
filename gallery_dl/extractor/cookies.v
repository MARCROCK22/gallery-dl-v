module extractor

import math
import gallery_dl.random
import gallery_dl.dt
import time
import gallery_dl.cookies
import gallery_dl.exception
import gallery_dl.fs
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
	if select_.truthy() && !source.is_str() {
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
	if source.is_dict() {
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
	} else if source.is_list() {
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
	mut fp := util.open_file(path_tmp, 'w')!
	fp.write_string(content) or {
		fp.close()
		return err
	}
	fp.close()
	fs.replace(path_tmp, util.follow(path))!
}

// cookies_update updates the session's cookiejar with name-value pairs from a dict, or with the cookies
// of a cookie_jar().
pub fn (mut x Extractor) cookies_update(pairs Value, domain ...string) {
	if pairs.is_str() {
		x.set_cookies(util.cookiestxt_load(pairs.s) or {
			x.log.warning('cookies: ${err.msg()}')
			return
		})
		return
	}
	x.cookies_update_dict(pairs, domain[0] or { x.cookies_domain })
}

fn (mut x Extractor) cookies_update_dict(pairs Value, domain string) {
	for name, val in pairs.items() {
		if val.is_none() {
			// as RequestsCookieJar.set()
			x.cookies.delete(name, domain)
		} else {
			x.cookies.set(name, val.str(), domain)
		}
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

		if cookie.value == '' {
			x.log.warning('cookies: ${cookie.domain.trim_left('.')}/${cookie.name} is empty')
			continue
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

// cookie_jar makes a Value of a jar, to cache its cookies with their domains, paths and expiry:
// upstream's `return self.cookies`. It is the text of a cookies.txt file.
pub fn cookie_jar(jar &http.CookieJar) Value {
	return v(util.cookiestxt_store(jar.all()))
}
