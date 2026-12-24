module re

import math.bits

// The compiler: the tree of nodes becomes a list of instructions, for the matcher.

enum Op as u8 {
	str          // the y bytes at x of `literals`, which begin with ch
	item         // a character
	repeat       // a character, min times and `more` times more
	split        // go on at x, or else at y
	jump         // go to x
	save         // the group that has register x begins
	close        // the group that has register x, number y, ends
	at           // a position: `at`
	peek         // a character that comes next, or before
	look         // a lookahead or lookbehind of y characters, until x
	look_end     // the end of it
	atomic_start // what matches until atomic_end is final: its other alternatives are dropped
	atomic_end
	loop_start  // a loop with the registers y and y + 1, whose `loop` is at x
	loop        // go to x for one more time, or go on
	backref     // the text of the group that has register y
	conditional // go on at x if the group that has register y took part, else at `other`
	matched     // the end of the pattern
}

// Kind is what a character has to be.
enum Kind as u8 {
	byte     // ch
	not_byte // anything but ch, which is ASCII
	any      // anything
	set      // a member of `set`
}

struct Inst {
mut:
	op        Op
	kind      Kind
	ch        u8
	at        At
	mode      Mode
	negated   bool
	behind    bool
	narrow    bool // matches only ASCII characters
	fold      bool // compare lowercase characters
	ascii     bool // re.ASCII
	multiline bool
	x         i32
	y         i32
	min       i32
	more      i32 // -1: no limit
	set       i32 // in `sets`
	other     i32 // of a conditional: where to go when the group did not take part
	next      i32 = -1 // in `firsts`: what can come next (of split: at x); -1 when anything can
	next_y    i32 = -1 // of split: what can come at y
	byte      i32 = -1 // of repeat: the only byte that can come next
}

struct Compiler {
	parser Parser
mut:
	code      []Inst
	sets      []Set
	firsts    []u64
	literals  []u8
	registers int
	budget    int
}

fn compile_pattern(pattern string, flags int) !&Regex {
	nodes, parser := parse(pattern, flags)!
	mut c := Compiler{
		parser:    parser
		code:      []Inst{cap: 2 * nodes.len + 2}
		registers: 2 * (parser.widths.len - 1)
	}
	c.sequence(nodes, parser.flags)!
	c.emit(Inst{
		op: .matched
	})
	for pc in 0 .. c.code.len {
		c.look_forward(pc)
	}
	mut first := -1
	if index, _ := c.what_comes(0) {
		first = index
	}
	prefix, whole := c.prefix()
	return &Regex{
		pattern:   pattern
		groups:    parser.widths.len - 1
		names:     parser.names
		code:      c.code
		sets:      c.sets
		firsts:    c.firsts
		literals:  c.literals
		registers: c.registers
		anchored:  c.anchored()
		prefix:    prefix
		whole:     whole
		rare:      rarest(prefix)
		first:     first
		min_len:   int(parser.width(nodes).lo)
	}
}

fn (mut c Compiler) emit(i Inst) int {
	c.code << i
	return c.code.len - 1
}

fn is_cased(ch i32, flags int) bool {
	return flags & flag_ignorecase != 0
		&& (is_ascii_letter(ch) || (ch >= 0x80 && flags & flag_ascii == 0))
}

fn combine(flags int, node Node) int {
	mut f := flags
	if node.add_flags & type_flags != 0 {
		f &= ~type_flags
	}
	return (f | node.add_flags) & ~node.del_flags
}

fn (mut c Compiler) sequence(nodes []Node, flags int) ! {
	mut i := 0
	for i < nodes.len {
		if nodes[i].kind != .literal || is_cased(nodes[i].ch, flags) {
			c.node(nodes[i], flags)!
			i++
			continue
		}
		start := c.literals.len
		for i < nodes.len && nodes[i].kind == .literal && !is_cased(nodes[i].ch, flags) {
			encode(mut c.literals, nodes[i].ch)
			i++
		}
		c.emit(Inst{
			op: .str
			ch: c.literals[start]
			x:  i32(start)
			y:  i32(c.literals.len - start)
		})
	}
}

fn (mut c Compiler) node(node Node, flags int) ! {
	match node.kind {
		.literal, .not_literal, .any, .set {
			c.emit(c.item(node, flags))
		}
		.at {
			mut at := node.at
			if flags & flag_multiline == 0 && at == .beginning {
				at = .beginning_string
			}
			c.emit(Inst{
				op:        .at
				at:        at
				multiline: flags & flag_multiline != 0
				ascii:     flags & flag_ascii != 0
			})
		}
		.group {
			if node.number == 0 {
				c.sequence(node.alts[0], combine(flags, node))!
				return
			}
			register := i32(2 * (node.number - 1))
			c.emit(Inst{
				op: .save
				x:  register
			})
			c.sequence(node.alts[0], flags)!
			c.emit(Inst{
				op: .close
				x:  register + 1
				y:  i32(node.number)
			})
		}
		.atomic_group {
			c.emit(Inst{
				op: .atomic_start
			})
			c.sequence(node.alts[0], flags)!
			c.emit(Inst{
				op: .atomic_end
			})
		}
		.branch {
			mut jumps := []int{cap: node.alts.len}
			for i, alt in node.alts {
				if i == node.alts.len - 1 {
					c.sequence(alt, flags)!
					break
				}
				split := c.emit(Inst{
					op: .split
				})
				c.code[split].x = i32(c.code.len)
				c.sequence(alt, flags)!
				jumps << c.emit(Inst{
					op: .jump
				})
				c.code[split].y = i32(c.code.len)
			}
			for jump in jumps {
				c.code[jump].x = i32(c.code.len)
			}
		}
		.backref {
			c.emit(Inst{
				op:    .backref
				y:     i32(2 * (node.number - 1))
				fold:  flags & flag_ignorecase != 0
				ascii: flags & flag_ascii != 0
			})
		}
		.conditional {
			conditional := c.emit(Inst{
				op: .conditional
				y:  i32(2 * (node.number - 1))
			})
			c.code[conditional].x = i32(c.code.len)
			c.sequence(node.alts[0], flags)!
			if node.alts.len > 1 {
				jump := c.emit(Inst{
					op: .jump
				})
				c.code[conditional].other = i32(c.code.len)
				c.sequence(node.alts[1], flags)!
				c.code[jump].x = i32(c.code.len)
			} else {
				c.code[conditional].other = i32(c.code.len)
			}
		}
		.look {
			c.look(node, flags)!
		}
		.repeat {
			c.repeat(node, flags)!
		}
	}
}

// item is the instruction for one character: a literal, `.` or a set.
fn (mut c Compiler) item(node Node, flags int) Inst {
	mut set := Set{}
	match node.kind {
		.any {
			return if flags & flag_dotall != 0 {
				Inst{
					op:   .item
					kind: .any
				}
			} else {
				Inst{
					op:   .item
					kind: .not_byte
					ch:   `\n`
				}
			}
		}
		.set {
			set = new_set(node.items, node.negated, flags)
		}
		else {
			if node.ch < 0x80 && !is_cased(node.ch, flags) {
				return Inst{
					op:     .item
					kind:   if node.kind == .literal { .byte } else { .not_byte }
					ch:     u8(node.ch)
					narrow: node.kind == .literal
				}
			}
			set = new_set([single(node.ch)], node.kind == .not_literal, flags)
		}
	}

	if set.rest == .everything {
		lo, hi := ~set.bytes[0], ~set.bytes[1]
		if lo == 0 && hi == 0 {
			return Inst{
				op:   .item
				kind: .any
			}
		}
		if (lo == 0 && hi & (hi - 1) == 0) || (hi == 0 && lo & (lo - 1) == 0) {
			return Inst{
				op:   .item
				kind: .not_byte
				ch:   u8(if lo == 0 {
					64 + bits.trailing_zeros_64(hi)
				} else {
					bits.trailing_zeros_64(lo)
				})
			}
		}
	}
	c.sets << set
	return Inst{
		op:     .item
		kind:   .set
		set:    i32(c.sets.len - 1)
		narrow: set.rest == .nothing
	}
}

// single_item is the instruction for the nodes, when they are one character.
fn (mut c Compiler) single_item(nodes []Node, flags int) ?Inst {
	if nodes.len != 1 {
		return none
	}
	node := nodes[0]
	return match node.kind {
		.literal, .not_literal, .any, .set {
			c.item(node, flags)
		}
		.group {
			if node.number == 0 {
				c.single_item(node.alts[0], combine(flags, node))?
			} else {
				none
			}
		}
		else {
			none
		}
	}
}

fn (mut c Compiler) look(node Node, flags int) ! {
	mut back := i64(0)
	if node.behind {
		width := c.parser.width(node.alts[0])
		if width.lo != width.hi {
			return error('look-behind requires fixed-width pattern')
		}
		back = width.lo
	}
	if item := c.single_item(node.alts[0], flags) {
		c.emit(Inst{
			...item
			op:      .peek
			negated: node.negated
			behind:  node.behind
		})
		return
	}
	look := c.emit(Inst{
		op:      .look
		negated: node.negated
		y:       clamp(back)
	})
	c.sequence(node.alts[0], flags)!
	c.emit(Inst{
		op:      .look_end
		negated: node.negated
	})
	c.code[look].x = i32(c.code.len)
}

// clamp makes an i32 of a number of characters. No string is longer than that.
fn clamp(n i64) i32 {
	return if n > max_i32 { i32(max_i32) } else { i32(n) }
}

fn (mut c Compiler) repeat(node Node, flags int) ! {
	body := node.alts[0]
	more := if node.max == max_repeat { i32(-1) } else { clamp(node.max - node.min) }
	if item := c.single_item(body, flags) {
		c.emit(Inst{
			...item
			op:   .repeat
			min:  clamp(node.min)
			more: more
			mode: if more == 0 { Mode.possessive } else { node.mode }
		})
		return
	}
	if node.max == 0 {
		return
	}
	if node.mode == .possessive {
		// as in CPython, each time is atomic too: `(?:a{1,2}){2}+` does not match `aa`
		c.emit(Inst{
			op: .atomic_start
		})
		c.repeat(Node{
			...node
			mode: .greedy
			alts: [[Node{
				kind: .atomic_group
				alts: [body]
			}]]
		}, flags)!
		c.emit(Inst{
			op: .atomic_end
		})
		return
	}
	if node.min == 1 && node.max == 1 {
		c.sequence(body, flags)!
		return
	}
	empty := c.parser.width(body).lo == 0
	if node.min == 0 && (node.max == 1 || (more < 0 && !empty)) {
		// body?, body*
		split := c.emit(Inst{
			op: .split
		})
		c.sequence(body, flags)!
		if node.max != 1 {
			c.emit(Inst{
				op: .jump
				x:  i32(split)
			})
		}
		c.set_split(split, split + 1, c.code.len, node.mode)
		return
	}
	if node.min == 1 && more < 0 && !empty {
		// body+
		start := c.code.len
		c.sequence(body, flags)!
		split := c.emit(Inst{
			op: .split
		})
		c.set_split(split, start, split + 1, node.mode)
		return
	}
	register := i32(c.registers)
	c.registers += 2
	start := c.emit(Inst{
		op: .loop_start
		y:  register
	})
	c.sequence(body, flags)!
	c.code[start].x = i32(c.emit(Inst{
		op:   .loop
		x:    i32(start + 1)
		y:    register
		min:  clamp(node.min)
		more: more
		mode: node.mode
	}))
}

// set_split makes a split prefer `more`, or `exit` when it is lazy.
fn (mut c Compiler) set_split(split int, more int, exit int, mode Mode) {
	c.code[split].x = i32(if mode == .lazy { exit } else { more })
	c.code[split].y = i32(if mode == .lazy { more } else { exit })
}

// look_forward gives an instruction with alternatives what it needs to skip those that cannot match.
fn (mut c Compiler) look_forward(pc int) {
	i := c.code[pc]
	if i.op == .split {
		if first, _ := c.what_comes(i.x) {
			c.code[pc].next = i32(first)
		}
		if first, _ := c.what_comes(i.y) {
			c.code[pc].next_y = i32(first)
		}
	} else if i.op == .repeat {
		first, byte := c.what_comes(pc + 1) or { return }
		c.code[pc].next = i32(first)
		c.code[pc].byte = i32(byte)
		c.code[pc].x, c.code[pc].y = c.literal_at(pc + 1)
		// what comes next cannot be a character of the repeat: there is only one way to match
		mut item := [4]u64{}
		c.add_item(i, mut item)
		mut common := u64(0)
		for j in 0 .. 4 {
			common |= item[j] & c.firsts[4 * first + j]
		}
		if common == 0 {
			c.code[pc].mode = .possessive
		}
	}
}

// what_comes finds the bytes that a match from pc on can begin with: their set in `firsts`, and the
// byte when it is only one, else -1. none: it can be empty, or it is too complicated.
fn (mut c Compiler) what_comes(pc int) ?(int, int) {
	mut set := [4]u64{}
	c.budget = 1000
	if !c.first_bytes(pc, mut set) {
		return none
	}
	for b in set {
		c.firsts << b
	}
	mut byte := -1
	for i, b in set {
		if b != 0 {
			if byte >= 0 || b & (b - 1) != 0 {
				byte = -1
				break
			}
			byte = 64 * i + bits.trailing_zeros_64(b)
		}
	}
	if byte >= 0x80 && byte < 0xc0 {
		byte = -1 // not the start of a character
	}
	return c.firsts.len / 4 - 1, byte
}

fn (mut c Compiler) first_bytes(start int, mut set [4]u64) bool {
	mut pc := start
	for c.budget > 0 {
		c.budget--
		i := c.code[pc]
		match i.op {
			.str {
				set[i.ch >> 6] |= u64(1) << (i.ch & 63)
				return true
			}
			.item {
				c.add_item(i, mut set)
				return true
			}
			.repeat {
				c.add_item(i, mut set)
				if i.min > 0 {
					return true
				}
				pc++
			}
			.save, .close, .at, .peek, .atomic_start {
				pc++
			}
			.jump, .look, .loop_start {
				pc = i.x
			}
			.split {
				if !c.first_bytes(i.x, mut set) {
					return false
				}
				pc = i.y
			}
			.conditional {
				if !c.first_bytes(i.x, mut set) {
					return false
				}
				pc = i.other
			}
			.loop {
				if !c.first_bytes(i.x, mut set) {
					return false
				}
				pc++
			}
			.look_end, .atomic_end, .backref, .matched {
				// what comes after an atomic group must not decide what it takes
				return false
			}
		}
	}
	return false
}

fn (c &Compiler) add_item(i Inst, mut set [4]u64) {
	match i.kind {
		.byte {
			set[i.ch >> 6] |= u64(1) << (i.ch & 63)
		}
		.set {
			for j, b in c.sets[i.set].bytes {
				set[j] |= b
			}
		}
		.any, .not_byte {
			for j in 0 .. 4 {
				set[j] |= if i.kind == .not_byte && j == int(i.ch >> 6) {
					~(u64(1) << (i.ch & 63))
				} else {
					~u64(0)
				}
			}
		}
	}
}

// literal_at is the literal that has to come at pc: where it is in `literals`, and its length.
fn (c &Compiler) literal_at(start int) (i32, i32) {
	mut pc := start
	for pc < c.code.len {
		i := c.code[pc]
		match i.op {
			.str { return i.x, i.y }
			.save, .close, .at, .peek, .atomic_start { pc++ }
			.jump, .look { pc = i.x }
			else { break }
		}
	}
	return 0, 0
}

// prefix is the literal that every match begins with, and whether it is the whole pattern.
fn (c &Compiler) prefix() ([]u8, bool) {
	mut prefix := []u8{}
	for pc, i in c.code {
		match i.op {
			.str {
				prefix << c.literals[i.x..i.x + i.y]
			}
			.save, .close {}
			.matched {
				return prefix, pc == 1 && prefix[0] & 0xc0 != 0x80
			}
			else {
				break
			}
		}
	}
	if prefix.len > 0 && prefix[0] & 0xc0 == 0x80 {
		return []u8{}, false // not the start of a character
	}
	return prefix, false
}

// anchored tells whether a match can only be at the start of the string.
fn (c &Compiler) anchored() bool {
	for i in c.code {
		if i.op == .save {
			continue
		}
		return i.op == .at && i.at == .beginning_string
	}
	return false
}

// rarest is where the byte is that a text is likely to have the least of.
fn rarest(literal []u8) int {
	mut best := 0
	mut best_rank := 0
	for i, c in literal {
		rank := match c {
			`q`, `x`, `z`, `j`, `k`, `v`, `A`...`Z`, `!`, `#`...`&`, `(`...`+`, `@`, `[`...`^`,
			`\``,
			`{`...`~` {
				3
			}
			`b`, `f`, `g`, `h`, `m`, `p`, `u`, `w`, `y`, `0`...`9`, `:`, `;`, `?`, `_`, `=`, `-`,
			`,` {
				2
			}
			else {
				1
			}
		}
		if rank > best_rank {
			best = i
			best_rank = rank
		}
	}
	return best
}
