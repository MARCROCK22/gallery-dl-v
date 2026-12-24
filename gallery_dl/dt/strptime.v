module dt

import gallery_dl.re
import gallery_dl.value { DateTime, new_error, v }

// A port of CPython's _strptime.py, for the C locale.

const directives = {
	`d`: r'(?P<d>3[0-1]|[1-2]\d|0[1-9]|[1-9]| [1-9])'
	`f`: r'(?P<f>[0-9]{1,6})'
	`H`: r'(?P<H>2[0-3]|[0-1]\d|\d)'
	`I`: r'(?P<I>1[0-2]|0[1-9]|[1-9])'
	`G`: r'(?P<G>\d\d\d\d)'
	`j`: r'(?P<j>36[0-6]|3[0-5]\d|[1-2]\d\d|0[1-9]\d|00[1-9]|[1-9]\d|0[1-9]|[1-9])'
	`m`: r'(?P<m>1[0-2]|0[1-9]|[1-9])'
	`M`: r'(?P<M>[0-5]\d|\d)'
	`S`: r'(?P<S>6[0-1]|[0-5]\d|\d)'
	`U`: r'(?P<U>5[0-3]|[0-4]\d|\d)'
	`W`: r'(?P<W>5[0-3]|[0-4]\d|\d)'
	`w`: r'(?P<w>[0-6])'
	`u`: r'(?P<u>[1-7])'
	`V`: r'(?P<V>5[0-3]|0[1-9]|[1-4]\d|\d)'
	`y`: r'(?P<y>\d\d)'
	`Y`: r'(?P<Y>\d\d\d\d)'
	`z`: r'(?P<z>[+-]\d\d:?[0-5]\d(:?[0-5]\d(\.\d{1,6})?)?|(?-i:Z))'
	`A`: '(?P<A>wednesday|thursday|saturday|tuesday|monday|friday|sunday)'
	`a`: '(?P<a>mon|tue|wed|thu|fri|sat|sun)'
	`B`: '(?P<B>september|february|november|december|january|october|august|march|april|june|july|may)'
	`b`: '(?P<b>jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)'
	`p`: '(?P<p>am|pm)'
	// without the names of the local time zone
	`Z`: '(?P<Z>utc|gmt|utc)'
	`%`: '%'
	`c`: r'%a\s+%b\s+%d\s+%H:%M:%S\s+%Y'
	`x`: '%m/%d/%y'
	`X`: '%H:%M:%S'
}

// format_pattern is the regular expression of a format, and whether it has a directive twice.
fn format_pattern(format string) !(string, bool) {
	mut rest := re.re(r'([\\.^$*+?\(\){}\[\]|])').sub(r'\\\1', format)
	rest = re.re(r'\s+').sub(r'\\s+', rest)
	mut pattern := ''
	mut seen := []rune{}
	mut is_twice := false
	for {
		i := rest.index_u8(`%`)
		if i < 0 {
			break
		}
		if i + 1 == rest.len {
			return new_error('ValueError', "stray % in format '${format}'")
		}
		c := rest[i + 1..].runes()[0]
		expr := directives[c] or {
			// a backslash is there for a space, or for a character that it escapes
			shown := if c == `\\` { '%' } else { c.str() }
			return new_error('ValueError', "'${shown}' is a bad directive in format '${format}'")
		}
		if c in [`c`, `x`, `X`] {
			inner, _ := format_pattern(expr.replace(r'\s+', ' '))!
			pattern += rest[..i] + inner
			for part in expr.split('%')[1..] {
				d := rune(part[0])
				is_twice = is_twice || d in seen
				seen << d
			}
		} else {
			pattern += rest[..i] + expr
			is_twice = is_twice || (c in seen && c != `%`)
			seen << c
		}
		rest = rest[i + 1 + c.str().len..]
	}
	return pattern + rest, is_twice
}

// strptime is Python's datetime.strptime.
pub fn strptime(s string, format string) !DateTime {
	pattern, is_twice := format_pattern(format)!
	if is_twice {
		re.compile(pattern, .ignorecase) or { return new_error('re.error', err.msg()) }
	}
	found := re.re('(?i)' + pattern).match_(s) or {
		return new_error('ValueError', 'time data ${value.str_repr(s)} does not match format ${value.str_repr(format)}')
	}
	if found.end() != s.len {
		return new_error('ValueError', 'unconverted data remains: ${s[found.end()..]}')
	}

	mut year := ?int(none)
	mut iso_year := ?int(none)
	mut iso_week := ?int(none)
	mut week_of_year := ?int(none)
	mut weekday := ?int(none)
	mut julian := ?int(none)
	mut offset := ?int(none)
	mut month := 1
	mut day := 1
	mut hour := 0
	mut minute := 0
	mut second := 0
	mut micro := 0
	for name, i in found.regex.names {
		text := found.group(i)
		n := int((value.parse_int(text.trim_space(), 10) or { v(0) }).int())
		match name {
			// the Open Group specification has the values up to 68 in the century 2000
			'y' { year = if n <= 68 { n + 2000 } else { n + 1900 } }
			'Y' { year = n }
			'G' { iso_year = n }
			'm' { month = n }
			'B' { month = months.index(text.to_lower()) + 1 }
			'b' { month = months.map(it[..3]).index(text.to_lower()) + 1 }
			'd' { day = n }
			'H' { hour = n }
			'I' {
				hour = n % 12
				if 'p' in found.regex.names && found.name('p').to_lower() == 'pm' {
					hour += 12
				}
			}
			'M' { minute = n }
			'S' { second = n }
			'f' { micro = int((text + '0'.repeat(6 - text.len)).int()) }
			'A' { weekday = weekdays.index(text.to_lower()) }
			'a' { weekday = weekdays.map(it[..3]).index(text.to_lower()) }
			'w' { weekday = (n + 6) % 7 }
			'u' { weekday = n - 1 }
			'j' { julian = n }
			'U', 'W' { week_of_year = n }
			'V' { iso_week = n }
			'z' { offset = zone_offset(text)! }
			else {}
		}
	}

	// the week and the year of ISO 8601 have no default values
	if year == none && iso_year != none {
		if iso_week == none || weekday == none {
			return new_error('ValueError', "ISO year directive '%G' must be used with the ISO week directive '%V' and a weekday directive ('%A', '%a', '%w', or '%u').")
		}
		if julian != none {
			return new_error('ValueError', "Day of the year directive '%j' is not compatible with ISO year directive '%G'. Use '%Y' instead.")
		}
	} else if week_of_year == none && iso_week != none {
		if weekday == none {
			return new_error('ValueError', "ISO week directive '%V' must be used with the ISO year directive '%G' and a weekday directive ('%A', '%a', '%w', or '%u').")
		}
		return new_error('ValueError', "ISO week directive '%V' is incompatible with the year directive '%Y'. Use the ISO year '%G' instead.")
	}

	// 1904 is the first leap year of the century
	is_leap_day := year == none && month == 2 && day == 29
	mut y := year or { if is_leap_day { 1904 } else { 1900 } }

	// the day of the year, from the week and its day
	mut yday := julian or { 0 }
	mut has_yday := julian != none
	if !has_yday {
		if wday := weekday {
			if week := week_of_year {
				yday = day_of_week(y, week, wday, 'W' in found.regex.names)!
				has_yday = true
			} else if iso := iso_year {
				if week := iso_week {
					y, yday = day_of_iso_week(iso, week, wday + 1)!
					has_yday = true
				}
			}
			if has_yday && yday <= 0 {
				y--
				yday += if value.is_leap(y) { 366 } else { 365 }
			}
		}
	}
	mut date := value.new_datetime(y, month, day, 0, 0, 0, 0)!
	if has_yday {
		first := value.new_datetime(y, 1, 1, 0, 0, 0, 0)!
		date = value.datetime_from_micros(first.micros() + i64(yday - 1) * 86_400_000_000)!
	}
	return DateTime{
		...value.new_datetime(if is_leap_day { 1900 } else { date.year }, date.month, date.day,
			hour, minute, second, micro)!
		offset: offset
	}
}

// day_of_week is the day of the year of a day of a week as %U and %W count them. The weeks of %U
// start on Sunday.
fn day_of_week(year int, week int, weekday int, from_monday bool) !int {
	mut first := value.new_datetime(year, 1, 1, 0, 0, 0, 0)!.weekday()
	mut day := weekday
	if !from_monday {
		first = (first + 1) % 7
		day = (day + 1) % 7
	}
	if week == 0 {
		return 1 + day - first
	}
	return 1 + (7 - first) % 7 + 7 * (week - 1) + day
}

// day_of_iso_week is the year, and the day in it, of a day of a week of ISO 8601.
fn day_of_iso_week(iso_year int, week int, weekday int) !(int, int) {
	correction := value.new_datetime(iso_year, 1, 4, 0, 0, 0, 0)!.weekday() + 4
	day := week * 7 + weekday - correction
	if day < 1 {
		// it is in the year before
		first := value.new_datetime(iso_year, 1, 1, 0, 0, 0, 0)!.ordinal()
		return iso_year - 1, day + first - value.new_datetime(iso_year - 1, 1, 1, 0, 0, 0, 0)!.ordinal()
	}
	return iso_year, day
}

// zone_offset are the seconds of a %z; their fraction is lost.
fn zone_offset(text string) !int {
	if text == 'Z' {
		return 0
	}
	mut z := text
	if z[3] == `:` {
		z = z[..3] + z[4..]
		if z.len > 5 {
			if z[5] != `:` {
				return new_error('ValueError', 'Inconsistent use of : in ${text}')
			}
			z = z[..5] + z[6..]
		}
	}
	seconds := if z.len > 5 { z[5..7].int() } else { 0 }
	offset := int(z[1..3].int() * 3600 + z[3..5].int() * 60 + seconds)
	return if z[0] == `-` { -offset } else { offset }
}
