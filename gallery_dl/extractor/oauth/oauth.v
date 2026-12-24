// Copyright 2017-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Utility classes to setup OAuth and link accounts to gallery-dl
module oauth

import crypto.sha256
import encoding.base64
import io
import net
import os
import time
import gallery_dl.cache
import gallery_dl.config
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.mastodon
import gallery_dl.extractor.pixiv
import gallery_dl.http
import gallery_dl.interrupt
import gallery_dl.oauth
import gallery_dl.output
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, dict, v }

// site is what the classes have in common.
const site = Class{
	category: 'oauth'
}

pub const classes = [
	Class{
		...site
		name:        'OAuthFlickr'
		subcategory: 'flickr'
		pattern:     'oauth:flickr\$'
		example:     'oauth:flickr'
		new:         fn () Site {
			return &OAuthFlickr{}
		}
	},
	Class{
		...site
		name:        'OAuthSmugmug'
		subcategory: 'smugmug'
		pattern:     'oauth:smugmug\$'
		example:     'oauth:smugmug'
		new:         fn () Site {
			return &OAuthSmugmug{}
		}
	},
	Class{
		...site
		name:        'OAuthTumblr'
		subcategory: 'tumblr'
		pattern:     'oauth:tumblr\$'
		example:     'oauth:tumblr'
		new:         fn () Site {
			return &OAuthTumblr{}
		}
	},
	Class{
		...site
		name:        'OAuthDeviantart'
		subcategory: 'deviantart'
		pattern:     'oauth:deviantart\$'
		example:     'oauth:deviantart'
		new:         fn () Site {
			return &OAuthDeviantart{}
		}
	},
	Class{
		...site
		name:        'OAuthReddit'
		subcategory: 'reddit'
		pattern:     'oauth:reddit\$'
		example:     'oauth:reddit'
		new:         fn () Site {
			return &OAuthReddit{}
		}
	},
	Class{
		...site
		name:        'OAuthMastodon'
		subcategory: 'mastodon'
		pattern:     'oauth:mastodon:(?:https?://)?([^/?#]+)'
		example:     'oauth:mastodon:mastodon.social'
		new:         fn () Site {
			return &OAuthMastodon{}
		}
	},
	Class{
		...site
		name:        'OAuthPixiv'
		subcategory: 'pixiv'
		pattern:     'oauth:pixiv\$'
		example:     'oauth:pixiv'
		new:         fn () Site {
			return &OAuthPixiv{}
		}
	},
]

const redirect_uri_localhost = 'http://localhost:6414/'
const redirect_uri_https = 'https://mikf.github.io/gallery-dl/oauth-redirect.html'

// These are the constants of the APIs in the modules of the sites.
const smugmug_api_key = 'RCVHDGjcbc4Fhzq4qzqLdZmvwmwB6LM2'
const smugmug_api_secret = 'jGrdndvJqhTx8XSNs7TFTSSthhZHq92ddMpbpDpkDVNM7TDgnvLFMtfB5Mg5kH73'
const tumblr_api_key = 'O3hU2tMi5e4Qs5t3vezEi6L0qRORJ5y9oUpSGsrWu8iA3UCc3B'
const tumblr_api_secret = 'sFdsK3PDdP2QpYMRAoq0oDnw0sFS24XigXmdfnaeNZpJpqAn03'
const deviantart_client_id = '5388'
const deviantart_client_secret = '76b08c69cfb27f26d6161f9ab6d061a1'
const reddit_client_id = '6N9uN0krSDE-ig'
const reddit_user_agent = 'Python:gallery-dl:0.8.4 (by /u/mikf1)'

// OAuthBase is the base for OAuth helpers.
struct OAuthBase {
	extractor.Extractor
mut:
	redirect_uri string       = redirect_uri_localhost
	client       &net.TcpConn = unsafe { nil }
	use_cache    bool
}

fn (mut x OAuthBase) init() ! {
	x.use_cache = config.get(['extractor', x.category], 'cache', v(true)).truthy()
	if x.use_cache && cache.database() == none {
		x.log.warning('cache file is not writeable')
		x.use_cache = false
	}
}

fn (x &OAuthBase) oauth_config(key string, default ...string) Value {
	val := config.interpolate(['extractor', x.subcategory], key)
	if val.is_none() && default.len > 0 {
		return v(default[0])
	}
	return val
}

// recv opens a local HTTP server and receives the callback parameters.
fn (mut x OAuthBase) recv() !Value {
	output.stdout_write('Waiting for response. (Cancel with Ctrl+c)\n')!
	mut server := listen(x.config('host', v('localhost')), x.config('port', v(6414)))!

	x.client = accept(mut server)!

	mut data := ''
	mut msg := 'Failed to receive'
	mut exc := ''
	if received := x.receive() {
		data = received
		if data == '' {
			msg = 'Received empty'
		} else if path := data.split_nth(' ', 3)[1] {
			_, _, query := text.partition(path, '?')
			return text.parse_query(query)
		} else {
			x.log.warning('Response: ${value.str_repr(data)}')
			msg = 'Received invalid'
			exc = ' (IndexError: list index out of range)'
		}
	} else {
		if err is exception.Exit || exception.name(err) == 'KeyboardInterrupt' {
			return err
		}
		exc = ' (${exception.name(err)}: ${err.msg()})'
	}
	return exception.abort('${msg} OAuth response${exc}')
}

fn accept(mut server net.TcpListener) !&net.TcpConn {
	defer {
		server.close() or {}
	}
	// workaround for ctrl+c not working during server.accept
	server.set_accept_timeout(100 * time.millisecond)
	for {
		return server.accept() or {
			if err.code() == net.err_timed_out_code {
				interrupt.check()!
				continue
			}
			return err
		}
	}
	return error('')
}

fn (mut x OAuthBase) receive() !string {
	mut buf := []u8{len: 1024}
	x.client.set_read_timeout(100 * time.millisecond)
	for {
		n := x.client.read(mut buf) or {
			if err is io.Eof {
				return ''
			}
			if err.code() == net.err_timed_out_code {
				interrupt.check()!
				continue
			}
			return socket_error(err)
		}
		return text.decode_utf8(buf[..n])!
	}
	return ''
}

fn listen(host Value, port Value) !&net.TcpListener {
	if !port.is_int() {
		return value.new_error('TypeError', "'${port.type_name()}' object cannot be interpreted as an integer")
	}
	if port.int() < 0 || port.int() > 65535 {
		return value.new_error('OverflowError', 'bind(): port must be 0-65535.')
	}
	name := host.to_str()!
	address := if name.contains(':') { '[${name}]:${port}' } else { '${name}:${port}' }
	net.resolve_ipaddrs(address, .ip, .tcp) or {
		return value.new_error('gaierror', '[Errno ${err.code()}] ${err.msg().all_after_last(': ')}')
	}
	return net.listen_tcp(.ip, address, backlog: 1) or { return socket_error(err) }
}

// socket_error is Python's exception for an error of a socket.
fn socket_error(err IError) IError {
	return value.new_error(match err.code() {
		13 { 'PermissionError' }
		104 { 'ConnectionResetError' }
		else { 'OSError' }
	}, '[Errno ${err.code()}] ${os.posix_get_error_msg(err.code())}')
}

// send sends 'msg' to the socket opened in recv().
fn (mut x OAuthBase) send(msg string) ! {
	output.stdout_write(msg)!
	x.client.write_string('HTTP/1.1 200 OK\r\n\r\n' + msg) or { return socket_error(err) }
	x.client.close() or {}
}

// open opens 'url' in a browser. The response parameters are what recv() returns after it.
fn (mut x OAuthBase) open(url string, params Value) ! {
	full_url := '${url}?${text.build_query(params)}'

	mut opened := false
	if x.config('browser', v(true)).truthy() {
		if browser := find_browser() {
			if browser.open(full_url) {
				opened = true
				if browser.name != '' {
					x.log.info('Opening URL with ${text.capitalize(browser.name)}:')
				}
			}
		}
	}
	if !opened {
		x.log.info('Please open this URL in your browser:')
	}

	output.stdout_write('\n${full_url}\n\n')!
}

fn (mut x OAuthBase) error(msg Value) ! {
	x.send('Remote server reported an error:\n\n${msg}\n')!
}

// oauth1_authorization_flow performs the OAuth 1.0a authorization flow.
fn (mut x OAuthBase) oauth1_authorization_flow(default_key string, default_secret string, request_token_url string, authorize_url string, access_token_url string) ! {
	api_key := x.oauth_config('api-key').or_(v(default_key))
	api_secret := x.oauth_config('api-secret').or_(v(default_secret))
	client := oauth.OAuth1Client{
		consumer_key:    api_key.str()
		consumer_secret: api_secret.str()
	}
	mut session := oauth.new_session(client)
	session.transport = x.session.transport // that of a test
	x.session = session

	x.log.info('Using ${if api_key == v(default_key) { 'default' } else { 'custom' }} ${x.subcategory} API key (${api_key})')

	// get a request token
	mut data := text.parse_query(x.request(request_token_url,
		params: dict({
			'oauth_callback': v(x.redirect_uri)
		})
	)!.text())
	oauth.sign_requests(mut session, oauth.OAuth1Client{
		...client
		token_secret: data.at('oauth_token_secret')!.str()
	})

	// get the user's authorization
	x.open(authorize_url, dict({
		'oauth_token': data.at('oauth_token')!
		'perms':       v('read')
	}))!
	data = x.recv()!

	// exchange the request token for an access token
	data = text.parse_query(x.request(access_token_url, params: data)!.text())
	token := data.at('oauth_token')!
	token_secret := data.at('oauth_token_secret')!

	// write to cache
	if x.use_cache {
		cache.update(oauth.token_cache(x.subcategory, api_key), v([token, token_secret]))
		x.log.info('Writing tokens to cache')
	}

	// display tokens
	x.send(x.generate_message(['access-token', 'access-token-secret'], [token, token_secret])!)!
}

@[params]
struct GrantArgs {
	client_id      Value
	client_secret  Value
	default_id     Value
	default_secret Value
	auth_url       string
	token_url      string
	scope          string = 'read'
	duration       string = 'permanent'
	key            string = 'refresh_token'
	auth           bool   = true
	cache          string // the function that has the token
	instance       string
	code_challenge bool
}

// oauth2_authorization_code_grant performs an OAuth2 authorization code grant.
fn (mut x OAuthBase) oauth2_authorization_code_grant(a GrantArgs) ! {
	client_id := if a.client_id.truthy() { v(a.client_id.str()) } else { a.default_id }
	client_secret := a.client_secret.or_(a.default_secret)

	x.log.info('Using ${if client_id == a.default_id { 'default' } else { 'custom' }} ${if a.instance != '' {
		a.instance
	} else {
		x.subcategory
	}} client ID (${client_id})')

	state := 'gallery-dl_${x.subcategory}_${oauth.nonce(8)}'

	auth_params := dict({
		'client_id':     client_id
		'response_type': v('code')
		'state':         v(state)
		'redirect_uri':  v(x.redirect_uri)
		'duration':      v(a.duration)
		'scope':         v(a.scope)
	})

	code_verifier := if a.code_challenge { oauth2_code_challenge(auth_params) } else { '' }

	// receive an authorization code
	x.open(a.auth_url, auth_params)!
	params := x.recv()!

	// check authorization response
	if params.get('state') != v(state) {
		x.send("'state' mismatch: expected ${state}, got ${params.get('state')}.\n")!
		return
	}
	if params.has('error') {
		x.error(params)!
		return
	}

	// exchange authorization code for a token
	mut data := dict({
		'grant_type':   v('authorization_code')
		'code':         params.at('code')!
		'redirect_uri': v(x.redirect_uri)
	})

	if a.code_challenge {
		data.set('code_verifier', code_verifier)
	}

	mut auth := ?http.Auth(none)
	if a.auth {
		authorization := util.basic_auth(client_id.str(), client_secret.str())
		auth = fn [authorization] (mut req http.Prepared) ! {
			req.headers.set('Authorization', authorization)
		}
	} else {
		data.set('client_id', client_id)
		data.set('client_secret', client_secret)
	}

	data = x.request_json(a.token_url, method: 'POST', data: data, auth: auth)!

	// check token response
	if data.has('error') {
		x.error(data)!
		return
	}

	token := data.at(a.key)!
	token_name := a.key.replace('_', '-')

	// write to cache
	if x.use_cache && a.cache != '' {
		x.cache_update('${a.cache}-${if a.instance != '' { a.instance } else { '#${client_id}' }}',
			token)
		x.log.info("Writing '${token_name}' to cache")
	}

	// display token
	x.send(x.generate_message([token_name], [token])!)!
}

// oauth2_code_challenge adds a new code challenge to 'params', and returns its verifier.
fn oauth2_code_challenge(params Value) string {
	code_verifier := util.generate_token(32)
	digest := sha256.sum(code_verifier.bytes())
	params.set('code_challenge_method', 'S256')
	params.set('code_challenge', base64.url_encode(digest))
	return code_verifier
}

fn (x &OAuthBase) generate_message(names []string, values []Value) !string {
	vh, va, is_, it_ := if names.len == 1 {
		'This value has', 'this value', 'is', 'it'
	} else {
		'These values have', 'these values', 'are', 'them'
	}

	key := names.map("'${it}'").join(' and ')
	mut vals := []string{}
	for val in values {
		vals << val.to_str()!
	}
	mut msg := '\nYour ${key} ${is_}\n\n${vals.join('\n')}\n\n'

	opt := x.oauth_config(names[0])
	if x.use_cache && (opt.is_none() || opt == v('cache')) {
		msg += vh + ' been cached and will automatically be used.\n'
	} else {
		msg += 'Put ${va} into your configuration file as \n'
		msg += names.map("'extractor.${x.subcategory}.${it}'").join(' and\n')
		if x.use_cache {
			msg = '${msg}\nor set\n\'extractor.${x.subcategory}.${names[0]}\' to "cache"'
		}
		msg = '${msg}\nto use ${it_}.\n'
	}

	return msg
}

// --------------------------------------------------------------------
// OAuth 1.0a

struct OAuthFlickr {
	OAuthBase
}

fn (mut x OAuthFlickr) items() ! {
	x.redirect_uri = redirect_uri_https
	x.oauth1_authorization_flow('', '', 'https://www.flickr.com/services/oauth/request_token',
		'https://www.flickr.com/services/oauth/authorize',
		'https://www.flickr.com/services/oauth/access_token')!
	x.yield_noop()!
}

struct OAuthSmugmug {
	OAuthBase
}

fn (mut x OAuthSmugmug) items() ! {
	x.oauth1_authorization_flow(smugmug_api_key, smugmug_api_secret,
		'https://api.smugmug.com/services/oauth/1.0a/getRequestToken',
		'https://api.smugmug.com/services/oauth/1.0a/authorize',
		'https://api.smugmug.com/services/oauth/1.0a/getAccessToken')!
	x.yield_noop()!
}

struct OAuthTumblr {
	OAuthBase
}

fn (mut x OAuthTumblr) items() ! {
	x.oauth1_authorization_flow(tumblr_api_key, tumblr_api_secret,
		'https://www.tumblr.com/oauth/request_token', 'https://www.tumblr.com/oauth/authorize',
		'https://www.tumblr.com/oauth/access_token')!
	x.yield_noop()!
}

// --------------------------------------------------------------------
// OAuth 2.0

struct OAuthDeviantart {
	OAuthBase
}

fn (mut x OAuthDeviantart) items() ! {
	x.redirect_uri = redirect_uri_https
	x.oauth2_authorization_code_grant(
		client_id:      x.oauth_config('client-id')
		client_secret:  x.oauth_config('client-secret')
		default_id:     v(deviantart_client_id)
		default_secret: v(deviantart_client_secret)
		auth_url:       'https://www.deviantart.com/oauth2/authorize'
		token_url:      'https://www.deviantart.com/oauth2/token'
		code_challenge: true
		scope:          'browse user.manage'
		cache:          'deviantart._refresh_token_cache'
	)!
	x.yield_noop()!
}

struct OAuthReddit {
	OAuthBase
}

fn (mut x OAuthReddit) items() ! {
	x.session.headers.set('User-Agent', reddit_user_agent)
	x.oauth2_authorization_code_grant(
		client_id:      x.oauth_config('client-id')
		client_secret:  v('')
		default_id:     v(reddit_client_id)
		default_secret: v('')
		auth_url:       'https://www.reddit.com/api/v1/authorize'
		token_url:      'https://www.reddit.com/api/v1/access_token'
		scope:          'read history'
		cache:          'reddit._refresh_token_cache'
	)!
	x.yield_noop()!
}

struct OAuthMastodon {
	OAuthBase
}

fn (mut x OAuthMastodon) items() ! {
	name := x.group(0)
	mut application := value.none_
	cls := mastodon.classes[0]
	cls.full_pattern() // has the instances of the configuration from here on
	for instance in cls.family.instances {
		_, _, domain := text.partition(instance.root, '://')
		if name == domain && instance.info.get('client-id').truthy()
			&& instance.info.get('client-secret').truthy() {
			application = instance.info
			break
		}
	}
	if application.is_none() {
		application = x.cache('oauth._register-${name}', fn [mut x, name] () !Value {
			return x.register(name)!
		},
			mem: false
		)!
	}

	x.oauth2_authorization_code_grant(
		client_id:      application.at('client-id')!
		client_secret:  application.at('client-secret')!
		default_id:     application.at('client-id')!
		default_secret: application.at('client-secret')!
		auth_url:       'https://${name}/oauth/authorize'
		token_url:      'https://${name}/oauth/token'
		instance:       name
		key:            'access_token'
		cache:          'mastodon._access_token_cache'
	)!
	x.yield_noop()!
}

fn (mut x OAuthMastodon) register(instance string) !Value {
	x.log.info("Registering application for '${instance}'")

	url := 'https://${instance}/api/v1/apps'
	data := x.request_json(url,
		method: 'POST'
		data:   dict({
			'client_name':   v('gdl:' + oauth.nonce(8))
			'redirect_uris': v(x.redirect_uri)
			'scopes':        v('read')
		})
	)!

	if !data.has('client_id') || !data.has('client_secret') {
		return exception.abort("Failed to register new application: '${data}'")
	}

	data.set('client-id', data.pop('client_id'))
	data.set('client-secret', data.pop('client_secret'))

	x.log.info('client-id:\n${data.get('client-id')}')
	x.log.info('client-secret:\n${data.get('client-secret')}')

	return data
}

// --------------------------------------------------------------------

struct OAuthPixiv {
	OAuthBase
}

fn (mut x OAuthPixiv) items() ! {
	params := dict({
		'client': v('pixiv-android')
	})
	code_verifier := oauth2_code_challenge(params)
	x.open('https://app-api.pixiv.net/web/v1/login', params)!
	code := x.input_code()!

	data := x.request_json('https://oauth.secure.pixiv.net/auth/token',
		method:  'POST'
		headers: {
			'User-Agent': 'PixivAndroidApp/5.0.234 (Android 11; Pixel 5)'
		}
		data:    dict({
			'client_id':      x.oauth_config('client-id', pixiv.client_id)
			'client_secret':  x.oauth_config('client-secret', pixiv.client_secret)
			'code':           v(code)
			'code_verifier':  v(code_verifier)
			'grant_type':     v('authorization_code')
			'include_policy': v('true')
			'redirect_uri':   v('https://app-api.pixiv.net/web/v1/users/auth/pixiv/callback')
		})
	)!

	if data.has('error') {
		output.stdout_write('\n${data}\n')!
		if data.get('error') in [v('invalid_request'), v('invalid_grant')] {
			output.stdout_write("'code' expired, try again\n\n")!
		}
		// upstream's items() returns None here
		return value.new_error('TypeError', "iter() returned non-iterator of type 'NoneType'")
	}

	token := data.at('refresh_token')!
	if x.use_cache {
		username := x.oauth_config('username')
		x.cache_update('pixiv._refresh_token_cache-${username}', token)
		x.log.info("Writing 'refresh-token' to cache")
	}

	output.stdout_write(x.generate_message(['refresh-token'], [token])!)!
	x.yield_noop()!
}

fn (mut x OAuthPixiv) input_code() !string {
	output.stdout_write("1) Open your browser's Developer Tools (F12) and switch to the Network tab
2) Login
3) Select the last network monitor entry ('callback?state=...')
4) Copy its 'code' query parameter, paste it below, and press Enter

- This 'code' will expire 30 seconds after logging in.
- Copy-pasting more than just the 'code' value will work as well,
  like the entire URL or several query parameters.

")!
	_, _, code := text.rpartition(x.input('code: ')!, '=')
	return text.strip(code)
}
