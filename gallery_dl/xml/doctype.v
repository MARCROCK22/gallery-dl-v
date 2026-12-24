module xml

import strings

// The XML declaration and the document type: doProlog of expat's xmlparse.c with the grammar of
// xmlrole.c. The external subset and parameter entities are not read, as ElementTree does not ask
// for them.

const syntax_error = 'syntax error'

// advance goes to the next token.
fn (mut p Parser) advance() ! {
	p.from = p.to
	p.event = p.from
	p.tok, p.to = prolog_token(p.doc, p.from)
	match p.tok {
		.invalid {
			p.event = p.to
			return p.fail(invalid_token)
		}
		.partial {
			return p.fail(unclosed_token)
		}
		.end {
			return p.fail(no_element)
		}
		.instance_start {}
		else {
			p.count(true, p.to - p.from)!
		}
	}
}

// next is the next token that is not white space.
fn (mut p Parser) next() !Token {
	p.advance()!
	for p.tok == .space {
		p.advance()!
	}
	return p.tok
}

// expect is for a token that has to be there.
fn (mut p Parser) expect(allowed ...Token) ! {
	if p.next()! !in allowed {
		return p.unexpected()
	}
}

fn (p &Parser) token_text() string {
	return p.doc[p.from..p.to]
}

fn (p &Parser) unexpected() IError {
	return p.fail(match p.tok {
		.param_ref { 'illegal parameter entity reference' }
		.xml_decl { 'XML or text declaration not at start of entity' }
		else { syntax_error }
	})
}

// prolog reads up to the root.
fn (mut p Parser) prolog() ! {
	if p.doc.starts_with('\xef\xbb\xbf') {
		p.to = 3
	}
	mut first := true
	mut has_doctype := false
	for {
		p.advance()!
		match p.tok {
			.instance_start {
				return
			}
			.space, .pi, .comment {}
			.xml_decl {
				if !first {
					return p.unexpected()
				}
				p.xml_declaration()!
			}
			.decl_open {
				if has_doctype || p.token_text() != '<!DOCTYPE' {
					return p.unexpected()
				}
				has_doctype = true
				p.doctype()!
			}
			else {
				return p.unexpected()
			}
		}
		first = false
	}
}

// PseudoAttribute is one of the XML declaration.
struct PseudoAttribute {
	name      string
	position  int
	value     string
	value_pos int
}

// xml_declaration: a string has no encoding, so that of the declaration is not used.
fn (mut p Parser) xml_declaration() ! {
	end := p.to - 2
	mut pos := p.from + 5
	mut attribute := PseudoAttribute{}
	mut found := false
	attribute, pos, found = p.pseudo_attribute(pos, end)!
	if !found {
		return p.bad_declaration(pos)
	}
	if attribute.name != 'version' {
		return p.bad_declaration(attribute.position)
	}
	attribute, pos, found = p.pseudo_attribute(pos, end)!
	if !found {
		return
	}
	if attribute.name == 'encoding' {
		if attribute.value == '' || !attribute.value[0].is_letter() {
			return p.bad_declaration(attribute.value_pos)
		}
		attribute, pos, found = p.pseudo_attribute(pos, end)!
		if !found {
			return
		}
	}
	if attribute.name != 'standalone' {
		return p.bad_declaration(attribute.position)
	}
	if attribute.value !in ['yes', 'no'] {
		return p.bad_declaration(attribute.value_pos)
	}
	pos = skip_space(p.doc, pos)
	if pos != end {
		return p.bad_declaration(pos)
	}
	p.standalone = attribute.value == 'yes'
}

fn (p &Parser) bad_declaration(position int) IError {
	return p.fail_at(position, 'XML declaration not well-formed')
}

// pseudo_attribute also returns the position after the attribute, and whether there is one.
fn (p &Parser) pseudo_attribute(start int, end int) !(PseudoAttribute, int, bool) {
	s := p.doc[..end]
	if start == end {
		return PseudoAttribute{}, start, false
	}
	if !is_space(s[start]) {
		return p.bad_declaration(start)
	}
	position := skip_space(s, start)
	if position == end {
		return PseudoAttribute{}, start, false
	}
	mut i := position
	for i < end && s[i] < 0x80 && s[i] != `=` && !is_space(s[i]) {
		i++
	}
	name := s[position..i]
	i = skip_space(s, i)
	if i == end || s[i] != `=` || name == '' {
		return p.bad_declaration(i)
	}
	i = skip_space(s, i + 1)
	if i == end || s[i] !in [`"`, `'`] {
		return p.bad_declaration(i)
	}
	quote := s[i]
	value_pos := i + 1
	i++
	for i < end && (s[i].is_alnum() || s[i] in [`.`, `-`, `_`]) {
		i++
	}
	if i == end || s[i] != quote {
		return p.bad_declaration(i)
	}
	return PseudoAttribute{name, position, s[value_pos..i], value_pos}, i + 1, true
}

fn (mut p Parser) doctype() ! {
	p.expect(.name, .prefixed_name)!
	mut tok := p.next()!
	if tok == .name {
		p.external_id()!
		p.has_param_refs = true
		tok = p.next()!
	}
	if tok == .open_bracket {
		p.internal_subset()!
		tok = p.next()!
	}
	if tok != .decl_close {
		return p.unexpected()
	}
}

// external_id is SYSTEM or PUBLIC with its literals. The token is the first of them.
fn (mut p Parser) external_id() ! {
	match p.token_text() {
		'SYSTEM' {}
		'PUBLIC' { p.public_id()! }
		else { return p.unexpected() }
	}
	p.expect(.literal)!
}

fn (mut p Parser) public_id() ! {
	p.expect(.literal)!
	for i in p.from + 1 .. p.to - 1 {
		c := p.doc[i]
		if !c.is_alnum() && c !in " \r\n-_.:'()+,/=?;!*#@$%".bytes() {
			return p.fail_at(i, 'illegal character(s) in public id')
		}
	}
}

fn (mut p Parser) internal_subset() ! {
	for {
		match p.next()! {
			.pi, .comment {}
			.param_ref {
				p.has_param_refs = true
				p.keep_processing = p.standalone
			}
			.close_bracket {
				return
			}
			.decl_open {
				match p.token_text()[2..] {
					'ENTITY' { p.entity_declaration()! }
					'ATTLIST' { p.attribute_list()! }
					'ELEMENT' { p.element_declaration()! }
					'NOTATION' { p.notation_declaration()! }
					else { return p.unexpected() }
				}
			}
			else {
				return p.unexpected()
			}
		}
	}
}

fn (mut p Parser) entity_declaration() ! {
	mut tok := p.next()!
	param := tok == .percent
	if param {
		tok = p.next()!
	}
	if tok != .name {
		return p.unexpected()
	}
	name := p.token_text()
	mut text := ?string(none)
	mut notation := false
	match p.next()! {
		.literal {
			if p.keep_processing {
				text = p.entity_value()!
			}
			tok = p.next()!
		}
		.name {
			p.external_id()!
			tok = p.next()!
			if tok == .name && !param && p.token_text() == 'NDATA' {
				p.expect(.name)!
				notation = true
				tok = p.next()!
			}
		}
		else {
			return p.unexpected()
		}
	}
	if tok != .decl_close {
		return p.unexpected()
	}
	// the first declaration counts
	if !param && p.keep_processing && name !in predefined && name !in p.entities {
		p.entities[name] = &Entity{
			text:     text
			notation: notation
		}
	}
}

// entity_value is the text of the literal, in which only the character references are replaced.
fn (mut p Parser) entity_value() !string {
	s := p.doc[p.from + 1..p.to - 1]
	start := p.from + 1
	mut out := strings.new_builder(s.len)
	mut from := 0
	for {
		tok, to := entity_value_token(s, from)
		match tok {
			.end {
				break
			}
			.entity_ref, .data {
				out.write_string(s[from..to])
			}
			.newline {
				out.write_u8(`\n`)
			}
			.char_ref {
				number := char_ref_number(s[from..to])
				if number < 0 {
					return p.fail_at(start + from, 'reference to invalid character number')
				}
				out.write_rune(rune(number))
			}
			.param_ref {
				return p.fail_at(start + from, 'illegal parameter entity reference')
			}
			.invalid {
				return p.fail_at(start + to, invalid_token)
			}
			else {
				return p.fail_at(start + from, invalid_token)
			}
		}
		from = to
	}
	return out.str()
}

fn (mut p Parser) attribute_list() ! {
	p.expect(.name, .prefixed_name)!
	element := p.token_text()
	for {
		tok := p.next()!
		if tok == .decl_close {
			return
		}
		if tok !in [.name, .prefixed_name] {
			return p.unexpected()
		}
		name := p.token_text()
		typ := p.attribute_type()!
		mut val := ?string(none)
		if p.next()! == .pound_name {
			match p.token_text() {
				'#IMPLIED', '#REQUIRED' {
					p.define(element, name, typ, none)
					continue
				}
				'#FIXED' {
					p.expect(.literal)!
				}
				else {
					return p.unexpected()
				}
			}
		} else if p.tok != .literal {
			return p.unexpected()
		}
		if p.keep_processing {
			start := p.from + 1
			val = p.attribute_value(p.doc[start..p.to - 1], start, true, typ == 'CDATA')!
			p.define(element, name, typ, val)
		}
	}
}

fn (mut p Parser) attribute_type() !string {
	tok := p.next()!
	typ := p.token_text()
	if tok == .open_paren {
		p.alternatives(.nmtoken, .name, .prefixed_name)!
	} else if tok == .name && typ == 'NOTATION' {
		p.expect(.open_paren)!
		p.alternatives(.name)!
	} else if tok != .name || typ !in ['CDATA', 'ID', 'IDREF', 'IDREFS', 'ENTITY', 'ENTITIES',
		'NMTOKEN', 'NMTOKENS'] {
		return p.unexpected()
	}
	return typ
}

// alternatives are the values of an enumeration, up to the parenthesis.
fn (mut p Parser) alternatives(allowed ...Token) ! {
	for {
		p.expect(...allowed)!
		p.expect(.close_paren, .or_)!
		if p.tok == .close_paren {
			return
		}
	}
}

fn (mut p Parser) define(element string, name string, typ string, val ?string) {
	if !p.keep_processing {
		return
	}
	mut list := p.defaults[element]
	if (val != none || typ == 'ID') && list.any(it.name == name) {
		return
	}
	list << DefaultAttribute{
		name:  name
		value: val
		cdata: typ == 'CDATA'
	}
	p.defaults[element] = list
}

// element_declaration only checks the syntax.
fn (mut p Parser) element_declaration() ! {
	p.expect(.name, .prefixed_name)!
	tok := p.next()!
	if tok == .open_paren {
		p.content_model()!
	} else if tok != .name || p.token_text() !in ['EMPTY', 'ANY'] {
		return p.unexpected()
	}
	p.expect(.decl_close)!
}

fn (mut p Parser) content_model() ! {
	// of the open groups, the one that both sides have: ',' or '|'
	mut separators := [Token.end]
	if p.next()! == .pound_name {
		if p.token_text() != '#PCDATA' {
			return p.unexpected()
		}
		p.expect(.close_paren, .close_paren_asterisk, .or_)!
		for p.tok == .or_ {
			p.expect(.name, .prefixed_name)!
			p.expect(.close_paren_asterisk, .or_)!
		}
		return
	}
	for {
		match p.tok {
			.open_paren {
				separators << .end
				p.next()!
				continue
			}
			.name, .prefixed_name, .name_question, .name_asterisk, .name_plus {}
			else {
				return p.unexpected()
			}
		}
		for {
			tok := p.next()!
			if tok in [.comma, .or_] {
				if separators.last() !in [.end, tok] {
					return p.unexpected()
				}
				separators[separators.len - 1] = tok
				break
			}
			if tok !in [.close_paren, .close_paren_question, .close_paren_asterisk, .close_paren_plus] {
				return p.unexpected()
			}
			separators.pop()
			if separators.len == 0 {
				return
			}
		}
		p.next()!
	}
}

fn (mut p Parser) notation_declaration() ! {
	p.expect(.name)!
	p.expect(.name)!
	if p.token_text() == 'PUBLIC' {
		p.public_id()!
		p.expect(.literal, .decl_close)!
		if p.tok == .decl_close {
			return
		}
	} else {
		p.external_id()!
	}
	p.expect(.decl_close)!
}
