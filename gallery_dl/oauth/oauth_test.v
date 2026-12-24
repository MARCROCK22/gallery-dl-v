// Copyright 2018-2023 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Upstream's test/test_oauth.py. Its tests with the server 'term.ie', which is unreachable, are
// skipped there too.
module oauth

import gallery_dl.dt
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
