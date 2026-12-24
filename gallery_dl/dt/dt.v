// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Date/Time utilities
module dt

import math
import time as systime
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
	return from_ts(i64(time())) or { none_ }
}

// today is Python's date.today(): the current date in the local time zone.
pub fn today() DateTime {
	t := systime.unix(i64(time())).local()
	return DateTime{
		year:  t.year
		month: t.month
		day:   t.day
	}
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

// date_fromisoformat is Python 3.11's date.fromisoformat.
pub fn date_fromisoformat(s string) !DateTime {
	if s.len !in [7, 8, 10] {
		return value.new_error('ValueError', 'Invalid isoformat string: ${value.str_repr(s)}')
	}
	return fromisoformat(s)!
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
