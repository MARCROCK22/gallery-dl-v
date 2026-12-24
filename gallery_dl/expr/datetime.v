module expr

import math.big
import time
import gallery_dl.dt
import gallery_dl.value { DateTime, TimeDelta, Value, new_error, v }
import math

// Python's datetime module. A datetime and a timedelta are kinds of Value; the other classes are
// here.

const date_methods = ['ctime', 'isocalendar', 'isoformat', 'isoweekday', 'replace', 'strftime',
	'timetuple', 'toordinal', 'weekday']
const datetime_methods = ['astimezone', 'ctime', 'date', 'dst', 'isocalendar', 'isoformat', 'isoweekday',
	'replace', 'strftime', 'time', 'timestamp', 'timetuple', 'timetz', 'toordinal', 'tzname',
	'utcoffset', 'utctimetuple', 'weekday']
const time_methods = ['dst', 'isoformat', 'replace', 'strftime', 'tzname', 'utcoffset']

fn datetime_attr(name string) ?Value {
	return match name {
		'datetime', 'date', 'time', 'timedelta', 'timezone' { type_object('datetime.' + name) }
		'MINYEAR' { v(1) }
		'MAXYEAR' { v(9999) }
		else { none }
	}
}

// Date is datetime.date.
struct Date {
	value.Plain
	d DateTime
}

fn new_date(d DateTime) Value {
	return native(&Date{
		Plain: value.Plain{
			type_: 'datetime.date'
		}
		d:     DateTime{
			year:  d.year
			month: d.month
			day:   d.day
		}
	})
}

fn as_date(x Value) ?DateTime {
	if n := x.as_native() {
		if n is Date {
			return n.d
		}
	}
	return none
}

fn (d Date) repr() string {
	return 'datetime.date(${d.d.year}, ${d.d.month}, ${d.d.day})'
}

fn (d Date) text() ?string {
	return d.d.str()[..10]
}

fn (d Date) equals(o Value) bool {
	return (d.compare(o) or { 1 }) == 0
}

fn (d Date) compare(o Value) ?int {
	x := as_date(o)?
	return d.d.compare(x)
}

fn (d Date) hash_key() ?string {
	return d.d.str()
}

fn (d Date) attr(name string) ?Value {
	match name {
		'year' { return v(d.d.year) }
		'month' { return v(d.d.month) }
		'day' { return v(d.d.day) }
		else {}
	}

	if name !in date_methods {
		return none
	}
	date := d.d
	return func(name, fn [date, name] (args []Value, kw Value) !Value {
		return date_method('date', date, name, args, kw)!
	})
}

// Time is datetime.time.
struct Time {
	value.Plain
	d DateTime // on 1900-01-01
}

fn new_time(d DateTime) Value {
	return native(&Time{
		Plain: value.Plain{
			type_: 'datetime.time'
		}
		d:     DateTime{
			...d
			year:  1900
			month: 1
			day:   1
		}
	})
}

fn as_time(x Value) ?DateTime {
	if n := x.as_native() {
		if n is Time {
			return n.d
		}
	}
	return none
}

fn (t Time) repr() string {
	return 'datetime.time(' + t.d.repr().all_after('(1900, 1, 1, ')
}

fn (t Time) text() ?string {
	return t.d.isoformat('T')[11..]
}

fn (t Time) equals(o Value) bool {
	return (t.compare(o) or { 1 }) == 0
}

fn (t Time) compare(o Value) ?int {
	x := as_time(o)?
	if (x.offset == none) != (t.d.offset == none) {
		return none
	}
	return t.d.compare(x)
}

fn (t Time) hash_key() ?string {
	return t.d.str()
}

fn (t Time) attr(name string) ?Value {
	d := t.d
	match name {
		'hour' { return v(d.hour) }
		'minute' { return v(d.minute) }
		'second' { return v(d.second) }
		'microsecond' { return v(d.microsecond) }
		'fold' { return v(0) }
		'tzinfo' { return zone_of(d) }
		else {}
	}

	if name !in time_methods {
		return none
	}
	return func(name, fn [d, name] (args []Value, kw Value) !Value {
		match name {
			'isoformat' {
				a := bind(name, ['timespec?'], args, kw)!
				return v(isoformat(d, 'T', a[0])!.all_after('T'))
			}
			'replace' {
				a := bind(name, ['hour?', 'minute?', 'second?', 'microsecond?', 'tzinfo?', '*fold?'],
					args, kw)!
				return new_time(with_time(DateTime{
					year:  1900
					month: 1
					day:   1
				}, [given_int(a[0], d.hour)!, given_int(a[1], d.minute)!, given_int(a[2], d.second)!,
					given_int(a[3], d.microsecond)!], if given(a[4]) { a[4] } else { zone_of(d) })!)
			}
			else {
				return datetime_method(d, name, args, kw)!
			}
		}
	})
}

// Zone is datetime.timezone.
struct Zone {
	value.Plain
	offset int
	name   string
}

fn new_zone(offset int, name string) Value {
	return native(&Zone{
		Plain:  value.Plain{
			type_: 'datetime.timezone'
		}
		offset: offset
		name:   name
	})
}

fn as_zone(x Value) ?Zone {
	if n := x.as_native() {
		if n is Zone {
			return *n
		}
	}
	return none
}

fn zone_of(d DateTime) Value {
	return new_zone(d.offset or { return none_ }, '')
}

fn (z Zone) repr() string {
	if z.name == '' && z.offset == 0 {
		return 'datetime.timezone.utc'
	}
	name := if z.name == '' { '' } else { ', ' + value.str_repr(z.name) }
	return 'datetime.timezone(${seconds(z.offset).repr()}${name})'
}

fn (z Zone) text() ?string {
	if z.name != '' {
		return z.name
	}
	return DateTime{
		offset: z.offset
	}.strftime('%Z')
}

fn (z Zone) same(o Value) bool {
	return z.equals(o)
}

fn (z Zone) equals(o Value) bool {
	x := as_zone(o) or { return false }
	return x.offset == z.offset
}

fn (z Zone) hash_key() ?string {
	return z.offset.str()
}

fn (z Zone) attr(name string) ?Value {
	return match name {
		'utcoffset' {
			function(name, ['/dt'], fn [z] (a []Value) !Value {
				return v(seconds(z.offset))
			})
		}
		'tzname' {
			function(name, ['/dt'], fn [z] (a []Value) !Value {
				return v(z.text() or { '' })
			})
		}
		'dst' {
			function(name, ['/dt'], fn (a []Value) !Value {
				return none_
			})
		}
		else {
			none
		}
	}
}

fn seconds(n int) TimeDelta {
	return TimeDelta{i64(n) * 1_000_000}
}

// with_zone is the datetime with a tzinfo argument.
fn with_zone(d DateTime, tz Value) !DateTime {
	if !given(tz) || tz.is_none() {
		return DateTime{
			...d
			offset: none
		}
	}
	zone := as_zone(tz) or {
		return type_error("tzinfo argument must be None or of a tzinfo subclass, not type '${tz.type_name()}'")
	}
	return DateTime{
		...d
		offset: zone.offset
	}
}

// --------------------------------------------------------------------
// local time

// local_seconds is what the clock on the wall shows at a time, as if it were UTC.
fn local_seconds(ts i64) i64 {
	t := time.unix(ts).local()
	return value.days_from_civil(t.year, t.month, t.day) * 86400 + t.hour * 3600 + t.minute * 60 +
		t.second
}

// local_to_utc is the time at which the clock on the wall shows `t`: the _mktime of CPython's
// datetime.py.
pub fn local_to_utc(t i64) i64 {
	a := local_seconds(t) - t
	first := t - a
	t1 := local_seconds(first)
	b := if t1 == t {
		earlier := first - 24 * 3600
		local_seconds(earlier) - earlier
	} else {
		t1 - first
	}
	if t1 == t && a == b {
		return first
	}
	second := t - b
	if local_seconds(second) == t {
		return second
	}
	return if t1 == t || first > second { first } else { second }
}

fn micros_now() i64 {
	return time.now().unix_micro()
}

// at_time is the datetime at a time in microseconds: in a time zone, or the local one.
fn at_time(micros i64, tz Value) !DateTime {
	if offset := with_zone(DateTime{}, tz)!.offset {
		return with_zone(value.datetime_from_micros(micros + i64(offset) * 1_000_000)!, tz)!
	}
	secs := floor_seconds(micros)
	return value.datetime_from_micros(micros + (local_seconds(secs) - secs) * 1_000_000)!
}

fn floor_seconds(micros i64) i64 {
	return if micros < 0 { (micros - 999_999) / 1_000_000 } else { micros / 1_000_000 }
}

// timestamp_micros are the microseconds of a timestamp argument.
fn timestamp_micros(x Value) !i64 {
	if x.kind == .custom_none {
		return 0
	}
	if !x.is_number() {
		return type_error("'${x.full_type_name()}' object cannot be interpreted as an integer")
	}
	f := x.f64()
	if f != f {
		return value_error('Invalid value NaN (not a number)')
	}
	if math.abs(f) >= 9223372036854775807.0 {
		return overflow('timestamp out of range for platform time_t')
	}
	if f > 253402300799 || f < -62135596800 {
		year := if f > 0 { i64(f / 31556952) + 1970 } else { i64(0) }
		return value_error('year ${year} is out of range')
	}
	return if x.is_int() { x.int() * 1_000_000 } else { i64(round_half_even(f * 1e6)) }
}

// --------------------------------------------------------------------
// methods

fn isoformat(d DateTime, sep string, timespec Value) !string {
	spec := if given(timespec) { timespec.str() } else { 'auto' }
	s := d.isoformat(sep)
	base := s[..10] + sep
	clock := s[10 + sep.len..]
	zone := DateTime{
		offset: d.offset
	}.isoformat(' ')[19..]
	return match spec {
		'auto' { s }
		'hours' { base + clock[..2] + zone }
		'minutes' { base + clock[..5] + zone }
		'seconds' { base + clock[..8] + zone }
		'milliseconds' { base + clock[..8] + '.${d.microsecond / 1000:03}' + zone }
		'microseconds' { base + clock[..8] + '.${d.microsecond:06}' + zone }
		else { value_error('Unknown timespec value') }
	}
}

// field is a part of a date or time, that CPython reads as an int.
fn field(x Value) !int {
	n := index_of(x)!
	if n.kind == .bigint {
		return overflow('Python int too large to convert to C long')
	}
	if n.num > max_i32 {
		return overflow('signed integer is greater than maximum')
	}
	if n.num < min_i32 {
		return overflow('signed integer is less than minimum')
	}
	return int(n.num)
}

fn given_int(x Value, default int) !int {
	return if given(x) { field(x)! } else { default }
}

// with_time makes a datetime of a date and [hour, minute, second, microsecond].
fn with_time(d DateTime, t []int, tz Value) !DateTime {
	if t[3] < 0 || t[3] > 999_999 {
		return value_error('microsecond must be in 0..999999')
	}
	return with_zone(value.new_datetime(d.year, d.month, d.day, t[0], t[1], t[2], t[3])!, tz)!
}

fn strftime(d DateTime, format string) !string {
	if has_surrogates(format) {
		encode(format, 'utf-8', 'strict')!
	}
	return d.strftime(format)
}

// date_method are the methods that date and datetime share.
fn date_method(class string, d DateTime, name string, args []Value, kw Value) !Value {
	full := '${class}.${name}'
	match name {
		'strftime' {
			a := bind(name, ['format'], args, kw)!
			if !a[0].is_str() {
				return type_error('strftime() argument 1 must be str, not ${a[0].full_type_name()}')
			}
			return v(strftime(d, a[0].s)!)
		}
		'replace' {
			a := bind(name, ['year?', 'month?', 'day?'], args, kw)!
			return new_date(value.new_datetime(given_int(a[0], d.year)!, given_int(a[1], d.month)!,
				given_int(a[2], d.day)!, 0, 0, 0, 0)!)
		}
		else {}
	}

	bind(full, [], args, kw)!
	return match name {
		'weekday' {
			v(d.weekday())
		}
		'isoweekday' {
			v(d.weekday() + 1)
		}
		'toordinal' {
			v(d.ordinal())
		}
		'isocalendar' {
			year, week, weekday := d.isocalendar()
			value.named_tuple('datetime.IsoCalendarDate', ['year', 'week', 'weekday'], [
				v(year),
				v(week),
				v(weekday),
			])
		}
		'isoformat' {
			v(d.str()[..10])
		}
		'ctime' {
			v(d.strftime('%a %b %e %H:%M:%S %Y'))
		}
		else {
			struct_time(d, if d.offset == none { -1 } else { 0 })
		}
	}
}

fn datetime_method(d DateTime, name string, args []Value, kw Value) !Value {
	full := 'datetime.${name}'
	match name {
		'isoformat' {
			a := bind(name, ['sep?', 'timespec?'], args, kw)!
			sep := if given(a[0]) { a[0].str() } else { 'T' }
			if sep.len_utf8() != 1 {
				return type_error('isoformat() argument 1 must be a unicode character, not str')
			}
			return v(isoformat(d, sep, a[1])!)
		}
		'replace' {
			a := bind(name, ['year?', 'month?', 'day?', 'hour?', 'minute?', 'second?', 'microsecond?',
				'tzinfo?', '*fold?'], args, kw)!
			date := DateTime{
				year:  given_int(a[0], d.year)!
				month: given_int(a[1], d.month)!
				day:   given_int(a[2], d.day)!
			}
			return v(with_time(date, [given_int(a[3], d.hour)!, given_int(a[4], d.minute)!,
				given_int(a[5], d.second)!, given_int(a[6], d.microsecond)!], if given(a[7]) {
				a[7]
			} else {
				zone_of(d)
			})!)
		}
		'astimezone' {
			a := bind(name, ['tz?'], args, kw)!
			utc := datetime_micros(d)
			if given(a[0]) && !a[0].is_none() {
				return v(at_time(utc, a[0])!)
			}
			secs := floor_seconds(utc)
			return v(at_time(utc, new_zone(int(local_seconds(secs) - secs), ''))!)
		}
		'date' {
			bind(full, [], args, kw)!
			return new_date(d)
		}
		'time', 'timetz' {
			bind(full, [], args, kw)!
			return new_time(if name == 'timetz' {
				d
			} else {
				DateTime{
					...d
					offset: none
				}
			})
		}
		'timestamp' {
			bind(full, [], args, kw)!
			return v(f64(datetime_micros(d)) / 1e6)
		}
		'utcoffset' {
			bind(full, [], args, kw)!
			return v(seconds(d.offset or { return none_ }))
		}
		'tzname' {
			bind(full, [], args, kw)!
			return if d.offset == none { none_ } else { v(d.strftime('%Z')) }
		}
		'dst' {
			bind(full, [], args, kw)!
			return none_
		}
		'utctimetuple' {
			bind(full, [], args, kw)!
			return struct_time(if d.offset == none {
				d
			} else {
				value.datetime_from_micros(datetime_micros(d))!
			},
				0)
		}
		else {
			return date_method('datetime', d, name, args, kw)!
		}
	}
}

// datetime_micros is the timestamp of a datetime in microseconds; a naive one is in local time.
fn datetime_micros(d DateTime) i64 {
	if offset := d.offset {
		return d.micros() - i64(offset) * 1_000_000
	}
	return local_to_utc(d.timestamp()) * 1_000_000 + d.microsecond
}

fn date_attr(d DateTime, name string) ?Value {
	return match name {
		'year' { v(d.year) }
		'month' { v(d.month) }
		'day' { v(d.day) }
		'hour' { v(d.hour) }
		'minute' { v(d.minute) }
		'second' { v(d.second) }
		'microsecond' { v(d.microsecond) }
		'tzinfo' { zone_of(d) }
		'fold' { v(0) }
		else { none }
	}
}

// date_class_attr are the class methods and constants of the classes.
fn date_class_attr(class string, name string) ?Value {
	is_datetime := class == 'datetime.datetime'
	make := fn [is_datetime] (d DateTime) Value {
		return if is_datetime { v(d) } else { new_date(d) }
	}
	last := DateTime{
		year:        9999
		month:       12
		day:         31
		hour:        23
		minute:      59
		second:      59
		microsecond: 999_999
	}
	match class {
		'datetime.timedelta' {
			return match name {
				// the days of Python's, 999999999, are more than the microseconds in an i64
				'resolution' { v(TimeDelta{1}) }
				else { none }
			}
		}
		'datetime.timezone' {
			return if name == 'utc' { new_zone(0, '') } else { none }
		}
		'datetime.time' {
			return match name {
				'min' {
					new_time(DateTime{})
				}
				'max' {
					new_time(last)
				}
				'fromisoformat' {
					function(name, ['/time_string'], fn (a []Value) !Value {
						d := dt.fromisoformat('1900-01-01T' + a[0].str().trim_string_left('T')) or {
							return value_error('Invalid isoformat string: ${a[0].repr()}')
						}
						return new_time(d)
					})
				}
				else {
					none
				}
			}
		}
		else {}
	}

	return match name {
		'min' {
			make(DateTime{})
		}
		'max' {
			make(last)
		}
		'resolution' {
			v(TimeDelta{if is_datetime { i64(1) } else { i64(86_400_000_000) }})
		}
		'today' {
			function('${class}.today', [], fn [make] (a []Value) !Value {
				return make(at_time(micros_now(), none_)!)
			})
		}
		'fromtimestamp' {
			function(name, if is_datetime { ['timestamp', 'tz?'] } else { ['/timestamp'] }, fn [make] (a []Value) !Value {
				return make(at_time(timestamp_micros(a[0])!, if a.len > 1 { a[1] } else { none_ })!)
			})
		}
		'fromordinal' {
			function('${class}.fromordinal', ['/ordinal'], fn [make] (a []Value) !Value {
				n := field(a[0])!
				if n < 1 {
					return value_error('ordinal must be >= 1')
				}
				return make(value.datetime_from_micros(i64(n - 719163) * 86_400_000_000)!)
			})
		}
		'fromisoformat' {
			function('${class}.fromisoformat', ['/date_string'], fn [make] (a []Value) !Value {
				if !a[0].is_str() {
					return type_error('fromisoformat: argument must be str')
				}
				return make(dt.fromisoformat(a[0].s)!)
			})
		}
		'fromisocalendar' {
			function(name, ['year', 'week', 'day'], fn [make] (a []Value) !Value {
				return make(from_isocalendar(field(a[0])!, field(a[1])!, field(a[2])!)!)
			})
		}
		'now', 'utcnow', 'utcfromtimestamp', 'strptime', 'combine' {
			if is_datetime {
				func(name, fn [name] (args []Value, kw Value) !Value {
					return datetime_class_method(name, args, kw)!
				})
			} else {
				none
			}
		}
		else {
			none
		}
	}
}

fn from_isocalendar(year int, week int, day int) !DateTime {
	if year < 1 || year > 9999 {
		return value_error('Year is out of range: ${year}')
	}
	fourth := DateTime{
		year: year
		day:  4
	}
	first := fourth.ordinal() - fourth.weekday()
	last := DateTime{
		year:  year
		month: 12
		day:   28
	}
	_, weeks, _ := last.isocalendar()
	if week < 1 || week > weeks {
		return value_error('Invalid week: ${week}')
	}
	if day < 1 || day > 7 {
		return value_error('Invalid weekday: ${day} (range is [1, 7])')
	}
	return value.datetime_from_micros(i64(first + (week - 1) * 7 + day - 1 - 719163) * 86_400_000_000)!
}

fn datetime_class_method(name string, args []Value, kw Value) !Value {
	match name {
		'now' {
			a := bind(name, ['tz?'], args, kw)!
			return v(at_time(micros_now(), a[0])!)
		}
		'utcnow' {
			bind('datetime.utcnow', [], args, kw)!
			return v(value.datetime_from_micros(micros_now())!)
		}
		'utcfromtimestamp' {
			a := bind('datetime.utcfromtimestamp', ['/timestamp'], args, kw)!
			return v(value.datetime_from_micros(timestamp_micros(a[0])!)!)
		}
		'strptime' {
			a := bind(name, ['/date_string', '/format'], args, kw)!
			for i, e in a {
				if !e.is_str() {
					return type_error('strptime() argument ${i + 1} must be str, not ${e.full_type_name()}')
				}
			}
			return v(dt.strptime(a[0].s, a[1].s)!)
		}
		else {
			a := bind(name, ['date', 'time', 'tzinfo?'], args, kw)!
			d := as_date(a[0]) or {
				if !a[0].is_datetime() {
					return type_error('combine() argument 1 must be datetime.date, not ${a[0].full_type_name()}')
				}
				a[0].datetime()
			}
			t := as_time(a[1]) or {
				return type_error('combine() argument 2 must be datetime.time, not ${a[1].full_type_name()}')
			}
			return v(with_time(d, [t.hour, t.minute, t.second, t.microsecond], if given(a[2]) {
				a[2]
			} else {
				zone_of(t)
			})!)
		}
	}
}

// construct_date calls a class of the module.
fn construct_date(class string, args []Value, kw Value) !Value {
	match class {
		'datetime.datetime' {
			a := bind('function', ['year', 'month', 'day', 'hour?', 'minute?', 'second?', 'microsecond?',
				'tzinfo?', '*fold?'], args, kw)!
			date := DateTime{
				year:  field(a[0])!
				month: field(a[1])!
				day:   field(a[2])!
			}
			return v(with_time(date, [given_int(a[3], 0)!, given_int(a[4], 0)!, given_int(a[5], 0)!,
				given_int(a[6], 0)!], a[7])!)
		}
		'datetime.date' {
			a := bind('function', ['year', 'month', 'day'], args, kw)!
			return new_date(value.new_datetime(field(a[0])!, field(a[1])!, field(a[2])!,
				0, 0, 0, 0)!)
		}
		'datetime.time' {
			a := bind('function', ['hour?', 'minute?', 'second?', 'microsecond?', 'tzinfo?', '*fold?'],
				args, kw)!
			return new_time(with_time(DateTime{}, [given_int(a[0], 0)!, given_int(a[1], 0)!,
				given_int(a[2], 0)!, given_int(a[3], 0)!], a[4])!)
		}
		'datetime.timezone' {
			a := bind('timezone', ['offset', 'name?'], args, kw)!
			if a[0].kind != .timedelta {
				return type_error('timezone() argument 1 must be datetime.timedelta, not ${a[0].full_type_name()}')
			}
			if a[0].num <= -86_400_000_000 || a[0].num >= 86_400_000_000 {
				return value_error('offset must be a timedelta strictly between -timedelta(hours=24) and timedelta(hours=24), not ${a[0].repr()}.')
			}
			return new_zone(int(a[0].num / 1_000_000), if given(a[1]) { a[1].str() } else { '' })
		}
		else {
			return make_timedelta(args, kw)!
		}
	}
}

const timedelta_units = {
	'days':         i64(86_400_000_000)
	'seconds':      i64(1_000_000)
	'microseconds': i64(1)
	'milliseconds': i64(1000)
	'minutes':      i64(60_000_000)
	'hours':        i64(3_600_000_000)
	'weeks':        i64(604_800_000_000)
}

fn make_timedelta(args []Value, kw Value) !Value {
	names := timedelta_units.keys()
	a := bind('__new__', names.map(it + '?'), args, kw)!
	mut whole := big.zero_int
	mut rest := 0.0
	for name in ['microseconds', 'milliseconds', 'seconds', 'minutes', 'hours', 'days', 'weeks'] {
		x := a[names.index(name)]
		if !given(x) {
			continue
		}
		unit := timedelta_units[name]
		if x.is_int() {
			whole += x.big() * big.integer_from_i64(unit)
		} else if x.is_float() {
			f := x.f64()
			whole += x.to_int()!.big() * big.integer_from_i64(unit)
			fraction := (f - math.trunc(f)) * f64(unit)
			whole += big.integer_from_i64(i64(fraction))
			rest += fraction - math.trunc(fraction)
		} else {
			return type_error('unsupported type for timedelta ${name} component: ${x.full_type_name()}')
		}
	}
	mut micros := math.round(rest)
	if math.abs(micros - rest) == 0.5 {
		odd := if whole.is_odd() { 1.0 } else { 0.0 }
		micros = 2.0 * math.round((rest + odd) * 0.5) - odd
	}
	return timedelta_of(whole + big.integer_from_i64(i64(micros)))!
}

fn timedelta_of(micros big.Integer) !Value {
	x := value.from_big(micros)
	if x.kind == .bigint {
		days, _ := divmod_ints(x, v(i64(86_400_000_000)))!
		c_int_arg(days)!
		return overflow('days=${days.str()}; must have magnitude <= 999999999')
	}
	return v(TimeDelta{x.num})
}

// --------------------------------------------------------------------
// arithmetic

// divide_nearest is a / b, rounded to the nearest, and to even in between.
fn divide_nearest(a big.Integer, b big.Integer) !Value {
	q, r := divmod_ints(value.from_big(a), value.from_big(b))!
	twice := r.big() + r.big()
	d := b.abs()
	up := d < twice.abs() || (twice.abs() == d && q.big().is_odd())
	return if up { add_ints(q, v(1)) } else { q }
}

fn added(d DateTime, t TimeDelta) !DateTime {
	return d.add(t) or { return overflow('date value out of range') }
}

// date_op is an operator between dates, times and numbers; false when they do not have it.
fn date_op(op string, a Value, b Value) !(Value, bool) {
	if b.kind == .timedelta {
		t := b.timedelta()
		signed := if op == '-' { TimeDelta{-t.micros} } else { t }
		if op in ['+', '-'] {
			if a.kind == .datetime {
				return v(added(a.datetime(), signed)!), true
			}
			if d := as_date(a) {
				days, _, _ := t.parts()
				whole := i64(if op == '-' { -days } else { days }) * 86_400_000_000
				return new_date(added(d, TimeDelta{whole})!), true
			}
		}
	}
	if op == '+' && a.kind == .timedelta && (b.kind == .datetime || as_date(b) != none) {
		return date_op(op, b, a)!
	}
	if op == '-' {
		if a.kind == .datetime && b.kind == .datetime {
			x := a.datetime()
			y := b.datetime()
			if (x.offset == none) != (y.offset == none) {
				return type_error("can't subtract offset-naive and offset-aware datetimes")
			}
			return v(x.sub(y)), true
		}
		if x := as_date(a) {
			if y := as_date(b) {
				return v(x.sub(y)), true
			}
		}
	}
	if op == '*' && b.kind == .timedelta && a.is_number() {
		return date_op(op, b, a)!
	}
	if a.kind != .timedelta {
		return none_, false
	}
	if b.kind == .timedelta {
		match op {
			'+' {
				return timedelta_of(micros_of(a) + micros_of(b))!, true
			}
			'-' {
				return timedelta_of(micros_of(a) - micros_of(b))!, true
			}
			'/' {
				return v(div_ints(v(a.num), v(b.num))!), true
			}
			'//' {
				q, _ := divmod_ints(v(a.num), v(b.num))!
				return q, true
			}
			'%' {
				_, r := divmod_ints(v(a.num), v(b.num))!
				return v(TimeDelta{r.num}), true
			}
			else {}
		}

		return none_, false
	}
	if b.is_int() {
		match op {
			'*' {
				return timedelta_of(micros_of(a) * b.big())!, true
			}
			'//' {
				q, _ := divmod_ints(v(a.num), b)!
				return v(TimeDelta{q.num}), true
			}
			'/' {
				if !b.truthy() {
					return zero_division('integer division or modulo by zero')
				}
				return timedelta_of(divide_nearest(micros_of(a), b.big())!.big())!, true
			}
			else {}
		}
	} else if b.is_float() && op in ['*', '/'] {
		// exactly, as the ratio of two integers
		ratio := float_method(b.f64(), 'as_integer_ratio', [], none_)!
		mut num := ratio.idx(0)!.big()
		mut den := ratio.idx(1)!.big()
		if op == '/' {
			if num == big.zero_int {
				return zero_division('integer division or modulo by zero')
			}
			num, den = den, num
		}
		return timedelta_of(divide_nearest(micros_of(a) * num, den)!.big())!, true
	}
	return none_, false
}

fn micros_of(x Value) big.Integer {
	return big.integer_from_i64(x.num)
}

// object_compare compares two objects of the library; false when their class does not do it.
fn object_compare(a Value, b Value) !(int, bool) {
	if a.kind == .datetime && as_date(b) != none {
		return type_error("can't compare datetime.datetime to datetime.date")
	}
	if as_date(a) != none && b.kind == .datetime {
		return type_error("can't compare datetime.datetime to datetime.date")
	}
	if x := as_time(a) {
		if y := as_time(b) {
			if (x.offset == none) != (y.offset == none) {
				return type_error("can't compare offset-naive and offset-aware times")
			}
		}
	}
	if n := a.as_native() {
		if c := n.compare(b) {
			return c, true
		}
	}
	return 0, false
}

// --------------------------------------------------------------------
// time.struct_time

const struct_time_fields = ['tm_year', 'tm_mon', 'tm_mday', 'tm_hour', 'tm_min', 'tm_sec', 'tm_wday',
	'tm_yday', 'tm_isdst']

fn struct_time(d DateTime, is_dst int) Value {
	return value.named_tuple('time.struct_time', struct_time_fields, [v(d.year), v(d.month), v(d.day),
		v(d.hour), v(d.minute), v(d.second), v(d.weekday()), v(d.yearday()), v(is_dst)])
}

// from_struct_time is the date and time of a struct_time, or of a tuple like it.
fn from_struct_time(x Value) !DateTime {
	if !x.is_tuple() {
		return type_error('Tuple or struct_time argument required')
	}
	if x.len() != 9 {
		return type_error('function takes exactly 9 arguments (${x.len()} given)')
	}
	mut t := []int{}
	for e in x.arr() {
		t << int(int_arg(e)!)
	}
	return value.new_datetime(t[0], t[1], t[2], t[3], t[4], t[5], 0)!
}

fn time_attr(name string) ?Value {
	match name {
		'time' {
			return function('time.time', [], fn (a []Value) !Value {
				return v(f64(micros_now()) / 1e6)
			})
		}
		'time_ns' {
			return function('time.time_ns', [], fn (a []Value) !Value {
				return v(time.now().unix_nano())
			})
		}
		'monotonic', 'perf_counter' {
			return function('time.' + name, [], fn (a []Value) !Value {
				return v(f64(time.sys_mono_now()) / 1e9)
			})
		}
		'sleep' {
			return function('time.sleep', ['/seconds'], fn (a []Value) !Value {
				secs := float_of(a[0])!
				if secs < 0 {
					return value_error('sleep length must be non-negative')
				}
				time.sleep(i64(secs * 1e9))
				return none_
			})
		}
		'gmtime', 'localtime' {
			return function(name, ['/seconds?'], fn [name] (a []Value) !Value {
				micros := if given(a[0]) && !a[0].is_none() {
					timestamp_micros(a[0])!
				} else {
					micros_now()
				}
				if name == 'gmtime' {
					return struct_time(value.datetime_from_micros(micros)!, 0)
				}
				d := at_time(micros, none_)!
				return struct_time(d, is_dst(floor_seconds(micros)))
			})
		}
		'mktime' {
			return function('time.mktime', ['/t'], fn (a []Value) !Value {
				return v(f64(local_to_utc(from_struct_time(a[0])!.timestamp())))
			})
		}
		'strftime' {
			return function(name, ['/format', '/t?'], fn (a []Value) !Value {
				if !a[0].is_str() {
					return type_error('strftime() argument 1 must be str, not ${a[0].full_type_name()}')
				}
				d := if given(a[1]) {
					from_struct_time(a[1])!
				} else {
					at_time(micros_now(), none_)!
				}
				return v(strftime(d, a[0].s)!)
			})
		}
		'strptime' {
			return function('_strptime_time', ['data_string', 'format?'], fn (a []Value) !Value {
				format := if given(a[1]) { a[1].str() } else { '%a %b %d %H:%M:%S %Y' }
				return struct_time(dt.strptime(a[0].str(), format)!, -1)
			})
		}
		'asctime', 'ctime' {
			return function(name, ['/t?'], fn [name] (a []Value) !Value {
				d := if !given(a[0]) || a[0].is_none() {
					at_time(micros_now(), none_)!
				} else if name == 'asctime' {
					from_struct_time(a[0])!
				} else {
					at_time(timestamp_micros(a[0])!, none_)!
				}
				return v(d.strftime('%a %b %e %H:%M:%S %Y'))
			})
		}
		'timezone' {
			return v(-standard_offset())
		}
		'struct_time' {
			return type_object('time.struct_time')
		}
		else {
			return none
		}
	}
}

// standard_offset is the offset of the local time zone without daylight saving time, in seconds:
// the smaller one of January's and July's.
fn standard_offset() i64 {
	year := time.now().year
	january := value.days_from_civil(year, 1, 1) * 86400
	july := value.days_from_civil(year, 7, 1) * 86400
	a := local_seconds(january) - january
	b := local_seconds(july) - july
	return if a < b { a } else { b }
}

fn is_dst(ts i64) int {
	return int(local_seconds(ts) - ts > standard_offset())
}
