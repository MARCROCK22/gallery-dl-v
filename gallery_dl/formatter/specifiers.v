module formatter

import time
import gallery_dl.dt
import gallery_dl.expr
import gallery_dl.text
import gallery_dl.value { TimeDelta, Value, new_error, v }

// build_format_func is the function for a format specifier. Without one, it is Python's format(), or
// util.identity().
fn build_format_func(format_spec string, identity bool) !Func {
	if format_spec == '' {
		return if identity { Func(unchanged) } else { Func(format_default) }
	}
	return match format_spec[0] {
		`?` { parse_optional(format_spec, identity)! }
		`[` { parse_slice(format_spec, identity)! }
		`A` { parse_arithmetic(format_spec, identity)! }
		`C` { parse_conversion(format_spec, identity)! }
		`D` { parse_datetime(format_spec, identity)! }
		`I` { Func(unchanged) }
		`J` { parse_join(format_spec, identity)! }
		`L` { parse_maxlen(format_spec, identity)! }
		`M` { parse_map(format_spec, identity)! }
		`O` { parse_offset(format_spec, identity)! }
		`R` { parse_replace(format_spec, identity)! }
		`S` { parse_sort(format_spec, identity)! }
		`X` { parse_limit(format_spec, identity)! }
		else { default_format(format_spec) }
	}
}

fn unchanged(obj Value) !Value {
	return obj
}

fn format_default(obj Value) !Value {
	return if obj.is_str() { obj } else { v(expr.format_value(obj, '')!) }
}

fn default_format(format_spec string) Func {
	return fn [format_spec] (obj Value) !Value {
		return v(expr.format_value(obj, format_spec)!)
	}
}

// partition is format_spec.partition(_SEPARATOR), without the separator.
fn partition(format_spec string) (string, string) {
	head, _, tail := text.partition(format_spec, options().separator)
	return head, tail
}

// split is format_spec.split(_SEPARATOR, 2).
fn split(format_spec string) !(string, string, string) {
	parts := format_spec.split_nth(options().separator, 3)
	if parts.len != 3 {
		return new_error('ValueError', 'not enough values to unpack (expected 3, got ${parts.len})')
	}
	return parts[0], parts[1], parts[2]
}

// second_is tells whether the second character is `c`; there has to be one.
fn second_is(s string, c u8) !bool {
	if s.len < 2 {
		return new_error('IndexError', 'string index out of range')
	}
	return s[1] == c
}

fn parse_optional(format_spec string, identity bool) !Func {
	head, after, rest := split(format_spec)!
	before := head[1..]
	fmt := build_format_func(rest, identity)!

	return fn [before, after, fmt] (obj Value) !Value {
		if !obj.truthy() {
			return v('')
		}
		return v(before + expr.format_value(fmt(obj)!, '')! + after)
	}
}

fn parse_slice(format_spec string, identity bool) !Func {
	indices, _, rest := text.partition(format_spec, ']')
	fmt := build_format_func(rest, identity)!
	of_bytes := second_is(indices, `b`)!
	slice := slice_getter(indices[if of_bytes { 2 } else { 1 }..], of_bytes)!

	return fn [slice, fmt] (obj Value) !Value {
		return fmt(slice(obj)!)!
	}
}

fn parse_arithmetic(format_spec string, identity bool) !Func {
	head, rest := partition(format_spec)
	fmt := build_format_func(rest, identity)!

	operand := py_int(head#[2..])!
	op := head[1..2]
	if op !in ['+', '-', '*'] {
		return fmt
	}
	return fn [op, operand, fmt] (obj Value) !Value {
		return fmt(expr.binary(op, obj, operand)!)!
	}
}

fn parse_conversion(format_spec string, identity bool) !Func {
	conversions, rest := partition(format_spec)
	mut convs := []Func{}
	for c in conversions[1..].runes() {
		convs << conversion(c.str())!
	}
	fmt := build_format_func(rest, identity)!
	if convs.len == 0 {
		return new_error('IndexError', 'string index out of range')
	}

	return fn [convs, fmt] (x Value) !Value {
		mut obj := x
		for conv in convs {
			obj = conv(obj)!
		}
		return fmt(obj)!
	}
}

fn parse_maxlen(format_spec string, identity bool) !Func {
	limit, replacement, rest := split(format_spec)!
	fmt := build_format_func(rest, identity)!
	of_bytes := second_is(limit, `b`)!
	maxlen := text.parse_int(limit[if of_bytes { 2 } else { 1 }..])
	length := python_func(if of_bytes { 'len(x.encode("utf-8"))' } else { 'len(x)' }, {})!

	return fn [fmt, length, maxlen, replacement] (x Value) !Value {
		obj := fmt(x)!
		return if length(obj)!.int() <= maxlen { obj } else { v(replacement) }
	}
}

fn parse_join(format_spec string, identity bool) !Func {
	head, rest := partition(format_spec)
	fmt := build_format_func(rest, identity)!
	join := python_func('separator.join(x)', {
		'separator': v(head[1..])
	})!

	return fn [join, fmt] (obj Value) !Value {
		return fmt(if obj.is_str() { obj } else { join(obj)! })!
	}
}

fn parse_map(format_spec string, identity bool) !Func {
	head, rest := partition(format_spec)
	key := head[1..]
	fmt := build_format_func(rest, identity)!
	// upstream has its `default` function for items without the key
	missing := value.builtin(if identity { 'identity' } else { 'format' }, fn (args []Value, kw Value) !Value {
		return v(expr.format_value(args[0], '')!)
	})

	return fn [key, fmt, missing] (obj Value) !Value {
		if !obj.truthy() || obj.is_str() {
			return fmt(obj)!
		}
		mut results := []Value{}
		for item in obj.iter()! {
			results << if item.is_dict() { item.get_or(key, missing) } else { item }
		}
		return fmt(v(results))!
	}
}

fn parse_replace(format_spec string, identity bool) !Func {
	head, new, rest := split(format_spec)!
	old := head[1..]
	fmt := build_format_func(rest, identity)!
	replace := python_func('x.replace(old, new)', {
		'old': v(old)
		'new': v(new)
	})!

	return fn [replace, fmt] (obj Value) !Value {
		return fmt(replace(obj)!)!
	}
}

fn parse_datetime(format_spec string, identity bool) !Func {
	head, rest := partition(format_spec)
	dt_format := head[1..]
	fmt := build_format_func(rest, identity)!

	return fn [dt_format, fmt] (obj Value) !Value {
		return fmt(v(dt.parse(obj, dt_format)))!
	}
}

fn parse_offset(format_spec string, identity bool) !Func {
	head, rest := partition(format_spec)
	offset := head[1..]
	fmt := build_format_func(rest, identity)!

	if offset == '' || offset == 'local' {
		return fn [fmt] (obj Value) !Value {
			if !obj.is_datetime() {
				return new_error('TypeError', "unsupported operand type(s) for -: '${obj.full_type_name()}' and 'datetime.datetime'")
			}
			return fmt(add_seconds(obj, local_offset(obj.datetime().timestamp()))!)!
		}
	}

	hours, _, minutes := text.partition(offset, ':')
	mut seconds := 3600 * py_int(hours)!.int()
	if minutes != '' {
		n := py_int(minutes)!.int()
		seconds += 60 * (if seconds > 0 { n } else { -n })
	}
	return fn [seconds, fmt] (obj Value) !Value {
		return fmt(add_seconds(obj, seconds)!)!
	}
}

fn add_seconds(obj Value, seconds i64) !Value {
	return expr.binary('+', obj, v(TimeDelta{seconds * 1_000_000}))!
}

// local_offset is what the local time is ahead of UTC at a time, in seconds.
fn local_offset(ts i64) i64 {
	t := time.unix(ts).local()
	d := value.new_datetime(t.year, t.month, t.day, t.hour, t.minute, t.second, 0) or { return 0 }
	return d.timestamp() - ts
}

fn parse_sort(format_spec string, identity bool) !Func {
	args, rest := partition(format_spec)
	fmt := build_format_func(rest, identity)!
	sort := python_func(if args.contains_any('dr') {
		'sorted(x, reverse=True)'
	} else {
		'sorted(x)'
	}, {})!

	return fn [sort, fmt] (obj Value) !Value {
		return fmt(sort(obj)!)!
	}
}

fn parse_limit(format_spec string, identity bool) !Func {
	head, hint, rest := split(format_spec)!
	fmt := build_format_func(rest, identity)!
	of_bytes := second_is(head, `b`)!
	limit := py_int(head[if of_bytes { 2 } else { 1 }..])!
	size := if of_bytes { hint.len } else { hint.len_utf8() }
	apply := python_func(if of_bytes {
		'(o[:end] + hint).decode("utf-8", "ignore") if len(o := x.encode("utf-8")) > limit else x'
	} else {
		'x[:end] + hint if len(x) > limit else x'
	}, {
		'limit': limit
		'end':   v(limit.int() - size)
		'hint':  if of_bytes { value.bytes(hint.bytes()) } else { v(hint) }
	})!

	return fn [apply, fmt] (obj Value) !Value {
		return fmt(apply(obj)!)!
	}
}
