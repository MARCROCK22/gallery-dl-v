module expr

import gallery_dl.text
import gallery_dl.value { Value, v }

// Python's urllib.parse.

fn urllib_attr(name string) ?Value {
	return if name == 'parse' { module_('urllib.parse', urllib_parse_attr) } else { none }
}

const urllib_functions = ['parse_qs', 'parse_qsl', 'quote', 'quote_from_bytes', 'quote_plus', 'unquote',
	'unquote_plus', 'unquote_to_bytes', 'urldefrag', 'urlencode', 'urljoin', 'urlparse', 'urlsplit',
	'urlunparse', 'urlunsplit']

fn urllib_parse_attr(name string) ?Value {
	if name !in urllib_functions {
		return none
	}
	return func(name, fn [name] (args []Value, kw Value) !Value {
		return urllib_call(name, args, kw)!
	})
}

const split_fields = ['scheme', 'netloc', 'path', 'query', 'fragment']
const parse_fields = ['scheme', 'netloc', 'path', 'params', 'query', 'fragment']

fn url_split(args []Value, kw Value) !Value {
	a := bind('urlsplit', ['url', 'scheme?', 'allow_fragments?'], args, kw)!
	if a[0].kind !in [.text, .bytes] {
		return attribute_error(a[0], 'decode')
	}
	mut u := text.urlsplit(a[0].s)
	if u.scheme == '' && given(a[1]) {
		u.scheme = a[1].str()
	}
	if given(a[2]) && !a[2].truthy() && u.fragment != '' {
		tail := '#' + u.fragment
		u.fragment = ''
		if u.query == '' {
			u.path += tail
		} else {
			u.query += tail
		}
	}
	if (u.netloc.contains('[') && !u.netloc.contains(']'))
		|| (u.netloc.contains(']') && !u.netloc.contains('[')) {
		return value_error('Invalid IPv6 URL')
	}
	make := Str{'', a[0].kind == .bytes}
	return value.named_tuple('SplitResult', split_fields, [u.scheme, u.netloc, u.path, u.query,
		u.fragment].map(make.make(it)))
}

fn url_unsplit(parts []Value) string {
	return text.Url{
		scheme:   parts[0].str()
		netloc:   parts[1].str()
		path:     parts[2].str()
		query:    parts[3].str()
		fragment: parts[4].str()
	}.str()
}

// url_attr are the attributes of a SplitResult or ParseResult that are not fields.
fn url_attr(x Value, name string) ?Value {
	netloc := x.idx(1) or { return none }.s
	user := if netloc.contains('@') { netloc.all_before_last('@') } else { '' }
	match name {
		'geturl' {
			// V bug: https://github.com/vlang/v/issues/35900 (`x.type_name()` in the closure)
			unsplit := if x.type_name() == 'SplitResult' { 'urlunsplit' } else { 'urlunparse' }
			return function(name, [], fn [x, unsplit] (a []Value) !Value {
				return urllib_call(unsplit, [x], value.new_dict())!
			})
		}
		'hostname' {
			h := text.Url{
				netloc: netloc
			}.hostname()
			return if h == '' { none_ } else { v(h) }
		}
		'port' {
			return url_port(x) or { return none }
		}
		'username' {
			return if netloc.contains('@') { v(user.all_before(':')) } else { none_ }
		}
		'password' {
			return if user.contains(':') { v(user.all_after(':')) } else { none_ }
		}
		else {
			return none
		}
	}
}

// url_port is the port of a SplitResult or ParseResult, None without one.
fn url_port(x Value) !Value {
	host := x.idx(1)!.s.all_after_last('@')
	after := if host.contains('[') { host.all_after('[').all_after(']') } else { host }
	if !after.contains(':') || after.ends_with(':') {
		return none_
	}
	port := after.all_after_first(':')
	if !port.bytes().all(it.is_digit()) {
		return value_error('Port could not be cast to integer value as ${value.str_repr(port)}')
	}
	n := value.integer(port)
	if n.kind == .bigint || n.num > 65535 {
		return value_error('Port out of range 0-65535')
	}
	return n
}

fn split_params(path string) (string, string) {
	from := path.last_index('/') or { 0 }
	i := path.index_after(';', from) or { return path, '' }
	return path[..i], path[i + 1..]
}

fn unquote_to_bytes(s string) string {
	mut out := []u8{cap: s.len}
	mut i := 0
	for i < s.len {
		if s[i] == `%` && i + 2 < s.len && s[i + 1].is_hex_digit() && s[i + 2].is_hex_digit() {
			out << u8(hex_value(s[i + 1]) * 16 + hex_value(s[i + 2]))
			i += 3
			continue
		}
		out << s[i]
		i++
	}
	return out.bytestr()
}

fn url_quote(x Value, safe Value, encoding []Value, plus bool) !string {
	s := match x.kind {
		.text {
			encode(x.s, codec_arg('quote', encoding, 0, 'utf-8')!, codec_arg('quote', encoding,
				1, 'strict')!)!.bytestr()
		}
		.bytes { x.s }
		else { return type_error('quote_from_bytes() expected bytes') }
	}
	keep := if given(safe) {
		safe.s
	} else if plus {
		''
	} else {
		'/'
	}
	return if plus { text.quote_plus(s, keep) } else { text.quote(s, keep) }
}

fn unquote(s string, encoding []Value) !string {
	if !s.contains('%') {
		return s
	}
	if !given(encoding[0]) && !given(encoding[1]) {
		return text.unquote(s)
	}
	return decode(unquote_to_bytes(s), codec_arg('unquote', encoding, 0, 'utf-8')!,
		codec_arg('unquote', encoding, 1, 'replace')!)!
}

// parse_pairs is urllib.parse.parse_qsl().
fn parse_pairs(args []Value, kw Value, name string) ![][]Value {
	a := bind(name, ['qs', 'keep_blank_values?', 'strict_parsing?', 'encoding?', 'errors?',
		'max_num_fields?', 'separator?'], args, kw)!
	keep := given(a[1]) && a[1].truthy()
	strict := given(a[2]) && a[2].truthy()
	separator := if given(a[6]) { a[6].str() } else { '&' }
	if separator == '' {
		return value_error('Separator must be of type string or bytes.')
	}
	query := a[0].s
	if given(a[5]) && !a[5].is_none() && query.count(separator) + 1 > int_arg(a[5])! {
		return value_error('Max number of fields exceeded')
	}
	make := Str{'', a[0].kind == .bytes}
	mut out := [][]Value{}
	for part in if query == '' { []string{} } else { query.split(separator) } {
		if part == '' && !strict {
			continue
		}
		if !part.contains('=') {
			if strict {
				return value_error('bad query field: ${value.str_repr(part)}')
			}
			if !keep {
				continue
			}
		}
		val := if part.contains('=') { part.all_after_first('=') } else { '' }
		if val != '' || keep {
			key := unquote(part.all_before('=').replace('+', ' '), a[3..5])!
			out << [make.make(key), make.make(unquote(val.replace('+', ' '), a[3..5])!)]
		}
	}
	return out
}

fn urllib_call(name string, args []Value, kw Value) !Value {
	match name {
		'quote', 'quote_plus' {
			a := bind(name, ['string', 'safe?', 'encoding?', 'errors?'], args, kw)!
			return v(url_quote(a[0], a[1], a[2..4], name == 'quote_plus')!)
		}
		'quote_from_bytes' {
			a := bind(name, ['bs', 'safe?'], args, kw)!
			if a[0].kind != .bytes {
				return type_error('quote_from_bytes() expected bytes')
			}
			return v(url_quote(a[0], a[1], [missing, missing], false)!)
		}
		'unquote', 'unquote_plus' {
			a := bind(name, ['string', 'encoding?', 'errors?'], args, kw)!
			if a[0].kind !in [.text, .bytes] {
				return type_error("argument of type '${a[0].full_type_name()}' is not iterable")
			}
			s := if name == 'unquote_plus' { a[0].s.replace('+', ' ') } else { a[0].s }
			return v(unquote(s, a[1..3])!)
		}
		'unquote_to_bytes' {
			a := bind(name, ['string'], args, kw)!
			return value.bytes(unquote_to_bytes(a[0].s).bytes())
		}
		'urlencode' {
			return v(url_encode(args, kw)!)
		}
		'urljoin' {
			a := bind(name, ['base', 'url', 'allow_fragments?'], args, kw)!
			return v(text.urljoin(a[0].str(), a[1].str()))
		}
		'urlsplit' {
			return url_split(args, kw)!
		}
		'urlparse' {
			u := url_split(args, kw)!.arr()
			has_params := u[0].s in ['', 'ftp', 'hdl', 'prospero', 'http', 'imap', 'https', 'shttp',
				'rtsp', 'rtspu', 'sip', 'sips', 'mms', 'sftp', 'tel']
			path, params := if has_params { split_params(u[2].s) } else { u[2].s, '' }
			return value.named_tuple('ParseResult', parse_fields, [u[0], u[1], v(path), v(params),
				u[3], u[4]])
		}
		'urldefrag' {
			a := bind(name, ['url'], args, kw)!
			u := text.urlsplit(a[0].str())
			return value.named_tuple('DefragResult', ['url', 'fragment'], [
				v(if u.fragment == '' && !a[0].str().contains('#') {
					a[0].str()
				} else {
					text.Url{
						...u
						fragment: ''
					}.str()
				}),
				v(u.fragment),
			])
		}
		'urlunsplit', 'urlunparse' {
			mut parts := bind(name, ['components'], args, kw)![0].iter()!.clone()
			count := if name == 'urlunsplit' { 5 } else { 6 }
			if parts.len != count {
				return value_error(if parts.len > count {
					'too many values to unpack (expected ${count})'
				} else {
					'not enough values to unpack (expected ${count}, got ${parts.len})'
				})
			}
			if count == 6 {
				if parts[3].truthy() {
					parts[2] = v(parts[2].str() + ';' + parts[3].str())
				}
				parts.delete(3)
			}
			return v(url_unsplit(parts))
		}
		'parse_qsl' {
			return value.list(parse_pairs(args, kw, name)!.map(value.tuple(it)))
		}
		else {
			d := value.new_dict()
			for pair in parse_pairs(args, kw, name)! {
				key := pair[0].hash_key()!
				if key in d.items() {
					d.get(key).push(pair[1])
				} else {
					d.set_key(pair[0], value.list([pair[1]]))!
				}
			}
			return d
		}
	}
}

fn url_encode(args []Value, kw Value) !string {
	a := bind('urlencode', ['query', 'doseq?', 'safe?', 'encoding?', 'errors?', 'quote_via?'],
		args, kw)!
	doseq := given(a[1]) && a[1].truthy()
	items := if a[0].is_dict() {
		new_view(a[0], 'items').iter()!
	} else {
		a[0].iter() or { return type_error('not a valid non-string sequence or mapping object') }
	}
	write := fn [a] (x Value) !string {
		s := if x.kind == .bytes { x } else { v(x.str()) }
		if given(a[5]) {
			return call_function(a[5], [s, if given(a[2]) { a[2] } else { v('') }], none_)!.str()
		}
		return url_quote(s, a[2], a[3..5], true)!
	}
	mut parts := []string{}
	for item in items {
		pair := item.iter()!
		if pair.len != 2 {
			return type_error('not a valid non-string sequence or mapping object')
		}
		key := write(pair[0])!
		if doseq && pair[1].kind !in [.text, .bytes] && is_iterable(pair[1]) {
			for e in pair[1].iter()! {
				parts << key + '=' + write(e)!
			}
		} else {
			parts << key + '=' + write(pair[1])!
		}
	}
	return parts.join('&')
}
