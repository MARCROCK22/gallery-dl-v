module dt

import gallery_dl.value { DateTime, dict, list, new_dict, new_list, v }

fn date(y int, m int, d int, rest ...int) DateTime {
	return datetime(y, m, d, ...rest) or { panic(err) }
}

fn test_convert() {
	d := date(2010, 1, 1)
	for x in [v(d), v(1262304000), v(1262304000.0), v(1262304000.123), v('1262304000'),
		v('2010-01-01'), v('2010-01-01 00:00:00'), v('2010-01-01T00:00:00'),
		v('2010-01-01T00:00:00.123456'), v('2009-12-31T19:00:00-05:00'),
		v('2009-12-31T19:00:00.123456-05:00'), v('2010-01-01T00:00:00Z'),
		v('2010-01-01T00:00:00.123456Z'), v('2009-12-31T19:00:00-0500'),
		v('2009-12-31T19:00:00.123456-0500'), v('2009-12-31T19:00:00-05'),
		v('2009-12-31T19:00:00.123456-05')] {
		assert convert(x) == d, x.repr()
	}
	for x in [v(0), v(''), v('foo'), value.none_, new_list(), new_dict(), list([v(1), v(2), v(3)])] {
		assert convert(x) == none_, x.repr()
	}
}

fn test_to_timestamp() {
	assert to_ts(epoch) == 0.0
	assert to_ts(date(2010, 1, 1)) == 1262304000.0
	assert to_ts(date(2010, 1, 1, 0, 0, 0, 128000)) == 1262304000.128000
}

fn test_to_timestamp_string() {
	assert to_ts_string(v(epoch)) == '0'
	assert to_ts_string(v(date(2010, 1, 1))) == '1262304000'
	assert to_ts_string(value.none_) == ''
}

fn test_from_timestamp() {
	assert from_ts(0)! == epoch
	assert from_ts(1262304000)! == date(2010, 1, 1)
}

fn test_parse_timestamp() {
	null := from_ts(0)!
	x := from_ts(1555816235)!
	assert parse_ts(0) == null
	assert parse_ts('0') == null
	assert parse_ts(1555816235) == x
	assert parse_ts('1555816235') == x
	for y in [new_list(), new_dict(), value.none_, v('')] {
		assert parse_ts(y) == none_
	}
}

fn test_parse() {
	assert parse('1970.01.01', '%Y.%m.%d') == epoch
	assert parse('May 7, 2019 9:33 am', '%B %d, %Y %I:%M %p') == date(2019, 5, 7, 9, 33, 0)
	assert parse('2019-05-07T21:25:02.753+0900', '%Y-%m-%dT%H:%M:%S.%f%z') == date(2019, 5, 7, 12, 25,
		2)
	for x in [new_list(), new_dict(), value.none_, v(1), v(2.3)] {
		assert parse(x, '%Y') == none_
	}
	// expected values of CPython
	cases := [
		['12 PM Jan 3 24', '%I %p %b %d %y', '2024-01-03 12:00:00'],
		['12am 3JAN1970', '%I%p %d%b%Y', '1970-01-03 00:00:00'],
		['Tue, 05 Mar 2024 10:20:30 GMT', '%a, %d %b %Y %H:%M:%S %Z', '2024-03-05 10:20:30'],
		['2024 060', '%Y %j', '2024-02-29 00:00:00'],
		['1/2/2024', '%m/%d/%Y', '2024-01-02 00:00:00'],
		['20240102030405', '%Y%m%d%H%M%S', '2024-01-02 03:04:05'],
		['2024-01-02  03:04', '%Y-%m-%d %H:%M', '2024-01-02 03:04:00'],
		['2024-01-02T03:04:05.1Z', '%Y-%m-%dT%H:%M:%S.%f%z', '2024-01-02 03:04:05'],
		['2024-01-02 03:04:05-03:30', '%Y-%m-%d %H:%M:%S%z', '2024-01-02 06:34:05'],
		['2024-01-02 x', '%Y-%m-%d', '[Invalid DateTime]'],
		['24-01-02', '%Y-%m-%d', '[Invalid DateTime]'],
		['2023-02-29', '%Y-%m-%d', '[Invalid DateTime]'],
	]
	for c in cases {
		assert parse(c[0], c[1]).str() == c[2], c.str()
	}
}

fn test_parse_iso() {
	assert parse_iso('1970-01-01T00:00:00+00:00') == from_ts(0)!
	assert parse_iso('2019-05-07T21:25:02+09:00') == date(2019, 5, 7, 12, 25, 2)
	assert parse_iso('2019-05-07T12:25:02Z') == date(2019, 5, 7, 12, 25, 2)
	assert parse_iso('2019-05-07 21:25:02') == date(2019, 5, 7, 21, 25, 2)
	assert parse_iso('1970-01-01') == epoch
	assert parse_iso('1970.01.01') == none_
	assert parse_iso('1970-01-01T00:00:00+0000') == epoch
	assert parse_iso('2019-05-07T21:25:02.753+0900') == date(2019, 5, 7, 12, 25, 2)
	for x in [new_list(), new_dict(), value.none_, v(1), v(2.3), dict({
		'a': v(1)
	})] {
		assert parse_iso(x) == none_
	}
	// expected values of CPython 3.11
	cases := {
		'20190507T212502':              '2019-05-07 21:25:02'
		'2019-05-07T2125':              '2019-05-07 21:25:00'
		'2019-05-07T21':                '2019-05-07 21:00:00'
		'2019-W19-2':                   '2019-05-07 00:00:00'
		'2019W192T10':                  '2019-05-07 10:00:00'
		'2020-W53-7':                   '2021-01-03 00:00:00'
		'2019-W53-1':                   '[Invalid DateTime]'
		'2019-05-07T21:25:02,5Z':       '2019-05-07 21:25:02'
		'2019-05-07T21:25:02.':         '[Invalid DateTime]'
		'2019-05-07T':                  '[Invalid DateTime]'
		'2019-05-07T21:25:02 ':         '[Invalid DateTime]'
		'2019-13-07':                   '[Invalid DateTime]'
		'2019-05-07T25:00:00':          '[Invalid DateTime]'
		'2019-0507':                    '[Invalid DateTime]'
		'2019-05-07T21:25:02.753Z':     '2019-05-07 21:25:02'
		'2019-05-07T21:25:02+05:30:10': '2019-05-07 15:54:52'
	}
	for s, want in cases {
		assert parse_iso(s).str() == want, s
	}
}

fn test_date_fromisoformat() {
	assert date_fromisoformat('2013-06-06')! == date(2013, 6, 6)
	assert date_fromisoformat('20130606')! == date(2013, 6, 6)
	assert date_fromisoformat('2013-W23-4')! == date(2013, 6, 6)
	assert date_fromisoformat('2013W23')! == date(2013, 6, 3)
	for s in ['', '2013-6-6', '2013-06-06T00:00:00', '2013-06-06 '] {
		if d := date_fromisoformat(s) {
			assert false, '${s}: ${d}'
		} else {
			assert err.msg() == "Invalid isoformat string: '${s}'"
		}
	}
}

fn test_today() {
	freeze(1262304000)
	defer {
		unfreeze()
	}
	// the local time zone is not known here
	assert today() in [date(2009, 12, 31), date(2010, 1, 1)]
}

fn test_none() {
	assert !v(none_).truthy()
	assert none_.str() == '[Invalid DateTime]'
}

fn test_parsedate() {
	cases := {
		'Tue, 05 Mar 2024 10:20:30 GMT':   '2024-03-05 10:20:30'
		'Tue, 05 Mar 2024 10:20:30 +0200': '2024-03-05 08:20:30'
		'Tuesday, 05-Mar-24 10:20:30 GMT': '2024-03-05 10:20:30'
		'5 Mar 2024 10:20:30 -0130':       '2024-03-05 11:50:30'
		'Tue Mar  5 10:20:30 2024':        '2024-03-05 10:20:30'
		'nothing':                         ''
		'':                                ''
	}
	for s, want in cases {
		got := if d := parsedate(s) { d.normalize().str() } else { '' }
		assert got == want, s
	}
}

fn test_timedelta() {
	assert timedelta(days: 1, hours: 2).str() == '1 day, 2:00:00'
	assert timedelta(seconds: -1).str() == '-1 day, 23:59:59'
	assert (date(2020, 1, 1).add(timedelta(days: -1))!).str() == '2019-12-31 00:00:00'
}
