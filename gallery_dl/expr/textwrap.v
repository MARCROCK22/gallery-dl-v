module expr

import gallery_dl.re
import gallery_dl.unicodedata
import gallery_dl.value { Value, v }

// Python's textwrap module.

const wrap_options = ['width?', '*initial_indent?', '*subsequent_indent?', '*expand_tabs?',
	'*replace_whitespace?', '*fix_sentence_endings?', '*break_long_words?', '*drop_whitespace?',
	'*break_on_hyphens?', '*tabsize?', '*max_lines?', '*placeholder?']

const space_class = '\\t\\n\\x0b\\x0c\\r '
const word_punct = '[\\w!"\'&.,?]'
const letter = '[^\\d\\W]'

// where a line can break: at spaces, at a dash between words, and after the hyphens in words
const word_separator = re.re('([${space_class}]+|(?<=${word_punct})-{2,}(?=\\w)|[^${space_class}]+?(?:' +
	'-(?:(?<=${letter}{2}-)|(?<=${letter}-${letter}-))(?=${letter}-?${letter})' +
	'|(?=[${space_class}]|\\Z)|(?<=${word_punct})(?=-{2,}\\w)))')
const space_separator = re.re('([${space_class}]+)')
const sentence_end = re.re('[a-z][.!?]["\']?\\Z')

fn textwrap_attr(name string) ?Value {
	return match name {
		'wrap', 'fill', 'shorten' {
			func(name, fn [name] (args []Value, kw Value) !Value {
				mut params := ['text']
				params << if name == 'shorten' { ['width'] } else { ['width?'] }
				params << wrap_options[1..]
				a := bind(name, params, args, kw)!
				if name != 'shorten' {
					lines := wrap(a[0].str(), a[1..])!
					return if name == 'wrap' { v(lines) } else { v(lines.join('\n')) }
				}
				mut options := a[1..].clone()
				options[10] = v(1)
				text := Str{a[0].str(), false}.words(-1, false).join(' ')
				return v(wrap(text, options)!.join('\n'))
			})
		}
		'dedent' {
			function(name, ['text'], fn (a []Value) !Value {
				return v(dedent(a[0].str()))
			})
		}
		'indent' {
			function(name, ['text', 'prefix', 'predicate?'], fn (a []Value) !Value {
				mut out := ''
				for line in Str{a[0].str(), false}.splitlines(true) {
					indented := if given(a[2]) && !a[2].is_none() {
						call_function(a[2], [v(line)], value.none_)!.truthy()
					} else {
						Str{line, false}.strip(value.none_, true, true)! != ''
					}
					out += if indented { a[1].str() + line } else { line }
				}
				return v(out)
			})
		}
		else {
			none
		}
	}
}

fn dedent(text string) string {
	mut lines := text.split('\n').map(if it.trim(' \t') == '' { '' } else { it })
	mut margin := ''
	mut first := true
	for line in lines {
		if line == '' {
			continue
		}
		indent := line[..line.len - line.trim_left(' \t').len]
		if first {
			margin = indent
			first = false
		}
		for !indent.starts_with(margin) {
			margin = margin[..margin.len - 1]
		}
	}
	return lines.map(if it == '' { it } else { it[margin.len..] }).join('\n')
}

fn width_of(s string) int {
	return s.len_utf8()
}

// wrap is TextWrapper(...).wrap(text): a port of CPython's.
fn wrap(text_ string, o []Value) ![]string {
	flag := fn [o] (i int, default bool) bool {
		return if given(o[i]) { o[i].truthy() } else { default }
	}
	initial := if given(o[1]) { o[1].str() } else { '' }
	subsequent := if given(o[2]) { o[2].str() } else { '' }
	has_limit := given(o[10]) && !o[10].is_none()
	placeholder := if given(o[11]) { o[11].str() } else { ' [...]' }
	drop := flag(7, true)
	mut text := text_
	if flag(3, true) {
		text = Str{text, false}.expandtabs(if given(o[9]) { c_int_arg(o[9])! } else { 8 })
	}
	if flag(4, true) {
		text = text.replace_each(['\t', ' ', '\n', ' ', '\x0b', ' ', '\x0c', ' ', '\r', ' '])
	}
	separator := if flag(8, true) { word_separator } else { space_separator }
	mut chunks := separator.split(text).filter(it != '')
	if flag(5, false) {
		mut i := 0
		for i < chunks.len - 1 {
			if chunks[i + 1] == ' ' && sentence_end.search(chunks[i]) != none {
				chunks[i + 1] = '  '
				i += 2
			} else {
				i++
			}
		}
	}
	if given(o[0]) && compare('<=', o[0], v(0))! {
		return value_error('invalid width ${o[0].str()} (must be > 0)')
	}
	width := if given(o[0]) { clamped(o[0])! } else { i64(70) }
	max_lines := if has_limit { clamped(o[10])! } else { i64(0) }
	if has_limit {
		indent := if max_lines > 1 { subsequent } else { initial }
		if width_of(indent) + width_of(placeholder.trim_left(whitespace)) > width {
			return value_error('placeholder too large for max width')
		}
	}
	mut lines := []string{}
	chunks.reverse_in_place()
	for chunks.len > 0 {
		mut line := []string{}
		mut len := 0
		indent := if lines.len > 0 { subsequent } else { initial }
		room := width - width_of(indent)
		if drop && lines.len > 0 && chunks.last().trim(whitespace) == '' {
			chunks.pop()
		}
		for chunks.len > 0 {
			n := width_of(chunks.last())
			if len + n > room {
				break
			}
			line << chunks.pop()
			len += n
		}
		if chunks.len > 0 && width_of(chunks.last()) > room {
			// a word that is longer than a line
			space := if room < 1 { 1 } else { room - len }
			if flag(6, true) {
				mut end := space
				chunk := unicodedata.code_points(chunks.last())
				if flag(8, true) && chunk.len > space {
					// after its last hyphen that fits, if there is something else before it
					head := chunk[..space]
					hyphen := head.last_index(`-`)
					if hyphen > 0 && head[..hyphen].any(it != `-`) {
						end = hyphen + 1
					}
				}
				line << unicodedata.from_code_points(chunk[..end])
				chunks[chunks.len - 1] = unicodedata.from_code_points(chunk[end..])
			} else if line.len == 0 {
				line << chunks.pop()
			}
			len = 0
			for part in line {
				len += width_of(part)
			}
		}
		if drop && line.len > 0 && line.last().trim(whitespace) == '' {
			len -= width_of(line.pop())
		}
		if line.len == 0 {
			continue
		}
		if !has_limit || lines.len + 1 < max_lines
			|| ((chunks.len == 0 || (drop && chunks.len == 1 && chunks[0].trim(whitespace) == ''))
				&& len <= room) {
			lines << indent + line.join('')
			continue
		}
		mut placed := false
		for line.len > 0 {
			if line.last().trim(whitespace) != '' && len + width_of(placeholder) <= room {
				line << placeholder
				lines << indent + line.join('')
				placed = true
				break
			}
			len -= width_of(line.pop())
		}
		if !placed {
			if lines.len > 0 {
				last := lines.last().trim_right(whitespace)
				if width_of(last) + width_of(placeholder) <= width {
					lines[lines.len - 1] = last + placeholder
					break
				}
			}
			lines << indent + placeholder.trim_left(whitespace)
		}
		break
	}
	return lines
}
