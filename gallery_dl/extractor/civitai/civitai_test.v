module civitai

import gallery_dl.http
import gallery_dl.logging
import gallery_dl.value { Value, dict, v }

fn response(headers []http.Header, body string) Value {
	return value.object(http.new_response(&http.Prepared{}, 200, 'OK', headers, body.bytes()))
}

fn html(body string) Value {
	return response([
		http.Header{
			name: 'Content-Type'
			val:  'text/html; charset=utf-8'
		},
	], body)
}

// The replay tests do not call what is in `_http_validate`.
fn test_validate_file_model() ! {
	messages := value.new_list()
	mut root := logging.root()
	root.handlers = [
		&logging.Handler{
			format: fn [messages] (r &logging.Record) !string {
				messages.push(r.message)
				return ''
			}
			write:  fn (line string) ! {}
		},
	]

	mut x := &CivitaiModel{}
	x.log = logging.get_logger('civitai')

	assert x.validate_file_model(response([], ''))!
	assert x.validate_file_model(response([
		http.Header{
			name: 'content-type'
			val:  'application/octet-stream'
		},
	], '<html>'))!
	assert messages.len() == 0

	assert !x.validate_file_model(html('<div class="mantine-Alert-message"><p>Log <b>in</b></p></div></div></div>'))!
	assert !x.validate_file_model(html('<html>'))!
	assert messages.strings() == ['"Log in" - \'api-key\' required',
		"'api-key' required to download this file"]
}

fn test_require_auth() ! {
	mut x := &CivitaiUserImages{}
	x.name = 'CivitaiUserImagesExtractor'
	x.cookies = http.new_cookie_jar()
	x.api = &CivitaiTrpcAPI{
		headers: value.new_dict()
	}

	x.cookies.set('__Secure-civitai-token', 'x')
	x.cookies.set('__Secure-civitai-token', 'x', '.civitai.com')
	x.cookies.set('other', 'x', '.civitai.red')
	if _ := auth_of(mut x) {
		assert false
	} else {
		assert value.error_name(err) == 'AttributeError'
	}

	x.cookies.set('__Secure-civitai-token', 'x', '.civitai.red')
	x.require_auth()!
}

fn auth_of(mut x CivitaiUserImages) !bool {
	x.require_auth()!
	return true
}

fn test_type_params() ! {
	params := dict({
		'tags':        v(['1', '2'])
		'modelId':     v('3')
		'tools':       value.tuple([v('4')])
		'remixesOnly': v('false')
		'withMeta':    v('true')
		'username':    v('5')
	})
	assert type_params(params)!.repr() == "{'tags': [1, 2], 'modelId': 3, 'tools': ('4',), 'remixesOnly': False, 'withMeta': True, 'username': '5'}"
}

fn test_generate_filter() ! {
	assert generate_filter(v(0))! == '()'
	assert generate_filter(v(1))! == '(nsfwLevel=1)'
	assert generate_filter(v(31))! == '(nsfwLevel=1 OR nsfwLevel=2 OR nsfwLevel=4 OR nsfwLevel=8 OR nsfwLevel=16)'
}
