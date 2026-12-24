module expr

import math
import math.big
import rand
import gallery_dl.value { Value, new_error, v }

// Python's math and random modules.

const math_functions = {
	'acos':    math.acos
	'acosh':   math.acosh
	'asin':    math.asin
	'asinh':   math.asinh
	'atan':    math.atan
	'atanh':   math.atanh
	'cos':     math.cos
	'cosh':    math.cosh
	'degrees': math.degrees
	'erf':     math.erf
	'erfc':    math.erfc
	'exp':     math.exp
	'expm1':   math.expm1
	'fabs':    math_fabs
	'gamma':   math.gamma
	'lgamma':  math.log_gamma
	'log1p':   math.log1p
	'radians': math.radians
	'sin':     math.sin
	'sinh':    math.sinh
	'sqrt':    math.sqrt
	'tan':     math.tan
	'tanh':    math.tanh
}

// vector_norm is the root of the sum of the squares, with the correction that CPython makes.
fn vector_norm(list []f64) f64 {
	mut largest := 0.0
	mut has_nan := false
	for x in list {
		if math.is_inf(x, 0) {
			return math.inf(1)
		}
		has_nan = has_nan || math.is_nan(x)
		largest = math.max(largest, math.abs(x))
	}
	if has_nan {
		return math.nan()
	}
	if largest == 0 || list.len <= 1 {
		return largest
	}
	mut sum := Sum{}
	_, exp := math.frexp(largest)
	if exp < -1023 {
		for x in list {
			sum.add(0, (x / largest) * (x / largest))
		}
		return largest * math.sqrt(sum.total - 1.0 + sum.rest[0])
	}
	scale := math.ldexp(1.0, -exp)
	for x in list {
		sum.add_square(x * scale, 1.0)
	}
	h := math.sqrt(sum.result())
	sum.add_square(h, -1.0)
	return (h + sum.result() / (2.0 * h)) / scale
}

// Sum adds squares to 1.0, and keeps what the rounding of each addition loses.
struct Sum {
mut:
	total f64 = 1.0
	rest  [3]f64
}

fn (mut s Sum) add(i int, x f64) {
	old := s.total
	s.total += x
	s.rest[i] += (old - s.total) + x
}

fn (mut s Sum) add_square(x f64, sign f64) {
	t := x * 134217729.0 // 2**27 + 1, which splits the number into two halves
	high := t - (t - x)
	low := x - high
	s.add(0, sign * high * high)
	s.add(1, sign * 2.0 * high * low)
	s.add(2, sign * low * low)
}

fn (s Sum) result() f64 {
	return s.total - 1.0 + (s.rest[0] + s.rest[1] + s.rest[2])
}

const math_more = ['atan2', 'ceil', 'comb', 'copysign', 'dist', 'factorial', 'floor', 'fmod', 'frexp',
	'fsum', 'gcd', 'hypot', 'isclose', 'isfinite', 'isinf', 'isnan', 'isqrt', 'lcm', 'ldexp', 'log',
	'log10', 'log2', 'modf', 'nextafter', 'perm', 'pow', 'prod', 'remainder', 'trunc', 'ulp']

fn math_fabs(x f64) f64 {
	return math.abs(x)
}

fn math_attr(name string) ?Value {
	if f := math_functions[name] {
		return function('math.' + name, ['/x'], fn [f] (a []Value) !Value {
			x := float_of(a[0])!
			y := f(x)
			if math.is_nan(y) && !math.is_nan(x) {
				return value_error('math domain error')
			}
			if math.is_inf(y, 0) && !math.is_inf(x, 0) {
				return overflow('math range error')
			}
			return v(y)
		})
	}
	return match name {
		'pi' {
			v(math.pi)
		}
		'e' {
			v(math.e)
		}
		'tau' {
			v(math.tau)
		}
		'inf' {
			v(math.inf(1))
		}
		'nan' {
			v(math.nan())
		}
		else {
			if name in math_more {
				func(name, fn [name] (args []Value, kw Value) !Value {
					return math_call(name, args, kw)!
				})
			} else {
				none
			}
		}
	}
}

fn math_call(name string, args []Value, kw Value) !Value {
	full := 'math.${name}'
	match name {
		'ceil', 'floor', 'trunc' {
			x := bind(full, ['/x'], args, kw)![0]
			if x.is_int() {
				return x.to_int()!
			}
			f := float_of(x)!
			return v(match name {
				'ceil' { math.ceil(f) }
				'floor' { math.floor(f) }
				else { math.trunc(f) }
			}).to_int()!
		}
		'isfinite', 'isinf', 'isnan' {
			f := float_of(bind(full, ['/x'], args, kw)![0])!
			return v(match name {
				'isfinite' { !math.is_nan(f) && !math.is_inf(f, 0) }
				'isinf' { math.is_inf(f, 0) }
				else { math.is_nan(f) }
			})
		}
		'atan2', 'copysign', 'fmod', 'nextafter', 'pow', 'remainder' {
			a := bind(full, ['/x', '/y'], args, kw)!
			x := float_of(a[0])!
			y := float_of(a[1])!
			r := match name {
				'atan2' { math.atan2(x, y) }
				'copysign' { math.copysign(x, y) }
				'fmod' { math.fmod(x, y) }
				'nextafter' { math.nextafter(x, y) }
				'pow' { math.pow(x, y) }
				else { math.remainder(x, y) }
			}
			if (math.is_nan(r) && !math.is_nan(x) && !math.is_nan(y))
				|| (name == 'pow' && x == 0 && y < 0) {
				return value_error('math domain error')
			}
			if math.is_inf(r, 0) && !math.is_inf(x, 0) && !math.is_inf(y, 0) && name == 'pow' {
				return overflow('math range error')
			}
			return v(r)
		}
		'log' {
			a := bind(full, ['/x', '/base?'], args, kw)!
			x := logarithm(name, a[0])!
			if !given(a[1]) {
				return v(x)
			}
			base := logarithm(name, a[1])!
			if base == 0 {
				return zero_division('float division by zero')
			}
			return v(x / base)
		}
		'log2', 'log10' {
			return v(logarithm(name, bind(full, ['/x'], args, kw)![0])!)
		}
		'hypot', 'dist' {
			mut list := []f64{}
			if name == 'dist' {
				a := bind(full, ['/p', '/q'], args, kw)!
				p := a[0].iter()!
				q := a[1].iter()!
				if p.len != q.len {
					return value_error('both points must have the same number of dimensions')
				}
				for i, x in p {
					list << float_of(x)! - float_of(q[i])!
				}
			} else {
				for x in args {
					list << float_of(x)!
				}
			}
			return v(vector_norm(list))
		}
		'frexp' {
			f := float_of(bind(full, ['/x'], args, kw)![0])!
			if f == 0 || math.is_nan(f) || math.is_inf(f, 0) {
				return value.tuple([v(f), v(0)])
			}
			m, e := math.frexp(f)
			return value.tuple([v(m), v(e)])
		}
		'modf' {
			f := float_of(bind(full, ['/x'], args, kw)![0])!
			if math.is_inf(f, 0) {
				return value.tuple([v(math.copysign(0.0, f)), v(f)])
			}
			return value.tuple([v(math.copysign(f - math.trunc(f), f)), v(math.trunc(f))])
		}
		'ldexp' {
			a := bind(full, ['/x', '/i'], args, kw)!
			r := math.ldexp(float_of(a[0])!, int(int_arg(a[1])!))
			if math.is_inf(r, 0) && !math.is_inf(float_of(a[0])!, 0) {
				return overflow('math range error')
			}
			return v(r)
		}
		'ulp' {
			f := math.abs(float_of(bind(full, ['/x'], args, kw)![0])!)
			if math.is_nan(f) || math.is_inf(f, 0) {
				return v(f)
			}
			up := math.nextafter(f, math.inf(1))
			return v(if math.is_inf(up, 0) { f - math.nextafter(f, 0) } else { up - f })
		}
		'isclose' {
			a := bind(name, ['a', 'b', '*rel_tol?', '*abs_tol?'], args, kw)!
			x := float_of(a[0])!
			y := float_of(a[1])!
			rel := if given(a[2]) { float_of(a[2])! } else { 1e-9 }
			abs := if given(a[3]) { float_of(a[3])! } else { 0.0 }
			if rel < 0 || abs < 0 {
				return value_error('tolerances must be non-negative')
			}
			if x == y {
				return v(true)
			}
			if math.is_inf(x, 0) || math.is_inf(y, 0) {
				return v(false)
			}
			d := math.abs(x - y)
			return v(d <= math.abs(rel * x) || d <= math.abs(rel * y) || d <= abs)
		}
		'fsum' {
			return v(exact_sum(bind(full, ['/seq'], args, kw)![0].iter()!)!)
		}
		'prod' {
			a := bind(name, ['/iterable', '*start?'], args, kw)!
			mut r := if given(a[1]) { a[1] } else { v(1) }
			for x in a[0].iter()! {
				r = binary('*', r, x)!
			}
			return r
		}
		'gcd', 'lcm' {
			mut r := if name == 'gcd' { big.zero_int } else { big.one_int }
			for x in args {
				n := index_of(x)!.big().abs()
				r = if name == 'gcd' {
					r.gcd(n)
				} else if n == big.zero_int || r == big.zero_int {
					big.zero_int
				} else {
					r / r.gcd(n) * n
				}
			}
			return value.from_big(r)
		}
		'isqrt' {
			n := index_of(bind(full, ['/n'], args, kw)![0])!.big()
			if n < big.zero_int {
				return value_error('isqrt() argument must be nonnegative')
			}
			return value.from_big(n.isqrt())
		}
		'factorial' {
			x := bind(full, ['/x'], args, kw)![0]
			n := int_arg(x)!
			if n < 0 {
				return value_error('factorial() not defined for negative values')
			}
			return value.from_big(product(1, n))
		}
		else {
			// comb and perm
			a := bind(full, if name == 'comb' { ['/n', '/k'] } else { ['/n', '/k?'] }, args, kw)!
			n := int_arg(a[0])!
			mut k := if given(a[1]) && !a[1].is_none() { int_arg(a[1])! } else { n }
			if n < 0 {
				return value_error('n must be a non-negative integer')
			}
			if k < 0 {
				return value_error('k must be a non-negative integer')
			}
			if k > n {
				return v(0)
			}
			if name == 'perm' {
				return value.from_big(product(n - k + 1, n))
			}
			if k > n - k {
				k = n - k
			}
			return value.from_big(product(n - k + 1, n) / product(1, k))
		}
	}
}

fn product(from i64, to i64) big.Integer {
	mut r := big.one_int
	for i in from .. to + 1 {
		r *= big.integer_from_i64(i)
	}
	return r
}

fn logarithm(name string, x Value) !f64 {
	calc := fn [name] (f f64) f64 {
		return match name {
			'log2' { math.log2(f) }
			'log10' { math.log10(f) }
			else { math.log(f) }
		}
	}
	if x.kind == .bigint && x.s[0] != `-` {
		// it can be larger than a float
		f := x.f64()
		if !math.is_inf(f, 0) {
			return calc(f)
		}
		n := x.big()
		bits := n.bit_len()
		return calc(scale(n, -bits)) + calc(2.0) * f64(bits)
	}
	f := float_of(x)!
	if f <= 0 {
		return value_error('math domain error')
	}
	return calc(f)
}

// exact_sum is math.fsum(): the sum without rounding errors on the way.
fn exact_sum(items []Value) !f64 {
	mut total := big.zero_int
	mut special := 0.0
	// all as multiples of 2**-1074, which every float is
	for x in items {
		f := float_of(x)!
		if math.is_nan(f) || math.is_inf(f, 0) {
			if math.is_inf(special, 0) && math.is_inf(f, 0) && f != special {
				return value_error('-inf + inf in fsum')
			}
			special += f
			continue
		}
		mant, exp := parts_of(f)
		n := big.integer_from_u64(mant).left_shift(u32(exp + 1074))
		total = if f < 0 { total - n } else { total + n }
	}
	if special != 0 {
		return special
	}
	negative := total < big.zero_int
	r := scale(total.abs(), -1074)
	if math.is_inf(r, 0) {
		return overflow('intermediate overflow in fsum')
	}
	return if negative { -r } else { r }
}

// --------------------------------------------------------------------
// random

const random_functions = ['random', 'uniform', 'randint', 'randrange', 'getrandbits', 'choice',
	'choices', 'sample', 'shuffle', 'gauss', 'normalvariate', 'triangular', 'expovariate', 'seed',
	'randbytes']

fn random_attr(name string) ?Value {
	if name !in random_functions {
		return none
	}
	return func(name, fn [name] (args []Value, kw Value) !Value {
		return random_call(name, args, kw)!
	})
}

fn random_below(n i64) !i64 {
	return rand.i64n(n) or { return value_error('empty range for randrange()') }
}

fn random_call(name string, args []Value, kw Value) !Value {
	full := 'Random.${name}'
	match name {
		'random' {
			bind(full, [], args, kw)!
			return v(rand.f64())
		}
		'uniform' {
			a := bind(full, ['a', 'b'], args, kw)!
			x := float_of(a[0])!
			return v(x + (float_of(a[1])! - x) * rand.f64())
		}
		'randint', 'randrange' {
			a := if name == 'randint' {
				bind(full, ['a', 'b'], args, kw)!
			} else {
				bind(full, ['start', 'stop?', 'step?'], args, kw)!
			}
			mut start := int_arg(a[0])!
			mut stop := if given(a[1]) { int_arg(a[1])! } else { start }
			if !given(a[1]) {
				start = 0
			}
			if name == 'randint' {
				stop++
			}
			step := if a.len > 2 && given(a[2]) { int_arg(a[2])! } else { i64(1) }
			if step == 0 {
				return value_error('zero step for randrange()')
			}
			r := Range{
				start: start
				stop:  stop
				step:  step
			}
			if r.size() <= 0 {
				return value_error('empty range for randrange() (${start}, ${stop}, ${stop - start})')
			}
			return v(start + step * random_below(r.size())!)
		}
		'getrandbits' {
			a := bind(full, ['/k'], args, kw)!
			k := int(int_arg(a[0])!)
			if k < 0 {
				return value_error('number of bits must be non-negative')
			}
			b := rand.bytes((k + 7) / 8)!
			return value.from_big(big.integer_from_bytes(b).right_shift(u32(b.len * 8 - k)))
		}
		'randbytes' {
			a := bind(full, ['n'], args, kw)!
			return value.bytes(rand.bytes(int(int_arg(a[0])!))!)
		}
		'choice' {
			a := bind(full, ['seq'], args, kw)!
			n := a[0].len()
			return getitem(a[0], v(if n == 0 { i64(0) } else { random_below(n)! }))!
		}
		'choices' {
			a := bind(full, ['population', 'weights?', '*cum_weights?', '*k?'], args, kw)!
			items := a[0].iter()!
			if items.len == 0 {
				return new_error('IndexError', 'list index out of range')
			}
			mut limits := []f64{}
			mut total := 0.0
			if given(a[1]) && !a[1].is_none() {
				for w in a[1].iter()! {
					total += float_of(w)!
					limits << total
				}
			} else if given(a[2]) && !a[2].is_none() {
				for w in a[2].iter()! {
					total = float_of(w)!
					limits << total
				}
			}
			if limits.len > 0 && limits.len != items.len {
				return value_error('The number of weights does not match the population')
			}
			mut out := []Value{}
			for _ in 0 .. if given(a[3]) { int_arg(a[3])! } else { 1 } {
				if limits.len == 0 {
					out << items[int(random_below(items.len)!)]
					continue
				}
				x := rand.f64() * total
				mut i := 0
				for i < limits.len - 1 && limits[i] <= x {
					i++
				}
				out << items[i]
			}
			return value.list(out)
		}
		'sample', 'shuffle' {
			a := if name == 'sample' {
				bind(full, ['population', 'k', '*counts?'], args, kw)!
			} else {
				bind(full, ['x'], args, kw)!
			}
			mut items := a[0].iter()!.clone()
			if name == 'sample' {
				if a[0].is_dict() {
					return type_error('Population must be a sequence.  For dicts or sets, use sorted(d).')
				}
				if given(a[2]) && !a[2].is_none() {
					counts := a[2].iter()!
					if counts.len != items.len {
						return value_error('The number of counts does not match the population')
					}
					mut all := []Value{}
					for i, e in items {
						all << repeat(value.list([e]), counts[i])!.arr()
					}
					items = all.clone()
				}
			}
			for i := items.len - 1; i > 0; i-- {
				j := int(random_below(i + 1)!)
				items[i], items[j] = items[j], items[i]
			}
			if name == 'shuffle' {
				if !a[0].is_list() {
					return type_error("'${a[0].full_type_name()}' object does not support item assignment")
				}
				a[0].clear()
				a[0].extend(value.list(items))
				return none_
			}
			k := clamped(a[1])!
			if k < 0 || k > items.len {
				return value_error('Sample larger than population or is negative')
			}
			return value.list(items[..int(k)].clone())
		}
		'gauss', 'normalvariate' {
			a := bind(full, ['mu?', 'sigma?'], args, kw)!
			mu := if given(a[0]) { float_of(a[0])! } else { 0.0 }
			sigma := if given(a[1]) { float_of(a[1])! } else { 1.0 }
			return v(mu + sigma * math.sqrt(-2.0 * math.log(1.0 - rand.f64())) * math.cos(math.tau * rand.f64()))
		}
		'triangular' {
			a := bind(full, ['low?', 'high?', 'mode?'], args, kw)!
			low := if given(a[0]) { float_of(a[0])! } else { 0.0 }
			high := if given(a[1]) { float_of(a[1])! } else { 1.0 }
			mode := if given(a[2]) && !a[2].is_none() { float_of(a[2])! } else { (low + high) / 2 }
			u := rand.f64()
			c := if high == low { 1.0 } else { (mode - low) / (high - low) }
			return v(if u > c {
				high + (low - high) * math.sqrt((1.0 - u) * (1.0 - c))
			} else {
				low + (high - low) * math.sqrt(u * c)
			})
		}
		'expovariate' {
			a := bind(full, ['lambd'], args, kw)!
			return v(-math.log(1.0 - rand.f64()) / float_of(a[0])!)
		}
		else {
			// seed: the numbers are not those of Python's generator
			a := bind(full, ['a?', 'version?'], args, kw)!
			if given(a[0]) && !a[0].is_none() {
				h := u64(hash(a[0])!)
				rand.seed([u32(h), u32(h >> 32)])
			}
			return none_
		}
	}
}
