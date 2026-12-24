module argparse

import os
import term
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value

const indent = 2

// Formatter lays out the help text: Python's HelpFormatter. `usage` and `invocation` are functions
// because gallery-dl has its own.
pub struct Formatter {
pub:
	prog              string
	usage             fn (prog string) string @[required]
	invocation        fn (a &Action) string   @[required]
	max_help_position int = 24
	width             int = terminal_width() - 2
}

// terminal_width is the number of columns of Python's shutil.get_terminal_size().
fn terminal_width() int {
	if columns := value.parse_int(os.getenv('COLUMNS'), 10) {
		if columns.int() > 0 {
			return int(columns.int())
		}
	}
	columns, _ := term.get_terminal_size()
	return columns
}

fn (f &Formatter) format_usage() string {
	return tidy(f.usage(f.prog))
}

fn (f &Formatter) format_text(s string) string {
	return tidy(wrap(squeeze(s), int_max(f.width, 11)).join('\n'))
}

fn (f &Formatter) format_help(groups []&Group) string {
	// the longest line on the left
	mut length := 0
	for group in groups {
		for a in group.actions {
			if a.help != suppress {
				length = int_max(length, f.invocation(a).len_utf8() + indent)
			}
		}
	}
	max_help_position := int_min(f.max_help_position, int_max(f.width - 20, indent * 2))
	help_position := int_min(length + 2, max_help_position)

	mut out := f.usage(f.prog)
	for group in groups {
		items := group.actions.filter(it.help != suppress).map(f.format_action(it, help_position))
		// nothing if the section is empty
		if items.len > 0 {
			out += '\n${group.title}:\n${items.join('')}\n'
		}
	}
	return tidy(out)
}

fn (f &Formatter) format_action(a &Action, help_position int) string {
	action_width := help_position - indent - 2
	header := f.invocation(a)
	length := header.len_utf8()
	margin := ' '.repeat(help_position)
	lines := wrap(squeeze(a.help), int_max(f.width - help_position, 11)).join('\n${margin}')

	mut out := ' '.repeat(indent) + header
	if lines == '' {
		return out + '\n'
	}
	out += if length <= action_width {
		// short action name; start on the same line and pad two spaces
		' '.repeat(action_width - length + 2)
	} else {
		// long action name; start on the next line
		'\n' + margin
	}
	return out + lines + '\n'
}

// squeeze makes a single space of all whitespace.
fn squeeze(s string) string {
	return text.strip(re.re(r'[\t\n\r\f\v ]+').sub(' ', s))
}

// tidy leaves no more than one empty line, and none around the text.
fn tidy(s string) string {
	return re.re(r'\n\n\n+').sub('\n\n', s).trim('\n') + '\n'
}

// chunks is the regular expression that Python's textwrap splits a text with.
const chunks = r'([\t\n\x0b\x0c\r ]+' + // any whitespace
r"|(?<=[\w!\x22'&.,?])-{2,}(?=\w)" + // em-dash between words
r'|[^\t\n\x0b\x0c\r ]+?(?:' + // word, possibly hyphenated
r'-(?:(?<=[^\d\W]{2}-)|(?<=[^\d\W]-[^\d\W]-))(?=[^\d\W]-?[^\d\W])' + // hyphenated word
r'|(?=[\t\n\x0b\x0c\r ]|\Z)' + // end of word
r"|(?<=[\w!\x22'&.,?])(?=-{2,}\w)" + // em-dash
r'))'

// wrap is Python's textwrap.wrap(): the lines of a paragraph.
fn wrap(paragraph string, width int) []string {
	mut lines := []string{}
	mut parts := re.re(chunks).split(paragraph).filter(it != '')
	mut i := 0
	for i < parts.len {
		mut line := []string{}
		mut length := 0
		// no whitespace at the start of a line, unless it is the first one
		if lines.len > 0 && text.strip(parts[i]) == '' {
			i++
		}
		for i < parts.len && length + parts[i].len_utf8() <= width {
			line << parts[i]
			length += parts[i].len_utf8()
			i++
		}
		// the next part is too long for any line
		if i < parts.len && parts[i].len_utf8() > width {
			end := split_position(parts[i], width - length)
			line << value.slice(parts[i], 0, end)
			parts[i] = value.slice(parts[i], end)
		}
		if line.len > 0 && text.strip(line.last()) == '' {
			line.delete_last()
		}
		if line.len > 0 {
			lines << line.join('')
		}
	}
	return lines
}

// split_position is where to break a long word that has to fit in some space: after its last hyphen
// there, but only if there are non-hyphens before it.
fn split_position(word string, space int) int {
	if hyphen := value.slice(word, 0, space).last_index('-') {
		if word[..hyphen].trim('-') != '' {
			return word[..hyphen].len_utf8() + 1
		}
	}
	return space
}
