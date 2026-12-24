// Copyright 2018-2023 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Upstream's test/test_oauth.py. Its tests with the server 'term.ie', which is unreachable, are
// skipped there too.
module oauth

import gallery_dl.cache
import gallery_dl.config
import gallery_dl.dt
import gallery_dl.extractor { Extractor }
import gallery_dl.http
import gallery_dl.value { v }

const client = OAuth1Client{
	consumer_key:    'key'
	consumer_secret: 'secret'
	token:           'accesskey'
	token_secret:    'accesssecret'
}

fn test_concat() {
	assert concat() == ''
	assert concat('str') == 'str'
	assert concat('str1', 'str2') == 'str1&str2'

	assert concat('&', '?/') == '%26&%3F%2F'
	assert concat('GET', 'http://example.org/', 'foo=bar&baz=a') == 'GET&http%3A%2F%2Fexample.org%2F&foo%3Dbar%26baz%3Da'
}

fn test_nonce() {
	size := 16
	mut nonce_values := map[string]bool{}
	for _ in 0 .. size {
		nonce_values[nonce(size)] = true
	}

	// uniqueness
	assert nonce_values.len == size

	// length
	for val, _ in nonce_values {
		assert val.len == size
	}
}

fn test_quote() {
	reserved := ',;:!"§$%&/(){}[]=?`´+*\'äöü'
	unreserved := 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~'

	for c in unreserved.runes() {
		assert quote(c.str()) == c.str()
	}

	for c in reserved.runes() {
		quoted := quote(c.str())
		quoted_hex := quoted.replace('%', '')
		assert quoted.starts_with('%')
		assert quoted.len >= 3
		assert quoted_hex.to_upper() == quoted_hex
	}
}

fn test_generate_signature() {
	mut req := &http.Prepared{
		method: 'GET'
	}
	assert client.generate_signature(req, [][]string{}) == 'Wt2xo49dM5pkL4gsnCakNdHaVUo%3D'

	req = &http.Prepared{
		method: 'GET'
		url:    'https://example.org/'
	}
	assert client.generate_signature(req, [['hello', 'world'], ['foo', 'bar']]) == 'ay2269%2F8uKpZqKJR1doTtpv%2Bzn0%3D'

	req = &http.Prepared{
		method: 'POST'
		url:    'https://example.org/index.html?hello=world&foo=bar'
	}
	assert client.generate_signature(req, [
		['oauth_signature_method', 'HMAC-SHA1'],
	]) == 'yVZWb1ts4smdMmXxMlhaXrkoOng%3D'
}

fn test_dunder_call() {
	mut req := &http.Prepared{
		method: 'GET'
		url:    'https://example.org/'
	}
	dt.freeze(123456789.123)
	client.sign(mut req, 'abcdefghijklmno')
	dt.unfreeze()

	assert req.headers.get_or('Authorization', '') == 'OAuth ' + [
		'oauth_consumer_key="key"',
		'oauth_nonce="abcdefghijklmno"',
		'oauth_signature_method="HMAC-SHA1"',
		'oauth_timestamp="123456789"',
		'oauth_version="1.0"',
		'oauth_token="accesskey"',
		'oauth_signature="DjtTk5j5P3BDZFnstZ%2FtEYcwD6c%3D"',
	].join(',')
}

fn test_token_cache() {
	assert token_cache('flickr', v('abc')) == "gallery_dl.oauth._token_cache-('flickr', 'abc')"
	assert token_cache('tumblr', value.none_) == "gallery_dl.oauth._token_cache-('tumblr', None)"
}

// Server answers like upstream's test server did: '/redirect' leads to '/echo_api.php'.
@[heap]
struct Server {
mut:
	requests []&http.Prepared
}

fn (mut s Server) send(req &http.Prepared) !&http.Response {
	s.requests << &http.Prepared{
		...*req
		headers: req.headers.copy()
	}
	if req.url.contains('/redirect') {
		return http.new_response(req, 302, 'Found', [
			http.Header{
				name: 'Location'
				val:  '/echo_api.php?a=%C3%A4'
			},
		], [])
	}
	return http.new_response(req, 200, 'OK', [], 'ok'.bytes())
}

fn signature_of(req &http.Prepared) string {
	return req.headers.get_or('Authorization', '').all_after('oauth_signature="').all_before('"')
}

// is_signed tells whether the signature of a request is the one for its URL and its nonce.
fn is_signed(req &http.Prepared, c OAuth1Client) bool {
	authorization := req.headers.get_or('Authorization', '')
	mut copy := &http.Prepared{
		method: req.method
		url:    req.url
	}
	c.sign(mut copy, authorization.all_after('oauth_nonce="').all_before('"'))
	return authorization != '' && copy.headers.get_or('Authorization', '') == authorization
}

fn test_session() {
	dt.freeze(123456789.123)
	defer {
		dt.unfreeze()
	}
	mut server := &Server{}
	mut session := new_session(client)
	session.transport = server
	r := session.request('GET', 'https://example.org/redirect', http.Options{
		params: value.dict({
			'method':   v('foo')
			'a':        v('äöüß/?&#')
			'äöüß/?&#': v('a')
		})
	})!
	assert r.status == 200
	assert server.requests.len == 2
	assert server.requests[0].url == 'https://example.org/redirect?method=foo&a=%C3%A4%C3%B6%C3%BC%C3%9F%2F%3F%26%23&%C3%A4%C3%B6%C3%BC%C3%9F%2F%3F%26%23=a'
	assert server.requests[1].url == 'https://example.org/echo_api.php?a=%C3%A4'
	for req in server.requests {
		assert is_signed(req, client)
	}
	assert signature_of(server.requests[0]) != signature_of(server.requests[1])

	other := OAuth1Client{
		...client
		token:        ''
		token_secret: 'other'
	}
	sign_requests(mut session, other)
	session.request('POST', 'https://example.org/', http.Options{})!
	assert is_signed(server.requests[2], other)
	assert !is_signed(server.requests[2], client)
	assert !server.requests[2].headers.get_or('Authorization', '').contains('oauth_token=')
}

fn test_api() {
	config.clear()
	config.set(['cache'], 'file', v(':memory:'))
	mut server := &Server{}
	extractor.set_transport(server)
	extractor.add([
		extractor.Class{
			name:     'TestExtractor'
			category: 'test'
			pattern:  'test:'
			new:      fn () extractor.Site {
				return &Extractor{}
			}
		},
	])

	new_test_api := fn () !OAuth1API {
		mut site := extractor.from_url('TestExtractor', 'test:')!
		extractor.prepare(mut site)!
		return new_api(mut site.base(), v('api key'), v('api secret'))!
	}

	mut api := new_test_api()!
	assert api.api_key == v('api key')
	assert voidptr(api.session) == voidptr(api.x.session)
	api.request('https://example.org/')!
	assert !server.requests[0].headers.has('Authorization')

	// the tokens that 'gallery-dl oauth:SITE' has written to the cache
	cache.update(token_cache('test', v('api key')), v(['accesskey', 'accesssecret']))
	keys := OAuth1Client{
		...client
		consumer_key:    'api key'
		consumer_secret: 'api secret'
	}
	api = new_test_api()!
	assert api.api_key.is_none()
	api.request('https://example.org/')!
	assert is_signed(server.requests[1], keys)

	config.set(['extractor', 'test'], 'access-token', v('cache'))
	api = new_test_api()!
	assert api.api_key.is_none()

	// other keys have other tokens
	config.set(['extractor', 'test'], 'api-key', v('own'))
	api = new_test_api()!
	assert api.api_key == v('own')

	config.set(['extractor', 'test'], 'api-secret', v('own secret'))
	config.set(['extractor', 'test'], 'access-token', v('accesskey'))
	config.set(['extractor', 'test'], 'access-token-secret', v('accesssecret'))
	api = new_test_api()!
	assert api.api_key.is_none()
	api.request('https://example.org/')!
	assert is_signed(server.requests[2], OAuth1Client{
		...keys
		consumer_key:    'own'
		consumer_secret: 'own secret'
	})
}
