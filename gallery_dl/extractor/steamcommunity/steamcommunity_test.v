module steamcommunity

import gallery_dl.dt

fn test_parse_date() {
	dt.freeze(1768478400.0) // 2026-01-15 12:00:00 UTC

	assert parse_date('5 Aug, 2014 @ 9:29am').str() == '2014-08-05 09:29:00'
	assert parse_date('29 Feb, 2024 @ 12:05AM').str() == '2024-02-29 00:05:00'
	assert parse_date('28 Dec @ 4:35pm').str() == '2026-12-28 16:35:00'

	// without a year, there is no 29 February
	assert parse_date('29 Feb @ 1:00am').str() == '[Invalid DateTime]'
	assert parse_date('soon').str() == '[Invalid DateTime]'
}
