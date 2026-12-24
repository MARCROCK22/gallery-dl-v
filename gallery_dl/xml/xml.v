// What gallery-dl uses of Python's xml.etree.ElementTree.
//
// The parser gives the elements, and for a malformed document the message and the position, that
// ElementTree gives with expat 2.4.7, of whose source (Copyright (c) 1997-2022 the Expat
// maintainers, MIT license) it is a port. Like ElementTree it reads no external entities.
module xml

import gallery_dl.value

// Element is an XML element. Names with a namespace are '{uri}name'. `text` is what follows the
// start tag and `tail` what follows the end tag, up to the next tag; there may be none.
@[heap]
pub struct Element {
pub mut:
	tag      string
	text     ?string
	tail     ?string
	attrib   map[string]string
	children []&Element
}

// get is the value of an attribute.
pub fn (e &Element) get(name string, default ...string) ?string {
	return e.attrib[name] or { default[0] or { return none } }
}

// len is the number of children.
pub fn (e &Element) len() int {
	return e.children.len
}

// idx is a child; a negative index counts from the end.
pub fn (e &Element) idx(i int) !&Element {
	n := if i < 0 { i + e.children.len } else { i }
	if n < 0 || n >= e.children.len {
		return value.new_error('IndexError', 'child index out of range')
	}
	return e.children[n]
}

// iter is the element and all those in it with the given tag, in document order.
pub fn (e &Element) iter(tag ...string) []&Element {
	mut found := []&Element{}
	e.collect(tag[0] or { '*' }, mut found)
	return found
}

fn (e &Element) collect(tag string, mut found []&Element) {
	if tag == '*' || e.tag == tag {
		found << e
	}
	for child in e.children {
		child.collect(tag, mut found)
	}
}

// find is the first element that findall gives.
pub fn (e &Element) find(path string) ?&Element {
	return e.findall(path)[0] or { return none }
}

// findtext is the text of the first element that findall gives, which is '' when it has none.
pub fn (e &Element) findtext(path string, default ...string) ?string {
	found := e.find(path) or { return default[0] or { return none } }
	return found.text or { '' }
}

// findall is the elements at a path like 'a/b' or './/a', of tags, '*' and '.'. '{*}a' is an `a` of
// any namespace, and '{uri}*' all of one. No extractor needs the rest of ElementTree's syntax.
pub fn (e &Element) findall(path string) []&Element {
	if path.starts_with('/') {
		panic('SyntaxError: cannot use absolute path on element')
	}
	mut found := [e]
	mut rest := if path.ends_with('/') { path + '*' } else { path }
	for rest != '' {
		below := rest.starts_with('//')
		rest = rest.trim_left('/')
		// a namespace may have slashes
		start := if rest.starts_with('{') { rest.index_u8(`}`) + 1 } else { 0 }
		length := rest[start..].index_u8(`/`)
		step := if length < 0 { rest } else { rest[..start + length] }
		rest = rest[step.len..]
		if step in ['', '..'] || step[start..].contains_any('[]()@!=\'" \t') || (below && step == '.') {
			panic('SyntaxError: invalid path')
		}
		if step == '.' {
			continue
		}
		mut next := []&Element{}
		for element in found {
			candidates := if below { element.iter()[1..] } else { element.children }
			next << candidates.filter(it.has_tag(step))
		}
		found = next.clone()
	}
	return if path == '' { []&Element{} } else { found }
}

fn (e &Element) has_tag(pattern string) bool {
	if pattern in ['*', '{*}*', e.tag] {
		return true
	}
	if pattern.starts_with('{*}') {
		return e.tag == pattern[3..] || e.tag.ends_with(pattern[2..])
	}
	if pattern == '{}*' {
		return !e.tag.starts_with('{')
	}
	return pattern.ends_with('}*') && e.tag.starts_with(pattern[..pattern.len - 1])
}
