// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Date/Time utilities
module dt

import math
import time
import gallery_dl.value { DateTime, TimeDelta, Value, v }

// none_ is a date that is not one: falsy, and '[Invalid DateTime]' as a string.
pub const none_ = value.invalid_datetime
pub const epoch = DateTime{
	year: 1970
}

pub fn normalize(d DateTime) DateTime {
	return d.normalize()
}

// convert converts a value to a naive UTC datetime.
pub fn convert(x Value) DateTime {
	if !x.truthy() {
		return none_
	}
	if x.is_datetime() {
		return x.datetime().normalize()
	}
	if x.is_str() {
		d := parse_iso(x)
		if !d.invalid {
			return d
		}
	}
	return parse_ts(x)
}

// datetime is Python's datetime(year, month, day, hour, minute, second).
pub fn datetime(y int, m int, d int, rest ...int) !DateTime {
	return value.new_datetime(y, m, d, rest[0] or { 0 }, rest[1] or { 0 }, rest[2] or { 0 },
		rest[3] or { 0 })
}

// TimeDeltaArgs are the arguments of Python's timedelta.
@[params]
pub struct TimeDeltaArgs {
pub:
	weeks        f64
	days         f64
	hours        f64
	minutes      f64
	seconds      f64
	milliseconds f64
	microseconds f64
}

pub fn timedelta(a TimeDeltaArgs) TimeDelta {
	secs := a.weeks * 604800 + a.days * 86400 + a.hours * 3600 + a.minutes * 60 + a.seconds
	return TimeDelta{
		micros: i64(math.round(secs * 1_000_000 + a.milliseconds * 1000 + a.microseconds))
	}
}

// parse parses a string according to a format of Python's strptime.
pub fn parse[T](x T, format string) DateTime {
	s := v(x)
	if !s.is_str() {
		return none_
	}
	d := strptime(s.str(), format) or { return none_ }
	return d.normalize()
}

// parse_iso parses a string as ISO 8601 value.
pub fn parse_iso[T](x T) DateTime {
	s := v(x)
	if !s.is_str() {
		return none_
	}
	d := fromisoformat(s.str()) or { return none_ }
	return d.normalize()
}

// parse_ts creates a datetime from a Unix timestamp.
pub fn parse_ts[T](x T) DateTime {
	ts := v(x).to_int() or { return none_ }
	return from_ts(ts.int()) or { none_ }
}

// from_ts converts a Unix timestamp to a naive UTC datetime.
pub fn from_ts(ts i64) !DateTime {
	if ts > 253402300799 || ts < -62135596800 {
		return value.new_error('ValueError', 'year is out of range')
	}
	return value.datetime_from_micros(ts * 1_000_000)
}

// now is the current time in UTC.
pub fn now() DateTime {
	return from_ts(time.now().unix()) or { none_ }
}

// to_ts converts a naive UTC datetime to a Unix timestamp.
pub fn to_ts(d DateTime) f64 {
	return f64(d.micros()) / 1_000_000
}

// to_ts_string converts a naive UTC datetime to a Unix timestamp string.
pub fn to_ts_string(x Value) string {
	if !x.is_datetime() {
		return ''
	}
	return x.datetime().timestamp().str()
}

// --------------------------------------------------------------------
// parsers

fn digits(s string, pos int, n int) !int {
	if pos + n > s.len {
		return value.new_error('ValueError', 'Invalid isoformat string: ${value.str_repr(s)}')
	}
	mut r := 0
	for c in s[pos..pos + n] {
		if !c.is_digit() {
			return value.new_error('ValueError', 'Invalid isoformat string: ${value.str_repr(s)}')
		}
		r = r * 10 + int(c - `0`)
	}
	return r
}

// fromisoformat is Python 3.11's datetime.fromisoformat.
pub fn fromisoformat(s string) !DateTime {
	invalid := value.new_error('ValueError', 'Invalid isoformat string: ${value.str_repr(s)}')
	if s.len < 7 {
		return invalid
	}
	year := digits(s, 0, 4)!
	mut pos := 4
	extended := s[4] == `-`
	if extended {
		pos++
	}
	mut month := 0
	mut day := 0
	if s[pos] == `W` {
		week := digits(s, pos + 1, 2)!
		pos += 3
		mut wd := 1
		if extended && pos + 1 < s.len && s[pos] == `-` && s[pos + 1].is_digit() {
			wd = digits(s, pos + 1, 1)!
			pos += 2
		} else if !extended && pos < s.len && s[pos].is_digit() {
			wd = digits(s, pos, 1)!
			pos++
		}
		if year < 1 || week < 1 || week > 53 || wd < 1 || wd > 7 {
			return invalid
		}
		// the ISO year begins on the Monday of the week that has January 4th
		jan4 := DateTime{
			year:  year
			month: 1
			day:   4
		}
		days := value.days_from_civil(year, 1, 4) - jan4.weekday() + (week - 1) * 7 + wd - 1
		date := value.datetime_from_micros(days * 86400 * 1_000_000)!
		if week == 53 {
			_, w, _ := date.isocalendar()
			if w != 53 {
				return invalid
			}
		}
		if pos >= s.len {
			return date
		}
		return iso_time(s, pos, date.year, date.month, date.day)
	}
	month = digits(s, pos, 2)!
	pos += 2
	if extended {
		if pos >= s.len || s[pos] != `-` {
			return invalid
		}
		pos++
	}
	day = digits(s, pos, 2)!
	pos += 2
	if pos >= s.len {
		return value.new_datetime(year, month, day, 0, 0, 0, 0)
	}
	return iso_time(s, pos, year, month, day)
}

// iso_time reads the separator and the time after a date.
fn iso_time(s string, start int, year int, month int, day int) !DateTime {
	invalid := value.new_error('ValueError', 'Invalid isoformat string: ${value.str_repr(s)}')
	// any single character separates them
	mut pos := start + 1
	for pos < s.len && s[pos] & 0xc0 == 0x80 {
		pos++
	}
	if pos >= s.len {
		return invalid
	}
	mut end := pos
	for end < s.len && s[end] !in [`+`, `-`, `Z`] {
		end++
	}
	hour, minute, second, micro := iso_hms(s, pos, end)!
	mut offset := ?int(none)
	if end < s.len {
		if s[end] == `Z` {
			if end + 1 != s.len {
				return invalid
			}
			offset = 0
		} else {
			oh, om, osec, _ := iso_hms(s, end + 1, s.len)!
			o := oh * 3600 + om * 60 + osec
			if o >= 86400 {
				return invalid
			}
			offset = if s[end] == `-` { -o } else { o }
		}
	}
	d := value.new_datetime(year, month, day, hour, minute, second, micro)!
	return DateTime{
		...d
		offset: offset
	}
}

// iso_hms reads HH[:MM[:SS[.ffffff]]] or HH[MM[SS[.ffffff]]] in s[from..to].
fn iso_hms(s string, from int, to int) !(int, int, int, int) {
	invalid := value.new_error('ValueError', 'Invalid isoformat string: ${value.str_repr(s)}')
	mut n := [0, 0, 0]!
	mut pos := from
	mut colon := false
	for i in 0 .. 3 {
		if pos + 2 > to {
			return invalid
		}
		n[i] = digits(s, pos, 2)!
		pos += 2
		if pos >= to {
			return n[0], n[1], n[2], 0
		}
		if i == 0 {
			colon = s[pos] == `:`
		}
		if i == 2 {
			break
		}
		if colon {
			if s[pos] != `:` {
				return invalid
			}
			pos++
		}
	}
	if s[pos] !in [`.`, `,`] || pos + 1 >= to {
		return invalid
	}
	pos++
	mut micro := 0
	mut count := 0
	for c in s[pos..to] {
		if !c.is_digit() {
			return invalid
		}
		if count < 6 {
			micro = micro * 10 + int(c - `0`)
			count++
		}
	}
	for count < 6 {
		micro *= 10
		count++
	}
	return n[0], n[1], n[2], micro
}

const months = ['january', 'february', 'march', 'april', 'may', 'june', 'july', 'august', 'september',
	'october', 'november', 'december']
const weekdays = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday']

struct Strptime {
	s string
mut:
	i int
}

// number reads up to n digits, as the regular expressions of Python's _strptime do.
fn (mut p Strptime) number(n int, min int, max int) !int {
	start := p.i
	mut r := 0
	for p.i < p.s.len && p.i - start < n && p.s[p.i].is_digit() {
		next := r * 10 + int(p.s[p.i] - `0`)
		if next > max && p.i > start {
			break
		}
		r = next
		p.i++
	}
	if p.i == start || r < min || r > max {
		return error('')
	}
	return r
}

fn (mut p Strptime) name(names []string, short bool) !int {
	rest := p.s[p.i..].to_lower()
	for i, name in names {
		n := if short { name[..3] } else { name }
		if rest.starts_with(n) {
			p.i += n.len
			return i
		}
	}
	return error('')
}

fn (mut p Strptime) spaces() int {
	start := p.i
	for p.i < p.s.len && p.s[p.i].is_space() {
		p.i++
	}
	return p.i - start
}

// strptime is Python's datetime.strptime.
pub fn strptime(s string, format string) !DateTime {
	mismatch := value.new_error('ValueError', 'time data ${value.str_repr(s)} does not match format ${value.str_repr(format)}')
	mut p := Strptime{
		s: s
	}
	mut year := 1900
	mut month := 1
	mut day := 1
	mut hour := 0
	mut minute := 0
	mut second := 0
	mut micro := 0
	mut yday := 0
	mut pm := -1
	mut h12 := false
	mut offset := ?int(none)

	// %c and the like are short for others
	mut fmt := format
	for a, b in {
		'%c': '%a %b %d %H:%M:%S %Y'
		'%x': '%m/%d/%y'
		'%X': '%H:%M:%S'
		'%D': '%m/%d/%y'
		'%T': '%H:%M:%S'
		'%R': '%H:%M'
		'%F': '%Y-%m-%d'
	} {
		fmt = fmt.replace(a, b)
	}
	mut i := 0
	for i < fmt.len {
		c := fmt[i]
		i++
		if c.is_space() {
			for i < fmt.len && fmt[i].is_space() {
				i++
			}
			if p.spaces() == 0 {
				return mismatch
			}
			continue
		}
		if c != `%` {
			if p.i >= s.len || ascii_lower(s[p.i]) != ascii_lower(c) {
				return mismatch
			}
			p.i++
			continue
		}
		if i >= fmt.len {
			return value.new_error('ValueError', 'stray %% in format ${value.str_repr(format)}')
		}
		f := fmt[i]
		i++
		match f {
			`Y` {
				start := p.i
				year = p.number(4, 0, 9999) or { return mismatch }
				if p.i - start != 4 {
					return mismatch
				}
			}
			`y` {
				start := p.i
				year = p.number(2, 0, 99) or { return mismatch }
				if p.i - start != 2 {
					return mismatch
				}
				year += if year <= 68 { 2000 } else { 1900 }
			}
			`m` {
				month = p.number(2, 1, 12) or { return mismatch }
			}
			`d`, `e` {
				if p.i < s.len && s[p.i] == ` ` {
					p.i++
				}
				day = p.number(2, 1, 31) or { return mismatch }
			}
			`H` {
				hour = p.number(2, 0, 23) or { return mismatch }
			}
			`I` {
				hour = p.number(2, 1, 12) or { return mismatch }
				h12 = true
			}
			`M` {
				minute = p.number(2, 0, 59) or { return mismatch }
			}
			`S` {
				second = p.number(2, 0, 61) or { return mismatch }
			}
			`f` {
				start := p.i
				micro = p.number(6, 0, 999999) or { return mismatch }
				for _ in p.i - start .. 6 {
					micro *= 10
				}
			}
			`j` {
				yday = p.number(3, 1, 366) or { return mismatch }
			}
			`B` {
				month = p.name(months, false) or { return mismatch } + 1
			}
			`b`, `h` {
				month = p.name(months, true) or { return mismatch } + 1
			}
			`A` {
				p.name(weekdays, false) or { return mismatch }
			}
			`a` {
				p.name(weekdays, true) or { return mismatch }
			}
			`p` {
				pm = p.name(['am', 'pm'], false) or { return mismatch }
			}
			`U`, `W` {
				p.number(2, 0, 53) or { return mismatch }
			}
			`u`, `w` {
				p.number(1, 0, 7) or { return mismatch }
			}
			`z` {
				offset = p.offset() or { return mismatch }
			}
			`Z` {
				rest := s[p.i..].to_lower()
				if rest.starts_with('utc') || rest.starts_with('gmt') {
					p.i += 3
				}
			}
			`%` {
				if p.i >= s.len || s[p.i] != `%` {
					return mismatch
				}
				p.i++
			}
			else {
				return value.new_error('ValueError', "'${f.ascii_str()}' is a bad directive in format ${value.str_repr(format)}")
			}
		}
	}
	if p.i != s.len {
		return value.new_error('ValueError', 'unconverted data remains: ${s[p.i..]}')
	}
	if h12 {
		if pm == 1 {
			if hour != 12 {
				hour += 12
			}
		} else if hour == 12 {
			hour = 0
		}
	}
	if yday > 0 {
		date :=
			value.datetime_from_micros((value.days_from_civil(year, 1, 1) + yday - 1) * 86400 * 1_000_000)!
		month = date.month
		day = date.day
	}
	d := value.new_datetime(year, month, day, hour, minute, second, micro)!
	return DateTime{
		...d
		offset: offset
	}
}

fn ascii_lower(c u8) u8 {
	return if c >= `A` && c <= `Z` { c + 32 } else { c }
}

// offset reads the time zone of %z: +HHMM[SS], +HH:MM[:SS] or Z.
fn (mut p Strptime) offset() !int {
	if p.i >= p.s.len {
		return error('')
	}
	sign := p.s[p.i]
	p.i++
	if sign == `Z` {
		return 0
	}
	if sign !in [`+`, `-`] {
		return error('')
	}
	mut parts := [0, 0, 0]!
	mut colon := false
	for n in 0 .. 3 {
		if n > 0 && p.i < p.s.len {
			if n == 1 {
				colon = p.s[p.i] == `:`
			}
			if colon {
				if p.s[p.i] != `:` {
					break
				}
				p.i++
			}
		}
		if p.i + 2 > p.s.len || !p.s[p.i].is_digit() || !p.s[p.i + 1].is_digit() {
			if n < 2 {
				return error('')
			}
			break
		}
		parts[n] = int(p.s[p.i] - `0`) * 10 + int(p.s[p.i + 1] - `0`)
		p.i += 2
	}
	o := parts[0] * 3600 + parts[1] * 60 + parts[2]
	return if sign == `-` { -o } else { o }
}

// parsedate parses the date of an HTTP header or an e-mail, as Python's email.utils.parsedate_tz.
pub fn parsedate(s string) ?DateTime {
	mut parts := s.replace(',', ' ').fields()
	if parts.len > 0 && parts[0].len >= 3 && parts[0][..3].to_lower() in weekdays.map(it[..3]) {
		parts.delete(0)
	}
	if parts.len > 0 && parts[0].count('-') == 2 {
		first := parts[0].split('-')
		parts.delete(0)
		parts.prepend(first)
	}
	if parts.len < 4 {
		return none
	}
	mut day := parts[0]
	mut mon := parts[1].to_lower()
	mut year := parts[2]
	mut clock := parts[3]
	if day.len > 0 && !day[0].is_digit() {
		day, mon = mon, day.to_lower()
	}
	if year.contains(':') {
		year, clock = clock, year
	}
	mut month := -1
	for i, name in months {
		if mon == name || (mon.len >= 3 && mon[..3] == name[..3]) {
			month = i + 1
		}
	}
	if month < 0 || day == '' || !day[0].is_digit() || year == '' || !year[0].is_digit() {
		return none
	}
	hms := clock.split(':').map(it.int())
	if hms.len < 2 {
		return none
	}
	mut y := year.int()
	if y < 100 {
		y += if y > 68 { 1900 } else { 2000 }
	}
	mut offset := 0
	if parts.len > 4 {
		tz := parts[4].to_upper()
		if tz.len >= 5 && tz[0] in [`+`, `-`] {
			n := tz[1..].int()
			offset = (n / 100 * 3600 + n % 100 * 60) * (if tz[0] == `-` { -1 } else { 1 })
		} else {
			offset = {
				'EST': -18000
				'EDT': -14400
				'CST': -21600
				'CDT': -18000
				'MST': -25200
				'MDT': -21600
				'PST': -28800
				'PDT': -25200
			}[tz] or { 0 }
		}
	}
	d := value.new_datetime(y, month, day.int(), hms[0], hms[1], hms[2] or { 0 }, 0) or {
		return none
	}
	return DateTime{
		...d
		offset: offset
	}
}
