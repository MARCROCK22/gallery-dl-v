module re

import gallery_dl.value
import os
import time

// The files of testdata/ have what Python does; testdata/generate.py makes them.
fn load(name string) []value.Value {
	text := os.read_file(os.join_path(os.dir(@FILE), 'testdata', name)) or { panic(err) }
	return (value.json_loads(text) or { panic(err) }).arr()
}

fn ints(x value.Value) []int {
	return x.arr().map(int(it.int()))
}

// spans_of is what a match is in the files: where the groups begin and end, and lastindex.
fn spans_of(m Match) []int {
	mut out := []int{}
	for i in 0 .. m.regex.groups + 1 {
		out << m.start(i)
		out << m.end(i)
	}
	out << m.lastindex()
	return out
}

fn optional_spans(m ?Match) []int {
	return spans_of(m or { return [] })
}

fn text_of(s string, span []int, group int) string {
	a, b := span[2 * group], span[2 * group + 1]
	return if a < 0 { '' } else { s[a..b] }
}

fn parse_flags(s string) []Flag {
	mut flags := []Flag{}
	for c in s {
		flags << match c {
			`i` { Flag.ignorecase }
			`m` { Flag.multiline }
			`s` { Flag.dotall }
			`x` { Flag.verbose }
			else { Flag.ascii }
		}
	}
	return flags
}

// check compares what a pattern does with a case of cases.json. The result is what is wrong.
fn check(c value.Value) string {
	pattern := c.get('p').str()
	s := c.get('s').str()
	r := compile(pattern, ...parse_flags(if c.has('f') { c.get('f').str() } else { '' })) or {
		want := c.get('error').str()
		return if err.msg() == want { '' } else { 'error: ${err.msg()}, not ${want}' }
	}
	if c.has('error') {
		return 'no error, but it is ${c.get('error').str()}'
	}
	all := c.get('all').arr().map(ints(it))
	first := if all.len > 0 { all[0] } else { []int{} }
	mut got := optional_spans(r.search(s))
	if got != first {
		return 'search: ${got}, not ${first}'
	}
	at_start := if first.len > 0 && first[0] == 0 { first } else { []int{} }
	got = optional_spans(r.match_(s))
	if got != at_start {
		return 'match: ${got}, not ${at_start}'
	}
	full := ints(c.get('full'))
	got = optional_spans(r.fullmatch(s))
	if got != full {
		return 'fullmatch: ${got}, not ${full}'
	}
	matches := r.finditer(s).map(spans_of(it))
	if matches != all {
		return 'finditer: ${matches}, not ${all}'
	}
	if c.has('at') {
		at := c.get('at').arr()
		pos := int(at[0].int())
		got = optional_spans(r.search_at(s, pos))
		if got != ints(at[1]) {
			return 'search_at ${pos}: ${got}, not ${at[1]}'
		}
		got = optional_spans(r.match_at(s, pos))
		if got != ints(at[2]) {
			return 'match_at ${pos}: ${got}, not ${at[2]}'
		}
	}
	found := r.findall(s)
	texts := all.map(text_of(s, it, if r.groups == 1 { 1 } else { 0 }))
	if found != texts {
		return 'findall: ${found}, not ${texts}'
	}
	groups := r.findall_groups(s)
	if groups != all.map(fn [s, r] (span []int) []string {
		return []string{len: r.groups, init: text_of(s, span, index + 1)}
	}) {
		return 'findall_groups: ${groups}'
	}
	parts := r.split(s)
	if parts != c.get('split').strings() {
		return 'split: ${parts}, not ${c.get('split').strings()}'
	}
	mut template := '<\\g<0>'
	for i in 1 .. if r.groups > 9 { 10 } else { r.groups + 1 } {
		template += '|\\${i}'
	}
	replaced := r.sub(template + '>', s)
	if replaced != c.get('sub').str() {
		return 'sub: ${replaced}, not ${c.get('sub').str()}'
	}
	return ''
}

fn test_cases() {
	mut failed := 0
	cases := load('cases.json')
	assert cases.len > 2000
	for c in cases {
		problem := check(c)
		if problem != '' {
			failed++
			println('${c.repr()}\n    ${problem}')
		}
	}
	assert failed == 0
}

// Every extractor's pattern, with its example URL and with those of all the others.
fn test_extractors() {
	rows := load('urls.json')
	assert rows.len == 920
	mut watch := time.new_stopwatch()
	mut patterns := []&Regex{}
	for row in rows {
		pattern := row.idx(0)!.str()
		patterns << compile(pattern) or { panic('${err}: ${pattern}') }
	}
	println('${patterns.len} patterns compiled in ${watch.elapsed()}')
	mut failed := 0
	watch.restart()
	for i, row in rows {
		url := row.idx(1)!.str()
		got := optional_spans(patterns[i].match_(url))
		if got != ints(row.idx(2)!) {
			failed++
			println('${patterns[i].pattern}\n    ${url}: ${got}, not ${row.idx(2)!}')
		}
		mut matching := []int{}
		for j, r in patterns {
			if _ := r.match_(url) {
				matching << j
			}
		}
		if matching != ints(row.idx(3)!) {
			failed++
			println('${url}: matches ${matching}, not ${row.idx(3)!}')
		}
	}
	println('${rows.len} URLs matched with all of them in ${watch.elapsed()}')
	assert failed == 0
	assert watch.elapsed() < 60 * time.second
}

// The patterns in upstream's calls of text.re() and util.re().
fn test_other_patterns() {
	rows := load('patterns.json')
	assert rows.len > 100
	for row in rows {
		pattern := row.idx(0)!.str()
		r := compile(pattern) or { panic('${err}: ${pattern}') }
		assert r.groups == int(row.idx(1)!.int()), pattern
	}
}

fn test_match() {
	m := re(r'(?P<year>\d+)-(?P<month>\d+)(-(\d+))?').search('é 2024-12!') or { panic('') }
	assert m.start() == 3
	assert m.end() == 10
	assert m.group(0) == '2024-12'
	assert m.group(1) == '2024'
	assert m.name('month') == '12'
	assert m.groups() == ['2024', '12', '', '']
	assert m.groupdict() == {
		'year':  '2024'
		'month': '12'
	}
	assert m.has(0) && m.has(2) && !m.has(3)
	assert m.start(2) == 8 && m.end(2) == 10
	assert m.start(3) == -1 && m.end(3) == -1
	assert m.lastindex() == 2
	assert m.expand(r'\2/\g<year>\4 \g<0>\n') == '12/2024 2024-12\n'
	assert m.regex.groups == 4
	assert m.regex.names == {
		'year':  1
		'month': 2
	}
}

fn test_positions() {
	r := re('b')
	assert optional_spans(r.match_at('abb', 1)) == [1, 2, 0]
	assert optional_spans(r.match_at('abb', 0)) == []
	assert optional_spans(r.match_at('abb', 9)) == []
	assert optional_spans(r.search_at('abb', 2)) == [2, 3, 0]
	assert optional_spans(r.search_at('abb', -2)) == [1, 2, 0]
	assert optional_spans(re('').search_at('abb', 9)) == [3, 3, 0]
	// what is before the position counts
	assert re('^b').search_at('ab', 1) == none
	assert re('^b').match_at('ab', 1) == none
	assert re(r'\bb').match_at('ab', 1) == none
	assert optional_spans(re('(?m)^b').search_at('a\nb', 1)) == [2, 3, 0]
	assert optional_spans(re('(?<=a)b').match_at('ab', 1)) == [1, 2, 0]
}

fn test_sub() {
	assert re('a').sub('b', 'aaa') == 'bbb'
	assert re('a').sub('b', 'aaa', 2) == 'bba'
	assert re('a').sub('b', 'aaa', 0) == 'bbb'
	assert re('a').sub('b', 'aaa', -1) == 'aaa'
	assert re('x*').sub('-', 'abxd') == '-a-b--d-'
	assert re('(a)|b').sub(r'[\1]', 'ab') == '[a][]'
	assert re('(.)').sub(r'\\\1\t\101\0\g<1>\.', 'x') == '\\x\tA\0x\\.'
	assert re('(?P<a>x)').sub(r'\g<a>\g<a>', 'xy') == 'xxy'
	assert re('é').sub('ü', 'été') == 'ütü'
	out, n := re(r'/v\d+/').subn('/', '/v1/v2/v3/')
	assert out == '/v2/'
	assert n == 2
	same, zero := re('x').subn('/', 'abc')
	assert same == 'abc' && zero == 0
	assert re(r'\d+').sub_fn(fn (m Match) string {
		return (m.group(0).int() * 2).str()
	}, 'a1b22') == 'a2b44'
	assert re(r'\d').sub_fn(fn (m Match) string {
		return '#'
	}, 'a1b22', 2) == 'a#b#2'
}

fn test_check_repl() {
	r := re('(?P<n>a)(b)')
	for repl, want in {
		r'\1\2\g<n>\g<2>\\': ''
		r'\3':               'invalid group reference 3 at position 1'
		r'x\g<3>':           'invalid group reference 3 at position 4'
		r'\g':               'missing < at position 2'
		r'\g<':              'missing group name at position 3'
		r'\g<>':             'missing group name at position 3'
		r'\g<1':             'missing >, unterminated name at position 3'
		r'\g<-1>':           "bad character in group name '-1' at position 3"
		r'\g<x>':            "unknown group name 'x'"
		r'\q':               r'bad escape \q at position 0'
		r'\400':             r'octal escape value \400 outside of range 0-0o377 at position 0'
		'\\':                'bad escape (end of pattern) at position 0'
	} {
		mut got := ''
		r.check_repl(repl) or { got = err.msg() }
		assert got == want, repl
	}
}

fn test_split() {
	assert re(',').split('a,b,,c') == ['a', 'b', '', 'c']
	assert re(',').split('a,b,,c', 2) == ['a', 'b', ',c']
	assert re(',').split('a,b,,c', -1) == ['a,b,,c']
	assert re('(,)|(;)').split('a,b;c') == ['a', ',', '', 'b', '', ';', 'c']
	assert re('x*').split('axbc') == ['', 'a', '', 'b', 'c', '']
	assert re(',').split('') == ['']
}

fn test_escape() {
	assert escape('a.b*c-d_é&#~ "/@') == r'a\.b\*c\-d_é\&\#\~\ "/@'
	assert escape('\n()[]{}?+|^$\\') == '\\\n' + r'\(\)\[\]\{\}\?\+\|\^\$\\'
	text := 'https://example.org/?a=[b]&c={d}|(e)*+-^$#~ \t\n\\'
	assert optional_spans(compile(escape(text))!.fullmatch(text)) == [0, text.len, 0]
}

fn test_invalid_utf8() {
	s := [u8(`a`), 0xff, 0xc3, `b`, 0xa9, 0xe2, 0x82].bytestr()
	assert re('.').findall(s).len == 7
	assert re('[^a]+').findall(s) == [s[1..]]
	assert re(r'\w').findall(s) == ['a', 'b']
	assert re('.*b').findall(s) == [s[..4]]
	assert re('(?<=.)b').findall(s) == ['b']
}

fn test_cache() {
	a := re('cached(.)')
	b := re('cached(.)')
	assert voidptr(a) == voidptr(b)
}

fn count_matches(r &Regex, s string) int {
	mut n := 0
	for _ in 0 .. 50 {
		n += r.findall(s).len
	}
	return n
}

fn test_threads() {
	r := re(r'(?:(a)|b)+?(?=c)|\d+(?<!0)')
	s := 'abababc 10 bbac 125 '.repeat(20)
	want := count_matches(r, s)
	mut threads := []thread int{}
	for _ in 0 .. 8 {
		threads << spawn count_matches(r, s)
	}
	for n in threads.wait() {
		assert n == want
	}
	assert want == 50 * 20 * 4
}

// What a page of several megabytes takes, and strings that are long in the other ways.
fn test_time() {
	line := '<li class="item"><a href="/post/12345">Título &amp; more</a> <b>x</b></li>\n'
	page := line.repeat(5_000_000 / line.len + 1) + '<img lazy-src="/last.jpg">'
	n := page.count('\n')
	mut watch := time.new_stopwatch()
	for pattern, want in {
		'lazy-src="([^"]+)':                                                                      1
		'(?s)<img .*?src="([^"]+)':                                                               1
		r'<a href="([^"]+)">([^<]+)':                                                             n
		r'\d+':                                                                                   n
		r'(?i)HREF="[^"]*"':                                                                      n
		'not there':                                                                              0
		r'(?:x|y)>':                                                                              0
		'<b>.*?</b>':                                                                             n
		r'<li class="([^-"]+)"[^>]*>.+</li>':                                                     n
		r'(?s)^.*lazy-src=':                                                                      1
		r'(?s).*?lazy-src=':                                                                      1
		r'(?s)(?:.|\n)*lazy-src=':                                                                1
		r'(?:[^"]|"[^"]*")*lazy-src=':                                                            1
		r'(?:<[^>]*>|[^<])+$':                                                                    1
		r'\w+@\w+':                                                                               0
		r'(?i)<(?:img|video|source)\s[^>]*src(?:set)?=["' + r"']?(?P<URL>[^" + r'"' + r"'\s>]+)": 1
	} {
		watch.restart()
		got := re(pattern).findall(page).len
		println('${watch.elapsed()}  ${pattern}')
		assert got == want, pattern
		assert watch.elapsed() < 10 * time.second, pattern
	}
	// one line, and no way to match: what a pattern like these must not do is take forever
	watch.restart()
	long := 'a'.repeat(2000)
	assert re(r'(?:(.+)\s*-\s*)?[Cc]hapter\s*(\d+)').search(long) == none
	assert re(r'(.+?)( \([^)]+\))?( \[[^\]]+\])?\s*$').match_(long) or { panic('') }.end() == 2000
	assert re(r'(?:\s+-)?(?:\s+[Cc]hapter \d+(?:\s+[Ee]xtras)?)?(?:\s+\([^)]+\))?(?:\s+(?:-\s+)?\[[^\]]+\])?\s*$').sub('',
		'x' + ' '.repeat(2000) + 'y').len == 2002
	println('${watch.elapsed()}  long lines')
	assert watch.elapsed() < 20 * time.second
}
