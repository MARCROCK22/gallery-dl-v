module util

import os
import term
import gallery_dl.dt
import gallery_dl.http
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Value }

@[params]
pub struct DumpArgs {
pub:
	headers    bool
	no_content bool
	hide_auth  bool = true
}

// write_response writes the contents of 'response' into a file.
pub fn write_response(path string, mut response http.Response, a DumpArgs) ! {
	os.write_file_array(path, dump_response(mut response, a)!)!
}

// dump_response is a description of the request and the response, and the contents of 'response'.
pub fn dump_response(mut response http.Response, a DumpArgs) ![]u8 {
	mut out := []u8{}
	if a.headers {
		request := response.request
		mut req_headers := request.headers.copy()
		mut res_headers := response.headers.copy()

		if a.hide_auth {
			authorization := req_headers.get_or('Authorization', '')
			if authorization != '' {
				typ, sep, _ := text.partition(authorization, ' ')
				req_headers.set('Authorization', if sep != '' { typ + ' ***' } else { '***' })
			}

			cookie := req_headers.get_or('Cookie', '')
			if cookie != '' {
				req_headers.set('Cookie', cookie.split(';').map(it.all_before('=') + '=***').join(';'))
			}

			set_cookie := res_headers.get_or('Set-Cookie', '')
			if set_cookie != '' {
				res_headers.set('Set-Cookie',
					re.re(r'(^|, )([^ =]+)=[^,;]*').sub(r'\1\2=***', set_cookie))
			}
		}

		out << '${request.method} ${request.url}
Status: ${response.status} ${response.reason}

Request Headers
---------------
${header_lines(req_headers)}
'.bytes()
		request_cookies := request.headers.get_or('Cookie', '')
		if request_cookies != '' {
			out << '
Request Cookies
---------------
'.bytes()
			lines := request_cookies.split('; ').map(if a.hide_auth {
				it#[..it.index('=') or { -1 }]
			} else {
				it.replace_once('=', ': ')
			})
			out << lines.join('\n').bytes()
			out << `\n`
		}
		body := request.body or { []u8{} }
		if body.len > 0 {
			out << '
Request Body
------------
'.bytes()
			out << body
			out << `\n`
		}
		out << '
Response Headers
----------------
${header_lines(res_headers)}
'.bytes()
		cookies := response.cookies.all()
		if cookies.len > 0 {
			out << '
Response Cookies
----------------
'.bytes()
			lines := cookies.map(if a.hide_auth {
				it.name
			} else {
				'${it.name}: ${if it.no_value { 'None' } else { it.value }} (${it.expires or { 0 }})'
			})
			out << lines.join('\n').bytes()
			out << `\n`
		}
	}

	if !a.no_content {
		if a.headers {
			out << '\nContent\n-------\n'.bytes()
		}
		out << response.content()!
	}
	return out
}

fn header_lines(headers http.Headers) string {
	return headers.items().map('${it.name}: ${it.val}').join('\n')
}

// extract_headers are the headers as metadata, with the file name and the date that they give.
pub fn extract_headers(response &http.Response) Value {
	data := value.new_dict()
	for header in response.headers.items() {
		data.set(header.name, header.val)
	}

	disposition := response.headers.get_or('content-disposition', '')
	if disposition != '' {
		name := text.filename_from_contentdisposition(disposition)
		if name != '' {
			text.nameext_from_name(name, data)
		}
	}

	modified := response.headers.get_or('last-modified', '')
	if modified != '' {
		if date := dt.parsedate(modified) {
			// the time as it is written, whatever its zone is
			data.set('date', value.DateTime{
				...date
				offset: none
			})
		}
	}
	return data
}

// detect_challenge is the name of the challenge that a response asks to solve, or ''.
pub fn detect_challenge(mut response http.Response) !string {
	server := response.headers.get_or('server', '')
	if server.starts_with('cloudflare') {
		if response.status !in [403, 503] {
			return ''
		}
		if response.headers.get_or('cf-mitigated', '').to_lower() == 'challenge' {
			return 'Cloudflare challenge'
		}
		content := response.content()!.bytestr()
		if content.contains('_cf_chl_opt') || content.contains('jschl-answer') {
			return 'Cloudflare challenge'
		} else if content.contains('name="captcha-bypass"') {
			return 'Cloudflare CAPTCHA'
		}
	} else if server.starts_with('ddos-guard') {
		if response.status == 403
			&& response.content()!.bytestr().contains('/ddos-guard/js-challenge/') {
			return 'DDoS-Guard challenge'
		}
	}
	return ''
}

// cookiestxt_load_file parses a Netscape cookies.txt file and returns its cookies.
pub fn cookiestxt_load_file(path string) ![]http.Cookie {
	return cookiestxt_load(read_file(path)!)!
}

// cookiestxt_load parses the text of a Netscape cookies.txt file and returns its cookies.
pub fn cookiestxt_load(content string) ![]http.Cookie {
	mut cookies := []http.Cookie{}
	for raw in content.replace('\r\n', '\n').split('\n') {
		mut line := raw.trim_left(' ')
		// strip '#HttpOnly_'
		if line.starts_with('#HttpOnly_') {
			line = line[10..]
		}
		// ignore empty lines and comments
		if line == '' || line[0] in [`#`, `$`] {
			continue
		}

		f := line.split('\t')
		if f.len != 7 {
			return value.new_error('ValueError', if f.len < 7 {
				'not enough values to unpack (expected 7, got ${f.len})'
			} else {
				'too many values to unpack (expected 7)'
			})
		}
		domain, expires := f[0], f[4]
		cookies << http.Cookie{
			name:               if f[5] != '' { f[5] } else { f[6] }
			value:              if f[5] != '' { f[6] } else { '' }
			no_value:           f[5] == ''
			domain:             domain
			domain_specified:   f[1] == 'TRUE'
			domain_initial_dot: domain.starts_with('.')
			path:               f[2]
			secure:             f[3] == 'TRUE'
			expires:            if expires in ['', '0'] {
				?i64(none)
			} else {
				?i64(i64(text.parse_float(expires)))
			}
		}
	}
	return cookies
}

// cookiestxt_store is the text of a Netscape cookies.txt file with 'cookies'.
pub fn cookiestxt_store(cookies []http.Cookie) string {
	mut out := '# Netscape HTTP Cookie File\n\n'
	for cookie in cookies {
		if cookie.domain == '' {
			continue
		}
		mut name, mut val := cookie.name, cookie.value
		if cookie.no_value {
			name, val = '', cookie.name
		}
		expires := cookie.expires or { 0 }
		out += [cookie.domain, if cookie.domain[0] == `.` { 'TRUE' } else { 'FALSE' }, cookie.path,
			if cookie.secure { 'TRUE' } else { 'FALSE' }, expires.str(), name, val].join('\t') +
			'\n'
	}
	return out
}

// --------------------------------------------------------------------
// passwords

// Secret is a password. A lazy one is asked for when its text is needed: upstream's LazyPrompt.
pub struct Secret {
	password string
	lazy     bool
}

pub fn secret(password string) Secret {
	return Secret{
		password: password
	}
}

pub fn lazy_prompt() Secret {
	return Secret{
		lazy: true
	}
}

// is_lazy tells whether the user has to be asked for it.
pub fn (s Secret) is_lazy() bool {
	return s.lazy
}

// is_set tells whether there is a password, or will be.
pub fn (s Secret) is_set() bool {
	return s.lazy || s.password != ''
}

pub fn (s Secret) str() string {
	return if s.lazy { getpass() } else { s.password }
}

// getpass asks for a password on the terminal, without showing it.
pub fn getpass(prompt ...string) string {
	eprint(prompt[0] or { 'Password: ' })
	mut echo := true
	term.enable_echo(false)
	echo = false
	defer {
		if !echo {
			term.enable_echo(true)
			eprintln('')
		}
	}
	return os.get_raw_line().trim_right('\r\n')
}
