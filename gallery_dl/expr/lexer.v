module expr

import gallery_dl.unicodedata
import gallery_dl.value { Value, new_error }

enum TokenKind as u8 {
	name
	keyword
	number
	text // a string literal, with its prefix and quotes
	op
	newline
	indent
	end
	bad // where the source stops being Python; its error is in Lexer.err
}

struct Token {
	kind  TokenKind
	s     string // what it is in the source; the name in NFKC
	val   Value  // of a number
	line  int
	level int // how many brackets are open after it
}

const keywords = ['False', 'None', 'True', 'and', 'as', 'assert', 'async', 'await', 'break', 'class',
	'continue', 'def', 'del', 'elif', 'else', 'except', 'finally', 'for', 'from', 'global', 'if',
	'import', 'in', 'is', 'lambda', 'nonlocal', 'not', 'or', 'pass', 'raise', 'return', 'try',
	'while', 'with', 'yield']

const operators3 = ['**=', '//=', '>>=', '<<=', '...']
const operators2 = ['**', '//', '>>', '<<', '<=', '>=', '==', '!=', '<>', '->', '+=', '-=', '*=',
	'/=', '%=', '&=', '|=', '^=', '@=', ':=']
const operators1 = '()[]{}:,;+-*/|&<>=.%~^@'

struct Bracket {
	c    u8
	line int
}

struct Lexer {
	src  string
	name string // the file name in error messages
	what string // 'f-string: ' in the expressions of an f-string
mut:
	i      int
	line   int = 1
	open   []Bracket
	tokens []Token
	err    ?IError
	eof    bool // whether err is the end of the source inside of brackets
}

fn syntax_error(msg string, name string, line int) IError {
	return new_error('SyntaxError', '${msg} (${name}, line ${line})')
}

fn (mut l Lexer) fail(msg string, line int) {
	l.err = syntax_error(l.what + msg, l.name, line)
	l.tokens << Token{
		kind:  .bad
		line:  line
		level: l.open.len
	}
}

fn (mut l Lexer) add(kind TokenKind, s string, line int) {
	l.tokens << Token{
		kind:  kind
		s:     s
		line:  line
		level: l.open.len
	}
}

fn (l &Lexer) at(i int) u8 {
	return if i < l.src.len { l.src[i] } else { u8(0) }
}

fn is_word_byte(c u8) bool {
	return c.is_alnum() || c == `_` || c >= 0x80
}

// tokenize splits the source up to its end or its first error.
fn (mut l Lexer) tokenize() {
	mut start := true // of a line that is not inside of brackets
	for l.err == none {
		if start && l.open.len == 0 {
			start = false
			mut width := 0
			for l.i < l.src.len && l.src[l.i] in [` `, `\t`, `\f`] {
				width = if l.src[l.i] == `\f` { 0 } else { width + 1 }
				l.i++
			}
			c := l.at(l.i)
			if width > 0 && c !in [`#`, `\n`, `\r`] && (c != 0 || l.tokens.len == 0) {
				l.add(.indent, '', l.line)
			}
		}
		for l.i < l.src.len && l.src[l.i] in [` `, `\t`, `\f`] {
			l.i++
		}
		if l.at(l.i) == `#` {
			for l.i < l.src.len && l.src[l.i] !in [`\n`, `\r`] {
				l.i++
			}
		}
		if l.i >= l.src.len {
			if l.open.len > 0 {
				b := l.open.last()
				l.eof = true
				l.fail("'${b.c.ascii_str()}' was never closed", b.line)
				return
			}
			if l.tokens.len > 0 && l.tokens.last().kind != .newline {
				l.add(.newline, '', l.line)
			}
			l.add(.end, '', if l.src.len == 0 {
				0
			} else if l.src.ends_with('\n') {
				l.line - 1
			} else {
				l.line
			})
			return
		}
		c := l.src[l.i]
		if c in [`\n`, `\r`] {
			l.i += if c == `\r` && l.at(l.i + 1) == `\n` { 2 } else { 1 }
			if l.open.len == 0 {
				if l.tokens.len > 0 && l.tokens.last().kind != .newline {
					l.add(.newline, '', l.line)
				}
				start = true
			}
			l.line++
			continue
		}
		if c == `\\` {
			mut j := l.i + 1
			if l.at(j) == `\r` {
				j++
			}
			if l.at(j) == `\n` {
				l.i = j + 1
				l.line++
				continue
			}
			l.fail(if l.i + 1 >= l.src.len {
				'unexpected EOF while parsing'
			} else {
				'unexpected character after line continuation character'
			}, l.line)
			return
		}
		if c.is_digit() || (c == `.` && l.at(l.i + 1).is_digit()) {
			l.number()
		} else if is_word_byte(c) {
			l.word()
		} else if c in [`"`, `'`] {
			l.quoted(l.i)
		} else {
			l.operator(c)
		}
	}
}

// word reads a name, a keyword, or a string literal with a prefix.
fn (mut l Lexer) word() {
	from := l.i
	mut i := l.i
	for i < l.src.len && is_word_byte(l.src[i]) {
		i++
	}
	s := l.src[from..i]
	if l.at(i) in [`"`, `'`]
		&& s.to_lower() in ['r', 'u', 'b', 'f', 'br', 'rb', 'fr', 'rf'] {
		l.quoted(from)
		return
	}
	mut name := s
	if !s.is_ascii() {
		for j, r in s.runes() {
			if (j == 0 && !unicodedata.is_identifier_start(r)) || !unicodedata.is_identifier_part(r) {
				l.fail(if unicodedata.is_printable(r) {
					"invalid character '${r}' (U+${u32(r):04X})"
				} else {
					'invalid non-printable character U+${u32(r):04X}'
				}, l.line)
				return
			}
		}
		name = unicodedata.normalize('NFKC', s) or { s }
	}
	l.i = i
	l.add(if name in keywords { TokenKind.keyword } else { TokenKind.name }, name, l.line)
}

fn (mut l Lexer) operator(c u8) {
	rest := l.src[l.i..]
	mut op := ''
	for list in [operators3, operators2] {
		for o in list {
			if op == '' && rest.starts_with(o) {
				op = o
			}
		}
	}
	if op == '' {
		if !operators1.contains_u8(c) {
			if c < 0x20 || c == 0x7f {
				l.fail('invalid non-printable character U+${c:04X}', l.line)
			} else {
				l.fail('invalid syntax', l.line)
			}
			return
		}
		op = c.ascii_str()
	}
	match op {
		'(', '[', '{' {
			if l.open.len >= 200 {
				l.fail('too many nested parentheses', l.line)
				return
			}
			l.open << Bracket{c, l.line}
		}
		')', ']', '}' {
			if l.open.len == 0 {
				l.fail("unmatched '${op}'", l.line)
				return
			}
			b := l.open.pop()
			if (b.c == `(` && c != `)`) || (b.c == `[` && c != `]`) || (b.c == `{` && c != `}`) {
				l.fail("closing parenthesis '${op}' does not match opening parenthesis '${b.c.ascii_str()}'" +
					if b.line != l.line { ' on line ${b.line}' } else { '' }, l.line)
				return
			}
		}
		else {}
	}

	l.i += op.len
	l.add(.op, op, l.line)
}

// digits reads digits with single underscores between them.
fn (mut l Lexer) digits(is_valid fn (u8) bool) bool {
	if !is_valid(l.at(l.i)) {
		return false
	}
	for {
		for is_valid(l.at(l.i)) {
			l.i++
		}
		if l.at(l.i) != `_` {
			return true
		}
		if !is_valid(l.at(l.i + 1)) {
			return false
		}
		l.i++
	}
	return true
}

fn is_dec(c u8) bool {
	return c.is_digit()
}

fn is_hex(c u8) bool {
	return c.is_hex_digit()
}

fn is_oct(c u8) bool {
	return c >= `0` && c <= `7`
}

fn is_bin(c u8) bool {
	return c in [`0`, `1`]
}

// number reads a number, which a keyword can follow without a space.
fn (mut l Lexer) number() {
	from := l.i
	mut kind := 'decimal'
	mut val := value.none_
	if l.src[l.i] == `0` && (l.at(l.i + 1) | 0x20) in [`x`, `o`, `b`] {
		c := l.at(l.i + 1) | 0x20
		kind = match c {
			`x` { 'hexadecimal' }
			`o` { 'octal' }
			else { 'binary' }
		}

		is_valid := match c {
			`x` { is_hex }
			`o` { is_oct }
			else { is_bin }
		}

		l.i += 2
		if l.at(l.i) == `_` {
			l.i++
		}
		if !l.digits(is_valid) {
			if l.at(l.i) == `_` {
				l.i++
			}
			d := l.at(l.i)
			l.fail(if d.is_digit() {
				"invalid digit '${d.ascii_str()}' in ${kind} literal"
			} else {
				'invalid ${kind} literal'
			}, l.line)
			return
		}
		if l.at(l.i).is_digit() {
			l.fail("invalid digit '${l.at(l.i).ascii_str()}' in ${kind} literal", l.line)
			return
		}
		val = value.parse_int(l.src[from..l.i], 0) or { value.none_ }
	} else {
		mut is_float := false
		if l.src[l.i] != `.` && !l.digits(is_dec) {
			l.fail('invalid decimal literal', l.line)
			return
		}
		if l.at(l.i) == `.` {
			is_float = true
			l.i++
			if l.at(l.i).is_digit() && !l.digits(is_dec) {
				l.fail('invalid decimal literal', l.line)
				return
			}
		}
		if l.at(l.i) | 0x20 == `e` {
			mut j := l.i + 1
			signed := l.at(j) in [`+`, `-`]
			if signed {
				j++
			}
			if l.at(j).is_digit() {
				is_float = true
				l.i = j
				if !l.digits(is_dec) {
					l.fail('invalid decimal literal', l.line)
					return
				}
			} else if signed {
				l.fail('invalid decimal literal', l.line)
				return
			}
		}
		s := l.src[from..l.i]
		if l.at(l.i) | 0x20 == `j` {
			l.i++
			val = complex_value(0, value.parse_float(s) or { 0 })
			kind = 'imaginary'
		} else if is_float {
			val = value.v(value.parse_float(s) or { 0 })
		} else {
			if s[0] == `0` && s.trim('0_') != '' {
				l.fail('leading zeros in decimal integer literals are not permitted; use an 0o prefix for octal integers',
					l.line)
				return
			}
			val = value.parse_int(s, 10) or { value.none_ }
		}
	}
	if is_word_byte(l.at(l.i)) {
		mut ok := false
		for word in ['and', 'else', 'for', 'if', 'in', 'is', 'not', 'or'] {
			if l.src[l.i..].starts_with(word) {
				ok = true
			}
		}
		if !ok {
			l.fail('invalid ${kind} literal', l.line)
			return
		}
	}
	l.tokens << Token{
		kind:  .number
		s:     l.src[from..l.i]
		val:   val
		line:  l.line
		level: l.open.len
	}
}

// quoted reads a string literal; `from` is where its prefix starts.
fn (mut l Lexer) quoted(from int) {
	mut q := from
	mut is_f := false
	mut is_raw := false
	for l.src[q] !in [`"`, `'`] {
		is_f = is_f || l.src[q] | 0x20 == `f`
		is_raw = is_raw || l.src[q] | 0x20 == `r`
		q++
	}
	mut end := -1
	if is_f {
		end = scan_fstring(l.src, q, is_raw)
	}
	if end < 0 {
		end = scan_string(l.src, q)
	}
	line := l.line
	if end < 0 {
		quote := l.src[q]
		if l.at(q + 1) == quote && l.at(q + 2) == quote {
			rest := l.src[q..].trim_right('\n')
			l.fail('unterminated triple-quoted string literal (detected at line ${line +
				rest.count('\n')})', line)
		} else {
			mut i := q
			for i < l.src.len && l.src[i] != `\n` {
				i += if l.src[i] == `\\` { 2 } else { 1 }
			}
			rest := l.src[q..if i < l.src.len { i } else { l.src.len }]
			l.fail('unterminated string literal (detected at line ${line + rest.count('\n')})',
				line)
		}
		return
	}
	s := l.src[from..end]
	l.i = end
	l.line += s.count('\n')
	l.add(.text, s, line)
}

fn quote_len(s string, q int) int {
	return if q + 2 < s.len && s[q + 1] == s[q] && s[q + 2] == s[q] { 3 } else { 1 }
}

// scan_string is where the string whose opening quote is at s[q] ends, and -1 when it does not.
fn scan_string(s string, q int) int {
	n := quote_len(s, q)
	mut i := q + n
	for i < s.len {
		c := s[i]
		if c == `\\` {
			i += 2
			continue
		}
		if c == s[q] && (n == 1 || quote_len(s, i) == 3) {
			return i + n
		}
		if c == `\n` && n == 1 {
			return -1
		}
		i++
	}
	return -1
}

// scan_fstring is scan_string for an f-string: the quotes inside of its expressions do not end it.
fn scan_fstring(s string, q int, is_raw bool) int {
	n := quote_len(s, q)
	mut i := q + n
	for i < s.len {
		c := s[i]
		if c == `\\` {
			i += if !is_raw && s[i..].starts_with('\\N{') {
				(s.index_after('}', i) or { return -1 }) - i + 1
			} else if is_raw && i + 1 < s.len && s[i + 1] in [`{`, `}`] {
				1
			} else {
				2
			}
			continue
		}
		if c == s[q] && (n == 1 || quote_len(s, i) == 3) {
			return i + n
		}
		if c == `\n` && n == 1 {
			return -1
		}
		if c == `{` {
			if i + 1 < s.len && s[i + 1] == `{` {
				i += 2
				continue
			}
			i = scan_field(s, i + 1, s[q], n)
			if i < 0 {
				return -1
			}
			continue
		}
		i++
	}
	return -1
}

// scan_field is where the replacement field that starts at s[from] ends.
fn scan_field(s string, from int, quote u8, n int) int {
	mut i := from
	mut depth := 0
	for i < s.len {
		c := s[i]
		match c {
			`"`, `'` {
				mut p := i
				for p > from && s[p - 1].is_letter() && i - p < 2 {
					p--
				}
				prefix := s[p..i].to_lower()
				i = if prefix in ['f', 'fr', 'rf'] {
					scan_fstring(s, i, prefix.len == 2)
				} else {
					scan_string(s, i)
				}
				if i < 0 {
					return -1
				}
				continue
			}
			`(`, `[`, `{` {
				depth++
			}
			`)`, `]`, `}` {
				if depth == 0 {
					return if c == `}` { i + 1 } else { -1 }
				}
				depth--
			}
			`#` {
				return -1
			}
			`\n` {
				if n == 1 {
					return -1
				}
			}
			`:` {
				if depth == 0 {
					return scan_spec(s, i + 1, quote, n)
				}
			}
			else {}
		}

		i++
	}
	return -1
}

fn scan_spec(s string, from int, quote u8, n int) int {
	mut i := from
	for i < s.len {
		c := s[i]
		if c == `}` {
			return i + 1
		}
		if (c == quote && (n == 1 || quote_len(s, i) == 3)) || (c == `\n` && n == 1) {
			return -1
		}
		if c == `{` {
			i = scan_field(s, i + 1, quote, n)
			if i < 0 {
				return -1
			}
			continue
		}
		i++
	}
	return -1
}
