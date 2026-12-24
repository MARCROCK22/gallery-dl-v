module xenforo

import gallery_dl.exception
import gallery_dl.http
import gallery_dl.value { Value }

// The replay tests do not call what is in `_http_validate`.
fn response(status int, body string) Value {
	return value.object(http.new_response(&http.Prepared{}, status, '', [], body.bytes()))
}

fn test_validate() ! {
	extr := classes[0].from_url('https://simpcity.cr/posts/1')!
	assert extr is XenforoPost
	x := extr as XenforoPost

	assert x.validate(response(200, '<a>Log in</a>'))!
	assert x.validate(response(403, '<a>Log out</a>'))!

	if _ := x.validate(response(403, '<a>Log in</a><div class="blockMessage">\n No access </div>')) {
		assert false
	} else {
		assert exception.name(err) == 'AuthRequired'
		assert err.msg() == "username & password or authenticated cookies needed ('No access')"
	}
}
