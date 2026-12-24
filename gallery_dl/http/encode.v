// Bodies, query strings and headers of requests, as requests' RequestEncodingMixin makes them.
module http

import crypto.rand
import gallery_dl.value

// File is an entry of the `files` option, a part of a multipart/form-data body.
pub struct File {
pub:
	name         string // of the form field
	filename     string
	data         []u8
	content_type string
	headers      map[string]string
}

struct Field {
	key string
	val string
}

// form_fields expands a dict or a list of pairs. Lists give one field per item, None gives none.
fn form_fields(data value.Value) ![]Field {
	mut pairs := [][]value.Value{}
	match data.kind {
		.null {}
		.dict {
			for key, val in data.items() {
				pairs << [value.v(key), val]
			}
		}
		.list {
			for pair in data.arr() {
				pairs << pair.iter()!
			}
		}
		else {
			return value_error('cannot encode objects that are not 2-tuples')
		}
	}
	mut fields := []Field{}
	for pair in pairs {
		if pair.len != 2 {
			return value_error(if pair.len < 2 {
				'not enough values to unpack (expected 2, got ${pair.len})'
			} else {
				'too many values to unpack (expected 2)'
			})
		}
		key, val := pair[0], pair[1]
		vals := if val.kind in [.list, .dict] { val.iter()! } else { [val] }
		for item in vals {
			if !item.is_none() {
				fields << Field{raw_str(key), raw_str(item)}
			}
		}
	}
	return fields
}

// raw_str is str(x), except that bytes stay what they are.
fn raw_str(x value.Value) string {
	return if x.kind == .bytes { x.s } else { x.str() }
}

// encode_params makes a query string or a form body. A string or bytes are taken as they are.
fn encode_params(data value.Value) !string {
	if data.kind in [.text, .bytes] {
		return data.s
	}
	mut parts := []string{}
	for field in form_fields(data)! {
		parts << quote_plus(field.key) + '=' + quote_plus(field.val)
	}
	return parts.join('&')
}

// encode_files makes a multipart/form-data body. It returns the body and its content type.
fn encode_files(files []File, data value.Value) !([]u8, string) {
	if data.truthy() && data.kind in [.text, .bytes] {
		return value_error('Data must not be a string.')
	}
	boundary := rand.bytes(16)!.hex()
	mut body := []u8{}
	for field in form_fields(data)! {
		body << '--${boundary}\r\nContent-Disposition: form-data; name="${escape_param(field.key)}"\r\n\r\n'.bytes()
		body << field.val.bytes()
		body << '\r\n'.bytes()
	}
	for file in files {
		body << '--${boundary}\r\nContent-Disposition: form-data; name="${escape_param(file.name)}"; filename="${escape_param(file.filename)}"\r\n'.bytes()
		if file.content_type != '' {
			body << 'Content-Type: ${file.content_type}\r\n'.bytes()
		}
		for name, val in file.headers {
			if val != '' && name !in ['Content-Disposition', 'Content-Type', 'Content-Location'] {
				body << '${name}: ${val}\r\n'.bytes()
			}
		}
		body << '\r\n'.bytes()
		body << file.data
		body << '\r\n'.bytes()
	}
	body << '--${boundary}--\r\n'.bytes()
	return body, 'multipart/form-data; boundary=${boundary}'
}

fn escape_param(s string) string {
	return s.replace_each(['\n', '%0A', '\r', '%0D', '"', '%22'])
}

fn check_header_validity(h Header) ! {
	if h.name == '' || is_space(h.name[0]) || h.name.contains_any(':\r\n') {
		return invalid_header('name', h.name)
	}
	if h.val != '' && (is_space(h.val[0]) || h.val.contains_any('\r\n')) {
		return invalid_header('value', h.val)
	}
}

fn invalid_header(part string, text string) IError {
	return new_error(.invalid_header, 'Invalid leading whitespace, reserved character(s), or return character(s) in header ${part}: ${value.str_repr(text)}')
}
