// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// OAuth helper functions and classes
module oauth

import crypto.hmac
import crypto.sha1
import encoding.base64
import gallery_dl.cache
import gallery_dl.dt
import gallery_dl.extractor { Extractor, RequestArgs }
import gallery_dl.http
import gallery_dl.logging
import gallery_dl.random
import gallery_dl.text
import gallery_dl.value { Value, v }

const ascii_letters = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ'.bytes()

// nonce generates a nonce value with 'size' characters.
pub fn nonce(size int) string {
	mut res := []u8{cap: size}
	for _ in 0 .. size {
		res << random.choice(ascii_letters)
	}
	return res.bytestr()
}

// quote quotes 'val' according to the OAuth1.0 standard.
pub fn quote(val string) string {
	return text.quote(val, '~')
}

// concat concatenates 'args' as expected by OAuth1.0.
pub fn concat(args ...string) string {
	return args.map(quote(it)).join('&')
}

// new_session makes a session that supports OAuth 1.0: upstream's OAuth1Session.
pub fn new_session(client OAuth1Client) &http.Session {
	mut session := http.new_session()
	sign_requests(mut session, client)
	return session
}

// sign_requests makes a session sign its requests with the keys of 'client' from now on.
pub fn sign_requests(mut session http.Session, client OAuth1Client) {
	session.auth = fn [client] (mut req http.Prepared) ! {
		client.authorize(mut req)
	}
	session.rebuild_auth = fn [client] (mut req http.Prepared, _ &http.Response) ! {
		if req.headers.has('Authorization') {
			req.headers.delete('Authorization')
			client.authorize(mut req)
		}
	}
}

// OAuth1Client is the OAuth1.0a authentication.
pub struct OAuth1Client {
pub:
	consumer_key    string
	consumer_secret string
	token           string
	token_secret    string
}

// authorize adds the 'Authorization' header to a request.
pub fn (c OAuth1Client) authorize(mut req http.Prepared) {
	c.sign(mut req, nonce(16))
}

fn (c OAuth1Client) sign(mut req http.Prepared, nonce_ string) {
	mut oauth_params := [
		['oauth_consumer_key', c.consumer_key],
		['oauth_nonce', nonce_],
		['oauth_signature_method', 'HMAC-SHA1'],
		['oauth_timestamp', i64(dt.time()).str()],
		['oauth_version', '1.0'],
	]
	if c.token != '' {
		oauth_params << ['oauth_token', c.token]
	}

	signature := c.generate_signature(req, oauth_params)
	oauth_params << ['oauth_signature', signature]

	req.headers.set('Authorization', 'OAuth ' + oauth_params.map('${it[0]}="${it[1]}"').join(','))
}

// generate_signature generates the 'oauth_signature' value.
fn (c OAuth1Client) generate_signature(req &http.Prepared, oauth_params [][]string) string {
	url, _, query := text.partition(req.url, '?')

	mut params := oauth_params.clone()
	for key, val in text.parse_query(query).items() {
		params << [quote(key), quote(val.str())]
	}
	params.sort_with_compare(fn (a &[]string, b &[]string) int {
		x, y := *a, *b
		return if x[0] == y[0] { compare_strings(x[1], y[1]) } else { compare_strings(x[0], y[0]) }
	})

	message := concat(req.method, url, params.map(it.join('=')).join('&')).bytes()
	key := concat(c.consumer_secret, c.token_secret).bytes()
	signature := hmac.new(key, message, sha1.sum, sha1.block_size)

	return quote(base64.encode(signature))
}

// OAuth1API is the base for OAuth1.0 based API interfaces.
pub struct OAuth1API {
pub mut:
	log     &logging.Logger
	session &http.Session
	api_key Value // None when the requests are signed
mut:
	x &Extractor
}

// new_api makes the base of an API. `api_key` and `api_secret` are upstream's API_KEY and API_SECRET,
// or None.
pub fn new_api(mut x Extractor, api_key Value, api_secret Value) !OAuth1API {
	key := x.config('api-key', api_key)
	secret := x.config('api-secret', api_secret)
	mut token := x.config('access-token')
	mut token_secret := x.config('access-token-secret')
	key_type := if key == api_key { 'default' } else { 'custom' }

	if token.is_none() || token == v('cache') {
		tokens := cache.memo(token_cache(x.category, key), fn () !Value {
			return v([value.none_, value.none_])
		}, mem: false)!
		token, token_secret = tokens.idx(0)!, tokens.idx(1)!
	}

	if key.truthy() && secret.truthy() && token.truthy() && token_secret.truthy() {
		x.log.debug('Using ${key_type} OAuth1.0 authentication')
		mut session := new_session(
			consumer_key:    key.str()
			consumer_secret: secret.str()
			token:           token.str()
			token_secret:    token_secret.str()
		)
		session.transport = x.session.transport // that of a test
		return OAuth1API{
			x:       x.base()
			log:     x.log
			session: session
		}
	}
	x.log.debug('Using ${key_type} api_key authentication')
	return OAuth1API{
		x:       x.base()
		log:     x.log
		session: x.session
		api_key: key
	}
}

pub fn (mut a OAuth1API) request(url string, args RequestArgs) !&http.Response {
	return a.x.request(url, RequestArgs{
		...args
		fatal:   .none_
		session: a.session
	})!
}

// token_cache is the key in the cache for the access token and its secret: a list of both.
pub fn token_cache(category string, api_key Value) string {
	return 'gallery_dl.oauth._token_cache-${value.tuple([v(category), api_key])}'
}
