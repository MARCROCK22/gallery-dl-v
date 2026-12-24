module value

// strftime formats the date as Python's strftime does in the C locale, with the flags and the width
// of glibc: %-d, %_m, %^b, %10Y.
pub fn (d DateTime) strftime(format string) string {
	if d.invalid {
		return '[Invalid DateTime]'
	}
	mut out := []u8{cap: format.len * 2}
	mut i := 0
	for i < format.len {
		start := i
		i++
		if format[start] != `%` {
			out << format[start]
			continue
		}
		mut f := Directive{}
		for i < format.len {
			match format[i] {
				`_`, `-`, `0` { f.pad = format[i] }
				`^` { f.upper = true }
				`#` { f.swap = true }
				else { break }
			}

			i++
		}
		for i < format.len && format[i].is_digit() {
			f.width = f.width * 10 + int(format[i] - `0`)
			i++
		}
		if i == format.len {
			out << format[start..].bytes()
			break
		}
		i++
		s := d.directive(format[i - 1], f) or { format[start..i] }
		out << s.bytes()
	}
	return out.bytestr()
}

// Directive is what is between the % and the letter.
struct Directive {
mut:
	pad   u8 // `_`, `-`, `0`, or 0 for that of the letter
	upper bool
	swap  bool
	width int
}

fn (f Directive) text(s string) string {
	if s.len >= f.width {
		return s
	}
	fill := if f.pad == `0` { '0' } else { ' ' }
	return fill.repeat(f.width - s.len) + s
}

// name is the name of a month or a day.
fn (f Directive) name(s string) string {
	return f.text(if f.upper || f.swap { s.to_upper() } else { s })
}

fn (f Directive) number(n int, digits int, pad u8) string {
	s := n.str()
	size := if f.width > digits { f.width } else { digits }
	how := if f.pad == 0 { pad } else { f.pad }
	if how == `-` || s.len >= size {
		return f.text(s)
	}
	fill := if how == `_` { ' ' } else { '0' }
	return fill.repeat(size - s.len) + s
}

fn (d DateTime) directive(letter u8, f Directive) ?string {
	long := match letter {
		`D`, `x` { '%m/%d/%y' }
		`F` { '%Y-%m-%d' }
		`T`, `X` { '%H:%M:%S' }
		`R` { '%H:%M' }
		`r` { '%I:%M:%S %p' }
		`c` { '%a %b %e %H:%M:%S %Y' }
		else { '' }
	}
	if long != '' {
		s := d.strftime(long)
		return f.text(if f.upper { s.to_upper() } else { s })
	}
	h12 := if d.hour % 12 == 0 { 12 } else { d.hour % 12 }
	iso_year, iso_week, _ := d.isocalendar()
	return match letter {
		`Y` { f.number(d.year, 1, `0`) }
		`G` { f.number(iso_year, 1, `0`) }
		`g` { f.number(iso_year % 100, 2, `0`) }
		`V` { f.number(iso_week, 2, `0`) }
		`C` { f.number(d.year / 100, 2, `0`) }
		`y` { f.number(d.year % 100, 2, `0`) }
		`m` { f.number(d.month, 2, `0`) }
		`d` { f.number(d.day, 2, `0`) }
		`e` { f.number(d.day, 2, `_`) }
		`H` { f.number(d.hour, 2, `0`) }
		`k` { f.number(d.hour, 2, `_`) }
		`I` { f.number(h12, 2, `0`) }
		`l` { f.number(h12, 2, `_`) }
		`M` { f.number(d.minute, 2, `0`) }
		`S` { f.number(d.second, 2, `0`) }
		`j` { f.number(d.yearday(), 3, `0`) }
		`w` { f.number((d.weekday() + 1) % 7, 1, `0`) }
		`u` { f.number(d.weekday() + 1, 1, `0`) }
		`U` { f.number((d.yearday() + 6 - (d.weekday() + 1) % 7) / 7, 2, `0`) }
		`W` { f.number((d.yearday() + 6 - d.weekday()) / 7, 2, `0`) }
		`f` { '${d.microsecond:06}' }
		`p` {
			s := if d.hour < 12 { 'AM' } else { 'PM' }
			f.text(if f.swap { s.to_lower() } else { s })
		}
		`P` { f.text(if d.hour < 12 { 'am' } else { 'pm' }) }
		`b`, `h` { f.name(month_names[d.month - 1][..3]) }
		`B` { f.name(month_names[d.month - 1]) }
		`a` { f.name(day_names[d.weekday()][..3]) }
		`A` { f.name(day_names[d.weekday()]) }
		`s` { f.text(d.timestamp().str()) }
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
		`n` { f.text('\n') }
		`t` { f.text('\t') }
		`%` { f.text('%') }
		else { none }
	}
}
