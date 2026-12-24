module expr

import gallery_dl.re
import gallery_dl.unicodedata
import gallery_dl.value { Value, new_error, v }

// Python's re module.

const re_flags = {
	'A': 256
	'I': 2
	'M': 8
	'S': 16
	'U': 32
	'X': 64
}

const re_flag_names = {
	'ASCII':      'A'
	'IGNORECASE': 'I'
	'MULTILINE':  'M'
	'DOTALL':     'S'
	'UNICODE':    'U'
	'VERBOSE':    'X'
}

const re_module = module_('re', re_attr)

const re_functions = ['compile', 'match', 'search', 'fullmatch', 'findall', 'finditer', 'sub',
	'subn', 'split', 'escape', 'purge']

fn re_attr(name string) ?Value {
	if flag := re_flags[re_flag_names[name] or { name }] {
		return v(flag)
	}
	return match name {
		'error' {
			type_object('re.error')
		}
		'Pattern', 'Match' {
			type_object('re.' + name)
		}
		else {
			if name in re_functions {
				func(name, fn [name] (args []Value, kw Value) !Value {
					return re_call(name, args, kw)!
				})
			} else {
				none
			}
		}
	}
}

fn re_call(name string, args []Value, kw Value) !Value {
	match name {
		'compile' {
			a := bind(name, ['pattern', 'flags?'], args, kw)!
			return native(compile_pattern(a[0], a[1])!)
		}
		'escape' {
			a := bind(name, ['pattern'], args, kw)!
			s := text_of(a[0])!
			return made_of(re.escape(s), a[0].kind == .bytes)
		}
		'purge' {
			return none_
		}
		'sub', 'subn' {
			a := bind(name, ['pattern', 'repl', 'string', 'count?', 'flags?'], args, kw)!
			p := compile_pattern(a[0], a[4])!
			return p.run(name, a[1..4].clone(), value.new_dict())!
		}
		'split' {
			a := bind(name, ['pattern', 'string', 'maxsplit?', 'flags?'], args, kw)!
			return compile_pattern(a[0], a[3])!.run(name, a[1..3].clone(), value.new_dict())!
		}
		else {
			a := bind(name, ['pattern', 'string', 'flags?'], args, kw)!
			return compile_pattern(a[0], a[2])!.run(name, [a[1]], value.new_dict())!
		}
	}
}

// Pattern is re.Pattern. One for bytes goes by the characters of Latin-1.
struct Pattern {
	value.Plain
	regex    &re.Regex
	flags    int
	is_bytes bool
}

// text_of is a str, or bytes as Latin-1.
fn text_of(x Value) !string {
	return match x.kind {
		.text { x.s }
		.bytes { decode(x.s, 'latin-1', 'strict')! }
		else { type_error('expected string or bytes-like object') }
	}
}

fn made_of(s string, is_bytes bool) Value {
	return if is_bytes { value.bytes(unicodedata.code_points(s).map(u8(it))) } else { v(s) }
}

// compile_regex is Python's re.compile(x).
pub fn compile_regex(x Value) !Value {
	return value.native(compile_pattern(x, v(0))!)
}

fn compile_pattern(x Value, flags_ Value) !&Pattern {
	flags := if given(flags_) { c_int_arg(flags_)! } else { 0 }
	if n := x.as_native() {
		if n is Pattern {
			if flags != 0 {
				return value_error('cannot process flags argument with a compiled pattern')
			}
			return n
		}
	}
	if x.kind !in [.text, .bytes] {
		return type_error('first argument must be string or compiled pattern')
	}
	mut list := []re.Flag{}
	for name, bit in re_flags {
		if flags & bit != 0 {
			match name {
				'A' { list << .ascii }
				'I' { list << .ignorecase }
				'M' { list << .multiline }
				'S' { list << .dotall }
				'X' { list << .verbose }
				else {}
			}
		}
	}
	if x.kind == .bytes {
		list << .ascii
	}
	return &Pattern{
		Plain:    value.Plain{
			type_: 're.Pattern'
		}
		regex:    re.compile(text_of(x)!, ...list) or { return new_error('re.error', err.msg()) }
		flags:    flags | if x.kind == .bytes { 0 } else { 32 }
		is_bytes: x.kind == .bytes
	}
}

fn (p Pattern) make(s string) Value {
	return made_of(s, p.is_bytes)
}

fn (p Pattern) repr() string {
	mut names := []string{}
	for name, flag in re_flag_names {
		if p.flags & re_flags[flag] != 0 && (flag != 'U' || p.is_bytes) {
			names << 're.' + name
		}
	}
	flags := if names.len > 0 { ', ' + names.join('|') } else { '' }
	return 're.compile(${p.make(p.regex.pattern).repr()}${flags})'
}

fn (p Pattern) equals(o Value) bool {
	if n := o.as_native() {
		if n is Pattern {
			return n.regex.pattern == p.regex.pattern && n.flags == p.flags
				&& n.is_bytes == p.is_bytes
		}
	}
	return false
}

fn (p Pattern) hash_key() ?string {
	return '${p.flags} ${p.regex.pattern}'
}

fn (p Pattern) attr(name string) ?Value {
	match name {
		'pattern' {
			return p.make(p.regex.pattern)
		}
		'flags' {
			return v(p.flags)
		}
		'groups' {
			return v(p.regex.groups)
		}
		'groupindex' {
			d := value.new_dict()
			for group, i in p.regex.names {
				d.set(group, i)
			}
			return d
		}
		else {}
	}

	if name in ['match', 'search', 'fullmatch', 'findall', 'finditer', 'sub', 'subn', 'split'] {
		return func(name, fn [p, name] (args []Value, kw Value) !Value {
			return p.run(name, args, kw)!
		})
	}
	return none
}

// subject is the string to search in.
fn (p Pattern) subject(x Value) !string {
	if x.kind !in [.text, .bytes] {
		return type_error('expected string or bytes-like object')
	}
	if p.is_bytes != (x.kind == .bytes) {
		return type_error(if p.is_bytes {
			'cannot use a bytes pattern on a string-like object'
		} else {
			'cannot use a string pattern on a bytes-like object'
		})
	}
	return text_of(x)!
}

// run calls a method.
fn (p Pattern) run(name string, args []Value, kw Value) !Value {
	match name {
		'match', 'search', 'fullmatch', 'findall', 'finditer' {
			a := bind(name, ['string', 'pos?', 'endpos?'], args, kw)!
			full := p.subject(a[0])!
			chars := Str{full, false}
			len := chars.len()
			pos := if given(a[1]) { clip(int_arg(a[1])!, len) } else { 0 }
			endpos := if given(a[2]) { clip(int_arg(a[2])!, len) } else { len }
			if endpos < pos {
				return if name == 'findall' {
					value.new_list()
				} else if name == 'finditer' {
					iter_list('callable_iterator', [])
				} else {
					none_
				}
			}
			s := full[..chars.offset(endpos)]
			from := chars.offset(pos)
			if name in ['findall', 'finditer'] {
				found := p.matches(s, from, 0)
				if name == 'finditer' {
					return iter_list('callable_iterator', found.map(p.new_match(it, a[0], pos, endpos)))
				}
				return value.list(found.map(p.found(it)))
			}
			mut m := if name == 'search' {
				p.regex.search_at(s, from)
			} else {
				p.regex.match_at(s, from)
			}
			if name == 'fullmatch' {
				m = p.regex.fullmatch(s[from..])
			}
			if found := m {
				return p.new_match(found, a[0], pos, endpos)
			}
			return none_
		}
		'sub', 'subn' {
			a := bind(name, ['repl', 'string', 'count?'], args, kw)!
			s := p.subject(a[1])!
			count := if given(a[2]) { int(int_arg(a[2])!) } else { 0 }
			is_text := a[0].kind in [.text, .bytes]
			mut template := ''
			if is_text {
				template = text_of(a[0])!
				p.regex.check_repl(template) or {
					if err.msg().starts_with('unknown group name ') {
						return new_error('IndexError', err.msg())
					}
					return new_error('re.error', err.msg())
				}
			}
			mut parts := []Value{}
			mut last := 0
			found := if count < 0 { []re.Match{} } else { p.matches(s, 0, count) }
			for m in found {
				if last < m.start() {
					parts << p.make(s[last..m.start()])
				}
				e := if is_text {
					p.make(m.expand(template))
				} else {
					call_function(a[0], [p.new_match(m, a[1], 0, Str{s, false}.len())], none_)!
				}
				if !e.is_none() {
					parts << e
				}
				last = m.end()
			}
			if last < s.len {
				parts << p.make(s[last..])
			}
			result := call_method(p.make(''), 'join', [value.list(parts)], value.new_dict())!
			return if name == 'sub' { result } else { value.tuple([result, v(found.len)]) }
		}
		else {
			a := bind(name, ['string', 'maxsplit?'], args, kw)!
			s := p.subject(a[0])!
			count := if given(a[1]) { int(int_arg(a[1])!) } else { 0 }
			mut out := []Value{}
			mut last := 0
			if count >= 0 {
				for m in p.matches(s, 0, count) {
					out << p.make(s[last..m.start()])
					for i in 1 .. p.regex.groups + 1 {
						out << p.group(m, i)
					}
					last = m.end()
				}
			}
			out << p.make(s[last..])
			return value.list(out)
		}
	}
}

fn clip(n i64, len int) int {
	return if n < 0 {
		0
	} else if n > len {
		len
	} else {
		int(n)
	}
}

// matches are the first `count` matches from a position on, and all of them when it is 0.
fn (p Pattern) matches(s string, from int, count int) []re.Match {
	mut out := []re.Match{}
	if from == 0 {
		out = p.regex.finditer(s)
	} else {
		mut pos := from
		mut m := p.regex.search_at(s, pos) or { return [] }
		for {
			out << m
			pos = m.end()
			if m.end() == m.start() {
				// an empty match: the next one starts after the next character
				pos += if pos < s.len { utf8_char_len(s[pos]) } else { 1 }
			}
			if pos > s.len {
				break
			}
			m = p.regex.search_at(s, pos) or { break }
		}
	}
	return if count > 0 && count < out.len { out[..count].clone() } else { out }
}

// group is the text of a group; None when it did not take part.
fn (p Pattern) group(m re.Match, i int) Value {
	return if m.has(i) { p.make(m.group(i)) } else { none_ }
}

// found is what findall() has for a match.
fn (p Pattern) found(m re.Match) Value {
	if p.regex.groups == 0 {
		return p.make(m.group(0))
	}
	groups := m.groups().map(p.make(it))
	return if groups.len == 1 { groups[0] } else { value.tuple(groups) }
}

// Found is re.Match.
struct Found {
	value.Plain
	p      Pattern
	m      re.Match
	str    Value // the whole string
	pos    int
	endpos int
	end    int // endpos in bytes
}

fn (p Pattern) new_match(m re.Match, s Value, pos int, endpos int) Value {
	return native(&Found{
		Plain:  value.Plain{
			type_: 're.Match'
		}
		p:      p
		m:      m
		str:    s
		pos:    pos
		endpos: endpos
		end:    Str{text_of(s) or { '' }, false}.offset(endpos)
	})
}

fn (f Found) repr() string {
	return '<re.Match object; span=${f.span(0).repr()}, match=${f.p.group(f.m, 0).repr()}>'
}

// span is where a group begins and ends, in characters.
fn (f Found) span(i int) Value {
	if !f.m.has(i) {
		return value.tuple([v(-1), v(-1)])
	}
	s := Str{f.m.s, false}
	// fullmatch() is given the string from `pos` on
	from := if f.m.s.len < f.end { f.pos } else { 0 }
	return value.tuple([v(from + s.index(f.m.start(i))), v(from + s.index(f.m.end(i)))])
}

// number is the number of a group that is given by its number or its name.
fn (f Found) number(x Value) !int {
	n := if x.is_str() {
		i64(f.p.regex.names[x.s] or { -1 })
	} else {
		clamped(x) or { -1 }
	}
	if n < 0 || n > f.p.regex.groups {
		return new_error('IndexError', 'no such group')
	}
	return int(n)
}

fn (f Found) item(key Value) !Value {
	return f.p.group(f.m, f.number(key)!)
}

fn (f Found) attr(name string) ?Value {
	match name {
		'string' {
			return f.str
		}
		're' {
			return native(&f.p)
		}
		'pos' {
			return v(f.pos)
		}
		'endpos' {
			return v(f.endpos)
		}
		'lastindex' {
			return if f.m.lastindex() == 0 { none_ } else { v(f.m.lastindex()) }
		}
		'lastgroup' {
			for group, i in f.p.regex.names {
				if i == f.m.lastindex() {
					return v(group)
				}
			}
			return none_
		}
		'regs' {
			return value.tuple([]Value{len: f.p.regex.groups + 1, init: f.span(index)})
		}
		else {}
	}

	if name !in ['group', 'groups', 'groupdict', 'start', 'end', 'span', 'expand', '__getitem__'] {
		return none
	}
	return func(name, fn [f, name] (args []Value, kw Value) !Value {
		match name {
			'group' {
				if args.len == 0 {
					return f.p.group(f.m, 0)
				}
				mut out := []Value{}
				for x in args {
					out << f.item(x)!
				}
				return if out.len == 1 { out[0] } else { value.tuple(out) }
			}
			'__getitem__' {
				return f.item(bind(name, ['/key'], args, kw)![0])!
			}
			'groups', 'groupdict' {
				a := bind(name, ['default?'], args, kw)!
				default := if given(a[0]) { a[0] } else { none_ }
				if name == 'groupdict' {
					d := value.new_dict()
					for group, i in f.p.regex.names {
						d.set(group, if f.m.has(i) { f.p.group(f.m, i) } else { default })
					}
					return d
				}
				mut out := []Value{}
				for i in 1 .. f.p.regex.groups + 1 {
					out << if f.m.has(i) { f.p.group(f.m, i) } else { default }
				}
				return value.tuple(out)
			}
			'expand' {
				a := bind(name, ['template'], args, kw)!
				template := text_of(a[0])!
				f.p.regex.check_repl(template) or { return new_error('re.error', err.msg()) }
				return f.p.make(f.m.expand(template))
			}
			else {
				a := bind(name, ['/group?'], args, kw)!
				span := f.span(if given(a[0]) { f.number(a[0])! } else { 0 })
				return match name {
					'span' { span }
					'start' { span.idx(0)! }
					else { span.idx(1)! }
				}
			}
		}
	})
}
