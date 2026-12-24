module re

// The parser: a pattern becomes a tree of nodes. The grammar, its quirks and the messages of its
// errors are those of CPython's Lib/re/_parser.py, Copyright (c) 1998-2001 by Secret Labs AB.

// max_repeat is `*`'s and `+`'s maximum, and more than any width.
const max_repeat = i64(4294967295)

const flag_ignorecase = 1
const flag_multiline = 2
const flag_dotall = 4
const flag_verbose = 8
const flag_ascii = 16
const flag_unicode = 32
const type_flags = flag_ascii | flag_unicode

enum NodeKind as u8 {
	literal     // ch
	not_literal // ch
	any
	set          // items, negated
	at           // at
	branch       // alts
	group        // number (0: none), add_flags, del_flags, alts[0]
	repeat       // min, max, mode, alts[0]
	backref      // number
	conditional  // number, alts[0], alts[1] when there is one
	look         // behind, negated, alts[0]
	atomic_group // alts[0]
}

enum At as u8 {
	beginning
	end
	beginning_string
	end_string
	boundary
	non_boundary
}

enum Mode as u8 {
	greedy
	lazy
	possessive
}

enum Category as u8 {
	digit
	space
	word
}

// SetItem is a member of a set: the characters lo to hi, or a category.
struct SetItem {
	lo          i32
	hi          i32
	is_category bool
	category    Category
	negated     bool
}

struct Node {
	kind      NodeKind
	at        At
	mode      Mode
	behind    bool
	negated   bool
	ch        i32
	number    int
	add_flags int
	del_flags int
	min       i64
	max       i64
	items     []SetItem
	alts      [][]Node
}

struct Width {
	lo i64
	hi i64
}

// Token is a character of the pattern, or a backslash and a character. Its length is 0 at the end.
struct Token {
	ch  rune
	len int
}

struct Parser {
	chars []rune
mut:
	index        int
	next         Token
	flags        int
	widths       []Width // of the groups; lo is -1 while a group is open
	names        map[string]int
	lookbehind   int = -1 // the number of groups before the lookbehind that is being parsed
	conditionals []int // number, position
	verbose      bool  // (?x) was found: the whole pattern has to be parsed again
}

fn (t Token) is(c rune) bool {
	return t.len == 1 && t.ch == c
}

fn (t Token) str() string {
	return match t.len {
		0 { '' }
		1 { char_str(t.ch) }
		else { '\\' + char_str(t.ch) }
	}
}

fn (t Token) is_digit() bool {
	return t.len == 1 && t.ch >= `0` && t.ch <= `9`
}

fn (t Token) is_octal() bool {
	return t.len == 1 && t.ch >= `0` && t.ch <= `7`
}

fn is_ascii_letter(c rune) bool {
	return (c >= `a` && c <= `z`) || (c >= `A` && c <= `Z`)
}

// pattern_error is Python's re.error.
fn pattern_error(msg string, chars []rune, pos int) IError {
	mut line := 1
	mut column := pos + 1
	mut lines := false
	for i, c in chars {
		if c == `\n` {
			lines = true
			if i < pos {
				line++
				column = pos - i
			}
		}
	}
	if lines {
		return error('${msg} at position ${pos} (line ${line}, column ${column})')
	}
	return error('${msg} at position ${pos}')
}

fn (p &Parser) tell() int {
	return p.index - p.next.len
}

fn (p &Parser) err(msg string, offset int) IError {
	return pattern_error(msg, p.chars, p.tell() - offset)
}

fn (mut p Parser) advance() ! {
	if p.index >= p.chars.len {
		p.next = Token{}
		return
	}
	c := p.chars[p.index]
	if c == `\\` {
		if p.index + 1 >= p.chars.len {
			return pattern_error('bad escape (end of pattern)', p.chars, p.chars.len - 1)
		}
		p.next = Token{p.chars[p.index + 1], 2}
	} else {
		p.next = Token{c, 1}
	}
	p.index += p.next.len
}

fn (mut p Parser) get() !Token {
	t := p.next
	p.advance()!
	return t
}

fn (mut p Parser) accept(c rune) !bool {
	if p.next.is(c) {
		p.advance()!
		return true
	}
	return false
}

fn (mut p Parser) seek(index int) ! {
	p.index = index
	p.advance()!
}

fn (mut p Parser) get_until(terminator rune, name string) !string {
	mut result := ''
	mut len := 0
	for {
		t := p.get()!
		if t.len == 0 {
			if len == 0 {
				return p.err('missing ${name}', 0)
			}
			return p.err('missing ${char_str(terminator)}, unterminated name', len)
		}
		if t.is(terminator) {
			if len == 0 {
				return p.err('missing ${name}', 1)
			}
			break
		}
		result += t.str()
		len += t.len
	}
	return result
}

// hex_escape reads the digits of \x, \u and \U.
fn (mut p Parser) hex_escape(letter rune, digits int) !i32 {
	mut seq := '\\' + char_str(letter)
	mut code := i64(0)
	for _ in 0 .. digits {
		d := hex_digit(p.next)
		if d < 0 {
			break
		}
		code = code * 16 + d
		seq += p.next.str()
		p.advance()!
	}
	if seq.len != digits + 2 {
		return p.err('incomplete escape ${seq}', seq.len)
	}
	if code > 0x10ffff {
		return p.err('bad escape ${seq}', seq.len)
	}
	return i32(code)
}

fn hex_digit(t Token) int {
	if t.len != 1 {
		return -1
	}
	return match t.ch {
		`0`...`9` { int(t.ch - `0`) }
		`a`...`f` { int(t.ch - `a`) + 10 }
		`A`...`F` { int(t.ch - `A`) + 10 }
		else { -1 }
	}
}

// named_escape is \N{...}. V has no table of the characters' names.
fn (mut p Parser) named_escape() !i32 {
	if !p.accept(`{`)! {
		return p.err('missing {', 0)
	}
	name := p.get_until(`}`, 'character name')!
	return p.err('undefined character name ${repr(name)}', name.runes().len + 4)
}

fn simple_escape(c rune) i32 {
	return match c {
		`a` { 7 }
		`b` { 8 }
		`f` { 12 }
		`n` { 10 }
		`r` { 13 }
		`t` { 9 }
		`v` { 11 }
		`\\` { 92 }
		else { -1 }
	}
}

fn category_escape(c rune) ?SetItem {
	category := match c {
		`d`, `D` { Category.digit }
		`s`, `S` { Category.space }
		`w`, `W` { Category.word }
		else { return none }
	}
	return SetItem{
		is_category: true
		category:    category
		negated:     c in [`D`, `S`, `W`]
	}
}

fn single(ch i32) SetItem {
	return SetItem{
		lo: ch
		hi: ch
	}
}

// class_escape is an escape inside of a set. The second result tells a character from a category.
fn (mut p Parser) class_escape(c rune) !(SetItem, bool) {
	simple := simple_escape(c)
	if simple >= 0 {
		return single(simple), true
	}
	if item := category_escape(c) {
		return item, false
	}
	match c {
		`x` {
			return single(p.hex_escape(c, 2)!), true
		}
		`u` {
			return single(p.hex_escape(c, 4)!), true
		}
		`U` {
			return single(p.hex_escape(c, 8)!), true
		}
		`N` {
			return single(p.named_escape()!), true
		}
		`0`...`7` {
			mut seq := '\\' + char_str(c)
			mut code := i32(c) - 48
			for _ in 0 .. 2 {
				if !p.next.is_octal() {
					break
				}
				code = code * 8 + i32(p.next.ch) - 48
				seq += p.next.str()
				p.advance()!
			}
			if code > 0o377 {
				return p.err('octal escape value ${seq} outside of range 0-0o377', seq.len)
			}
			return single(code), true
		}
		else {}
	}
	if is_ascii_letter(c) || (c >= `0` && c <= `9`) {
		return p.err('bad escape \\${char_str(c)}', 2)
	}
	return single(i32(c)), true
}

fn (mut p Parser) escape(c rune) !Node {
	match c {
		`A` {
			return Node{
				kind: .at
				at:   .beginning_string
			}
		}
		`Z` {
			return Node{
				kind: .at
				at:   .end_string
			}
		}
		`b` {
			return Node{
				kind: .at
				at:   .boundary
			}
		}
		`B` {
			return Node{
				kind: .at
				at:   .non_boundary
			}
		}
		else {}
	}
	if item := category_escape(c) {
		return Node{
			kind:  .set
			items: [item]
		}
	}
	simple := simple_escape(c)
	if simple >= 0 {
		return literal(simple)
	}
	match c {
		`x` {
			return literal(p.hex_escape(c, 2)!)
		}
		`u` {
			return literal(p.hex_escape(c, 4)!)
		}
		`U` {
			return literal(p.hex_escape(c, 8)!)
		}
		`N` {
			return literal(p.named_escape()!)
		}
		`0` {
			mut code := i32(0)
			for _ in 0 .. 2 {
				if !p.next.is_octal() {
					break
				}
				code = code * 8 + i32(p.next.ch) - 48
				p.advance()!
			}
			return literal(code)
		}
		`1`...`9` {
			// an octal escape or the number of a group
			mut seq := '\\' + char_str(c)
			mut number := int(c) - 48
			if p.next.is_digit() {
				second := p.get()!
				seq += second.str()
				number = number * 10 + int(second.ch) - 48
				if c <= `7` && second.is_octal() && p.next.is_octal() {
					third := p.get()!
					seq += third.str()
					code := (i32(c) - 48) * 64 + (i32(second.ch) - 48) * 8 + i32(third.ch) - 48
					if code > 0o377 {
						return p.err('octal escape value ${seq} outside of range 0-0o377',
							seq.len)
					}
					return literal(code)
				}
			}
			if number < p.widths.len {
				if p.widths[number].lo < 0 {
					return p.err('cannot refer to an open group', seq.len)
				}
				p.check_lookbehind(number)!
				return Node{
					kind:   .backref
					number: number
				}
			}
			return p.err('invalid group reference ${number}', seq.len - 1)
		}
		else {}
	}
	if is_ascii_letter(c) {
		return p.err('bad escape \\${char_str(c)}', 2)
	}
	return literal(i32(c))
}

fn literal(ch i32) Node {
	return Node{
		kind: .literal
		ch:   ch
	}
}

fn (p &Parser) check_lookbehind(number int) ! {
	if p.lookbehind >= 0 {
		if number >= p.widths.len || p.widths[number].lo < 0 {
			return p.err('cannot refer to an open group', 0)
		}
		if number >= p.lookbehind {
			return p.err('cannot refer to group defined in the same lookbehind subpattern', 0)
		}
	}
}

// parse parses a pattern: its nodes, and the parser with the flags and the names of the groups.
fn parse(pattern string, flags int) !([]Node, Parser) {
	mut p := Parser{
		chars:  decode(pattern)
		flags:  flags
		widths: [Width{-1, -1}]
	}
	p.advance()!
	nodes := p.parse_sub(flags & flag_verbose != 0, 0) or {
		if !p.verbose {
			return err
		}
		return parse(pattern, flags | flag_verbose)
	}
	if p.flags & type_flags == type_flags {
		return error('ASCII and UNICODE flags are incompatible')
	}
	if p.next.len > 0 {
		return p.err('unbalanced parenthesis', 0)
	}
	for i := 0; i < p.conditionals.len; i += 2 {
		if p.conditionals[i] >= p.widths.len {
			return pattern_error('invalid group reference ${p.conditionals[i]}', p.chars,
				p.conditionals[i + 1])
		}
	}
	return nodes, p
}

// parse_sub parses an alternation: a|b|c
fn (mut p Parser) parse_sub(verbose bool, nested int) ![]Node {
	mut alts := [][]Node{}
	for {
		alts << p.parse_sequence(verbose, nested + 1, nested == 0 && alts.len == 0)!
		if !p.accept(`|`)! {
			break
		}
	}
	if alts.len == 1 {
		return alts[0]
	}
	// an alternation of characters is a set
	mut items := []SetItem{}
	for alt in alts {
		if alt.len == 1 && alt[0].kind == .literal {
			items << single(alt[0].ch)
		} else if alt.len == 1 && alt[0].kind == .set && !alt[0].negated {
			items << alt[0].items
		} else {
			return [Node{
				kind: .branch
				alts: alts
			}]
		}
	}
	return [Node{
		kind:  .set
		items: items
	}]
}

fn (mut p Parser) parse_sequence(verbose bool, nested int, first bool) ![]Node {
	mut nodes := []Node{}
	for {
		t := p.next
		if t.len == 0 || t.is(`|`) || t.is(`)`) {
			break
		}
		p.advance()!
		if t.len == 2 {
			nodes << p.escape(t.ch)!
			continue
		}
		if verbose {
			if t.ch in [` `, `\t`, `\n`, `\r`, `\v`, `\f`] {
				continue
			}
			if t.ch == `#` {
				for {
					c := p.get()!
					if c.len == 0 || c.is(`\n`) {
						break
					}
				}
				continue
			}
		}
		match t.ch {
			`[` {
				nodes << p.parse_set()!
			}
			`*`, `+`, `?`, `{` {
				p.parse_repeat(t.ch, mut nodes)!
			}
			`.` {
				nodes << Node{
					kind: .any
				}
			}
			`(` {
				p.parse_group(verbose, nested, first && nodes.len == 0, mut nodes)!
			}
			`^` {
				nodes << Node{
					kind: .at
					at:   .beginning
				}
			}
			`$` {
				nodes << Node{
					kind: .at
					at:   .end
				}
			}
			else {
				nodes << literal(i32(t.ch))
			}
		}
	}
	// unpack the groups that neither capture nor set flags
	if nodes.any(it.is_plain_group()) {
		mut unpacked := []Node{cap: nodes.len}
		for node in nodes {
			if node.is_plain_group() {
				unpacked << node.alts[0]
			} else {
				unpacked << node
			}
		}
		return unpacked
	}
	return nodes
}

fn (n &Node) is_plain_group() bool {
	return n.kind == .group && n.number == 0 && n.add_flags == 0 && n.del_flags == 0
}

fn (mut p Parser) parse_set() !Node {
	here := p.tell() - 1
	mut items := []SetItem{}
	negated := p.accept(`^`)!
	for {
		t := p.get()!
		if t.len == 0 {
			return p.err('unterminated character set', p.tell() - here)
		}
		if t.is(`]`) && items.len > 0 {
			break
		}
		mut item := single(i32(t.ch))
		mut is_char := true
		if t.len == 2 {
			item, is_char = p.class_escape(t.ch)!
		}
		if p.accept(`-`)! {
			// potential range
			that := p.get()!
			if that.len == 0 {
				return p.err('unterminated character set', p.tell() - here)
			}
			if that.is(`]`) {
				items << item
				items << single(45)
				break
			}
			mut last := single(i32(that.ch))
			mut last_is_char := true
			if that.len == 2 {
				last, last_is_char = p.class_escape(that.ch)!
			}
			if !is_char || !last_is_char || last.lo < item.lo {
				return p.err('bad character range ${t}-${that}', t.len + 1 + that.len)
			}
			items << SetItem{
				lo: item.lo
				hi: last.lo
			}
		} else {
			items << item
		}
	}
	if items.len == 1 && !items[0].is_category && items[0].lo == items[0].hi {
		return Node{
			kind: if negated { NodeKind.not_literal } else { NodeKind.literal }
			ch:   items[0].lo
		}
	}
	return Node{
		kind:    .set
		negated: negated
		items:   items
	}
}

fn (mut p Parser) parse_repeat(c rune, mut nodes []Node) ! {
	here := p.tell()
	mut min := i64(0)
	mut max := max_repeat
	match c {
		`?` {
			max = 1
		}
		`+` {
			min = 1
		}
		`{` {
			if p.next.is(`}`) {
				nodes << literal(i32(c))
				return
			}
			lo := p.parse_count()!
			mut hi := lo
			if p.accept(`,`)! {
				hi = p.parse_count()!
			}
			if !p.accept(`}`)! {
				nodes << literal(i32(c))
				p.seek(here)!
				return
			}
			if lo >= max_repeat || hi >= max_repeat {
				return error('the repetition number is too large')
			}
			if lo >= 0 {
				min = lo
			}
			if hi >= 0 {
				max = hi
				if max < min {
					return p.err('min repeat greater than max repeat', p.tell() - here)
				}
			}
		}
		else {}
	}
	// figure out which item to repeat
	if nodes.len == 0 || nodes.last().kind == .at {
		return p.err('nothing to repeat', p.tell() - here + 1)
	}
	item := nodes.pop()
	if item.kind == .repeat {
		return p.err('multiple repeat', p.tell() - here + 1)
	}
	mode := if p.accept(`?`)! {
		Mode.lazy
	} else if p.accept(`+`)! {
		Mode.possessive
	} else {
		Mode.greedy
	}
	nodes << Node{
		kind: .repeat
		min:  min
		max:  max
		mode: mode
		alts: [if item.is_plain_group() { item.alts[0] } else { [item] }]
	}
}

// parse_count reads a number of {m,n}; -1 when there is none.
fn (mut p Parser) parse_count() !i64 {
	mut n := i64(-1)
	for p.next.is_digit() {
		n = if n < 0 { i64(0) } else { n * 10 }
		n += i64(p.next.ch) - 48
		if n > max_repeat {
			n = max_repeat
		}
		p.advance()!
	}
	return n
}

// parse_group parses what comes after a `(`. Comments and flags for the whole pattern add no node.
fn (mut p Parser) parse_group(verbose bool, nested int, first bool, mut nodes []Node) ! {
	start := p.tell() - 1
	mut name := ''
	mut capture := true
	mut is_atomic := false
	mut add_flags := 0
	mut del_flags := 0
	if p.accept(`?`)! {
		t := p.get()!
		if t.len == 0 {
			return p.err('unexpected end of pattern', 0)
		}
		c := if t.len == 1 { t.ch } else { rune(0) }
		match c {
			`P` {
				if p.accept(`<`)! {
					name = p.parse_name(`>`)!
				} else if p.accept(`=`)! {
					ref := p.parse_name(`)`)!
					len := ref.runes().len
					number := p.names[ref] or {
						return p.err('unknown group name ${repr(ref)}', len + 1)
					}
					if p.widths[number].lo < 0 {
						return p.err('cannot refer to an open group', len + 1)
					}
					p.check_lookbehind(number)!
					nodes << Node{
						kind:   .backref
						number: number
					}
					return
				} else {
					e := p.get()!
					if e.len == 0 {
						return p.err('unexpected end of pattern', 0)
					}
					return p.err('unknown extension ?P${e}', e.len + 2)
				}
			}
			`:` {
				capture = false
			}
			`#` {
				for {
					if p.next.len == 0 {
						return p.err('missing ), unterminated comment', p.tell() - start)
					}
					if p.get()!.is(`)`) {
						break
					}
				}
				return
			}
			`=`, `!`, `<` {
				nodes << p.parse_look(c, start, verbose, nested)!
				return
			}
			`(` {
				nodes << p.parse_conditional(start, verbose, nested)!
				return
			}
			`>` {
				capture = false
				is_atomic = true
			}
			else {
				if c != `-` && flag_of(t) == 0 && c != `L` {
					return p.err('unknown extension ?${t}', t.len + 1)
				}
				mut global := false
				add_flags, del_flags, global = p.parse_flags(t)!
				if global {
					if !first {
						return p.err('global flags not at the start of the expression',
							p.tell() - start)
					}
					if p.flags & flag_verbose != 0 && !verbose {
						p.verbose = true
						return error('verbose')
					}
					return
				}
				capture = false
			}
		}
	}
	mut number := 0
	if capture {
		number = p.widths.len
		p.widths << Width{-1, -1}
		if name != '' {
			if other := p.names[name] {
				return p.err('redefinition of group name ${repr(name)} as group ${number}; was group ${other}',
					name.runes().len + 1)
			}
			p.names[name] = number
		}
	}
	sub_verbose := (verbose || add_flags & flag_verbose != 0) && del_flags & flag_verbose == 0
	body := p.parse_sub(sub_verbose, nested + 1)!
	if !p.accept(`)`)! {
		return p.err('missing ), unterminated subpattern', p.tell() - start)
	}
	if capture {
		p.widths[number] = p.width(body)
	}
	nodes << Node{
		kind:      if is_atomic { NodeKind.atomic_group } else { NodeKind.group }
		number:    number
		add_flags: add_flags
		del_flags: del_flags
		alts:      [body]
	}
}

fn (mut p Parser) parse_name(terminator rune) !string {
	name := p.get_until(terminator, 'group name')!
	if !is_identifier(name) {
		return p.err('bad character in group name ${repr(name)}', name.runes().len + 1)
	}
	return name
}

fn (mut p Parser) parse_look(kind rune, start int, verbose bool, nested int) !Node {
	mut c := kind
	mut behind := false
	outer := p.lookbehind
	if c == `<` {
		t := p.get()!
		if t.len == 0 {
			return p.err('unexpected end of pattern', 0)
		}
		if !t.is(`=`) && !t.is(`!`) {
			return p.err('unknown extension ?<${t}', t.len + 2)
		}
		c = t.ch
		behind = true
		if outer < 0 {
			p.lookbehind = p.widths.len
		}
	}
	body := p.parse_sub(verbose, nested + 1)!
	p.lookbehind = outer
	if !p.accept(`)`)! {
		return p.err('missing ), unterminated subpattern', p.tell() - start)
	}
	return Node{
		kind:    .look
		behind:  behind
		negated: c == `!`
		alts:    [body]
	}
}

fn (mut p Parser) parse_conditional(start int, verbose bool, nested int) !Node {
	name := p.get_until(`)`, 'group name')!
	len := name.runes().len
	mut number := 0
	if is_identifier(name) {
		number = p.names[name] or { return p.err('unknown group name ${repr(name)}', len + 1) }
	} else {
		if name.len > 18 || !name.bytes().all(it.is_digit()) {
			return p.err('bad character in group name ${repr(name)}', len + 1)
		}
		number = name.int()
		if number == 0 {
			return p.err('bad group number', len + 1)
		}
		p.conditionals << number
		p.conditionals << p.tell() - len - 1
	}
	p.check_lookbehind(number)!
	mut alts := [p.parse_sequence(verbose, nested + 1, false)!]
	if p.accept(`|`)! {
		alts << p.parse_sequence(verbose, nested + 1, false)!
		if p.next.is(`|`) {
			return p.err('conditional backref with more than two branches', 0)
		}
	}
	if !p.accept(`)`)! {
		return p.err('missing ), unterminated subpattern', p.tell() - start)
	}
	return Node{
		kind:   .conditional
		number: number
		alts:   alts
	}
}

fn flag_of(t Token) int {
	if t.len != 1 {
		return 0
	}
	return match t.ch {
		`i` { flag_ignorecase }
		`m` { flag_multiline }
		`s` { flag_dotall }
		`x` { flag_verbose }
		`a` { flag_ascii }
		`u` { flag_unicode }
		else { 0 }
	}
}

// parse_flags parses the flags that `(?i-s:...)` adds and removes, or those that `(?i)` sets for the
// whole pattern (true).
fn (mut p Parser) parse_flags(first Token) !(int, int, bool) {
	mut t := first
	mut add := 0
	mut del := 0
	if !t.is(`-`) {
		for {
			if t.is(`L`) {
				return p.err("bad inline flags: cannot use 'L' flag with a str pattern", 0)
			}
			flag := flag_of(t)
			add |= flag
			if flag & type_flags != 0 && add & type_flags != flag {
				return p.err("bad inline flags: flags 'a', 'u' and 'L' are incompatible", 0)
			}
			t = p.get()!
			if t.len == 0 {
				return p.err('missing -, : or )', 0)
			}
			if t.is(`)`) || t.is(`-`) || t.is(`:`) {
				break
			}
			if flag_of(t) == 0 && !t.is(`L`) {
				return p.err(if t.is_alpha() { 'unknown flag' } else { 'missing -, : or )' }, t.len)
			}
		}
	}
	if t.is(`)`) {
		p.flags |= add
		return 0, 0, true
	}
	if t.is(`-`) {
		t = p.get()!
		if t.len == 0 {
			return p.err('missing flag', 0)
		}
		if flag_of(t) == 0 && !t.is(`L`) {
			return p.err(if t.is_alpha() { 'unknown flag' } else { 'missing flag' }, t.len)
		}
		for {
			flag := flag_of(t)
			if flag & type_flags != 0 || flag == 0 {
				return p.err("bad inline flags: cannot turn off flags 'a', 'u' and 'L'", 0)
			}
			del |= flag
			t = p.get()!
			if t.len == 0 {
				return p.err('missing :', 0)
			}
			if t.is(`:`) {
				break
			}
			if flag_of(t) == 0 && !t.is(`L`) {
				return p.err(if t.is_alpha() { 'unknown flag' } else { 'missing :' }, t.len)
			}
		}
	}
	if add & del != 0 {
		return p.err('bad inline flags: flag turned on and off', 1)
	}
	return add, del, false
}

fn (t Token) is_alpha() bool {
	return t.len == 1 && (is_ascii_letter(t.ch) || (t.ch >= 0x80 && is_word(i32(t.ch))))
}

fn is_identifier(s string) bool {
	for i, c in decode(s) {
		if is_ascii_letter(c) || c == `_` {
			continue
		}
		if c < 0x80 {
			if i == 0 || c < `0` || c > `9` {
				return false
			}
		} else if !is_word(i32(c)) || (i == 0 && is_digit(i32(c))) {
			return false
		}
	}
	return s != ''
}

// width is how many characters the nodes match, at least and at most.
fn (p &Parser) width(nodes []Node) Width {
	mut lo := i64(0)
	mut hi := i64(0)
	for node in nodes {
		mut w := Width{}
		match node.kind {
			.literal, .not_literal, .any, .set {
				w = Width{1, 1}
			}
			.group, .atomic_group {
				w = p.width(node.alts[0])
			}
			.repeat {
				body := p.width(node.alts[0])
				w = Width{times(body.lo, node.min), times(body.hi, node.max)}
			}
			.backref {
				w = p.widths[node.number]
			}
			.branch, .conditional {
				w = p.width(node.alts[0])
				for alt in node.alts[1..] {
					other := p.width(alt)
					w = Width{if other.lo < w.lo { other.lo } else { w.lo }, if other.hi > w.hi {
						other.hi
					} else {
						w.hi
					}}
				}
				if node.kind == .conditional && node.alts.len == 1 {
					w = Width{0, w.hi}
				}
			}
			.at, .look {}
		}

		lo += w.lo
		hi += w.hi
	}
	return Width{if lo < max_repeat { lo } else { max_repeat - 1 }, if hi < max_repeat {
		hi
	} else {
		max_repeat
	}}
}

fn times(a i64, b i64) i64 {
	if a == 0 || b == 0 {
		return 0
	}
	return if a > max_repeat / b { max_repeat } else { a * b }
}

// repr is Python's repr() of a string.
fn repr(s string) string {
	quote := if s.contains("'") && !s.contains('"') { '"' } else { "'" }
	mut out := quote
	for c in decode(s) {
		out += match true {
			c == `\\` { '\\\\' }
			c == `\n` { '\\n' }
			c == `\r` { '\\r' }
			c == `\t` { '\\t' }
			char_str(c) == quote { '\\' + quote }
			c < 0x20 || c == 0x7f { '\\x${u8(c).hex()}' }
			else { char_str(c) }
		}
	}
	return out + quote
}
