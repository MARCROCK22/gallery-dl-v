module xml

// The tokens of expat's xmltok_impl.c. A function gets the text and a position in it, and returns
// the token with the position of its end; that of `.invalid` is where the bad character is.

enum Token {
	end     // of the text
	invalid // a character that cannot be there
	partial // the text ends too soon
	trailing_cr
	trailing_rsqb
	data // characters
	newline
	space // white space of a markup declaration, or in an attribute
	entity_ref
	char_ref
	param_ref // %name;
	comment
	pi
	xml_decl
	cdata_open
	cdata_close
	start_tag
	empty_tag
	end_tag
	instance_start // of the document element
	decl_open      // <!NAME
	decl_close     // >
	cond_open      // <![
	cond_close     // ]]>
	open_bracket
	close_bracket
	open_paren
	close_paren
	close_paren_question
	close_paren_asterisk
	close_paren_plus
	comma
	or_
	percent
	pound_name // #NAME
	literal    // in quotes
	name
	prefixed_name
	nmtoken // a name that begins with a digit, for example
	name_question
	name_asterisk
	name_plus
}

// Attribute is where the name and the value of one are.
struct Attribute {
	name      int
	name_end  int
	value     int
	value_end int
}

fn is_space(c u8) bool {
	return c in [` `, `\t`, `\r`, `\n`]
}

fn skip_space(s string, start int) int {
	mut i := start
	for i < s.len && is_space(s[i]) {
		i++
	}
	return i
}

// decode returns the character at a position and the number of its bytes, 0 if it is not UTF-8.
fn decode(s string, i int) (int, int) {
	c := int(s[i])
	size, low, mut code := match true {
		c < 0x80 { 1, 0, c }
		c >= 0xc2 && c < 0xe0 { 2, 0x80, c & 0x1f }
		c >= 0xe0 && c < 0xf0 { 3, 0x800, c & 0x0f }
		c >= 0xf0 && c < 0xf5 { 4, 0x10000, c & 0x07 }
		else { 0, 0, 0 }
	}
	if size == 0 || i + size > s.len {
		return 0, 0
	}
	for j in 1 .. size {
		if s[i + j] & 0xc0 != 0x80 {
			return 0, 0
		}
		code = code * 64 + (s[i + j] & 0x3f)
	}
	return if code < low || code > 0x10ffff || (code >= 0xd800 && code < 0xe000) {
		0, 0
	} else {
		code, size
	}
}

// char_len is the number of bytes of the character at a position, or 0 if XML does not allow it.
fn char_len(s string, i int) int {
	c := s[i]
	if c < 0x80 {
		return if c >= 0x20 || is_space(c) { 1 } else { 0 }
	}
	code, size := decode(s, i)
	return if code in [0xfffe, 0xffff] { 0 } else { size }
}

// start_len is the number of bytes of the character at a position if a name can begin with it, or
// else 0; name_len is it for a character of a name. Neither is for the colon.
fn start_len(s string, i int) int {
	c := s[i]
	if c < 0x80 {
		return if c.is_letter() || c == `_` { 1 } else { 0 }
	}
	code, size := decode(s, i)
	return if in_ranges(name_start_ranges, code) { size } else { 0 }
}

fn name_len(s string, i int) int {
	c := s[i]
	if c < 0x80 {
		return if c.is_letter() || c.is_digit() || c in [`_`, `-`, `.`] { 1 } else { 0 }
	}
	code, size := decode(s, i)
	return if in_ranges(name_ranges, code) { size } else { 0 }
}

fn in_ranges(ranges []u16, code int) bool {
	mut low, mut high := 0, ranges.len / 2
	for low < high {
		middle := (low + high) / 2
		if code > ranges[middle * 2 + 1] {
			low = middle + 1
		} else if code < ranges[middle * 2] {
			high = middle
		} else {
			return true
		}
	}
	return false
}

// skip_name is the end of the characters of a name.
fn skip_name(s string, start int) int {
	mut i := start
	for i < s.len {
		size := name_len(s, i)
		if size == 0 {
			break
		}
		i += size
	}
	return i
}

// scan_name is for a name without a colon that something has to follow.
fn scan_name(s string, start int) (Token, int) {
	if start >= s.len {
		return .partial, start
	}
	size := start_len(s, start)
	if size == 0 {
		return .invalid, start
	}
	end := skip_name(s, start + size)
	return if end >= s.len { Token.partial, start } else { Token.name, end }
}

fn scan_qualified_name(s string, start int) (Token, int) {
	mut tok, mut end := scan_name(s, start)
	if tok == .name && s[end] == `:` {
		tok, end = scan_name(s, end + 1)
		if tok == .name && s[end] == `:` {
			return .invalid, end
		}
	}
	return tok, end
}

// scan_comment begins after '<!-'.
fn scan_comment(s string, start int) (Token, int) {
	mut i := start
	if i < s.len && s[i] != `-` {
		return .invalid, i
	}
	i++
	for i < s.len {
		size := char_len(s, i)
		if size == 0 {
			return .invalid, i
		}
		i += size
		if s[i - size] == `-` && i < s.len && s[i] == `-` {
			i++
			if i >= s.len {
				break
			}
			return if s[i] == `>` { Token.comment, i + 1 } else { Token.invalid, i }
		}
	}
	return .partial, start
}

// scan_pi begins after '<?'.
fn scan_pi(s string, start int) (Token, int) {
	tok, end := scan_name(s, start)
	if tok != .name {
		return tok, end
	}
	target := s[start..end]
	if (!is_space(s[end]) && s[end] != `?`) || (target.to_lower() == 'xml' && target != 'xml') {
		return .invalid, end
	}
	found := if target == 'xml' { Token.xml_decl } else { Token.pi }
	mut i := end
	for i < s.len {
		size := char_len(s, i)
		if size == 0 {
			return .invalid, i
		}
		i += size
		if s[i - size] == `?` && i < s.len {
			if s[i] == `>` {
				return found, i + 1
			}
			if i == end + 1 {
				return .invalid, i
			}
		}
	}
	return .partial, start
}

// scan_ref begins after '&'.
fn scan_ref(s string, start int) (Token, int) {
	if start < s.len && s[start] == `#` {
		return scan_char_ref(s, start + 1)
	}
	tok, end := scan_name(s, start)
	if tok != .name {
		return tok, end
	}
	return if s[end] == `;` { Token.entity_ref, end + 1 } else { Token.invalid, end }
}

fn scan_char_ref(s string, start int) (Token, int) {
	hex := start < s.len && s[start] == `x`
	first := if hex { start + 1 } else { start }
	for i := first; i < s.len; i++ {
		if s[i] == `;` && i > first {
			return .char_ref, i + 1
		}
		if !s[i].is_digit() && !(hex && s[i].is_hex_digit()) {
			return .invalid, i
		}
	}
	return .partial, start
}

// scan_end_tag begins after '</'.
fn scan_end_tag(s string, start int) (Token, int) {
	mut tok, mut end := scan_name(s, start)
	for tok == .name && s[end] == `:` {
		// the name has to be that of the start tag anyway
		end = skip_name(s, end + 1)
		if end >= s.len {
			tok = .partial
		}
	}
	if tok != .name {
		return tok, end
	}
	end = skip_space(s, end)
	if end >= s.len {
		return .partial, start
	}
	return if s[end] == `>` { Token.end_tag, end + 1 } else { Token.invalid, end }
}

// scan_start_tag begins after '<'.
fn scan_start_tag(s string, start int, mut attributes []Attribute) (Token, int) {
	mut tok, mut i := scan_qualified_name(s, start)
	if tok != .name {
		return tok, i
	}
	for {
		spaced := is_space(s[i])
		i = skip_space(s, i)
		if i >= s.len {
			break
		}
		if s[i] == `>` {
			return .start_tag, i + 1
		}
		if s[i] == `/` {
			if i + 1 >= s.len {
				break
			}
			return if s[i + 1] == `>` { Token.empty_tag, i + 2 } else { Token.invalid, i + 1 }
		}
		if !spaced {
			return .invalid, i
		}
		name := i
		tok, i = scan_qualified_name(s, name)
		if tok != .name {
			return tok, i
		}
		name_end := i
		i = skip_space(s, i)
		if i >= s.len {
			break
		}
		if s[i] != `=` {
			return .invalid, i
		}
		i = skip_space(s, i + 1)
		if i >= s.len {
			break
		}
		quote := s[i]
		if quote !in [`"`, `'`] {
			return .invalid, i
		}
		i++
		val := i
		for i < s.len && s[i] != quote {
			if s[i] == `&` {
				tok, i = scan_ref(s, i + 1)
				if tok in [.invalid, .partial] {
					return tok, i
				}
				continue
			}
			size := char_len(s, i)
			if size == 0 || s[i] == `<` {
				return .invalid, i
			}
			i += size
		}
		attributes << Attribute{name, name_end, val, i}
		i++
		if i >= s.len {
			break
		}
	}
	return .partial, start
}

// content_token is a token of an element's content, with the attributes of a start tag.
fn content_token(s string, start int, mut attributes []Attribute) (Token, int) {
	if start >= s.len {
		return .end, start
	}
	match s[start] {
		`<` {
			return scan_markup(s, start + 1, mut attributes)
		}
		`&` {
			return scan_ref(s, start + 1)
		}
		`\r` {
			return if start + 1 >= s.len { Token.trailing_cr, s.len } else { newline(s, start) }
		}
		`\n` {
			return newline(s, start)
		}
		else {}
	}
	mut i := start
	for i < s.len && s[i] !in [`<`, `&`, `\r`, `\n`] {
		if s[i] == `]` {
			if s[i..] in [']', ']]'] {
				if i == start {
					return .trailing_rsqb, s.len
				}
				break
			}
			if s[i + 1] == `]` && s[i + 2] == `>` {
				return .invalid, i + 2
			}
		}
		size := char_len(s, i)
		if size == 0 {
			if i == start {
				return .invalid, i
			}
			break
		}
		i += size
	}
	return .data, i
}

// newline is for a '\n', '\r' or '\r\n'.
fn newline(s string, start int) (Token, int) {
	pair := s[start] == `\r` && start + 1 < s.len && s[start + 1] == `\n`
	return .newline, start + if pair { 2 } else { 1 }
}

fn scan_markup(s string, start int, mut attributes []Attribute) (Token, int) {
	if start >= s.len {
		return .partial, start
	}
	match s[start] {
		`!` {
			i := start + 1
			if i >= s.len {
				return .partial, start
			}
			if s[i] == `-` {
				return scan_comment(s, i + 1)
			}
			if s[i] != `[` {
				return .invalid, i
			}
			if i + 7 > s.len {
				return .partial, start
			}
			for j, c in 'CDATA[' {
				if s[i + 1 + j] != c {
					return .invalid, i + 1 + j
				}
			}
			return .cdata_open, i + 7
		}
		`?` {
			return scan_pi(s, start + 1)
		}
		`/` {
			return scan_end_tag(s, start + 1)
		}
		else {
			return scan_start_tag(s, start, mut attributes)
		}
	}
}

fn cdata_token(s string, start int) (Token, int) {
	if start >= s.len {
		return .end, start
	}
	if s[start..] in [']', ']]', '\r'] {
		return .partial, start
	}
	if s[start..].starts_with(']]>') {
		return .cdata_close, start + 3
	}
	if s[start] in [`\r`, `\n`] {
		return newline(s, start)
	}
	mut i := start
	for i < s.len && s[i] !in [`\r`, `\n`] && (s[i] != `]` || i == start) {
		size := char_len(s, i)
		if size == 0 {
			if i == start {
				return .invalid, i
			}
			break
		}
		i += size
	}
	return .data, i
}

// attribute_token is a token of an attribute's value, which has been a token before. The '<' can be
// that of an entity.
fn attribute_token(s string, start int) (Token, int) {
	if start >= s.len {
		return .end, start
	}
	match s[start] {
		`&` { return scan_ref(s, start + 1) }
		`<` { return .invalid, start }
		`\r`, `\n` { return newline(s, start) }
		` `, `\t` { return .space, start + 1 }
		else {}
	}
	mut i := start
	for i < s.len && s[i] !in [`&`, `\r`, `\n`, ` `, `\t`] {
		if s[i] == `<` {
			return .invalid, i
		}
		i++
	}
	return .data, i
}

fn entity_value_token(s string, start int) (Token, int) {
	if start >= s.len {
		return .end, start
	}
	match s[start] {
		`&` {
			return scan_ref(s, start + 1)
		}
		`%` {
			tok, end := scan_percent(s, start + 1)
			return if tok == .percent { Token.invalid } else { tok }, end
		}
		`\r`, `\n` {
			return newline(s, start)
		}
		else {}
	}
	mut i := start
	for i < s.len && s[i] !in [`&`, `%`, `\r`, `\n`] {
		i++
	}
	return .data, i
}

// prolog_token is a token before and after the document element.
fn prolog_token(s string, start int) (Token, int) {
	if start >= s.len {
		return .end, start
	}
	i := start + 1
	next := if i < s.len { s[i] } else { u8(0) }
	match s[start] {
		`"`, `'` {
			return scan_literal(s, start)
		}
		`<` {
			if i >= s.len {
				return .partial, start
			}
			if next == `!` {
				return scan_declaration(s, i + 1)
			}
			if next == `?` {
				return scan_pi(s, i + 1)
			}
			return if next.is_letter() || next == `_` || next >= 0x80 {
				Token.instance_start, start
			} else {
				Token.invalid, i
			}
		}
		` `, `\t`, `\r`, `\n` {
			return .space, skip_space(s, i)
		}
		`%` {
			return scan_percent(s, i)
		}
		`,` {
			return .comma, i
		}
		`[` {
			return .open_bracket, i
		}
		`]` {
			if next == `]` {
				if i + 1 >= s.len {
					return .partial, start
				}
				if s[i + 1] == `>` {
					return .cond_close, i + 2
				}
			}
			return .close_bracket, i
		}
		`(` {
			return .open_paren, i
		}
		`)` {
			if i >= s.len {
				return .close_paren, i
			}
			return match next {
				`*` { Token.close_paren_asterisk, i + 1 }
				`?` { Token.close_paren_question, i + 1 }
				`+` { Token.close_paren_plus, i + 1 }
				` `, `\t`, `\r`, `\n`, `>`, `,`, `|`, `)` { Token.close_paren, i }
				else { Token.invalid, i }
			}
		}
		`|` {
			return .or_, i
		}
		`>` {
			return .decl_close, i
		}
		`#` {
			return scan_pound_name(s, i)
		}
		else {
			return scan_prolog_name(s, start)
		}
	}
}

fn scan_prolog_name(s string, start int) (Token, int) {
	mut tok := Token.name
	mut size := start_len(s, start)
	if size == 0 {
		tok = .nmtoken
		size = if s[start] == `:` { 1 } else { name_len(s, start) }
	}
	if size == 0 {
		return .invalid, start
	}
	mut i := start + size
	for {
		i = skip_name(s, i)
		if i >= s.len {
			break
		}
		match s[i] {
			`>`, `)`, `,`, `|`, `[`, `%`, ` `, `\t`, `\r`, `\n` {
				break
			}
			`:` {
				i++
				if tok == .name {
					if i >= s.len {
						return .partial, start
					}
					tok = if name_len(s, i) > 0 { Token.prefixed_name } else { Token.nmtoken }
				} else {
					tok = .nmtoken
				}
			}
			`+`, `*`, `?` {
				if tok == .nmtoken {
					return .invalid, i
				}
				return match s[i] {
					`+` { Token.name_plus, i + 1 }
					`*` { Token.name_asterisk, i + 1 }
					else { Token.name_question, i + 1 }
				}
			}
			else {
				return .invalid, i
			}
		}
	}
	return tok, i
}

fn scan_literal(s string, start int) (Token, int) {
	mut i := start + 1
	for i < s.len {
		size := char_len(s, i)
		if size == 0 {
			return .invalid, i
		}
		i += size
		if s[i - size] == s[start] {
			return if i >= s.len || is_space(s[i]) || s[i] in [`>`, `%`, `[`] {
				Token.literal, i
			} else {
				Token.invalid, i
			}
		}
	}
	return .partial, start
}

// scan_declaration begins after '<!'.
fn scan_declaration(s string, start int) (Token, int) {
	if start >= s.len {
		return .partial, start
	}
	if s[start] == `-` {
		return scan_comment(s, start + 1)
	}
	if s[start] == `[` {
		return .cond_open, start + 1
	}
	mut i := start
	for i < s.len && (s[i].is_letter() || s[i] == `_`) {
		i++
	}
	if i >= s.len {
		return .partial, start
	}
	if i > start && is_space(s[i]) {
		return .decl_open, i
	}
	if i > start && s[i] == `%` {
		if i + 1 >= s.len {
			return .partial, start
		}
		// don't allow <!ENTITY% foo "whatever">
		if !is_space(s[i + 1]) && s[i + 1] != `%` {
			return .decl_open, i
		}
	}
	return .invalid, i
}

// scan_percent begins after '%'.
fn scan_percent(s string, start int) (Token, int) {
	if start < s.len && (is_space(s[start]) || s[start] == `%`) {
		return .percent, start
	}
	tok, end := scan_name(s, start)
	if tok != .name {
		return tok, end
	}
	return if s[end] == `;` { Token.param_ref, end + 1 } else { Token.invalid, end }
}

// scan_pound_name begins after '#'.
fn scan_pound_name(s string, start int) (Token, int) {
	if start >= s.len {
		return .partial, start
	}
	size := start_len(s, start)
	if size == 0 {
		return .invalid, start
	}
	i := skip_name(s, start + size)
	return if i >= s.len || is_space(s[i]) || s[i] in [`)`, `>`, `%`, `|`] {
		Token.pound_name, i
	} else {
		Token.invalid, i
	}
}

// char_ref_number is the character that '&#...;' is, or -1 if XML does not allow it.
fn char_ref_number(ref string) int {
	hex := ref[2] == `x`
	mut number := 0
	for c in ref[if hex { 3 } else { 2 }..ref.len - 1] {
		digit := if c.is_digit() { c - `0` } else { (c | 0x20) - `a` + 10 }
		number = number * if hex { 16 } else { 10 } + int(digit)
		if number >= 0x110000 {
			return -1
		}
	}
	allowed := number >= 0x20 || number in [0x09, 0x0a, 0x0d]
	return if !allowed || (number >= 0xd800 && number < 0xe000) || number in [0xfffe, 0xffff] {
		-1
	} else {
		number
	}
}
