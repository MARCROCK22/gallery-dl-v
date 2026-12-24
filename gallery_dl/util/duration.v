module util

import math
import gallery_dl.random
import gallery_dl.text
import gallery_dl.value { Value }

// Selection is a number, or a range to choose one from: upstream's build_selection_func().
pub struct Selection {
pub:
	set     bool // false is upstream's None
	lower   f64
	upper   ?f64
	integer bool
}

// get is the number, or a random one of the range.
pub fn (s Selection) get() f64 {
	upper := s.upper or { return s.lower }
	if s.integer {
		low, high := i64(s.lower), i64(upper)
		return f64(random.randint(low, high))
	}
	return random.uniform(s.lower, upper)
}

@[params]
pub struct SelectionArgs {
pub:
	min   f64
	bytes bool // numbers of bytes, '500k', instead of floats
}

fn selection_number(x Value, a SelectionArgs) !f64 {
	return if a.bytes { f64(text.parse_bytes(x)) } else { x.to_f64()! }
}

// build_selection_func makes a Selection out of 3, '3', '2-4' or [2, 4].
pub fn build_selection_func(x Value, a SelectionArgs) !Selection {
	if !x.truthy() {
		return Selection{
			set:   a.min != 0
			lower: a.min
		}
	}
	mut lower := x
	mut upper := value.none_
	if x.kind == .text {
		low, _, high := text.partition(x.s, '-')
		lower, upper = value.v(low), value.v(high)
	} else if x.kind == .list {
		if x.len() != 2 {
			return value.new_error('ValueError', if x.len() > 2 {
				'too many values to unpack (expected 2)'
			} else {
				'not enough values to unpack (expected 2, got ${x.len()})'
			})
		}
		lower, upper = x.idx(0)!, x.idx(1)!
	}
	low := math.max(selection_number(lower, a)!, a.min)
	if !upper.truthy() {
		return Selection{
			set:     true
			lower:   low
			integer: a.bytes
		}
	}
	return Selection{
		set:     true
		lower:   low
		upper:   math.max(selection_number(upper, a)!, a.min)
		integer: a.bytes
	}
}

// build_duration_func makes a Selection of seconds.
pub fn build_duration_func(x Value, min ...f64) !Selection {
	return build_selection_func(x, min: min[0] or { 0.0 })
}

enum Growth {
	constant
	linear
	exponential
}

// Backoff is a duration that can grow with every try: upstream's build_duration_func_ex().
pub struct Backoff {
	growth  Growth
	value   Selection
	base    f64
	start   f64
	max     int
	limited bool
pub:
	set bool // false is upstream's None
}

// get is the duration of the n-th try, which starts at 1.
pub fn (b Backoff) get(n int) f64 {
	val := b.value.get()
	res := match b.growth {
		.constant { val }
		.linear { b.start + val * n }
		.exponential { b.start + val * math.pow(b.base, n - 1) }
	}
	return if b.limited { math.min(res, f64(b.max)) } else { res }
}

// no_wait is the Backoff of an option that is set to 0.
pub const no_wait = Backoff{
	set: true
}

// build_duration_func_ex makes a Backoff out of a duration, 'linear[:start[:max]]=duration' or
// 'exponential[:base[:start[:max]]]=duration'.
pub fn build_duration_func_ex(x Value) !Backoff {
	if !x.truthy() {
		return Backoff{}
	}
	if x.kind != .text || !x.s.contains('=') {
		return Backoff{
			set:   true
			value: build_duration_func(x)!
		}
	}
	name, _, duration := text.partition(x.s, '=')
	typ, _, args := text.partition(name, ':')
	val := build_duration_func(value.v(duration))!
	if !val.set {
		return value.new_error('TypeError', "'NoneType' object is not callable")
	}
	if 'exponential'.starts_with(typ) {
		base, _, rest := text.partition(args, ':')
		start, _, max := text.partition(rest, ':')
		return Backoff{
			set:     true
			growth:  .exponential
			value:   val
			base:    number_or(base, 2)!
			start:   number_or(start, 0)!
			max:     int(number_or(max, 3600)!)
			limited: args != ''
		}
	}
	if 'linear'.starts_with(typ) {
		start, _, max := text.partition(args, ':')
		return Backoff{
			set:     true
			growth:  .linear
			value:   val
			start:   number_or(start, 0)!
			max:     int(number_or(max, 3600)!)
			limited: args != ''
		}
	}
	return value.new_error('ValueError', 'Invalid duration type ${value.str_repr(typ)}')
}

fn number_or(s string, default f64) !f64 {
	if s == '' {
		return default
	}
	return value.parse_float(s) or {
		value.new_error('ValueError', 'could not convert string to float: ' + value.str_repr(s))
	}
}
