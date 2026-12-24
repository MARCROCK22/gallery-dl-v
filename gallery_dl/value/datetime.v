module value

// DateTime is Python's datetime. gallery-dl's are naive and in UTC; `offset` is only set while one
// with a time zone is parsed, or converted by a format string.
pub struct DateTime {
pub:
	year        int = 1
	month       int = 1
	day         int = 1
	hour        int
	minute      int
	second      int
	microsecond int
	offset      ?int // seconds east of UTC
	invalid     bool // gallery-dl's NullDatetime
}

// TimeDelta is Python's timedelta.
pub struct TimeDelta {
pub:
	micros i64
}

pub const invalid_datetime = DateTime{
	invalid: true
}

const month_names = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
	'September', 'October', 'November', 'December']!
const day_names = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday']!

pub fn is_leap(y int) bool {
	return y % 4 == 0 && (y % 100 != 0 || y % 400 == 0)
}

pub fn days_in_month(y int, m int) int {
	return match m {
		2 {
			if is_leap(y) {
				29
			} else {
				28
			}
		}
		4, 6, 9, 11 {
			30
		}
		else {
			31
		}
	}
}

// new_datetime makes a date, and a ValueError when it does not exist.
pub fn new_datetime(y int, m int, d int, hour int, min int, sec int, micro int) !DateTime {
	if y < 1 || y > 9999 {
		return new_error('ValueError', 'year ${y} is out of range')
	}
	if m < 1 || m > 12 {
		return new_error('ValueError', 'month must be in 1..12')
	}
	if d < 1 || d > days_in_month(y, m) {
		return new_error('ValueError', 'day is out of range for month')
	}
	if hour < 0 || hour > 23 {
		return new_error('ValueError', 'hour must be in 0..23')
	}
	if min < 0 || min > 59 {
		return new_error('ValueError', 'minute must be in 0..59')
	}
	if sec < 0 || sec > 59 {
		return new_error('ValueError', 'second must be in 0..59')
	}
	return DateTime{
		year:        y
		month:       m
		day:         d
		hour:        hour
		minute:      min
		second:      sec
		microsecond: micro
	}
}

// days_from_civil are the days from 1970-01-01 to a date.
pub fn days_from_civil(year int, m int, d int) i64 {
	y := i64(if m <= 2 { year - 1 } else { year })
	era := if y >= 0 { y / 400 } else { (y - 399) / 400 }
	yoe := y - era * 400
	mp := (m + 9) % 12
	doy := (153 * mp + 2) / 5 + d - 1
	doe := yoe * 365 + yoe / 4 - yoe / 100 + doy
	return era * 146097 + doe - 719468
}

fn civil_from_days(days i64) (int, int, int) {
	z := days + 719468
	era := if z >= 0 { z / 146097 } else { (z - 146096) / 146097 }
	doe := z - era * 146097
	yoe := (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
	doy := doe - (365 * yoe + yoe / 4 - yoe / 100)
	mp := (5 * doy + 2) / 153
	d := int(doy - (153 * mp + 2) / 5 + 1)
	m := int(if mp < 10 { mp + 3 } else { mp - 9 })
	y := int(yoe + era * 400 + (if m <= 2 { i64(1) } else { i64(0) }))
	return y, m, d
}

// micros are the microseconds from 1970-01-01, without regard to the offset.
pub fn (d DateTime) micros() i64 {
	secs := days_from_civil(d.year, d.month, d.day) * 86400 + d.hour * 3600 + d.minute * 60 +
		d.second
	return secs * 1_000_000 + d.microsecond
}

// timestamp are the seconds from 1970-01-01.
pub fn (d DateTime) timestamp() i64 {
	return days_from_civil(d.year, d.month, d.day) * 86400 + d.hour * 3600 + d.minute * 60 +
		d.second
}

// datetime_from_micros is the date that many microseconds from 1970-01-01.
pub fn datetime_from_micros(micros i64) !DateTime {
	mut secs := micros / 1_000_000
	mut us := micros % 1_000_000
	if us < 0 {
		us += 1_000_000
		secs--
	}
	mut days := secs / 86400
	mut rest := secs % 86400
	if rest < 0 {
		rest += 86400
		days--
	}
	y, m, d := civil_from_days(days)
	if y < 1 || y > 9999 {
		return new_error('ValueError', 'year ${y} is out of range')
	}
	return DateTime{
		year:        y
		month:       m
		day:         d
		hour:        int(rest / 3600)
		minute:      int(rest % 3600 / 60)
		second:      int(rest % 60)
		microsecond: int(us)
	}
}

// add is the date plus a timedelta.
pub fn (d DateTime) add(t TimeDelta) !DateTime {
	r := datetime_from_micros(d.micros() + t.micros)!
	return DateTime{
		...r
		offset: d.offset
	}
}

// sub is the time from another date to this one.
pub fn (d DateTime) sub(o DateTime) TimeDelta {
	return TimeDelta{d.utc_micros() - o.utc_micros()}
}

fn (d DateTime) utc_micros() i64 {
	return d.micros() - i64(d.offset or { 0 }) * 1_000_000
}

pub fn (d DateTime) compare(o DateTime) int {
	return cmp(d.utc_micros(), o.utc_micros())
}

// normalize is the date in UTC, without its microseconds.
pub fn (d DateTime) normalize() DateTime {
	if d.offset != none {
		r := datetime_from_micros(d.utc_micros()) or { return invalid_datetime }
		return DateTime{
			...r
			microsecond: 0
		}
	}
	return DateTime{
		...d
		microsecond: 0
	}
}

// weekday is 0 on Mondays.
pub fn (d DateTime) weekday() int {
	n := (days_from_civil(d.year, d.month, d.day) + 3) % 7
	return int(if n < 0 { n + 7 } else { n })
}

pub fn (d DateTime) yearday() int {
	return int(days_from_civil(d.year, d.month, d.day) - days_from_civil(d.year, 1, 1)) + 1
}

// ordinal is Python's date.toordinal().
pub fn (d DateTime) ordinal() i64 {
	return days_from_civil(d.year, d.month, d.day) + 719163
}

// isocalendar are the ISO 8601 year, week and weekday.
pub fn (d DateTime) isocalendar() (int, int, int) {
	wd := d.weekday()
	mut week := (d.yearday() - 1 - wd + 10) / 7
	mut year := d.year
	if week < 1 {
		year--
		week = iso_weeks(year)
	} else if week > iso_weeks(year) {
		week = 1
		year++
	}
	return year, week, wd + 1
}

fn iso_weeks(y int) int {
	first := DateTime{
		year: y
	}.weekday()
	return if first == 3 || (first == 2 && is_leap(y)) { 53 } else { 52 }
}

fn (d DateTime) offset_str(sep string) string {
	off := d.offset or { return '' }
	sign := if off < 0 { '-' } else { '+' }
	a := if off < 0 { -off } else { off }
	s := '${sign}${a / 3600:02}${sep}${a % 3600 / 60:02}'
	return if a % 60 != 0 { '${s}${sep}${a % 60:02}' } else { s }
}

// isoformat is Python's isoformat(sep).
pub fn (d DateTime) isoformat(sep string) string {
	mut s := '${d.year:04}-${d.month:02}-${d.day:02}${sep}${d.hour:02}:${d.minute:02}:${d.second:02}'
	if d.microsecond != 0 {
		s += '.${d.microsecond:06}'
	}
	return s + d.offset_str(':')
}

pub fn (d DateTime) str() string {
	if d.invalid {
		return '[Invalid DateTime]'
	}
	return d.isoformat(' ')
}

pub fn (d DateTime) repr() string {
	if d.invalid {
		return 'NullDatetime(1, 1, 1, 0, 0)'
	}
	mut parts := [d.year, d.month, d.day, d.hour, d.minute]
	if d.second != 0 || d.microsecond != 0 {
		parts << d.second
	}
	if d.microsecond != 0 {
		parts << d.microsecond
	}
	off := d.offset or { return 'datetime.datetime(' + parts.map(it.str()).join(', ') + ')' }
	tz := if off == 0 {
		'datetime.timezone.utc'
	} else {
		'datetime.timezone(' + TimeDelta{i64(off) * 1_000_000}.repr() + ')'
	}
	return 'datetime.datetime(' + parts.map(it.str()).join(', ') + ', tzinfo=${tz})'
}

// strftime formats the date as Python's strftime does in the C locale.
pub fn (d DateTime) strftime(format string) string {
	if d.invalid {
		return '[Invalid DateTime]'
	}
	mut out := []u8{cap: format.len * 2}
	mut i := 0
	for i < format.len {
		c := format[i]
		if c != `%` || i + 1 >= format.len {
			out << c
			i++
			continue
		}
		i++
		mut pad := true
		if format[i] == `-` && i + 1 < format.len {
			pad = false
			i++
		}
		f := format[i]
		i++
		h12 := if d.hour % 12 == 0 { 12 } else { d.hour % 12 }
		s := match f {
			`Y` { d.year.str() }
			`G` { iso_year(d) }
			`C` { two(d.year / 100, pad) }
			`y` { two(d.year % 100, pad) }
			`g` { two(iso_year(d).int() % 100, pad) }
			`m` { two(d.month, pad) }
			`d` { two(d.day, pad) }
			`e` {
				if pad { '${d.day:2}' } else { d.day.str() }
			}
			`H` { two(d.hour, pad) }
			`k` {
				if pad { '${d.hour:2}' } else { d.hour.str() }
			}
			`I` { two(h12, pad) }
			`l` {
				if pad { '${h12:2}' } else { h12.str() }
			}
			`M` { two(d.minute, pad) }
			`S` { two(d.second, pad) }
			`f` { '${d.microsecond:06}' }
			`j` {
				if pad { '${d.yearday():03}' } else { d.yearday().str() }
			}
			`p` {
				if d.hour < 12 { 'AM' } else { 'PM' }
			}
			`P` {
				if d.hour < 12 { 'am' } else { 'pm' }
			}
			`b`, `h` { month_names[d.month - 1][..3] }
			`B` { month_names[d.month - 1] }
			`a` { day_names[d.weekday()][..3] }
			`A` { day_names[d.weekday()] }
			`w` { ((d.weekday() + 1) % 7).str() }
			`u` { (d.weekday() + 1).str() }
			`U` { two((d.yearday() + 6 - (d.weekday() + 1) % 7) / 7, pad) }
			`W` { two((d.yearday() + 6 - d.weekday()) / 7, pad) }
			`V` { iso_week(d, pad) }
			`s` { d.timestamp().str() }
			`D`, `x` { d.strftime('%m/%d/%y') }
			`F` { d.strftime('%Y-%m-%d') }
			`T`, `X` { d.strftime('%H:%M:%S') }
			`R` { d.strftime('%H:%M') }
			`r` { d.strftime('%I:%M:%S %p') }
			`c` { d.strftime('%a %b %e %H:%M:%S %Y') }
			`z` { d.offset_str('') }
			`Z` {
				if d.offset == none {
					''
				} else if d.offset or { 0 } == 0 {
					'UTC'
				} else {
					'UTC' + d.offset_str(':')
				}
			}
			`n` { '\n' }
			`t` { '\t' }
			`%` { '%' }
			else { '%' + f.ascii_str() }
		}

		out << s.bytes()
	}
	return out.bytestr()
}

fn two(n int, pad bool) string {
	return if pad { '${n:02}' } else { n.str() }
}

fn iso_year(d DateTime) string {
	y, _, _ := d.isocalendar()
	return y.str()
}

fn iso_week(d DateTime, pad bool) string {
	_, w, _ := d.isocalendar()
	return two(w, pad)
}

pub fn (t TimeDelta) total_seconds() f64 {
	return f64(t.micros) / 1_000_000
}

// parts are the days, seconds and microseconds of Python's timedelta; only the days can be
// negative.
pub fn (t TimeDelta) parts() (i64, i64, i64) {
	mut secs := t.micros / 1_000_000
	mut us := t.micros % 1_000_000
	if us < 0 {
		us += 1_000_000
		secs--
	}
	mut days := secs / 86400
	mut rest := secs % 86400
	if rest < 0 {
		rest += 86400
		days--
	}
	return days, rest, us
}

pub fn (t TimeDelta) repr() string {
	days, secs, us := t.parts()
	mut args := []string{}
	if days != 0 {
		args << 'days=${days}'
	}
	if secs != 0 {
		args << 'seconds=${secs}'
	}
	if us != 0 {
		args << 'microseconds=${us}'
	}
	return 'datetime.timedelta(' + (if args.len == 0 { '0' } else { args.join(', ') }) + ')'
}

pub fn (t TimeDelta) str() string {
	days, rest, us := t.parts()
	mut s := '${rest / 3600}:${rest % 3600 / 60:02}:${rest % 60:02}'
	if us != 0 {
		s += '.${us:06}'
	}
	if days != 0 {
		plural := if days == 1 || days == -1 { '' } else { 's' }
		s = '${days} day${plural}, ${s}'
	}
	return s
}
