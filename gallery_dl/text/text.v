// Copyright 2015-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Collection of functions that work on strings/text
//
// Upstream's functions accept any object and give an empty result for what is not a string. Here
// they take a string: `x.s` of a Value is its text, and '' when it is not a str.
module text

import math
import gallery_dl.value { Value, new_dict, v }

// next_tag is the first HTML tag, `<[^>]+>`, from `pos` on.
fn next_tag(txt string, pos int) ?(int, int) {
	mut p := pos
	for {
		start := index(txt, '<', p) or { return none }
		if start + 1 < txt.len && txt[start + 1] != `>` {
			end := index(txt, '>', start + 1) or { return none }
			return start, end + 1
		}
		p = start + 1
	}
	return none
}

// split_tags splits a string at its HTML tags.
fn split_tags(txt string) []string {
	mut parts := []string{}
	mut pos := 0
	for {
		start, end := next_tag(txt, pos) or { break }
		parts << txt[pos..start]
		pos = end
	}
	parts << txt[pos..]
	return parts
}

@[params]
pub struct RemoveHtmlArgs {
pub:
	repl string = ' '
	sep  string = ' '
}

// remove_html removes html-tags from a string.
pub fn remove_html(txt string, a RemoveHtmlArgs) string {
	res := split_tags(txt).join(a.repl)
	if a.sep != '' {
		return split_ws(res).join(a.sep)
	}
	return strip(res)
}

// split_html splits the input string by HTML tags.
pub fn split_html(txt string) []string {
	return split_tags(txt).filter(strip(it) != '').map(strip(unescape(it)))
}

// slugify converts a string to a URL slug.
//
// Adapted from: https://github.com/django/django/blob/master/django/utils/text.py
pub fn slugify(val string) string {
	mut out := []rune{}
	mut dash := false
	for r in lower(val).runes_iterator() {
		if r == `-` || is_space(r) {
			dash = true
		} else if is_word(r) {
			if dash {
				out << `-`
				dash = false
			}
			out << r
		}
	}
	return out.string().trim('-_')
}

// sanitize_whitespace replaces all whitespace characters with a single space.
pub fn sanitize_whitespace(val string) string {
	return split_ws(val).join(' ')
}

// ensure_http_scheme prepends 'scheme' to 'url' if it doesn't have one.
pub fn ensure_http_scheme(url string, scheme ...string) string {
	if url != '' && !url.starts_with('https://') && !url.starts_with('http://') {
		return (scheme[0] or { 'https://' }) + url.trim_left('/:')
	}
	return url
}

// root_from_url extracts scheme and domain from a URL.
pub fn root_from_url(url string, scheme ...string) string {
	if !url.starts_with('https://') && !url.starts_with('http://') {
		return (scheme[0] or { 'https://' }) + url.all_before('/')
	}
	pos := index(url, '/', 8) or { return url }
	return url[..pos]
}

// filename_from_url extracts the last part of an URL to use as a filename.
pub fn filename_from_url(url string) string {
	return url.all_before('?').all_after_last('/')
}

// ext_from_url extracts the filename extension of an URL.
pub fn ext_from_url(url string) string {
	name, _, ext := rpartition(filename_from_url(url), '.')
	return if name != '' { lower(ext) } else { '' }
}

// nameext_from_url extracts the last part of an URL and fills 'data' accordingly.
pub fn nameext_from_url(url string, data ...Value) Value {
	return nameext_from_name(unquote(filename_from_url(url)), ...data)
}

// nameext_from_name extracts the last part of a file name and fills 'data' accordingly.
pub fn nameext_from_name(filename string, data ...Value) Value {
	d := data[0] or { new_dict() }
	name, _, ext := rpartition(filename, '.')
	if name != '' && ext.len_utf8() <= 16 {
		d.set('filename', name)
		d.set('extension', lower(ext))
	} else {
		d.set('filename', filename)
		d.set('extension', '')
	}
	return d
}

fn contentdisposition_value(cd string, start int) string {
	if start < cd.len && cd[start] == `"` {
		end := index(cd, '"', start + 1) or { cd.len - 1 }
		return cd[start + 1..end]
	}
	end := index(cd, ';', start) or { cd.len }
	return cd[start..end]
}

pub fn filename_from_contentdisposition(cd string) string {
	if pos := cd.index('filename*=') {
		val := contentdisposition_value(cd, pos + 10)
		parts := val.split_nth("'", 3)
		if parts.len == 3 {
			if name := unquote_charset(parts[2], parts[0]) {
				return name
			}
		}
	}
	if pos := cd.index('filename=') {
		return contentdisposition_value(cd, pos + 9)
	}
	return ''
}

// index is Python's s.index(sub, pos), with None instead of a ValueError.
pub fn index(s string, sub string, pos int) ?int {
	if pos > s.len {
		return none
	}
	if pos < 0 && s.len + pos > 0 {
		return index(s, sub, s.len + pos)
	}
	if pos <= 0 {
		return s.index(sub)
	}
	if sub == '' {
		return pos
	}
	i := s.index_after(sub, pos) or { return none }
	return if i < 0 { none } else { i }
}

// rindex is Python's s.rindex(sub, 0, end).
fn rindex(s string, sub string, end int) ?int {
	stop := if end < 0 { s.len + end } else { end }
	if stop < 0 {
		return none
	}
	return if stop < s.len { s[..stop].last_index(sub) } else { s.last_index(sub) }
}

// extract extracts the text between 'begin' and 'end' from 'txt', from 'pos' on.
//
// It returns the string between the two search-strings as well as the position after 'end'. If at
// least one of them is not found, it returns '' and 'pos' unchanged (upstream: None).
//
// Examples:
//     extract('abcde', 'b', 'd')    -> 'c', 4
//     extract('abcde', 'b', 'd', 3) -> '', 3
pub fn extract(txt string, begin string, end string, pos ...int) (string, int) {
	start := pos[0] or { 0 }
	first := index(txt, begin, start) or { return '', start }
	last := index(txt, end, first + begin.len) or { return '', start }
	return txt[first + begin.len..last], last + end.len
}

// extr is a stripped-down version of 'extract()'.
pub fn extr(txt string, begin string, end string, default ...string) string {
	return extr_opt(txt, begin, end) or { default[0] or { '' } }
}

// extract_value is extract(...)[0] as metadata: None when there is nothing between them.
pub fn extract_value(txt string, begin string, end string) Value {
	return v(extr_opt(txt, begin, end) or { return value.none_ })
}

// extr_opt is extr(..., None): none when there is no such text.
pub fn extr_opt(txt string, begin string, end string) ?string {
	first := txt.index(begin)? + begin.len
	last := index(txt, end, first)?
	return txt[first..last]
}

// rextract is 'extract()' from the end of 'txt', or from 'pos', backwards. It returns the position
// of 'begin', and -1, or 'pos', when nothing is found.
pub fn rextract(txt string, begin string, end string, pos ...int) (string, int) {
	stop := pos[0] or { txt.len }
	notfound := pos[0] or { -1 }
	first := rindex(txt, begin, stop) or { return '', notfound }
	last := index(txt, end, first + begin.len) or { return '', notfound }
	return txt[first + begin.len..last], first
}

@[params]
pub struct RextrArgs {
pub:
	pos     ?int
	default string
}

// rextr is a stripped-down version of 'rextract()'.
pub fn rextr(txt string, begin string, end string, a RextrArgs) string {
	first := rindex(txt, begin, a.pos or { txt.len }) or { return a.default }
	last := index(txt, end, first + begin.len) or { return a.default }
	return txt[first + begin.len..last]
}

// iextr extracts the text between 'begin' and 'end' around the position of 'needle'.
pub fn iextr(txt string, needle string, begin string, end string, default ...string) string {
	pos := index(txt, needle, 0) or { return default[0] or { '' } }
	first := txt[..pos].last_index(begin) or { return default[0] or { '' } }
	last := index(txt, end, pos + needle.len) or { return default[0] or { '' } }
	return txt[first + begin.len..last]
}

@[params]
pub struct ExtractAllArgs {
pub:
	pos    int
	values ?Value
}

// extract_all calls extract for each rule, [key, begin, end], and returns the result in a dict. A
// rule with an empty key only moves on; the value of what is not found is None.
pub fn extract_all(txt string, rules [][]string, a ExtractAllArgs) (Value, int) {
	values := a.values or { new_dict() }
	mut pos := a.pos
	for rule in rules {
		res, next := extract(txt, rule[1], rule[2], pos)
		found := next != pos || rule[1] + rule[2] == ''
		pos = next
		if rule[0] != '' {
			values.set(rule[0], if found { v(res) } else { value.none_ })
		}
	}
	return values, pos
}

// extract_iter gives the values that would be returned by repeated calls of extract().
pub fn extract_iter(txt string, begin string, end string, start ...int) []string {
	mut res := []string{}
	mut pos := start[0] or { 0 }
	for {
		first := index(txt, begin, pos) or { break }
		last := index(txt, end, first + begin.len) or { break }
		pos = last + end.len
		res << txt[first + begin.len..last]
	}
	return res
}

// ExtractFrom extracts one text after another from a string.
@[heap]
pub struct ExtractFrom {
	default string
pub:
	txt string
pub mut:
	pos int
}

@[params]
pub struct ExtractFromArgs {
pub:
	pos     int
	default string
}

// extract_from returns an object that extracts from 'txt':
//     mut extr := text.extract_from(page)
//     title := extr.get('<title>', '<')
pub fn extract_from(txt string, a ExtractFromArgs) &ExtractFrom {
	return &ExtractFrom{
		txt:     txt
		pos:     a.pos
		default: a.default
	}
}

// get is the next text between 'begin' and 'end'. The position stays when there is none.
pub fn (mut e ExtractFrom) get(begin string, end string) string {
	first := index(e.txt, begin, e.pos) or { return e.default }
	last := index(e.txt, end, first + begin.len) or { return e.default }
	e.pos = last + end.len
	return e.txt[first + begin.len..last]
}

// extract_urls finds all http(s) URLs, `https?://[^\s"'<>\\]+`.
pub fn extract_urls(txt string) []string {
	mut res := []string{}
	mut pos := 0
	for {
		start := index(txt, 'http', pos) or { break }
		pos = start + 4
		if pos < txt.len && txt[pos] == `s` {
			pos++
		}
		if !txt[pos..].starts_with('://') {
			continue
		}
		pos += 3
		mut end := pos
		for end < txt.len {
			c := txt[end]
			if c in [`"`, `'`, `<`, `>`, `\\`] {
				break
			}
			if c < 0x80 {
				if is_space(rune(c)) {
					break
				}
				end++
			} else {
				n := utf8_len(c)
				if end + n <= txt.len && is_space(txt[end..end + n].runes()[0] or { 0 }) {
					break
				}
				end += n
			}
		}
		if end > txt.len {
			end = txt.len
		}
		if end > pos {
			res << txt[start..end]
			pos = end
		}
	}
	return res
}

fn utf8_len(c u8) int {
	return if c >= 0xf0 {
		4
	} else if c >= 0xe0 {
		3
	} else if c >= 0xc0 {
		2
	} else {
		1
	}
}

fn hex_value(s string) ?u32 {
	mut n := u32(0)
	for c in s {
		d := match c {
			`0`...`9` { u32(c - `0`) }
			`a`...`f` { u32(c - `a`) + 10 }
			`A`...`F` { u32(c - `A`) + 10 }
			else { return none }
		}
		n = n * 16 + d
	}
	return n
}

fn parse_escapes(txt string, prefix string, digits int) string {
	mut out := []u8{cap: txt.len}
	mut pos := 0
	for {
		i := index(txt, prefix, pos) or { break }
		end := i + prefix.len + digits
		if end <= txt.len {
			if n := hex_value(txt[i + prefix.len..end]) {
				out << txt[pos..i].bytes()
				out << rune(n).bytes()
				pos = end
				continue
			}
		}
		out << txt[pos..i + prefix.len].bytes()
		pos = i + prefix.len
	}
	out << txt[pos..].bytes()
	return out.bytestr()
}

// parse_hex_escapes converts hex escapes in 'txt' into actual characters.
pub fn parse_hex_escapes(txt string) string {
	return parse_escapes(txt, '\\x', 2)
}

// parse_unicode_escapes converts JSON Unicode escapes in 'txt' into actual characters.
pub fn parse_unicode_escapes(txt string) string {
	return parse_escapes(txt, '\\u', 4)
}

// parse_bytes converts a bytes-amount ("500k", "2.5M", ...) to int.
pub fn parse_bytes[T](x T, default ...i64) i64 {
	return parse_bytes_base(x, 1024, default[0] or { i64(0) })
}

// parse_bytes_base is parse_bytes() where "1k" is `base`.
pub fn parse_bytes_base[T](x T, base int, def i64) i64 {
	val := v(x)
	if !val.truthy() {
		return def
	}
	mut s := strip(val.str())
	if s == '' {
		return def
	}
	mut mul := f64(1)
	last := s[s.len - 1..].to_lower()
	if i := 'bkmgtp'.index(last) {
		mul = math.pow(base, i)
		s = s[..s.len - 1]
	}
	f := value.parse_float(s) or { return def }
	if math.is_nan(f) || math.is_inf(f, 0) {
		return def
	}
	return i64(round_half_even(f * mul))
}

// round_half_even is Python's round().
pub fn round_half_even(f f64) f64 {
	r := math.floor(f)
	d := f - r
	if d > 0.5 || (d == 0.5 && math.fmod(r, 2) != 0) {
		return r + 1
	}
	return r
}

// parse_int converts a value to int.
pub fn parse_int[T](x T, default ...i64) i64 {
	return parse_int_opt(x) or { default[0] or { i64(0) } }
}

// parse_int_opt is parse_int(x, None).
pub fn parse_int_opt[T](x T) ?i64 {
	val := v(x)
	if !val.truthy() {
		return none
	}
	n := val.to_int() or { return none }
	return n.int()
}

// parse_float converts a value to float.
pub fn parse_float[T](x T, default ...f64) f64 {
	val := v(x)
	def := default[0] or { 0.0 }
	if !val.truthy() {
		return def
	}
	return val.to_f64() or { def }
}

// parse_query parses a query string into name-value pairs.
//
// It ignores values whose name has been seen before, and names without a value unless 'empty'.
pub fn parse_query(qs string, empty ...bool) Value {
	res := new_dict()
	if qs == '' {
		return res
	}
	for name_value in qs.split('&') {
		name, eq, val := partition(name_value, '=')
		if eq != '' || empty[0] or { false } {
			key := unquote(name.replace('+', ' '))
			if !res.has(key) {
				res.set(key, unquote(val.replace('+', ' ')))
			}
		}
	}
	return res
}

// parse_query_list parses a query string into name-value pairs, and combines values of names in
// 'as_list' into lists.
pub fn parse_query_list(qs string, as_list []string) Value {
	res := new_dict()
	if qs == '' {
		return res
	}
	for name_value in qs.split('&') {
		name, eq, val := partition(name_value, '=')
		if eq != '' {
			key := unquote(name.replace('+', ' '))
			dec := unquote(val.replace('+', ' '))
			if key in as_list {
				if res.has(key) {
					res.get(key).push(dec)
				} else {
					res.set(key, [dec])
				}
			} else if !res.has(key) {
				res.set(key, dec)
			}
		}
	}
	return res
}

pub fn build_query(params Value) string {
	mut parts := []string{}
	for name, val in params.items() {
		parts << '${quote(name)}=${quote(val.str())}'
	}
	return parts.join('&')
}
