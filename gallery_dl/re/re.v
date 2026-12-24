// Python's regular expressions: the syntax and the semantics of its `re` module for `str` patterns.
//
// Strings are UTF-8, and positions are byte offsets; a match goes by characters. `\N{...}` is the
// only syntax that is missing.
module re

import strings
import sync

pub enum Flag {
	ignorecase
	multiline
	dotall
	ascii
	verbose
}

// Regex is a compiled pattern. Threads can share it.
@[heap]
pub struct Regex {
	code      []Inst
	sets      []Set
	firsts    []u64
	literals  []u8
	registers int
	anchored  bool // matches only at the start of the string
	prefix    []u8 // what every match begins with
	rare      int  // the byte of the prefix to look for
	whole     bool // the prefix is the whole pattern
	first     int  // in `firsts`: the bytes that a match can begin with, or -1
	min_len   int
pub:
	pattern string
	groups  int            // how many there are
	names   map[string]int // the numbers of the named groups
}

// Match is a match of a pattern in `s`.
pub struct Match {
	spans []int // where each group begins and ends, -1 when it did not take part
	last  int
pub:
	s     string
	regex &Regex
}

@[heap]
struct Compiled {
mut:
	mutex    &sync.RwMutex = sync.new_rwmutex()
	patterns map[string]&Regex
}

// It cannot be called `cache`, as the module. V bug: https://github.com/vlang/v/issues/35925
const compiled = &Compiled{}

// compile compiles a pattern. The error is the message of Python's re.error.
pub fn compile(pattern string, flags ...Flag) !&Regex {
	mut bits := 0
	for flag in flags {
		bits |= match flag {
			.ignorecase { flag_ignorecase }
			.multiline { flag_multiline }
			.dotall { flag_dotall }
			.ascii { flag_ascii }
			.verbose { flag_verbose }
		}
	}
	return compile_pattern(pattern, bits)
}

// re is the compiled pattern, from a cache when it was needed before. It is for the patterns of
// the program itself: an invalid one is a panic.
pub fn re(pattern string) &Regex {
	mut c := unsafe { compiled }
	c.mutex.rlock()
	found := c.patterns[pattern] or { unsafe { nil } }
	c.mutex.runlock()
	if found != unsafe { nil } {
		return found
	}
	regex := compile(pattern) or { panic('re: ${err.msg()}: ${pattern}') }
	c.mutex.lock()
	c.patterns[pattern] = regex
	c.mutex.unlock()
	return regex
}

// escape escapes the special characters of a string, to match it literally.
pub fn escape(s string) string {
	mut out := strings.new_builder(s.len + 8)
	for c in s {
		if c in [`(`, `)`, `[`, `]`, `{`, `}`, `?`, `*`, `+`, `-`, `|`, `^`, `$`, `\\`, `.`, `&`,
			`~`, `#`, ` `, `\t`, `\n`, `\r`, `\v`, `\f`] {
			out << `\\`
		}
		out << c
	}
	return out.str()
}

// match_ is a match at the start of the string.
pub fn (r &Regex) match_(s string) ?Match {
	return r.match_at(s, 0)
}

// match_at is a match at a position.
pub fn (r &Regex) match_at(s string, pos int) ?Match {
	return r.one(s, pos, false)
}

// fullmatch is a match of the whole string.
pub fn (r &Regex) fullmatch(s string) ?Match {
	return r.one(s, 0, true)
}

fn (r &Regex) one(s string, pos int, full bool) ?Match {
	p := clip(pos, s.len)
	if r.first >= 0 {
		// most of the patterns that a URL is tried with end here
		if p >= s.len {
			return none
		}
		c := s[p]
		if (r.firsts[4 * r.first + int(c >> 6)] >> (c & 63)) & 1 == 0 {
			return none
		}
	}
	mut m := Matcher{}
	m.init(r, s)
	defer {
		m.free()
	}
	m.full = full
	if !m.try(p) {
		return none
	}
	return m.result(s)
}

fn clip(pos int, len int) int {
	return if pos < 0 {
		0
	} else if pos > len {
		len
	} else {
		pos
	}
}

// search is the first match in the string.
pub fn (r &Regex) search(s string) ?Match {
	return r.search_at(s, 0)
}

// search_at is the first match at a position or after it. `^` and lookbehind see what is before.
pub fn (r &Regex) search_at(s string, pos int) ?Match {
	mut m := Matcher{}
	m.init(r, s)
	defer {
		m.free()
	}
	if !m.search(clip(pos, s.len)) {
		return none
	}
	return m.result(s)
}

// findall has the text of every match, or that of its group when the pattern has exactly one.
pub fn (r &Regex) findall(s string) []string {
	mut out := []string{}
	mut m := Matcher{}
	m.init(r, s)
	for m.next() {
		out << m.group(s, if r.groups == 1 { 1 } else { 0 })
	}
	m.free()
	return out
}

// findall_groups has the groups of every match: Python's findall for a pattern with several groups.
pub fn (r &Regex) findall_groups(s string) [][]string {
	mut out := [][]string{}
	mut m := Matcher{}
	m.init(r, s)
	for m.next() {
		out << []string{len: r.groups, init: m.group(s, index + 1)}
	}
	m.free()
	return out
}

// finditer has every match.
pub fn (r &Regex) finditer(s string) []Match {
	mut out := []Match{}
	mut m := Matcher{}
	m.init(r, s)
	for m.next() {
		out << m.result(s)
	}
	m.free()
	return out
}

// sub replaces the matches, or the first `count` of them. `\1`, `\g<1>` and `\g<name>` in `repl` are
// the groups. An invalid `repl` is a panic; check_repl is for those that a user can write.
pub fn (r &Regex) sub(repl string, s string, count ...int) string {
	out, _ := r.subn(repl, s, ...count)
	return out
}

// subn is sub, with the number of replacements.
pub fn (r &Regex) subn(repl string, s string, count ...int) (string, int) {
	template := r.template(repl) or { panic('re: ${err.msg()}: ${repl}') }
	return r.replace(s, count, fn [template] (m &Matcher, s string, mut out strings.Builder) {
		template.expand(m, s, mut out)
	})
}

// sub_fn replaces the matches, or the first `count` of them, with what `repl` returns.
pub fn (r &Regex) sub_fn(repl fn (Match) string, s string, count ...int) string {
	out, _ := r.replace(s, count, fn [repl] (m &Matcher, s string, mut out strings.Builder) {
		out.write_string(repl(m.result(s)))
	})
	return out
}

fn (r &Regex) replace(s string, count []int, repl fn (&Matcher, string, mut strings.Builder)) (string, int) {
	max := if count.len > 0 { count[0] } else { 0 }
	mut out := strings.new_builder(s.len)
	mut m := Matcher{}
	m.init(r, s)
	mut n := 0
	mut pos := 0
	for (max == 0 || n < max) && m.next() {
		write(mut out, s, pos, m.start)
		repl(&m, s, mut out)
		pos = m.stop
		n++
	}
	m.free()
	if n == 0 {
		return s, 0
	}
	write(mut out, s, pos, s.len)
	return out.str(), n
}

fn write(mut out strings.Builder, s string, start int, end int) {
	if end > start {
		unsafe { out.write_ptr(s.str + start, end - start) }
	}
}

// split splits the string at the matches, or at the first `maxsplit` of them. The groups come in
// between, '' for one that did not take part.
pub fn (r &Regex) split(s string, maxsplit ...int) []string {
	max := if maxsplit.len > 0 { maxsplit[0] } else { 0 }
	mut out := []string{}
	mut m := Matcher{}
	m.init(r, s)
	mut n := 0
	mut pos := 0
	for (max == 0 || n < max) && m.next() {
		out << s[pos..m.start]
		for group in 1 .. r.groups + 1 {
			out << m.group(s, group)
		}
		pos = m.stop
		n++
	}
	m.free()
	out << s[pos..]
	return out
}

// check_repl fails with the message of Python's re.error when sub or expand cannot use `repl`.
pub fn (r &Regex) check_repl(repl string) ! {
	r.template(repl)!
}

// span is where a group begins and ends, or -1 and -1.
fn (m &Matcher) span(group int) (int, int) {
	if group == 0 {
		return m.start, m.stop
	}
	a := unsafe { int(m.registers[2 * group - 2]) }
	b := unsafe { int(m.registers[2 * group - 1]) }
	if a < 0 || b < 0 {
		return -1, -1
	}
	return a, b
}

fn (m &Matcher) group(s string, group int) string {
	a, b := m.span(group)
	return if b > a { s[a..b] } else { '' }
}

fn (m &Matcher) result(s string) Match {
	mut spans := []int{cap: 2 * m.regex.groups + 2}
	for group in 0 .. m.regex.groups + 1 {
		a, b := m.span(group)
		spans << a
		spans << b
	}
	return Match{
		s:     s
		regex: m.regex
		spans: spans
		last:  m.last
	}
}

// group is the text of a group, '' when it did not take part. Group 0 is the match.
pub fn (m Match) group(i int) string {
	m.check(i)
	a, b := m.spans[2 * i], m.spans[2 * i + 1]
	return if b > a { m.s[a..b] } else { '' }
}

fn (m Match) check(i int) {
	if i < 0 || 2 * i >= m.spans.len {
		panic('IndexError: no such group')
	}
}

// has tells whether a group took part in the match.
pub fn (m Match) has(i int) bool {
	m.check(i)
	return m.spans[2 * i] >= 0
}

// groups has the text of the groups from 1 on, '' for those that did not take part.
pub fn (m Match) groups() []string {
	return []string{len: m.regex.groups, init: m.group(index + 1)}
}

// groupdict has the text of the named groups, '' for those that did not take part.
pub fn (m Match) groupdict() map[string]string {
	mut out := map[string]string{}
	for name, i in m.regex.names {
		out[name] = m.group(i)
	}
	return out
}

// name is the text of a named group, '' when it did not take part.
pub fn (m Match) name(n string) string {
	return m.group(m.regex.names[n] or { panic('IndexError: no such group') })
}

// start is where the match, or a group, begins: a byte offset, or -1.
pub fn (m Match) start(i ...int) int {
	group := if i.len > 0 { i[0] } else { 0 }
	m.check(group)
	return m.spans[2 * group]
}

// end is where the match, or a group, ends: a byte offset, or -1.
pub fn (m Match) end(i ...int) int {
	group := if i.len > 0 { i[0] } else { 0 }
	m.check(group)
	return m.spans[2 * group + 1]
}

// expand is the template with the groups of the match, as in sub.
pub fn (m Match) expand(template string) string {
	parts := m.regex.template(template) or { panic('re: ${err.msg()}: ${template}') }
	mut out := strings.new_builder(template.len)
	for part in parts.parts {
		out.write_string(part.text)
		if part.group >= 0 {
			out.write_string(m.group(part.group))
		}
	}
	return out.str()
}

// lastindex is the number of the last group that was closed, 0 when there is none.
pub fn (m Match) lastindex() int {
	return m.last
}

// Template is a replacement string: texts, each with a group after it, or -1.
struct Template {
	parts []Part
}

struct Part {
	text  string
	group int
}

fn (t &Template) expand(m &Matcher, s string, mut out strings.Builder) {
	for part in t.parts {
		out.write_string(part.text)
		if part.group >= 0 {
			a, b := m.span(part.group)
			write(mut out, s, a, b)
		}
	}
}

// template parses a replacement string, as CPython's Lib/re/_parser.py does.
fn (r &Regex) template(source string) !Template {
	mut parts := []Part{}
	if !source.contains('\\') {
		return Template{[Part{source, -1}]}
	}
	mut p := Parser{
		chars: decode(source)
	}
	p.advance()!
	mut text := []u8{}
	for {
		t := p.get()!
		if t.len == 0 {
			break
		}
		if t.len == 1 {
			encode(mut text, i32(t.ch))
			continue
		}
		mut group := -1
		mut offset := 0
		if t.ch == `g` {
			if !p.accept(`<`)! {
				return p.err('missing <', 0)
			}
			name := p.get_until(`>`, 'group name')!
			offset = name.runes().len + 1
			if is_identifier(name) {
				group = r.names[name] or { return error('unknown group name ${repr(name)}') }
			} else if name.len > 18 || !name.bytes().all(it.is_digit()) {
				return p.err('bad character in group name ${repr(name)}', offset)
			} else {
				group = name.int()
			}
		} else if t.ch == `0` {
			mut code := i32(0)
			for _ in 0 .. 2 {
				if !p.next.is_octal() {
					break
				}
				code = code * 8 + i32(p.get()!.ch) - 48
			}
			encode(mut text, code)
			continue
		} else if t.ch >= `1` && t.ch <= `9` {
			mut seq := '\\' + char_str(t.ch)
			group = int(t.ch) - 48
			if p.next.is_digit() {
				second := p.get()!
				seq += second.str()
				group = group * 10 + int(second.ch) - 48
				if t.ch <= `7` && second.is_octal() && p.next.is_octal() {
					third := p.get()!
					seq += third.str()
					code := (i32(t.ch) - 48) * 64 + (i32(second.ch) - 48) * 8 + i32(third.ch) - 48
					if code > 0o377 {
						return p.err('octal escape value ${seq} outside of range 0-0o377',
							seq.len)
					}
					encode(mut text, code)
					continue
				}
			}
			offset = seq.len - 1
		} else {
			code := simple_escape(t.ch)
			if code >= 0 {
				encode(mut text, code)
			} else if is_ascii_letter(t.ch) {
				return p.err('bad escape ${t}', 2)
			} else {
				encode(mut text, 92)
				encode(mut text, i32(t.ch))
			}
			continue
		}
		if group > r.groups {
			return p.err('invalid group reference ${group}', offset)
		}
		parts << Part{text.bytestr(), group}
		text.clear()
	}
	if text.len > 0 {
		parts << Part{text.bytestr(), -1}
	}
	return Template{parts}
}
