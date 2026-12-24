module formatter

import gallery_dl.dt
import gallery_dl.expr
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, new_error, v }

// the conversions that are functions of Python itself
const python_conversions = {
	'l': 'str.lower(x)'
	'u': 'str.upper(x)'
	'c': 'str.capitalize(x)'
	't': 'str.strip(x)'
	'n': 'len(x)'
	's': 'str(x)'
	'r': 'repr(x)'
	'a': 'ascii(x)'
	'i': 'int(x)'
	'f': 'float(x)'
}

// conversion is the function for the letter of a conversion: `{f!l}`.
pub fn conversion(c string) !Func {
	if source := python_conversions[c] {
		return python_func(source, {})!
	}
	return match c {
		'C' { Func(capwords) }
		'j' { Func(json_dumps) }
		'L' { Func(code_to_language) }
		'T' { Func(to_ts_string) }
		'd' { Func(parse_ts) }
		'D' { Func(convert_date) }
		'q' { Func(quote) }
		'Q' { Func(unquote) }
		'U' { Func(unescape) }
		'H' { Func(html_to_text) }
		'g' { Func(slugify) }
		'R' { Func(extract_urls) }
		'W' { Func(sanitize_whitespace) }
		'S' { Func(to_string) }
		else { return new_error('KeyError', value.str_repr(c)) }
	}
}

fn capwords(x Value) !Value {
	if like_none(x) {
		return v('')
	}
	if !x.is_str() {
		return no_attribute(x, 'split')
	}
	return v(text.capwords(x.s))
}

fn json_dumps(x Value) !Value {
	return v(util.json_dumps(x))
}

fn code_to_language(x Value) !Value {
	if x.is_str() {
		name := util.code_to_language(x.s)
		return if name == '' { value.none_ } else { v(name) }
	}
	if x.truthy() {
		return no_attribute(x, 'lower')
	}
	return value.none_
}

fn to_ts_string(x Value) !Value {
	return v(if like_none(x) { 'None' } else { dt.to_ts_string(x) })
}

fn parse_ts(x Value) !Value {
	return v(dt.parse_ts(x))
}

fn convert_date(x Value) !Value {
	return v(dt.convert(x))
}

fn quote(x Value) !Value {
	if x.kind !in [.text, .bytes] {
		return new_error('TypeError', 'quote_from_bytes() expected bytes')
	}
	return v(text.quote(x.s))
}

// searched is x as Python's functions see it that do nothing without a certain character: whatever
// can be searched for it and does not contain it is given back as it is. x must be a string otherwise.
fn searched(x Value, character string) !string {
	if x.is_str() || like_none(x) {
		return x.s
	}
	return if expr.contains(x, v(character))! { not_a_string() } else { '' }
}

// like_none tells whether x is NONE, which these functions give back as it is.
fn like_none(x Value) bool {
	return x.kind == .custom_none
}

fn not_a_string() IError {
	return new_error('TypeError', 'expected string or bytes-like object')
}

fn no_attribute(x Value, name string) IError {
	return new_error('AttributeError', "'${x.full_type_name()}' object has no attribute '${name}'")
}

fn unquote(x Value) !Value {
	if x.kind == .bytes {
		return v(text.unquote(x.s))
	}
	s := searched(x, '%')!
	if like_none(x) {
		return x
	}
	return if x.is_str() { v(text.unquote(s)) } else { no_attribute(x, 'split') }
}

fn unescape(x Value) !Value {
	s := searched(x, '&')!
	return if x.is_str() { v(text.unescape(s)) } else { x }
}

fn html_to_text(x Value) !Value {
	return v(if x.is_str() { text.unescape(text.remove_html(x.s)) } else { '' })
}

fn slugify(x Value) !Value {
	return v(text.slugify(x.str()))
}

fn extract_urls(x Value) !Value {
	if !x.is_str() {
		return not_a_string()
	}
	return v(text.extract_urls(x.s))
}

fn sanitize_whitespace(x Value) !Value {
	if !x.is_str() {
		return if like_none(x) { not_a_string() } else { no_attribute(x, 'strip') }
	}
	return v(text.sanitize_whitespace(x.s))
}

fn to_string(x Value) !Value {
	return v(util.to_string(x))
}
