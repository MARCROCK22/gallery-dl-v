module xml

import strings
import gallery_dl.value

// The parser: expat's xmlparse.c with namespaces, and ElementTree's TreeBuilder.

const xml_namespace = 'http://www.w3.org/XML/1998/namespace'
const xmlns_namespace = 'http://www.w3.org/2000/xmlns/'

const invalid_token = 'not well-formed (invalid token)'
const unclosed_token = 'unclosed token'
const no_element = 'no element found'
const undefined_entity = 'undefined entity'
const asynchronous_entity = 'asynchronous entity'

const predefined = {
	'lt':   '<'
	'amp':  '&'
	'gt':   '>'
	'quot': '"'
	'apos': "'"
}

// Tag is an open element.
struct Tag {
	name    string
	element &Element
mut:
	hidden []Binding // what its namespace declarations replaced
}

struct Binding {
	prefix string
	uri    ?string
}

@[heap]
struct Entity {
	text     ?string // none for an external entity
	notation bool
mut:
	open bool // it is being read
}

struct DefaultAttribute {
	name  string
	value ?string
	cdata bool
}

struct Parser {
	doc string
mut:
	event int // the position for an error
	// the current token of the prolog
	tok  Token
	from int
	to   int
	// the document type
	standalone      bool
	has_param_refs  bool // there may be declarations that are not known
	keep_processing bool = true // of declarations
	entities        map[string]&Entity
	defaults        map[string][]DefaultAttribute
	// the bytes of the document and of its entities
	direct   i64
	indirect i64
	// the tree
	prefixes map[string]string // '' is that of the default namespace
	tags     []Tag
	root     &Element = unsafe { nil }
	last     &Element = unsafe { nil } // the element that began or ended last
	ended    bool // and which of the two
	text     strings.Builder
}

// fromstring parses a document and returns its root. A malformed one is a ParseError, which is a
// SyntaxError in Python.
pub fn fromstring(text string) !&Element {
	mut p := Parser{
		doc:      text
		prefixes: {
			'xml': xml_namespace
		}
		text:     strings.new_builder(256)
	}
	p.prolog()!
	p.content(text, p.from, true)!
	return p.root
}

// fail is a ParseError at the current position.
fn (p &Parser) fail(message string) IError {
	return p.fail_at(p.event, message)
}

// fail_at gives the line and column of a position; '\r\n' is one line break.
fn (p &Parser) fail_at(position int, message string) IError {
	mut line, mut column := 1, 0
	for i in 0 .. position {
		c := p.doc[i]
		if c == `\n` && i > 0 && p.doc[i - 1] == `\r` {
			continue
		}
		if c in [`\r`, `\n`] {
			line++
			column = 0
		} else if c & 0xc0 != 0x80 {
			column++
		}
	}
	return value.new_error('ParseError', '${message}: line ${line}, column ${column}')
}

// undefined is the error of ElementTree's own, for an entity whose declaration was not read.
fn (p &Parser) undefined(name string) IError {
	reference := '&${name};'
	return p.fail('${undefined_entity} ${if reference.len > 100 {
		reference[..100]
	} else {
		reference
	}}')
}

// count fails for entities that make a document much bigger.
fn (mut p Parser) count(direct bool, size int) ! {
	if direct {
		p.direct += size
	} else {
		p.indirect += size
	}
	output := p.direct + p.indirect
	if output >= 8 * 1024 * 1024 && p.direct > 0 && f32(output) / f32(p.direct) > 100 {
		return p.fail('limit on input amplification factor (from DTD and entities) breached')
	}
}

// content parses the content of the document from its root on, or that of an entity.
fn (mut p Parser) content(s string, start int, main bool) ! {
	level := p.tags.len
	mut from := start
	for {
		if main {
			p.event = from
		}
		mut attributes := []Attribute{}
		tok, to := content_token(s, from, mut attributes)
		if tok !in [.end, .invalid, .partial] {
			p.count(main, to - from)!
		}
		mut next := to
		match tok {
			.end, .trailing_cr, .trailing_rsqb {
				if tok == .trailing_rsqb && main {
					p.event = to
				}
				if main {
					return p.fail(no_element)
				}
				if p.tags.len != level {
					return p.fail(asynchronous_entity)
				}
				p.text.write_string(if tok == .trailing_cr { '\n' } else { s[from..to] })
				return
			}
			.invalid {
				if main {
					p.event = to
				}
				return p.fail(invalid_token)
			}
			.partial {
				return p.fail(unclosed_token)
			}
			.entity_ref {
				p.reference(s[from + 1..to - 1])!
			}
			.char_ref {
				number := char_ref_number(s[from..to])
				if number < 0 {
					return p.fail('reference to invalid character number')
				}
				p.text.write_rune(rune(number))
			}
			.start_tag, .empty_tag {
				p.start(s, from + 1, attributes, main)!
				if tok == .empty_tag {
					p.end()
				}
			}
			.end_tag {
				if p.tags.len == level {
					return p.fail(asynchronous_entity)
				}
				name := s[from + 2..to]
				open := p.tags.last().name
				if !name.starts_with(open) || (!is_space(name[open.len]) && name[open.len] != `>`) {
					if main {
						p.event = from + 2
					}
					return p.fail('mismatched tag')
				}
				p.end()
			}
			.xml_decl {
				return p.fail('XML or text declaration not at start of entity')
			}
			.newline {
				p.text.write_u8(`\n`)
			}
			.cdata_open {
				next = p.cdata(s, to, main)!
			}
			.data {
				p.text.write_string(s[from..to])
			}
			else {}
		}
		if p.tags.len == 0 {
			return p.epilog(next)
		}
		from = next
	}
}

// cdata reads a CDATA section and returns its end.
fn (mut p Parser) cdata(s string, start int, main bool) !int {
	mut from := start
	for {
		if main {
			p.event = from
		}
		tok, to := cdata_token(s, from)
		if tok !in [.end, .invalid, .partial] {
			p.count(main, to - from)!
		}
		match tok {
			.cdata_close {
				return to
			}
			.newline {
				p.text.write_u8(`\n`)
			}
			.data {
				p.text.write_string(s[from..to])
			}
			.invalid {
				if main {
					p.event = to
				}
				return p.fail(invalid_token)
			}
			else {
				return p.fail('unclosed CDATA section')
			}
		}
		from = to
	}
	return from
}

// epilog is what follows the root.
fn (mut p Parser) epilog(start int) ! {
	mut from := start
	for {
		p.event = from
		tok, to := prolog_token(p.doc, from)
		match tok {
			.end {
				return
			}
			.space, .pi, .comment {}
			.invalid {
				p.event = to
				return p.fail(invalid_token)
			}
			.partial {
				return p.fail(unclosed_token)
			}
			else {
				return p.fail('junk after document element')
			}
		}
		from = to
	}
}

// reference puts an entity in the content.
fn (mut p Parser) reference(name string) ! {
	if ch := predefined[name] {
		p.indirect++
		p.text.write_string(ch)
		return
	}
	mut entity := p.entities[name] or {
		return if p.knows_all() { p.fail(undefined_entity) } else { p.undefined(name) }
	}
	if entity.open {
		return p.fail('recursive entity reference')
	}
	if entity.notation {
		return p.fail('reference to binary entity')
	}
	text := entity.text or { return p.undefined(name) }
	entity.open = true
	p.content(text, 0, false)!
	entity.open = false
}

// knows_all tells whether an entity without a declaration is an error.
fn (p &Parser) knows_all() bool {
	return !p.has_param_refs || p.standalone
}

// start begins an element. `name_start` is the position after the '<'.
fn (mut p Parser) start(s string, name_start int, attributes []Attribute, main bool) ! {
	mut name_end := skip_name(s, name_start)
	if s[name_end] == `:` {
		name_end = skip_name(s, name_end + 1)
	}
	name := s[name_start..name_end]
	mut element := &Element{}
	mut tag := Tag{
		name:    name
		element: element
	}
	defaults := p.defaults[name]
	mut found := map[string]string{}
	mut seen := map[string]bool{}
	for a in attributes {
		attribute := s[a.name..a.name_end]
		if attribute in seen {
			if main {
				p.event = a.name
			}
			return p.fail('duplicate attribute')
		}
		seen[attribute] = true
		mut cdata := true
		for d in defaults {
			if d.name == attribute {
				cdata = d.cdata
				break
			}
		}
		val := p.attribute_value(s[a.value..a.value_end], a.value, main, cdata)!
		if !p.declares_namespace(attribute, val, mut tag)! {
			found[attribute] = val
		}
	}
	for d in defaults {
		if d.name !in seen {
			if val := d.value {
				if !p.declares_namespace(d.name, val, mut tag)! {
					found[d.name] = val
				}
			}
		}
	}
	for attribute, val in found {
		// attributes without a prefix are not in the default namespace
		full := if attribute.contains(':') { p.expand(attribute)! } else { attribute }
		if full in element.attrib {
			return p.fail('duplicate attribute')
		}
		element.attrib[full] = val
	}
	element.tag = p.expand(name)!

	p.flush()
	if p.tags.len > 0 {
		mut parent := p.tags.last().element
		parent.children << element
	} else {
		p.root = element
	}
	p.last = element
	p.ended = false
	p.tags << tag
}

// end ends the element that began last.
fn (mut p Parser) end() {
	p.flush()
	tag := p.tags.pop()
	p.last = tag.element
	p.ended = true
	for b in tag.hidden.reverse() {
		if uri := b.uri {
			p.prefixes[b.prefix] = uri
		} else {
			p.prefixes.delete(b.prefix)
		}
	}
}

// flush gives the characters since the last tag to the element they belong to.
fn (mut p Parser) flush() {
	if p.text.len == 0 {
		return
	}
	text := p.text.str()
	if p.ended {
		p.last.tail = text
	} else {
		p.last.text = text
	}
}

// expand puts the namespace into a name.
fn (p &Parser) expand(name string) !string {
	prefix := if name.contains(':') { name.all_before(':') } else { '' }
	uri := p.prefixes[prefix] or {
		if prefix == '' {
			return name
		}
		return p.fail('unbound prefix')
	}
	return '{${uri}}${name.all_after(':')}'
}

// declares_namespace is false for an attribute that is not a namespace declaration.
fn (mut p Parser) declares_namespace(attribute string, uri string, mut tag Tag) !bool {
	if attribute != 'xmlns' && !attribute.starts_with('xmlns:') {
		return false
	}
	prefix := if attribute == 'xmlns' { '' } else { attribute[6..] }
	if uri == '' && prefix != '' {
		return p.fail('must not undeclare prefix')
	}
	if prefix == 'xmlns' {
		return p.fail('reserved prefix (xmlns) must not be declared or undeclared')
	}
	if uri.contains('}') {
		return p.fail(syntax_error)
	}
	if (prefix == 'xml') != (uri == xml_namespace) {
		return p.fail(if prefix == 'xml' {
			'reserved prefix (xml) must not be undeclared or bound to another namespace name'
		} else {
			reserved_namespace
		})
	}
	if uri == xmlns_namespace {
		return p.fail(reserved_namespace)
	}
	tag.hidden << Binding{
		prefix: prefix
		uri:    if old := p.prefixes[prefix] { ?string(old) } else { ?string(none) }
	}
	if uri == '' {
		p.prefixes.delete('')
	} else {
		p.prefixes[prefix] = uri
	}
	return true
}

const reserved_namespace = 'prefix must not be bound to one of the reserved namespace names'

// attribute_value normalizes a value, which begins at `start` in the document, or in an entity.
// Only that of an attribute with a type other than CDATA has its spaces collapsed.
fn (mut p Parser) attribute_value(s string, start int, main bool, cdata bool) !string {
	mut out := strings.new_builder(s.len)
	p.append_value(mut out, s, start, main, cdata)!
	if !cdata && out.len > 0 && out.last() == ` ` {
		out.go_back(1)
	}
	return out.str()
}

fn (mut p Parser) append_value(mut out strings.Builder, s string, start int, main bool, cdata bool) ! {
	mut from := 0
	for {
		tok, to := attribute_token(s, from)
		if !main && tok !in [.end, .invalid, .partial] {
			p.count(false, to - from)!
		}
		position := if main { start + from } else { p.event }
		match tok {
			.end {
				return
			}
			.data {
				out.write_string(s[from..to])
			}
			.space, .newline {
				if cdata || (out.len > 0 && out.last() != ` `) {
					out.write_u8(` `)
				}
			}
			.char_ref {
				number := char_ref_number(s[from..to])
				if number < 0 {
					return p.fail_at(position, 'reference to invalid character number')
				}
				if number != 0x20 || cdata || (out.len > 0 && out.last() != ` `) {
					out.write_rune(rune(number))
				}
			}
			.entity_ref {
				name := s[from + 1..to - 1]
				if ch := predefined[name] {
					p.indirect++
					out.write_string(ch)
				} else if mut entity := p.entities[name] {
					if entity.open {
						return p.fail_at(position, 'recursive entity reference')
					}
					if entity.notation {
						return p.fail_at(position, 'reference to binary entity')
					}
					text := entity.text or {
						return p.fail_at(position, 'reference to external entity in attribute')
					}
					entity.open = true
					p.append_value(mut out, text, 0, false, cdata)!
					entity.open = false
				} else if p.knows_all() {
					return p.fail(undefined_entity)
				}
			}
			.invalid {
				return p.fail_at(if main { start + to } else { p.event }, invalid_token)
			}
			else {
				return p.fail_at(position, invalid_token)
			}
		}
		from = to
	}
}
