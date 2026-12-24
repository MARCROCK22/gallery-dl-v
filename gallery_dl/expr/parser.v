module expr

import strings
import gallery_dl.unicodedata
import gallery_dl.value { Value, v }

enum NodeKind as u8 {
	constant
	name
	attribute
	subscript
	slice
	call
	unary
	binary
	compare
	bool_op
	if_exp
	lambda
	list
	tuple
	set
	dict
	list_comp
	set_comp
	dict_comp
	generator
	walrus
	starred
	double_starred
	fstring   // a list of constants and formatted values
	formatted // the replacement field of an f-string
	yield_
	await_
}

@[heap]
struct Node {
	kind NodeKind
	line int
	s    string // a name, an operator, a conversion
	val  Value
mut:
	a       &Node = unsafe { nil }
	b       &Node = unsafe { nil }
	c       &Node = unsafe { nil }
	list    []&Node  // operands, elements; the keys of a dict; the positional arguments of a call
	ops     []string // of a comparison
	kws     []Keyword
	params  []Param
	clauses []Clause
}

// Keyword is a keyword argument of a call; `**x` has no name.
struct Keyword {
	name string
	node &Node = unsafe { nil }
	line int
}

struct Param {
	name    string
	kind    u8 // `/` before a slash, 0, `*`, `k` after a star, `d` for **
	default &Node = unsafe { nil }
}

// Clause is a `for ... in ... if ...` of a comprehension.
struct Clause {
	target &Node = unsafe { nil }
	iter   &Node = unsafe { nil }
mut:
	ifs []&Node
}

// NoMatch is a rule of the grammar that does not match, which is not an error yet.
struct NoMatch {
	Error
}

fn (e NoMatch) msg() string {
	return 'invalid syntax'
}

struct Memo {
	node &Node = unsafe { nil } // nil when the rule did not match
	end  int
}

// Parser follows CPython's grammar (that of 3.10, and the f-strings of 3.12). As CPython, it
// parses the source a second time when it is not valid, with rules that look for common mistakes.
struct Parser {
	toks []Token
	name string
	what string
	lerr ?IError // the error of the last token
	eof  bool
mut:
	i       int
	last    int  // the last token that was looked at
	touched bool // whether the parser reached the error of the lexer
	second  bool
	memo    map[int]Memo
	depth   int
}

fn (mut p Parser) no() IError {
	if p.touched {
		if e := p.lerr {
			return e
		}
	}
	return NoMatch{}
}

fn soft(err IError) ! {
	if err !is NoMatch {
		return err
	}
}

// fail is an error of the source, after which nothing else is tried. An error in how the source is
// split into tokens goes first.
fn (p &Parser) fail(msg string, line int) IError {
	if e := p.lerr {
		if p.touched || !p.eof {
			return e
		}
	}
	return syntax_error(p.what + msg, p.name, line)
}

fn (mut p Parser) look(i int) Token {
	j := if i < p.toks.len { i } else { p.toks.len - 1 }
	if j > p.last {
		p.last = j
	}
	if p.toks[j].kind == .bad {
		p.touched = true
	}
	return p.toks[j]
}

fn (mut p Parser) tok() Token {
	return p.look(p.i)
}

fn (mut p Parser) at(s string) bool {
	t := p.tok()
	return t.s == s && t.kind in [.op, .keyword]
}

fn (mut p Parser) eat(s string) bool {
	if p.at(s) {
		p.i++
		return true
	}
	return false
}

fn (mut p Parser) need(s string) ! {
	if !p.eat(s) {
		return p.no()
	}
}

fn (mut p Parser) line() int {
	return p.tok().line
}

fn parse(source string, name string, what string) !&Node {
	if source.contains_u8(0) {
		return value.new_error('ValueError', 'source code string cannot contain null bytes')
	}
	mut l := Lexer{
		src:  source
		name: name
		what: what
	}
	l.tokenize()
	mut p := Parser{
		toks: l.tokens
		name: name
		what: what
		lerr: l.err
		eof:  l.eof
	}
	node := p.eval() or {
		soft(err)!
		last := p.last
		p.i = 0
		p.second = true
		p.memo = map[int]Memo{}
		p.eval() or { soft(err)! }
		t := p.toks[last]
		if t.kind == .indent {
			if e := p.lerr {
				return e
			}
			return value.new_error('IndentationError', 'unexpected indent (${name}, line ${t.line})')
		}
		return p.fail('invalid syntax', t.line)
	}
	check(node, name)!
	return node
}

// eval: expressions NEWLINE* ENDMARKER
fn (mut p Parser) eval() !&Node {
	node := p.expressions()!
	for p.tok().kind == .newline {
		p.i++
	}
	if p.tok().kind != .end {
		return p.no()
	}
	return node
}

fn (mut p Parser) expressions() !&Node {
	line := p.line()
	first := p.expression()!
	if !p.at(',') {
		return first
	}
	mut list := [first]
	for p.eat(',') {
		save := p.i
		list << p.expression() or {
			soft(err)!
			p.i = save
			break
		}
	}
	return &Node{
		kind: .tuple
		line: line
		list: list
	}
}

// memoized is the result of a rule at this place: rule 0 is disjunction, 1 expression, 2 primary.
// As in CPython, what a rule found without the rules for mistakes is not looked at again with them.
fn (mut p Parser) memoized(rule int, parse fn (mut Parser) !&Node) !&Node {
	key := p.i * 3 + rule
	if m := p.memo[key] {
		if m.node == unsafe { nil } {
			return p.no()
		}
		p.i = m.end
		return m.node
	}
	node := parse(mut p) or {
		soft(err)!
		p.memo[key] = Memo{}
		return p.no()
	}
	p.memo[key] = Memo{node, p.i}
	return node
}

fn (mut p Parser) expression() !&Node {
	return p.memoized(1, fn (mut p Parser) !&Node {
		p.depth++
		defer {
			p.depth--
		}
		if p.depth > 400 {
			return value.new_error('MemoryError', '')
		}
		start := p.i
		if p.second {
			p.invalid_expression()!
			p.i = start
		}
		return p.expression_body()!
	})!
}

// expression_without_invalid does not try the rules for mistakes, inside of the expression either.
fn (mut p Parser) expression_without_invalid() !&Node {
	second := p.second
	p.second = false
	defer {
		p.second = second
	}
	return p.expression_body()!
}

fn (mut p Parser) expression_body() !&Node {
	if p.at('lambda') {
		return p.lambda()!
	}
	line := p.line()
	a := p.disjunction()!
	if !p.at('if') {
		return a
	}
	save := p.i
	p.i++
	b := p.disjunction() or {
		soft(err)!
		p.i = save
		return a
	}
	if !p.eat('else') {
		p.i = save
		return a
	}
	c := p.expression() or {
		soft(err)!
		p.i = save
		return a
	}
	return &Node{
		kind: .if_exp
		line: line
		a:    b
		b:    a
		c:    c
	}
}

// is_soft_keyword is whether CPython takes a name for `match`, `case` or `_`: their beginnings too.
fn is_soft_keyword(name string) bool {
	return ['_', 'case', 'match'].any(it.starts_with(name))
}

fn (mut p Parser) invalid_expression() ! {
	start := p.i
	first := p.tok()
	line := first.line
	a := p.disjunction() or {
		soft(err)!
		return
	}
	mid := p.i
	is_legacy := first.kind == .name && first.s in ['print', 'exec']
	if first.kind != .name
		|| (!is_soft_keyword(first.s) && p.look(start + 1).kind != .text) {
		if _ := p.expression_without_invalid() {
			if p.toks[p.i - 1].level > 0 && !(a.kind == .name && is_legacy) {
				return p.fail('invalid syntax. Perhaps you forgot a comma?', line)
			}
		} else {
			soft(err)!
		}
	}
	if is_legacy && p.look(start + 1).s != '(' {
		p.i = start + 1
		if _ := p.expressions() {
			return p.fail("Missing parentheses in call to '${first.s}'. Did you mean ${first.s}(...)?",
				line)
		} else {
			soft(err)!
		}
	}
	p.i = mid
	if p.eat('if') {
		p.disjunction() or {
			soft(err)!
			return
		}
		if !p.at('else') && !p.at(':') {
			return p.fail("expected 'else' after 'if' expression", line)
		}
	}
}

fn (mut p Parser) bool_op(op string, next fn (mut Parser) !&Node) !&Node {
	line := p.line()
	first := next(mut p)!
	if !p.at(op) {
		return first
	}
	mut list := [first]
	for p.at(op) {
		save := p.i
		p.i++
		list << next(mut p) or {
			soft(err)!
			p.i = save
			break
		}
	}
	if list.len == 1 {
		return first
	}
	return &Node{
		kind: .bool_op
		line: line
		s:    op
		list: list
	}
}

fn (mut p Parser) disjunction() !&Node {
	return p.memoized(0, fn (mut p Parser) !&Node {
		return p.bool_op('or', fn (mut p Parser) !&Node {
			return p.conjunction()!
		})!
	})!
}

fn (mut p Parser) conjunction() !&Node {
	return p.bool_op('and', fn (mut p Parser) !&Node {
		return p.inversion()!
	})!
}

fn (mut p Parser) inversion() !&Node {
	line := p.line()
	if p.eat('not') {
		return &Node{
			kind: .unary
			line: line
			s:    'not'
			a:    p.inversion()!
		}
	}
	return p.comparison()!
}

fn (mut p Parser) comparison() !&Node {
	line := p.line()
	first := p.binary(0)!
	mut ops := []string{}
	mut list := [first]
	for {
		save := p.i
		t := p.tok()
		mut op := ''
		if t.kind == .op && t.s in ['==', '!=', '<', '<=', '>', '>='] {
			op = t.s
			p.i++
		} else if p.eat('in') {
			op = 'in'
		} else if p.eat('is') {
			op = if p.eat('not') { 'is not' } else { 'is' }
		} else if p.at('not') {
			p.i++
			if p.eat('in') {
				op = 'not in'
			}
		}
		if op == '' {
			p.i = save
			break
		}
		list << p.binary(0) or {
			soft(err)!
			p.i = save
			break
		}
		ops << op
	}
	if ops.len == 0 {
		return first
	}
	return &Node{
		kind: .compare
		line: line
		list: list
		ops:  ops
	}
}

const binary_levels = [['|'], ['^'], ['&'], ['<<', '>>'], ['+', '-'], ['*', '/', '//', '%', '@']]

// binary: the operators from | to *, by their precedence
fn (mut p Parser) binary(level int) !&Node {
	if level == binary_levels.len {
		return p.factor()!
	}
	line := p.line()
	mut a := p.binary(level + 1)!
	for {
		t := p.tok()
		if t.kind != .op || t.s !in binary_levels[level] {
			break
		}
		save := p.i
		p.i++
		b := p.binary(level + 1) or {
			soft(err)!
			p.i = save
			break
		}
		a = &Node{
			kind: .binary
			line: line
			s:    t.s
			a:    a
			b:    b
		}
	}
	return a
}

fn (mut p Parser) factor() !&Node {
	t := p.tok()
	if t.kind == .op && t.s in ['+', '-', '~'] {
		p.i++
		a := p.factor()!
		return &Node{
			kind: .unary
			line: t.line
			s:    t.s
			a:    a
		}
	}
	mut a := &Node(unsafe { nil })
	if p.eat('await') {
		a = &Node{
			kind: .await_
			line: t.line
			a:    p.primary()!
		}
	} else {
		a = p.primary()!
	}
	if p.at('**') {
		save := p.i
		p.i++
		b := p.factor() or {
			soft(err)!
			p.i = save
			return a
		}
		return &Node{
			kind: .binary
			line: t.line
			s:    '**'
			a:    a
			b:    b
		}
	}
	return a
}

fn (mut p Parser) primary() !&Node {
	return p.memoized(2, fn (mut p Parser) !&Node {
		return p.primary_body()!
	})!
}

fn (mut p Parser) primary_body() !&Node {
	mut a := p.atom()!
	for {
		save := p.i
		line := a.line
		if p.eat('.') {
			t := p.tok()
			if t.kind != .name {
				p.i = save
				break
			}
			p.i++
			a = &Node{
				kind: .attribute
				line: line
				s:    t.s
				a:    a
			}
		} else if p.eat('(') {
			a = p.arguments(a) or {
				soft(err)!
				p.i = save
				break
			}
		} else if p.eat('[') {
			index := p.slices() or {
				soft(err)!
				p.i = save
				break
			}
			if !p.eat(']') {
				p.i = save
				break
			}
			a = &Node{
				kind: .subscript
				line: line
				a:    a
				b:    index
			}
		} else {
			break
		}
	}
	return a
}

fn (mut p Parser) slices() !&Node {
	line := p.line()
	first := p.slice()!
	if !p.at(',') {
		return first
	}
	mut list := [first]
	for p.eat(',') {
		save := p.i
		list << p.slice() or {
			soft(err)!
			p.i = save
			break
		}
	}
	return &Node{
		kind: .tuple
		line: line
		list: list
	}
}

fn (mut p Parser) slice() !&Node {
	line := p.line()
	start := p.i
	mut parts := []&Node{}
	mut colons := 0
	for i in 0 .. 3 {
		save := p.i
		if e := p.expression() {
			parts << e
		} else {
			soft(err)!
			p.i = save
			parts << &Node{
				kind: .constant
			}
		}
		if i < 2 && p.eat(':') {
			colons++
			continue
		}
		break
	}
	if colons == 0 {
		p.i = start
		return p.named_expression()!
	}
	for parts.len < 3 {
		parts << &Node{
			kind: .constant
		}
	}
	return &Node{
		kind: .slice
		line: line
		a:    parts[0]
		b:    parts[1]
		c:    parts[2]
	}
}

fn (mut p Parser) named_expression() !&Node {
	return p.assignment_or_expression(true)!
}

// argument is a named_expression without the rules for mistakes: that of a call.
fn (mut p Parser) argument() !&Node {
	return p.assignment_or_expression(false)!
}

fn (mut p Parser) assignment_or_expression(invalid bool) !&Node {
	t := p.tok()
	start := p.i
	if t.kind == .name && p.look(p.i + 1).s == ':=' {
		p.i += 2
		if e := p.expression() {
			return &Node{
				kind: .walrus
				line: t.line
				s:    t.s
				a:    e
			}
		} else {
			soft(err)!
			p.i = start
		}
	}
	if p.second && invalid {
		p.invalid_named_expression()!
		p.i = start
	}
	e := p.expression()!
	if p.at(':=') {
		return p.no()
	}
	return e
}

fn (mut p Parser) invalid_named_expression() ! {
	start := p.i
	t := p.tok()
	if e := p.expression() {
		if p.eat(':=') {
			p.expression() or {
				soft(err)!
				return
			}
			return p.fail('cannot use assignment expressions with ${expr_name(e)}', t.line)
		}
	} else {
		soft(err)!
	}
	p.i = start
	if t.kind == .name && p.look(p.i + 1).s == '=' {
		p.i += 2
		if _ := p.binary(0) {
			if !p.at('=') && !p.at(':=') {
				return p.fail("invalid syntax. Maybe you meant '==' or ':=' instead of '='?",
					t.line)
			}
		} else {
			soft(err)!
		}
		p.i = start
	}
	if t.kind == .keyword && t.s in ['True', 'None', 'False'] {
		return
	}
	a := p.binary(0) or {
		soft(err)!
		return
	}
	if a.kind in [.list, .tuple, .generator, .list_comp] && p.i > start
		&& p.toks[p.i - 1].s in [')', ']'] && t.s in ['(', '['] {
		return
	}
	if p.eat('=') {
		p.binary(0) or {
			soft(err)!
			return
		}
		if !p.at('=') && !p.at(':=') {
			return p.fail("cannot assign to ${expr_name(a)} here. Maybe you meant '==' instead of '='?",
				t.line)
		}
	}
}

// expr_name is what an expression is called in an error message.
fn expr_name(n &Node) string {
	return match n.kind {
		.attribute { 'attribute' }
		.subscript { 'subscript' }
		.starred { 'starred' }
		.name { 'name' }
		.list { 'list' }
		.tuple { 'tuple' }
		.lambda { 'lambda' }
		.call { 'function call' }
		.bool_op, .binary, .unary { 'expression' }
		.generator { 'generator expression' }
		.yield_ { 'yield expression' }
		.await_ { 'await expression' }
		.list_comp { 'list comprehension' }
		.set_comp { 'set comprehension' }
		.dict_comp { 'dict comprehension' }
		.dict { 'dict literal' }
		.set { 'set display' }
		.fstring, .formatted { 'f-string expression' }
		.constant {
			match n.s {
				'True', 'False', 'None', 'ellipsis' { n.s }
				else { 'literal' }
			}
		}
		.compare { 'comparison' }
		.if_exp { 'conditional expression' }
		.walrus { 'named expression' }
		else { 'expression' }
	}
}

fn (mut p Parser) star_named_expression() !&Node {
	line := p.line()
	if p.eat('*') {
		return &Node{
			kind: .starred
			line: line
			a:    p.binary(0)!
		}
	}
	return p.named_expression()!
}

// atom: names, literals, and what is inside of brackets
fn (mut p Parser) atom() !&Node {
	t := p.tok()
	match t.kind {
		.name {
			p.i++
			return &Node{
				kind: .name
				line: t.line
				s:    t.s
			}
		}
		.number {
			p.i++
			return &Node{
				kind: .constant
				line: t.line
				val:  t.val
			}
		}
		.text {
			return p.strings()!
		}
		.keyword {
			val := match t.s {
				'True' { v(true) }
				'False' { v(false) }
				'None' { none_ }
				else { return p.no() }
			}

			p.i++
			return &Node{
				kind: .constant
				line: t.line
				s:    t.s
				val:  val
			}
		}
		.op {
			match t.s {
				'(' {
					return p.parentheses()!
				}
				'[' {
					return p.brackets()!
				}
				'{' {
					return p.braces()!
				}
				'...' {
					p.i++
					return &Node{
						kind: .constant
						line: t.line
						s:    'ellipsis'
						val:  ellipsis
					}
				}
				else {}
			}
		}
		else {}
	}

	return p.no()
}

// elements reads what is between brackets, after the first element.
fn (mut p Parser) elements(first &Node) ![]&Node {
	mut list := [first]
	for p.eat(',') {
		save := p.i
		list << p.star_named_expression() or {
			soft(err)!
			p.i = save
			break
		}
	}
	return list
}

fn (mut p Parser) parentheses() !&Node {
	start := p.i
	line := p.line()
	p.i++
	if p.eat(')') {
		return &Node{
			kind: .tuple
			line: line
		}
	}
	if p.at('yield') {
		p.i++
		p.eat('from')
		save := p.i
		p.star_named_expression() or {
			soft(err)!
			p.i = save
		}
		p.need(')')!
		return &Node{
			kind: .yield_
			line: line
		}
	}
	if first := p.star_named_expression() {
		if p.at(',') {
			list := p.elements(first)!
			if p.eat(')') {
				return &Node{
					kind: .tuple
					line: line
					list: list
				}
			}
		} else if first.kind != .starred {
			if p.eat(')') {
				return first
			}
			if p.at_for() {
				clauses := p.for_if_clauses()!
				if p.eat(')') {
					return &Node{
						kind:    .generator
						line:    line
						a:       first
						clauses: clauses
					}
				}
			}
		}
	} else {
		soft(err)!
	}
	if p.second {
		p.i = start + 1
		inner := p.line()
		if p.eat('*') {
			if _ := p.binary(0) {
				if p.at(')') {
					return p.fail('cannot use starred expression here', inner)
				}
			} else {
				soft(err)!
			}
		} else if p.eat('**') {
			if _ := p.expression() {
				if p.at(')') {
					return p.fail('cannot use double starred expression here', inner)
				}
			} else {
				soft(err)!
			}
		}
		p.invalid_comprehension(start)!
	}
	return p.no()
}

fn (mut p Parser) brackets() !&Node {
	start := p.i
	line := p.line()
	p.i++
	if p.eat(']') {
		return &Node{
			kind: .list
			line: line
		}
	}
	if first := p.star_named_expression() {
		if p.at_for() && first.kind != .starred {
			clauses := p.for_if_clauses()!
			if p.eat(']') {
				return &Node{
					kind:    .list_comp
					line:    line
					a:       first
					clauses: clauses
				}
			}
		} else {
			list := p.elements(first)!
			if p.eat(']') {
				return &Node{
					kind: .list
					line: line
					list: list
				}
			}
		}
	} else {
		soft(err)!
	}
	if p.second {
		p.invalid_comprehension(start)!
	}
	return p.no()
}

fn (mut p Parser) invalid_comprehension(start int) ! {
	p.i = start + 1
	line := p.line()
	first := p.star_named_expression() or {
		soft(err)!
		return
	}
	if first.kind == .starred && p.at_for() {
		p.for_if_clauses() or {
			soft(err)!
			return
		}
		return p.fail('iterable unpacking cannot be used in comprehension', line)
	}
	if p.toks[start].s != '(' && p.at(',') {
		p.elements(first)!
		if p.at_for() {
			p.for_if_clauses() or {
				soft(err)!
				return
			}
			return p.fail('did you forget parentheses around the comprehension target?', line)
		}
	}
}

fn (mut p Parser) braces() !&Node {
	start := p.i
	line := p.line()
	p.i++
	if p.eat('}') {
		return &Node{
			kind: .dict
			line: line
		}
	}
	mut keys := []&Node{}
	mut values := []&Node{}
	if p.at('**') || p.is_dict_key() {
		for {
			save := p.i
			key, val := p.kvpair() or {
				soft(err)!
				p.i = save
				break
			}
			if keys.len == 0 && key.kind != .double_starred && p.at_for() {
				clauses := p.for_if_clauses()!
				if p.eat('}') {
					return &Node{
						kind:    .dict_comp
						line:    line
						a:       key
						b:       val
						clauses: clauses
					}
				}
				break
			}
			keys << key
			values << val
			if !p.eat(',') {
				break
			}
		}
		if p.eat('}') {
			mut n := &Node{
				kind: .dict
				line: line
				list: keys
			}
			for val in values {
				n.kws << Keyword{
					node: val
				}
			}
			return n
		}
		p.i = start + 1
		p.invalid_dict(line)!
		return p.no()
	}
	// CPython tries a dict before a set
	p.i = start + 1
	p.invalid_dict(line)!
	p.i = start + 1
	if first := p.star_named_expression() {
		if p.at_for() && first.kind != .starred {
			clauses := p.for_if_clauses()!
			if p.eat('}') {
				return &Node{
					kind:    .set_comp
					line:    line
					a:       first
					clauses: clauses
				}
			}
		} else {
			list := p.elements(first)!
			if p.eat('}') {
				return &Node{
					kind: .set
					line: line
					list: list
				}
			}
		}
	} else {
		soft(err)!
	}
	if p.second {
		p.invalid_comprehension(start)!
	}
	return p.no()
}

// is_dict_key tells whether an expression and a colon follow.
fn (mut p Parser) is_dict_key() bool {
	save := p.i
	p.expression() or {
		p.i = save
		return false
	}
	is_key := p.at(':')
	p.i = save
	return is_key
}

fn (mut p Parser) kvpair() !(&Node, &Node) {
	line := p.line()
	if p.eat('**') {
		val := p.binary(0)!
		return &Node{
			kind: .double_starred
			line: line
		}, val
	}
	key := p.expression()!
	p.need(':')!
	val := p.expression()!
	return key, val
}

// invalid_dict looks for mistakes in a dict, which CPython does in the first pass already.
fn (mut p Parser) invalid_dict(line int) ! {
	if p.second && p.at('**') {
		save := p.i
		p.i++
		if _ := p.binary(0) {
			if p.at_for() {
				p.for_if_clauses()!
				if p.at('}') {
					return p.fail('dict unpacking cannot be used in dict comprehension', line)
				}
			}
		} else {
			soft(err)!
		}
		p.i = save
	}
	mut n := 0
	for {
		save := p.i
		p.kvpair() or {
			soft(err)!
			p.i = save
			if p.at('**') || p.at('}') {
				return
			}
			p.expression() or {
				soft(err)!
				return
			}
			if !p.eat(':') {
				// `{a, b}` is a set, unless a pair went before
				if n > 0 {
					return p.fail("':' expected after dictionary key", p.toks[p.i - 1].line)
				}
				return
			}
			if p.eat('*') {
				p.binary(0) or {
					soft(err)!
					return
				}
				return p.fail('cannot use a starred expression in a dictionary value', line)
			}
			if p.at('}') || p.at(',') {
				return p.fail("expression expected after dictionary key and ':'", p.toks[p.i - 1].line)
			}
			return
		}
		n++
		if !p.eat(',') {
			return
		}
	}
}

fn (mut p Parser) at_for() bool {
	return p.at('for') || (p.at('async') && p.look(p.i + 1).s == 'for')
}

fn (mut p Parser) for_if_clauses() ![]Clause {
	mut clauses := []Clause{}
	for p.at_for() {
		p.eat('async')
		p.i++
		target := p.star_targets()!
		p.need('in')!
		mut clause := Clause{
			target: target
			iter:   p.disjunction()!
		}
		for p.eat('if') {
			clause.ifs << p.disjunction()!
		}
		clauses << clause
	}
	return clauses
}

// star_targets: what a `for` assigns to
fn (mut p Parser) star_targets() !&Node {
	line := p.line()
	start := p.i
	mut list := []&Node{}
	mut comma := false
	for {
		t := p.tok()
		mut n := &Node(unsafe { nil })
		if p.eat('*') {
			n = &Node{
				kind: .starred
				line: t.line
				a:    p.primary()!
			}
		} else {
			save := p.i
			n = p.primary() or {
				if list.len == 0 {
					return err
				}
				soft(err)!
				p.i = save
				break
			}
		}
		if bad := bad_target(n) {
			if p.second {
				return p.fail('cannot assign to ${expr_name(bad)}', t.line)
			}
			return p.no()
		}
		list << n
		if !p.eat(',') {
			break
		}
		comma = true
	}
	if !p.at('in') && p.second {
		// an operator after the target
		p.i = start
		if n := p.binary(0) {
			if bad := bad_target(n) {
				if p.at('in') {
					return p.fail('cannot assign to ${expr_name(bad)}', line)
				}
			}
		} else {
			soft(err)!
		}
		return p.no()
	}
	if comma {
		return &Node{
			kind: .tuple
			line: line
			list: list
		}
	}
	return list[0]
}

// bad_target is what cannot be assigned to in a target, and none when all of it can.
fn bad_target(n &Node) ?&Node {
	match n.kind {
		.name, .attribute, .subscript {
			return none
		}
		.starred {
			return bad_target(n.a)
		}
		.list, .tuple {
			for e in n.list {
				if bad := bad_target(e) {
					return bad
				}
			}
			return none
		}
		else {
			return unsafe { n }
		}
	}
}

// arguments reads the arguments of a call, after the opening parenthesis.
fn (mut p Parser) arguments(callee &Node) !&Node {
	start := p.i
	mut n := &Node{
		kind: .call
		line: callee.line
		a:    callee
	}
	if p.eat(')') {
		return n
	}
	if p.read_arguments(mut n)! {
		return n
	}
	if p.second {
		p.i = start
		p.invalid_arguments()!
	}
	return p.no()
}

fn (mut p Parser) read_arguments(mut n Node) !bool {
	for {
		save := p.i
		t := p.tok()
		if p.at(')') {
			break
		}
		if p.eat('**') {
			e := p.expression() or {
				soft(err)!
				p.i = save
				break
			}
			n.kws << Keyword{
				node: e
				line: t.line
			}
		} else if p.eat('*') {
			unpacks := n.kws.any(it.name == '')
			a := p.expression() or {
				soft(err)!
				p.i = save
				break
			}
			if unpacks {
				p.i = save
				break
			}
			n.list << &Node{
				kind: .starred
				line: t.line
				a:    a
			}
		} else if t.kind == .name && p.look(p.i + 1).s == '=' {
			p.i += 2
			e := p.expression() or {
				soft(err)!
				p.i = save
				break
			}
			n.kws << Keyword{
				name: t.s
				node: e
				line: t.line
			}
		} else {
			if n.kws.len > 0 {
				break
			}
			e := p.argument() or {
				soft(err)!
				p.i = save
				break
			}
			if p.at_for() && n.list.len == 0 {
				clauses := p.for_if_clauses()!
				if p.eat(')') {
					n.list << &Node{
						kind:    .generator
						line:    t.line
						a:       e
						clauses: clauses
					}
					return true
				}
				return false
			}
			n.list << e
		}
		if !p.eat(',') {
			break
		}
	}
	return p.eat(')')
}

fn (mut p Parser) invalid_arguments() ! {
	mut kws := []string{}
	mut n := 0
	line := p.line()
	for {
		save := p.i
		t := p.tok()
		if p.at(')') {
			return
		}
		if p.at('*') && n > 0 && kws.any(it == '') {
			return p.fail('iterable argument unpacking follows keyword argument unpacking', line)
		}
		if p.eat('*') {
			p.expression() or {
				soft(err)!
				if n > 0 {
					return p.fail('iterable argument unpacking follows keyword argument unpacking',
						line)
				}
				return
			}
		} else if p.eat('**') {
			p.expression() or {
				soft(err)!
				return
			}
			kws << ''
		} else {
			if p.look(p.i + 1).s == '=' {
				if t.kind == .keyword && t.s in ['True', 'False', 'None'] {
					return p.fail('cannot assign to ${t.s}', t.line)
				}
				if t.kind == .name {
					p.i += 2
					p.expression() or {
						soft(err)!
						return
					}
					if p.at_for() {
						p.for_if_clauses() or {
							soft(err)!
							return
						}
						return p.fail("invalid syntax. Maybe you meant '==' or ':=' instead of '='?",
							t.line)
					}
					kws << t.s
					n++
					if !p.eat(',') {
						return
					}
					continue
				}
			}
			p.expression() or {
				soft(err)!
				return
			}
			if p.at('=') {
				return p.fail('expression cannot contain assignment, perhaps you meant "=="?', t.line)
			}
			p.i = save
			p.argument() or {
				soft(err)!
				return
			}
			if p.at_for() {
				p.for_if_clauses() or {
					soft(err)!
					return
				}
				if n > 0 || p.at(',') {
					return p.fail('Generator expression must be parenthesized', t.line)
				}
				return
			}
			if kws.len > 0 {
				return p.fail(if kws.last() == '' {
					'positional argument follows keyword argument unpacking'
				} else {
					'positional argument follows keyword argument'
				}, line)
			}
		}
		n++
		if !p.eat(',') {
			return
		}
	}
}

fn (mut p Parser) lambda() !&Node {
	line := p.line()
	p.i++
	mut params := []Param{}
	mut star := false // after a `*`
	mut bare := false // a `*` without a name that no name follows yet
	mut default := false
	for !p.at(':') {
		t := p.tok()
		if p.eat('**') {
			name := p.tok()
			if name.kind != .name {
				return p.no()
			}
			p.i++
			params << Param{
				name: name.s
				kind: `d`
			}
			p.eat(',')
			break
		}
		if p.at('*') && !star {
			p.i++
			star = true
			if p.tok().kind == .name {
				params << Param{
					name: p.tok().s
					kind: `*`
				}
				p.i++
			} else {
				bare = true
			}
		} else if p.at('/') && !star && params.len > 0 && params.all(it.kind == 0) {
			p.i++
			for i in 0 .. params.len {
				params[i] = Param{
					...params[i]
					kind: `/`
				}
			}
		} else if t.kind == .name {
			p.i++
			mut node := &Node(unsafe { nil })
			if p.eat('=') {
				node = p.expression()!
				default = default || !star
			} else if default && !star {
				if p.second {
					return p.fail('non-default argument follows default argument', t.line)
				}
				return p.no()
			}
			params << Param{
				name:    t.s
				kind:    if star { `k` } else { u8(0) }
				default: node
			}
			bare = false
		} else {
			return p.no()
		}
		if !p.eat(',') {
			break
		}
	}
	if bare {
		if p.second && (p.at(':') || p.toks[p.i - 1].s == ',') {
			return p.fail('named arguments must follow bare *', line)
		}
		return p.no()
	}
	p.need(':')!
	return &Node{
		kind:   .lambda
		line:   line
		params: params
		a:      p.expression()!
	}
}

// --------------------------------------------------------------------
// strings

// strings reads adjacent string literals, which are one.
fn (mut p Parser) strings() !&Node {
	first := p.tok()
	mut parts := []&Node{}
	mut is_bytes := false
	mut is_text := false
	mut is_f := false
	mut text := strings.new_builder(32)
	for p.tok().kind == .text {
		t := p.tok()
		p.i++
		mut q := 0
		for t.s[q] !in [`"`, `'`] {
			q++
		}
		prefix := t.s[..q].to_lower()
		n := quote_len(t.s, q)
		body := t.s[q + n..t.s.len - n]
		if prefix.contains('b') {
			is_bytes = true
		} else {
			is_text = true
		}
		if is_bytes && is_text {
			return p.fail('cannot mix bytes and nonbytes literals', first.line)
		}
		if prefix.contains('f') {
			is_f = true
			p.fstring(body, prefix.contains('r'), t.line, 0, mut text, mut parts)!
		} else if is_bytes {
			if !unicodedata.is_ascii(body) {
				return p.fail('bytes can only contain ASCII literal characters', t.line)
			}
			text.write_string(if prefix.contains('r') {
				body
			} else {
				p.unescape_bytes(body, t.line)!
			})
		} else {
			text.write_string(if prefix.contains('r') { body } else { p.unescape(body, t.line)! })
		}
	}
	if !is_f {
		s := text.str()
		return &Node{
			kind: .constant
			line: first.line
			val:  if is_bytes { value.bytes(s.bytes()) } else { v(s) }
		}
	}
	flush(mut text, mut parts)
	return &Node{
		kind: .fstring
		line: first.line
		list: parts
	}
}

// flush makes a constant of the literal text of an f-string that has been read.
fn flush(mut text strings.Builder, mut parts []&Node) {
	if text.len > 0 {
		parts << &Node{
			kind: .constant
			val:  v(text.str())
		}
	}
}

// fstring reads the inside of an f-string, or of a format specification when depth > 0.
fn (mut p Parser) fstring(body string, is_raw bool, line_ int, depth int, mut text strings.Builder, mut parts []&Node) ! {
	mut line := line_
	mut i := 0
	mut literal := 0 // where the literal text starts
	for i < body.len {
		c := body[i]
		if c == `\\` && !is_raw && body[i..].starts_with('\\N{') {
			i = (body.index_after('}', i) or { body.len - 1 }) + 1
			continue
		}
		if c == `\\` && !is_raw && i + 1 < body.len && body[i + 1] !in [`{`, `}`] {
			i += 2
			continue
		}
		if c != `{` && c != `}` {
			i++
			continue
		}
		if depth == 0 && i + 1 < body.len && body[i + 1] == c {
			p.literal(body[literal..i + 1], is_raw, line, mut text)!
			i += 2
			literal = i
			continue
		}
		if c == `}` {
			return p.fail("f-string: single '}' is not allowed", line)
		}
		p.literal(body[literal..i], is_raw, line, mut text)!
		i = p.field(body, i + 1, is_raw, line + body[..i].count('\n'), depth, mut text, mut
			parts)!
		literal = i
	}
	p.literal(body[literal..], is_raw, line, mut text)!
}

fn (mut p Parser) literal(s string, is_raw bool, line int, mut text strings.Builder) ! {
	if s.len > 0 {
		text.write_string(if is_raw { s } else { p.unescape(s, line)! })
	}
}

// field reads a replacement field, whose expression starts at body[from], and returns where it
// ends.
fn (mut p Parser) field(body string, from int, is_raw bool, line int, depth int, mut text strings.Builder, mut parts []&Node) !int {
	if depth >= 2 {
		return p.fail('f-string: expressions nested too deeply', line)
	}
	mut i := from
	mut open := []u8{}
	for i < body.len {
		c := body[i]
		match c {
			`"`, `'` {
				end := scan_string(body, i)
				mut q := i
				for q > from && body[q - 1].is_letter() && i - q < 2 {
					q--
				}
				prefix := body[q..i].to_lower()
				fend := if prefix in ['f', 'fr', 'rf'] {
					scan_fstring(body, i, prefix.len == 2)
				} else {
					-1
				}
				if fend < 0 && end < 0 {
					return p.fail('f-string: unterminated string', line)
				}
				i = if fend >= 0 { fend } else { end }
				continue
			}
			`(`, `[`, `{` {
				if open.len >= 200 {
					return p.fail('f-string: too many nested parenthesis', line)
				}
				open << c
			}
			`#` {
				return p.fail("f-string expression part cannot include '#'", line)
			}
			`)`, `]`, `}` {
				if open.len == 0 {
					if c == `}` {
						break
					}
					return p.fail("f-string: unmatched '${c.ascii_str()}'", line)
				}
				o := open.pop()
				if (o == `(` && c != `)`) || (o == `[` && c != `]`) || (o == `{` && c != `}`) {
					return p.fail("f-string: closing parenthesis '${c.ascii_str()}' does not match opening parenthesis '${o.ascii_str()}'",
						line)
				}
			}
			`!`, `=`, `<`, `>` {
				if open.len == 0 {
					next := if i + 1 < body.len { body[i + 1] } else { u8(0) }
					if next == `=` {
						i += 2
						continue
					}
					if c in [`!`, `=`] {
						break
					}
				}
			}
			`:` {
				if open.len == 0 {
					break
				}
			}
			else {}
		}

		i++
	}
	code := body[from..i]
	if open.len > 0 {
		return p.fail("f-string: '${open.last().ascii_str()}' was never closed", line)
	}
	if i >= body.len {
		return p.fail("f-string: expecting '}'", line)
	}
	if code.trim_space() == '' {
		return p.fail('f-string: empty expression not allowed', line)
	}
	node := p.field_expression(code, line)!
	mut conversion := ''
	mut debug := false
	if body[i] == `=` {
		debug = true
		i++
		for i < body.len && body[i].is_space() {
			i++
		}
		p.literal(body[from..i], true, line, mut text)!
	}
	if i < body.len && body[i] == `!` {
		i++
		if i >= body.len {
			return p.fail("f-string: expecting '}'", line)
		}
		if body[i] !in [`s`, `r`, `a`] {
			return p.fail("f-string: invalid conversion character: expected 's', 'r', or 'a'", line)
		}
		conversion = body[i].ascii_str()
		i++
	}
	mut spec := &Node(unsafe { nil })
	if i < body.len && body[i] == `:` {
		end := scan_spec(body, i + 1, 0, 1)
		if end < 0 {
			return p.fail("f-string: expecting '}'", line)
		}
		mut spec_text := strings.new_builder(8)
		mut spec_parts := []&Node{}
		p.fstring(body[i + 1..end - 1], is_raw, line, depth + 1, mut spec_text, mut spec_parts)!
		flush(mut spec_text, mut spec_parts)
		spec = &Node{
			kind: .fstring
			line: line
			list: spec_parts
		}
		i = end - 1
	}
	if i >= body.len || body[i] != `}` {
		return p.fail("f-string: expecting '}'", line)
	}
	if debug && conversion == '' && spec == unsafe { nil } {
		conversion = 'r'
	}
	flush(mut text, mut parts)
	parts << &Node{
		kind: .formatted
		line: line
		s:    conversion
		a:    node
		b:    spec
	}
	return i + 1
}

fn (mut p Parser) field_expression(code string, line int) !&Node {
	// CPython puts the expression between parentheses too
	mut l := Lexer{
		src:  '(' + code + ')'
		name: p.name
		what: 'f-string: '
		line: line
	}
	l.tokenize()
	mut sub := Parser{
		toks: l.tokens
		name: p.name
		what: 'f-string: '
		lerr: l.err
		eof:  l.eof
	}
	if node := sub.eval() {
		return node
	} else {
		soft(err)!
		last := sub.last
		sub.i = 0
		sub.second = true
		sub.memo = map[int]Memo{}
		sub.eval() or { soft(err)! }
		return sub.fail('invalid syntax', sub.toks[last].line)
	}
}

// unescape replaces the escape sequences of a str literal.
fn (mut p Parser) unescape(s string, line int) !string {
	if !s.contains_u8(`\\`) {
		return s
	}
	mut sb := strings.new_builder(s.len)
	mut i := 0
	for i < s.len {
		if s[i] != `\\` || i + 1 >= s.len {
			sb.write_u8(s[i])
			i++
			continue
		}
		c := s[i + 1]
		start := i
		i += 2
		if simple := simple_escape(c) {
			sb.write_string(simple)
			continue
		}
		match c {
			`0`...`7` {
				mut n := u32(c - `0`)
				for _ in 0 .. 2 {
					if i < s.len && is_oct(s[i]) {
						n = n * 8 + u32(s[i] - `0`)
						i++
					}
				}
				unicodedata.write_code_point(mut sb, n)
			}
			`x`, `u`, `U` {
				size := match c {
					`x` { 2 }
					`u` { 4 }
					else { 8 }
				}

				mut n := u32(0)
				mut count := 0
				for count < size && i < s.len && s[i].is_hex_digit() {
					n = n * 16 + hex_value(s[i])
					i++
					count++
				}
				// the position is in the bytes that CPython decodes, where every
				// character that is not ASCII is an escape of 10
				from := escaped_len(s[..start])
				if count < size {
					what := match c {
						`x` { 'truncated \\xXX escape' }
						`u` { 'truncated \\uXXXX escape' }
						else { 'truncated \\UXXXXXXXX escape' }
					}

					return p.unicode_error(from, from + 1 + count, what, line)
				}
				if n > 0x10ffff {
					return p.unicode_error(from, from + 9, 'illegal Unicode character', line)
				}
				unicodedata.write_code_point(mut sb, n)
			}
			`N` {
				from := escaped_len(s[..start])
				if i >= s.len || s[i] != `{` {
					return p.unicode_error(from, from + 1, 'malformed \\N character escape', line)
				}
				end := s.index_after('}', i) or {
					return p.unicode_error(from, from + escaped_len(s[start..]) - 1,
						'malformed \\N character escape', line)
				}
				// there is no table of the names
				return p.unicode_error(from, from + end - start, 'unknown Unicode character name',
					line)
			}
			else {
				sb.write_u8(`\\`)
				sb.write_u8(c)
			}
		}
	}
	return sb.str()
}

fn (p &Parser) unicode_error(from int, to int, what string, line int) IError {
	return p.fail("(unicode error) 'unicodeescape' codec can't decode bytes in position ${from}-${to}: ${what}",
		line)
}

fn escaped_len(s string) int {
	mut n := 0
	for r in s.runes() {
		n += if r < 0x80 { 1 } else { 10 }
	}
	return n
}

fn hex_value(c u8) u32 {
	return u32(match c {
		`0`...`9` { c - `0` }
		`a`...`f` { c - `a` + 10 }
		else { c - `A` + 10 }
	})
}

fn simple_escape(c u8) ?string {
	return match c {
		`\n` { '' }
		`\\` { '\\' }
		`'` { "'" }
		`"` { '"' }
		`a` { '\x07' }
		`b` { '\x08' }
		`f` { '\x0c' }
		`n` { '\n' }
		`r` { '\r' }
		`t` { '\t' }
		`v` { '\x0b' }
		else { none }
	}
}

fn (mut p Parser) unescape_bytes(s string, line int) !string {
	mut out := []u8{cap: s.len}
	mut i := 0
	for i < s.len {
		if s[i] != `\\` || i + 1 >= s.len {
			out << s[i]
			i++
			continue
		}
		c := s[i + 1]
		start := i
		i += 2
		if simple := simple_escape(c) {
			out << simple.bytes()
			continue
		}
		match c {
			`0`...`7` {
				mut n := int(c - `0`)
				for _ in 0 .. 2 {
					if i < s.len && is_oct(s[i]) {
						n = n * 8 + int(s[i] - `0`)
						i++
					}
				}
				out << u8(n & 0xff)
			}
			`x` {
				if i + 1 >= s.len || !s[i].is_hex_digit() || !s[i + 1].is_hex_digit() {
					return p.fail('(value error) invalid \\x escape at position ${start}', line)
				}
				out << u8(hex_value(s[i]) * 16 + hex_value(s[i + 1]))
				i += 2
			}
			else {
				out << `\\`
				out << c
			}
		}
	}
	return out.bytestr()
}

// --------------------------------------------------------------------
// what CPython checks after parsing

struct Checker {
	name string
}

fn check(n &Node, name string) ! {
	c := Checker{name}
	c.node(n)!
}

fn (c Checker) fail(msg string, line int) IError {
	return syntax_error(msg, c.name, line)
}

fn (c Checker) node(n &Node) ! {
	if n == unsafe { nil } {
		return
	}
	match n.kind {
		.yield_ {
			return c.fail("'yield' outside function", n.line)
		}
		.await_ {
			return c.fail("'await' outside function", n.line)
		}
		.call {
			mut seen := []string{}
			for kw in n.kws {
				if kw.name != '' && kw.name in seen {
					return c.fail('keyword argument repeated: ${kw.name}', kw.line)
				}
				seen << kw.name
			}
		}
		.lambda {
			mut seen := []string{}
			for param in n.params {
				if param.name in seen {
					return c.fail("duplicate argument '${param.name}' in function definition", n.line)
				}
				seen << param.name
			}
		}
		.list_comp, .set_comp, .dict_comp, .generator {
			mut names := []string{}
			for clause in n.clauses {
				target_names(clause.target, mut names)
				if w := find_walrus(clause.iter, []) {
					return c.fail('assignment expression cannot be used in a comprehension iterable expression',
						w.line)
				}
			}
			mut inner := [n.a]
			if n.b != unsafe { nil } {
				inner << n.b
			}
			for clause in n.clauses {
				inner << clause.ifs
			}
			for e in inner {
				if w := find_walrus(e, names) {
					return c.fail("assignment expression cannot rebind comprehension iteration variable '${w.s}'",
						w.line)
				}
			}
		}
		else {}
	}

	for e in children(n) {
		c.node(e)!
	}
}

fn children(n &Node) []&Node {
	mut out := []&Node{}
	for e in [n.a, n.b, n.c] {
		if e != unsafe { nil } {
			out << e
		}
	}
	out << n.list
	for kw in n.kws {
		out << kw.node
	}
	for param in n.params {
		if param.default != unsafe { nil } {
			out << param.default
		}
	}
	for clause in n.clauses {
		out << clause.target
		out << clause.iter
		out << clause.ifs
	}
	return out
}

fn target_names(n &Node, mut names []string) {
	if n.kind == .name {
		names << n.s
	} else if n.kind in [.tuple, .list] {
		for e in n.list {
			target_names(e, mut names)
		}
	} else if n.kind == .starred {
		target_names(n.a, mut names)
	}
}

// find_walrus finds an assignment expression, to one of the names when there are any, that is not
// inside of a lambda.
fn find_walrus(n &Node, names []string) ?&Node {
	if n.kind == .walrus && (names.len == 0 || n.s in names) {
		return n
	}
	if n.kind == .lambda {
		return none
	}
	for e in children(n) {
		if w := find_walrus(e, names) {
			return w
		}
	}
	return none
}
