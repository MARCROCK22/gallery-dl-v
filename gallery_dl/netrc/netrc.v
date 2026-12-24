// What gallery-dl uses of Python's netrc module: CPython 3.14's Lib/netrc.py, by Eric S. Raymond,
// Copyright (c) 2001 Python Software Foundation.
module netrc

import encoding.utf8
import os
import os.user
import gallery_dl.util
import gallery_dl.value

// Info is what the file has for a host.
pub struct Info {
pub:
	login    string
	account  string
	password string
}

@[heap]
pub struct Netrc {
pub mut:
	hosts  map[string]Info
	macros map[string][]string
}

struct Lexer {
	s string
mut:
	pos      int
	lineno   int = 1
	pushback ?string
	pushed   bool
}

fn (mut l Lexer) read_char() ?u8 {
	if l.pos >= l.s.len {
		return none
	}
	ch := l.s[l.pos]
	l.pos++
	if ch == `\n` {
		l.lineno++
	}
	return ch
}

// readline does not count the line, as in Python.
fn (mut l Lexer) readline() string {
	start := l.pos
	for l.pos < l.s.len {
		l.pos++
		if l.s[l.pos - 1] == `\n` {
			break
		}
	}
	return l.s[start..l.pos]
}

// get_token returns none at the end of the file.
fn (mut l Lexer) get_token() ?string {
	if l.pushed {
		l.pushed = false
		return l.pushback
	}
	mut ch := l.read_char()?
	for (ch in whitespace) {
		ch = l.read_char()?
	}
	mut token := []u8{}
	quoted := ch == `"`
	if quoted {
		ch = l.read_char() or { return '' }
	}
	for {
		if (quoted && ch == `"`) || (!quoted && ch in whitespace) {
			break
		}
		if ch == `\\` {
			ch = l.read_char() or { break }
		}
		token << ch
		ch = l.read_char() or { break }
	}
	return token.bytestr()
}

const whitespace = [u8(`\n`), `\t`, `\r`, ` `]

fn (mut l Lexer) push_token(token ?string) {
	l.pushback = token
	l.pushed = true
}

// netrc reads a file, or ~/.netrc.
pub fn netrc(file ...string) !&Netrc {
	path := file[0] or { default_file() }
	if os.is_dir(path) {
		return value.os_error(21, path)
	}
	text := os.read_file(path) or { return value.os_error(err.code(), path) }
	if !utf8.validate_str(text) {
		return decode_error(text)
	}
	mut n := &Netrc{}
	n.parse(path, text.replace('\r\n', '\n').replace('\r', '\n'), file.len == 0)!
	return n
}

fn default_file() string {
	home := util.expand_path('~')
	file := os.join_path(home, '.netrc')
	if util.windows && !os.exists(file) {
		other := os.join_path(home, '_netrc')
		if os.exists(other) {
			return other
		}
	}
	return file
}

fn (mut n Netrc) parse(file string, text string, default_netrc bool) ! {
	mut lexer := Lexer{
		s: text
	}
	for {
		// Look for a machine, default, or macdef top-level keyword
		saved_lineno := lexer.lineno
		toplevel := lexer.get_token() or { break }
		if toplevel.starts_with('#') {
			if lexer.lineno == saved_lineno && toplevel.len == 1 {
				lexer.readline()
			}
			continue
		}
		entryname := match toplevel {
			'machine' {
				lexer.get_token() or { '' }
			}
			'default' {
				'default'
			}
			'macdef' {
				name := lexer.get_token() or { '' }
				mut macro := []string{}
				for {
					line := lexer.readline()
					if line == '' {
						return parse_error('Macro definition missing null line terminator.', file,
							lexer.lineno)
					}
					if line == '\n' {
						// a macro definition finished with consecutive new-line
						// characters. The first \n is encountered by the
						// readline() method and this is the second \n.
						break
					}
					macro << line
				}
				n.macros[name] = macro
				continue
			}
			else {
				return parse_error('bad toplevel token ${value.str_repr(toplevel)}', file, lexer.lineno)
			}
		}

		if entryname == '' {
			return parse_error('missing ${value.str_repr(toplevel)} name', file, lexer.lineno)
		}

		// We're looking at start of an entry for a named machine or default.
		mut login, mut account, mut password := '', '', ''
		for {
			prev_lineno := lexer.lineno
			tt := lexer.get_token() or {
				lexer.push_token(none)
				break
			}
			if tt.starts_with('#') {
				if lexer.lineno == prev_lineno {
					lexer.readline()
				}
				continue
			}
			match tt {
				'machine', 'default', 'macdef' {
					lexer.push_token(tt)
					break
				}
				'login', 'user' {
					login = lexer.get_token() or { '' }
				}
				'account' {
					account = lexer.get_token() or { '' }
				}
				'password' {
					password = lexer.get_token() or { '' }
				}
				else {
					return parse_error('bad follower token ${value.str_repr(tt)}', file,
						lexer.lineno)
				}
			}
		}
		n.hosts[entryname] = Info{login, account, password}
		if default_netrc && login != 'anonymous' {
			security_check(file)!
		}
	}
}

fn security_check(file string) ! {
	$if !windows {
		prop := os.stat(file) or { return value.os_error(err.code(), file) }
		current_user_id := os.getuid()
		if int(prop.uid) != current_user_id {
			return new_error('~/.netrc file owner (${user_name(int(prop.uid))}, ${user_name(current_user_id)}) does not match current user (None, line None)')
		}
		if prop.mode & 0o077 != 0 {
			return new_error('~/.netrc access too permissive: access permissions must restrict access to only the owner (None, line None)')
		}
	}
}

fn user_name(uid int) string {
	u := user.lookup_id(uid.str()) or { return 'uid ${uid}' }
	return u.username
}

fn parse_error(msg string, file string, lineno int) IError {
	return new_error('${msg} (${file}, line ${lineno})')
}

fn new_error(message string) IError {
	return value.new_error('NetrcParseError', message)
}

// decode_error is Python's error for a file that is not UTF-8.
fn decode_error(s string) IError {
	mut start, mut end := 0, 0
	mut reason := 'unexpected end of data'
	for {
		size := utf8_char_len(s[start])
		end = start + 1
		if (size == 1 && s[start] >= 0x80) || s[start] in [u8(0xc0), 0xc1] || s[start] > 0xf4 {
			reason = 'invalid start byte'
			break
		}
		for end < s.len && end < start + size {
			low := match true {
				end > start + 1 { u8(0x80) }
				s[start] == 0xe0 { u8(0xa0) }
				s[start] == 0xf0 { u8(0x90) }
				else { u8(0x80) }
			}
			high := match true {
				end > start + 1 { u8(0xbf) }
				s[start] == 0xed { u8(0x9f) }
				s[start] == 0xf4 { u8(0x8f) }
				else { u8(0xbf) }
			}
			if s[end] < low || s[end] > high {
				reason = 'invalid continuation byte'
				break
			}
			end++
		}
		if end < start + size {
			break
		}
		start = end
	}
	// Python decodes the incomplete end on its own
	position := if reason == 'unexpected end of data' { 0 } else { start }
	what := if end - start == 1 {
		'byte 0x${s[start]:02x} in position ${position}'
	} else {
		'bytes in position ${position}-${position + end - start - 1}'
	}
	return value.new_error('UnicodeDecodeError', "'utf-8' codec can't decode ${what}: ${reason}")
}

// authenticators is the entry for a host, or that for 'default'.
pub fn (n &Netrc) authenticators(host string) ?Info {
	return n.hosts[host] or { n.hosts['default'] or { return none } }
}
