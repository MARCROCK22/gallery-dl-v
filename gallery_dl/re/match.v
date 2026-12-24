module re

// The matcher: a backtracking machine with a stack of its own, so that long strings are no problem.

// Resume is what to do with an entry of the stack when what came after it did not match.
enum Resume as u8 {
	alternative // go on at pc, position a
	register    // register a was b
	closed      // register a was b, and the last closed group was pc
	greedy      // the repeat at pc went to b, and can go back to a
	lazy        // the repeat at pc went to a, and can go b characters further (-1: no limit)
	lazy_loop   // the loop at pc can go for one more time, at position a
	barrier     // the lookaround or atomic group at pc began at position a, inside of the one at b
}

struct Entry {
	resume Resume
	pc     i32
	a      i32
	b      i32
}

const first_entries = 32 // how many entries the stack has room for at first

// Matcher has the state of one search. A Regex is never changed.
struct Matcher {
mut:
	regex     &Regex = unsafe { nil }
	memory    &u8    = unsafe { nil }
	s         &u8    = unsafe { nil }
	end       int
	code      &Inst  = unsafe { nil }
	sets      &Set   = unsafe { nil }
	firsts    &u64   = unsafe { nil } // four of them are a set of bytes
	literals  &u8    = unsafe { nil }
	registers &i32   = unsafe { nil } // where the groups begin and end, then the loops' counts
	stack     &Entry = unsafe { nil }
	len       int // entries on the stack
	cap       int // entries it has room for
	barrier   int = -1 // the last barrier on the stack
	dirty     bool // the registers were written to without a way back
	full      bool // a match has to end at the end
	not_empty int = -1 // no empty match here
	pc        int
	pos       int
	left      int // characters that a lazy repeat can still take
	last      int // the last closed group
	from      int // where next() goes on
	start     int // the match
	stop      int
}

fn (mut m Matcher) init(r &Regex, s string) {
	unsafe {
		m.regex = r
		m.s = s.str
		m.end = s.len
		m.code = &Inst(r.code.data)
		m.sets = &Set(r.sets.data)
		m.firsts = &u64(r.firsts.data)
		m.literals = &u8(r.literals.data)
		// the stack, and the registers after it
		m.memory = malloc_noscan(first_entries * int(sizeof(Entry)) +
			r.registers * int(sizeof(i32)))
		m.stack = &Entry(m.memory)
		m.registers = &i32(m.memory + first_entries * int(sizeof(Entry)))
	}
	m.cap = first_entries
	m.dirty = true
}

fn (mut m Matcher) free() {
	unsafe {
		if m.cap > first_entries {
			free(m.stack)
		}
		free(m.memory)
	}
}

@[inline]
fn (mut m Matcher) push(resume Resume, pc int, a int, b int) {
	if m.len == m.cap {
		m.grow()
	}
	unsafe {
		m.stack[m.len] = Entry{resume, i32(pc), i32(a), i32(b)}
	}
	m.len++
}

fn (mut m Matcher) grow() {
	unsafe {
		stack := &Entry(malloc_noscan(2 * m.cap * int(sizeof(Entry))))
		C.memcpy(stack, m.stack, uint(m.cap) * sizeof(Entry))
		if m.cap > first_entries {
			free(m.stack)
		}
		m.stack = stack
	}
	m.cap *= 2
}

@[inline]
fn (mut m Matcher) set_register(register int, x int) {
	unsafe {
		if m.len > 0 {
			m.push(.register, 0, register, m.registers[register])
		} else {
			m.dirty = true
		}
		m.registers[register] = i32(x)
	}
}

// next finds the next match, as Python's findall, finditer, sub and split do: matches do not
// overlap, and an empty one does not come where the last one ended when that was empty, too.
fn (mut m Matcher) next() bool {
	if m.from > m.end || !m.search(m.from) {
		return false
	}
	m.not_empty = if m.stop == m.start { m.stop } else { -1 }
	m.from = m.stop
	return true
}

fn find_byte(s &u8, from int, end int, c u8) int {
	if from >= end {
		return -1
	}
	unsafe {
		p := &u8(C.memchr(s + from, i32(c), uint(end - from)))
		if p == nil {
			return -1
		}
		return int(p - s)
	}
}

// search finds the first match at `from` or later.
@[direct_array_access]
fn (mut m Matcher) search(from int) bool {
	r := m.regex
	s := m.s
	end := m.end
	last := end - r.min_len
	mut p := from
	if r.anchored {
		return p == 0 && p <= last && m.try(p)
	}
	if r.prefix.len > 0 {
		prefix := &u8(r.prefix.data)
		len := r.prefix.len
		c := r.prefix[r.rare]
		for {
			q := find_byte(s, p + r.rare, end - len + r.rare + 1, c)
			if q < 0 {
				return false
			}
			p = q - r.rare
			if unsafe { C.memcmp(s + p, prefix, uint(len)) } == 0 {
				if r.whole {
					m.start = p
					m.stop = p + len
					return true
				}
				if m.try(p) {
					return true
				}
			}
			p++
		}
	}
	if r.first >= 0 {
		first := unsafe { m.firsts + 4 * r.first }
		for p <= last && p < end {
			c := unsafe { s[p] }
			if unsafe { (first[c >> 6] >> (c & 63)) & 1 } != 0 && m.try(p) {
				return true
			}
			p += if c < 0x80 { 1 } else { char_len(s, p, end) }
		}
		return false
	}
	for p <= last {
		if m.try(p) {
			return true
		}
		p += if p < end { char_len(s, p, end) } else { 1 }
	}
	return false
}

// try looks for a match that begins at p.
fn (mut m Matcher) try(p int) bool {
	if m.dirty {
		for i in 0 .. m.regex.registers {
			unsafe {
				m.registers[i] = -1
			}
		}
		m.last = 0
		m.dirty = false
	}
	m.len = 0
	m.barrier = -1
	stop := m.run(p)
	if stop < 0 {
		return false
	}
	m.dirty = true
	m.start = p
	m.stop = stop
	return true
}

// run runs the program at a position. The result is where the match ends, or -1.
@[direct_array_access]
fn (mut m Matcher) run(start int) int {
	code := m.code
	s := m.s
	end := m.end
	registers := m.registers
	mut pc := 0
	mut pos := start
	for {
		i := unsafe { &code[pc] }
		match i.op {
			.str {
				if end - pos >= i.y && unsafe { s[pos] } == i.ch && (i.y == 1
					|| unsafe { C.memcmp(s + pos, m.literals + i.x, uint(i.y)) } == 0) {
					pos += i.y
					pc++
					continue
				}
			}
			.repeat {
				lo := if i.min == 0 { pos } else { m.skip(i, pos) }
				if lo >= 0 {
					if i.mode == .possessive {
						pos = if i.more == 0 { lo } else { m.scan(i, lo) }
						pc++
						continue
					}
					if i.mode == .greedy {
						p := m.back_to(i, lo, m.scan(i, lo))
						if p >= 0 {
							if p > lo {
								m.push(.greedy, pc, lo, p)
							}
							pos = p
							pc++
							continue
						}
					} else {
						p := m.forward_to(i, lo, i.more)
						if p >= 0 {
							if m.left != 0 {
								m.push(.lazy, pc, p, m.left)
							}
							pos = p
							pc++
							continue
						}
					}
				}
			}
			.item {
				n := m.step(i, pos)
				if n > 0 {
					pos += n
					pc++
					continue
				}
			}
			.split {
				mut x := true
				mut y := true
				if pos < end {
					c := unsafe { s[pos] }
					if i.next >= 0 {
						x = m.can_begin(i.next, c)
					}
					if i.next_y >= 0 {
						y = m.can_begin(i.next_y, c)
					}
				} else {
					x = i.next < 0
					y = i.next_y < 0
				}
				if x {
					if y {
						m.push(.alternative, i.y, pos, 0)
					}
					pc = i.x
					continue
				}
				if y {
					pc = i.y
					continue
				}
			}
			.jump {
				pc = i.x
				continue
			}
			.save {
				m.set_register(i.x, pos)
				pc++
				continue
			}
			.close {
				if m.len > 0 {
					m.push(.closed, m.last, i.x, unsafe { registers[i.x] })
				} else {
					m.dirty = true
				}
				unsafe {
					registers[i.x] = i32(pos)
				}
				m.last = i.y
				pc++
				continue
			}
			.at {
				if m.is_at(i, pos) {
					pc++
					continue
				}
			}
			.peek {
				mut found := false
				if !i.behind {
					found = m.step(i, pos) > 0
				} else if pos > 0 {
					found = m.step(i, char_before(s, pos, end)) > 0
				}
				if found != i.negated {
					pc++
					continue
				}
			}
			.loop {
				count := unsafe { registers[i.y] } + 1
				more := i.more < 0 || count - i.min < i.more
				if count < i.min {
					m.set_register(i.y, count)
					pc = i.x
				} else if !more || pos == unsafe { registers[i.y + 1] } {
					pc++
				} else if i.mode == .lazy {
					m.push(.lazy_loop, pc, pos, 0)
					pc++
				} else {
					m.push(.alternative, pc + 1, pos, 0)
					m.set_register(i.y, count)
					m.set_register(i.y + 1, pos)
					pc = i.x
				}
				continue
			}
			.loop_start {
				m.set_register(i.y, -1)
				m.set_register(i.y + 1, -1)
				pc = i.x
				continue
			}
			.look {
				mut p := pos
				for _ in 0 .. i.y {
					if p == 0 {
						p = -1
						break
					}
					p = char_before(s, p, end)
				}
				if p >= 0 {
					m.push(.barrier, pc, pos, m.barrier)
					m.barrier = m.len - 1
					pos = p
					pc++
					continue
				}
				if i.negated {
					pc = i.x
					continue
				}
			}
			.look_end {
				if !i.negated {
					pos = m.cut()
					pc++
					continue
				}
				// what must not match does: undo it, and the lookaround fails
				for m.len > m.barrier + 1 {
					m.len--
					m.restore(unsafe { m.stack[m.len] })
				}
				m.len = m.barrier
				m.barrier = unsafe { m.stack[m.len].b }
			}
			.atomic_start {
				m.push(.barrier, pc, pos, m.barrier)
				m.barrier = m.len - 1
				pc++
				continue
			}
			.atomic_end {
				m.cut()
				pc++
				continue
			}
			.backref {
				n := m.same_text(i, pos)
				if n >= 0 {
					pos += n
					pc++
					continue
				}
			}
			.conditional {
				a := unsafe { registers[i.y] }
				pc = if a >= 0 && unsafe { registers[i.y + 1] } >= a { i.x } else { i.other }
				continue
			}
			.matched {
				if (!m.full || pos == end) && pos != m.not_empty {
					return pos
				}
			}
		}
		// no match here: take the last alternative
		if !m.backtrack() {
			return -1
		}
		pc = m.pc
		pos = m.pos
	}
	return -1
}

@[inline]
fn (mut m Matcher) restore(e Entry) {
	if e.resume == .register {
		unsafe {
			m.registers[e.a] = e.b
		}
	} else if e.resume == .closed {
		unsafe {
			m.registers[e.a] = e.b
		}
		m.last = e.pc
	}
}

// backtrack sets pc and pos to the last alternative on the stack. false: there is none.
fn (mut m Matcher) backtrack() bool {
	for m.len > 0 {
		m.len--
		e := unsafe { m.stack[m.len] }
		match e.resume {
			.alternative {
				m.pc = e.pc
				m.pos = e.a
				return true
			}
			.register, .closed {
				m.restore(e)
			}
			.greedy {
				i := unsafe { &m.code[e.pc] }
				p := m.back_to(i, e.a, m.before(i, e.b))
				if p >= 0 {
					if p > e.a {
						m.push(.greedy, e.pc, e.a, p)
					}
					m.pc = e.pc + 1
					m.pos = p
					return true
				}
			}
			.lazy {
				i := unsafe { &m.code[e.pc] }
				n := m.step(i, e.a)
				if n > 0 {
					p := m.forward_to(i, e.a + n, if e.b < 0 { -1 } else { e.b - 1 })
					if p >= 0 {
						if m.left != 0 {
							m.push(.lazy, e.pc, p, m.left)
						}
						m.pc = e.pc + 1
						m.pos = p
						return true
					}
				}
			}
			.lazy_loop {
				i := unsafe { &m.code[e.pc] }
				m.set_register(i.y, unsafe { m.registers[i.y] } + 1)
				m.set_register(i.y + 1, e.a)
				m.pc = i.x
				m.pos = e.a
				return true
			}
			.barrier {
				m.barrier = e.b
				i := unsafe { &m.code[e.pc] }
				if i.op == .look && i.negated {
					m.pc = i.x
					m.pos = e.a
					return true
				}
			}
		}
	}
	return false
}

// cut drops the alternatives since the last barrier, but keeps what the registers were. The result
// is the position at the barrier.
fn (mut m Matcher) cut() int {
	mut n := m.barrier
	pos := unsafe { m.stack[n].a }
	m.barrier = unsafe { m.stack[n].b }
	for i in n + 1 .. m.len {
		e := unsafe { m.stack[i] }
		if e.resume == .register || e.resume == .closed {
			unsafe {
				m.stack[n] = e
			}
			n++
		}
	}
	m.len = n
	return pos
}

fn (m &Matcher) is_at(i &Inst, pos int) bool {
	return match i.at {
		.beginning_string { pos == 0 }
		.beginning { pos == 0 || unsafe { m.s[pos - 1] } == `\n` }
		.end_string { pos == m.end }
		.end { pos == m.end || (unsafe { m.s[pos] } == `\n` && (i.multiline || pos == m.end - 1)) }
		.boundary { m.end > 0 && m.is_word_at(i, pos) != m.is_word_before(i, pos) }
		.non_boundary { m.end > 0 && m.is_word_at(i, pos) == m.is_word_before(i, pos) }
	}
}

fn (m &Matcher) is_word_at(i &Inst, pos int) bool {
	if pos >= m.end {
		return false
	}
	c := unsafe { m.s[pos] }
	if c < 0x80 {
		return if c < 64 {
			(digit_mask >> c) & 1 != 0
		} else {
			(word_mask >> (c - 64)) & 1 != 0
		}
	}
	return !i.ascii && is_word(char_at(m.s, pos, char_len(m.s, pos, m.end)))
}

fn (m &Matcher) is_word_before(i &Inst, pos int) bool {
	return pos > 0 && m.is_word_at(i, char_before(m.s, pos, m.end))
}

// same_text is the length of the group's text at pos, or -1 when that is not there.
fn (m &Matcher) same_text(i &Inst, pos int) int {
	mut a := unsafe { int(m.registers[i.y]) }
	b := unsafe { int(m.registers[i.y + 1]) }
	if a < 0 || b < a {
		return -1
	}
	if !i.fold {
		if m.end - pos < b - a || unsafe { C.memcmp(m.s + a, m.s + pos, uint(b - a)) } != 0 {
			return -1
		}
		return b - a
	}
	mut p := pos
	for a < b {
		if p >= m.end {
			return -1
		}
		n := char_len(m.s, a, b)
		k := char_len(m.s, p, m.end)
		x, y := char_at(m.s, a, n), char_at(m.s, p, k)
		if x != y && ((i.ascii && (x >= 0x80 || y >= 0x80)) || to_lower(x) != to_lower(y)) {
			return -1
		}
		a += n
		p += k
	}
	return p - pos
}

// step is the length of the character at p, or 0 when it is not what the instruction wants.
@[direct_array_access]
fn (m &Matcher) step(i &Inst, p int) int {
	if p >= m.end {
		return 0
	}
	c := unsafe { m.s[p] }
	match i.kind {
		.byte {
			return if c == i.ch { 1 } else { 0 }
		}
		.not_byte {
			if c == i.ch {
				return 0
			}
		}
		.any {}
		.set {
			set := unsafe { &m.sets[i.set] }
			if (set.bytes[c >> 6] >> (c & 63)) & 1 == 0 {
				return 0
			}
			if c >= 0x80 && set.rest == .some {
				n := char_len(m.s, p, m.end)
				return if set.has(char_at(m.s, p, n)) { n } else { 0 }
			}
		}
	}

	return if c < 0x80 { 1 } else { char_len(m.s, p, m.end) }
}

// skip goes over the characters that a repeat needs at least. -1: they are not there.
fn (m &Matcher) skip(i &Inst, start int) int {
	mut p := start
	for _ in 0 .. i.min {
		n := m.step(i, p)
		if n == 0 {
			return -1
		}
		p += n
	}
	return p
}

// scan goes over as many characters as a repeat can take after those it needs.
@[direct_array_access]
fn (m &Matcher) scan(i &Inst, start int) int {
	s := m.s
	end := m.end
	mut p := start
	if i.more >= 0 {
		for _ in 0 .. i.more {
			n := m.step(i, p)
			if n == 0 {
				break
			}
			p += n
		}
		return p
	}
	match i.kind {
		.byte {
			for p < end && unsafe { s[p] } == i.ch {
				p++
			}
		}
		.not_byte {
			p = find_byte(s, p, end, i.ch)
			if p < 0 {
				p = end
			}
		}
		.any {
			p = end
		}
		.set {
			set := unsafe { &m.sets[i.set] }
			for p < end {
				c := unsafe { s[p] }
				if (set.bytes[c >> 6] >> (c & 63)) & 1 == 0 {
					break
				}
				if c < 0x80 || set.rest == .everything {
					p++
					continue
				}
				n := char_len(s, p, end)
				if !set.has(char_at(s, p, n)) {
					break
				}
				p += n
			}
		}
	}

	return p
}

// before is where the character that ends at p begins.
@[inline]
fn (m &Matcher) before(i &Inst, p int) int {
	return if i.narrow { p - 1 } else { char_before(m.s, p, m.end) }
}

// can_begin tells whether the byte is in a set of `firsts`.
@[inline]
fn (m &Matcher) can_begin(set i32, c u8) bool {
	return unsafe { (m.firsts[4 * int(set) + int(c >> 6)] >> (c & 63)) & 1 } != 0
}

// can_follow tells whether what comes after a repeat can match at p, as far as its first characters
// tell.
@[inline]
fn (m &Matcher) can_follow(i &Inst, p int) bool {
	if i.next < 0 {
		return true
	}
	if p >= m.end {
		return false
	}
	return m.can_begin(i.next, unsafe { m.s[p] }) && (i.y <= 1 || m.has_literal(i, p))
}

fn (m &Matcher) has_literal(i &Inst, p int) bool {
	return m.end - p >= i.y && unsafe { C.memcmp(m.s + p, m.literals + i.x, uint(i.y)) } == 0
}

// back_to finds the last position from `hi` back to `lo` where what follows can match, or -1.
fn (m &Matcher) back_to(i &Inst, lo int, hi int) int {
	mut p := hi
	for !m.can_follow(i, p) {
		if p <= lo {
			return -1
		}
		p = m.before(i, p)
	}
	return p
}

// forward_to finds the first position from `from` on where what follows can match, or -1, and sets
// `left`. A lazy repeat goes there, over at most `more` characters.
@[direct_array_access]
fn (mut m Matcher) forward_to(i &Inst, from int, more int) int {
	mut p := from
	if more < 0 && i.byte >= 0 {
		s := m.s
		end := m.end
		b := u8(i.byte)
		m.left = -1
		match i.kind {
			.any {
				for {
					p = find_byte(s, p, end, b)
					if p < 0 || i.y <= 1 || m.has_literal(i, p) {
						return p
					}
					p++
				}
			}
			.not_byte {
				for p < end {
					c := unsafe { s[p] }
					if c == b && (i.y <= 1 || m.has_literal(i, p)) {
						return p
					}
					if c == i.ch {
						break
					}
					p++
				}
				return -1
			}
			.set {
				set := unsafe { &m.sets[i.set] }
				for p < end {
					c := unsafe { s[p] }
					if c == b && (i.y <= 1 || m.has_literal(i, p)) {
						return p
					}
					if (set.bytes[c >> 6] >> (c & 63)) & 1 == 0 {
						break
					}
					if c < 0x80 || set.rest == .everything {
						p++
						continue
					}
					n := char_len(s, p, end)
					if !set.has(char_at(s, p, n)) {
						break
					}
					p += n
				}
				return -1
			}
			.byte {}
		}
	}
	mut left := more
	for !m.can_follow(i, p) {
		if left == 0 {
			return -1
		}
		n := m.step(i, p)
		if n == 0 {
			return -1
		}
		p += n
		if left > 0 {
			left--
		}
	}
	m.left = left
	return p
}
