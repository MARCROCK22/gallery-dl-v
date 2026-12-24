module expr

import math
import math.big
import strings
import gallery_dl.value { Value, from_big, new_error, v }

// Arithmetic of Python's numbers.

fn zero_division(msg string) IError {
	return new_error('ZeroDivisionError', msg)
}

fn overflow(msg string) IError {
	return new_error('OverflowError', msg)
}

// float_of is the float of a number, and an OverflowError when it is too large for one.
fn float_of(x Value) !f64 {
	if !x.is_number() && x.kind != .custom_none {
		return type_error('must be real number, not ${x.full_type_name()}')
	}
	f := x.f64()
	if x.kind == .bigint && math.is_inf(f, 0) {
		return overflow('int too large to convert to float')
	}
	return f
}

fn add_ints(a Value, b Value) Value {
	if a.kind != .bigint && b.kind != .bigint {
		sum := i64(u64(a.num) + u64(b.num))
		// it overflows when both have a sign that the sum has not
		if (a.num ^ sum) & (b.num ^ sum) >= 0 {
			return v(sum)
		}
	}
	return from_big(a.big() + b.big())
}

fn neg_int(a Value) Value {
	if a.kind != .bigint && a.num != min_i64 {
		return v(-a.num)
	}
	return from_big(a.big().neg())
}

fn sub_ints(a Value, b Value) Value {
	return add_ints(a, neg_int(b))
}

fn mul_ints(a Value, b Value) Value {
	limit := i64(3037000499) // the square root of the largest i64
	if a.kind != .bigint && b.kind != .bigint && a.num <= limit && a.num >= -limit && b.num <= limit
		&& b.num >= -limit {
		return v(a.num * b.num)
	}
	return from_big(a.big() * b.big())
}

// divmod_ints is the floor of a / b, and the rest, which has the sign of b.
fn divmod_ints(a Value, b Value) !(Value, Value) {
	if b.kind != .bigint && b.num == 0 {
		return zero_division('integer division or modulo by zero')
	}
	if a.kind != .bigint && b.kind != .bigint && a.num != min_i64 {
		mut q := a.num / b.num
		mut r := a.num % b.num
		if r != 0 && (r < 0) != (b.num < 0) {
			q--
			r += b.num
		}
		return v(q), v(r)
	}
	n := a.big()
	d := b.big()
	mut q, mut r := n.div_mod(d)
	if r.signum != 0 && (r.signum < 0) != (d.signum < 0) {
		q = q - big.one_int
		r = r + d
	}
	return from_big(q), from_big(r)
}

// div_ints is the true division of integers, correctly rounded.
fn div_ints(a Value, b Value) !f64 {
	if b.kind != .bigint && b.num == 0 {
		return zero_division('division by zero')
	}
	exact := i64(1) << 53
	if a.kind != .bigint && b.kind != .bigint && a.num <= exact && a.num >= -exact && b.num <= exact
		&& b.num >= -exact {
		return f64(a.num) / f64(b.num)
	}
	n := a.big().abs()
	d := b.big().abs()
	if n.signum == 0 {
		return math.copysign(0.0, b.big().signum)
	}
	// scale the quotient to 66 bits, so that a sticky bit rounds it
	shift := 66 - (n.bit_len() - d.bit_len())
	mut q := big.zero_int
	mut r := big.zero_int
	if shift >= 0 {
		q, r = n.left_shift(u32(shift)).div_mod(d)
	} else {
		q, r = n.div_mod(d.left_shift(u32(-shift)))
	}
	if r.signum != 0 {
		q = if q.is_odd() { q } else { q + big.one_int }
	}
	f := scale(q, -shift)
	if math.is_inf(f, 0) {
		return overflow('integer division result too large for a float')
	}
	return if a.big().signum * b.big().signum < 0 { -f } else { f }
}

// scale is n * 2**exp as the nearest float, for a positive n.
fn scale(n big.Integer, exp int) f64 {
	bits := n.bit_len()
	// how many bits a float of this size has
	mut keep := 53
	if bits + exp < -1021 {
		keep = 53 - (-1021 - (bits + exp))
		if keep < 0 {
			return 0.0
		}
	}
	mut m := n
	mut e := exp
	if bits > keep {
		drop := bits - keep
		m = n.right_shift(u32(drop))
		rest := n - m.left_shift(u32(drop))
		half := big.one_int.left_shift(u32(drop - 1))
		if half < rest || (rest == half && m.is_odd()) {
			m = m + big.one_int
		}
		e += drop
	}
	mut f := f64(m.str().u64())
	// in steps, to not go through a number out of range
	for e > 0 {
		step := if e > 1000 { 1000 } else { e }
		f *= math.pow(2, step)
		if math.is_inf(f, 0) {
			return f
		}
		e -= step
	}
	for e < 0 {
		step := if e < -1000 { 1000 } else { -e }
		f /= math.pow(2, step)
		e += step
	}
	return f
}

fn floor_mod(a f64, b f64) f64 {
	mut m := math.fmod(a, b)
	if m != 0 {
		if (b < 0) != (m < 0) {
			m += b
		}
	} else {
		m = math.copysign(0.0, b)
	}
	return m
}

fn floor_div(a f64, b f64) f64 {
	mut m := math.fmod(a, b)
	mut div := (a - m) / b
	if m != 0 && (b < 0) != (m < 0) {
		div -= 1.0
	}
	if div == 0 {
		return math.copysign(0.0, a / b)
	}
	mut f := math.floor(div)
	if div - f > 0.5 {
		f += 1.0
	}
	return f
}

fn pow_ints(a Value, b Value) !Value {
	if (b.kind == .bigint && b.s[0] == `-`) || (b.kind != .bigint && b.num < 0) {
		return pow_floats(float_of(a)!, float_of(b)!)!
	}
	if a.kind != .bigint && a.num in [i64(0), 1, -1] {
		is_odd := if b.kind == .bigint { b.big().is_odd() } else { b.num % 2 != 0 }
		return if b.num == 0 && b.kind != .bigint {
			v(1)
		} else if a.num == -1 && !is_odd {
			v(1)
		} else {
			v(a.num)
		}
	}
	if b.kind == .bigint || b.num > 100_000_000 {
		return new_error('MemoryError', '')
	}
	if a.kind != .bigint {
		mut r := i64(1)
		mut ok := true
		for _ in 0 .. int(b.num) {
			next := mul_ints(v(r), a)
			if next.kind == .bigint {
				ok = false
				break
			}
			r = next.num
		}
		if ok {
			return v(r)
		}
	}
	return from_big(a.big().pow(u32(b.num)))
}

fn pow_floats(a f64, b f64) !Value {
	if math.is_inf(b, 0) && !math.is_nan(a) {
		size := math.abs(a)
		return v(if size == 1 {
			1.0
		} else if (b > 0) == (size > 1) {
			math.inf(1)
		} else {
			0.0
		})
	}
	if a == 0 && b < 0 {
		return zero_division('0.0 cannot be raised to a negative power')
	}
	if a < 0 && !math.is_inf(a, 0) && !math.is_nan(b) && math.floor(b) != b {
		return complex_pow(Complex{ re: a }, Complex{ re: b })!
	}
	r := math.pow(a, b)
	if math.is_inf(r, 0) && !math.is_inf(a, 0) {
		return overflow("(34, 'Numerical result out of range')")
	}
	return v(r)
}

// bitwise is &, | or ^ of two integers, in two's complement.
fn bitwise(op string, a Value, b Value) Value {
	if a.kind != .bigint && b.kind != .bigint {
		return v(match op {
			'&' { a.num & b.num }
			'|' { a.num | b.num }
			else { a.num ^ b.num }
		})
	}
	x := a.big()
	y := b.big()
	bits := if x.bit_len() > y.bit_len() { x.bit_len() } else { y.bit_len() }
	mod := big.one_int.left_shift(u32(bits + 2))
	p := if x.signum < 0 { x + mod } else { x }
	q := if y.signum < 0 { y + mod } else { y }
	r := match op {
		'&' { p.bitwise_and(q) }
		'|' { p.bitwise_or(q) }
		else { p.bitwise_xor(q) }
	}
	// digits that are all 0 do not have a sign of their own
	s := big.integer_from_string(r.str()) or { big.zero_int }
	is_neg := match op {
		'&' { x.signum < 0 && y.signum < 0 }
		'|' { x.signum < 0 || y.signum < 0 }
		else { (x.signum < 0) != (y.signum < 0) }
	}
	return from_big(if is_neg { s - mod } else { s })
}

fn shift_int(op string, a Value, b Value) !Value {
	if (b.kind == .bigint && b.s[0] == `-`) || (b.kind != .bigint && b.num < 0) {
		return value_error('negative shift count')
	}
	if a.kind != .bigint && a.num == 0 {
		return v(0)
	}
	if op == '<<' {
		if b.kind == .bigint || b.num > 1_000_000_000 {
			return new_error('MemoryError', '')
		}
		if a.kind != .bigint && b.num < 62 && a.num >> (62 - int(b.num)) in [i64(0), -1] {
			return v(a.num * (i64(1) << int(b.num)))
		}
		return from_big(a.big().left_shift(u32(b.num)))
	}
	if a.kind != .bigint {
		return v(if b.kind == .bigint || b.num > 63 {
			if a.num < 0 { i64(-1) } else { i64(0) }
		} else {
			a.num >> int(b.num)
		})
	}
	is_neg := a.s[0] == `-`
	if b.kind == .bigint || b.num > max_int {
		return v(if is_neg { -1 } else { 0 })
	}
	mut q, r := a.big().abs().div_mod(big.one_int.left_shift(u32(b.num)))
	if is_neg {
		q = q.neg()
		if r.signum != 0 {
			q = q - big.one_int
		}
	}
	return from_big(q)
}

// int_to_base is the integer in a base, without a prefix.
fn int_to_base(x Value, base int) string {
	if x.kind == .bigint {
		return if base == 10 { x.s } else { x.big().radix_str(u32(base)) }
	}
	if base == 10 {
		return x.num.str()
	}
	mut n := if x.num < 0 { u64(0) - u64(x.num) } else { u64(x.num) }
	if n == 0 {
		return '0'
	}
	mut out := []u8{cap: 64}
	for n > 0 {
		d := u8(n % u64(base))
		out << if d < 10 { `0` + d } else { `a` + d - 10 }
		n /= u64(base)
	}
	if x.num < 0 {
		out << `-`
	}
	return out.reverse().bytestr()
}

// --------------------------------------------------------------------
// digits of floats

// Decimal is a positive number: 0.DIGITS * 10**point
struct Decimal {
	digits string
	point  int
}

// parts_of are the mantissa and the exponent of a positive finite float.
fn parts_of(f f64) (u64, int) {
	bits := math.f64_bits(f)
	exp := int((bits >> 52) & 0x7ff)
	mant := bits & 0xfffffffffffff
	if exp == 0 {
		return mant, -1074
	}
	return mant | (u64(1) << 52), exp - 1075
}

// round_scaled is f * 10**places as an integer, rounded to the nearest, and to even in between.
fn round_scaled(f f64, places int) big.Integer {
	n, up := scaled(f, places)
	return if up { n + big.one_int } else { n }
}

// scaled is the integer part of f * 10**places, and whether to round it up.
fn scaled(f f64, places int) (big.Integer, bool) {
	mant, exp := parts_of(f)
	mut n := big.integer_from_u64(mant)
	mut d := big.one_int
	ten := big.integer_from_int(10)
	if places >= 0 {
		n = n * ten.pow(u32(places))
	} else {
		d = d * ten.pow(u32(-places))
	}
	if exp >= 0 {
		n = n.left_shift(u32(exp))
	} else {
		d = d.left_shift(u32(-exp))
	}
	q, r := n.div_mod(d)
	twice := r + r
	return q, d < twice || (twice == d && q.is_odd())
}

// fixed_digits has the digits of a positive float up to a number of decimal places.
fn fixed_digits(f f64, places int) Decimal {
	s := round_scaled(f, places).str()
	if s == '0' {
		return Decimal{'', -places}
	}
	return Decimal{s, s.len - places}
}

// significant_digits has that many digits of a positive float.
fn significant_digits(f f64, count int) Decimal {
	if f == 0 {
		return Decimal{'0'.repeat(count), 1}
	}
	mut point := int(math.floor(math.log10(f))) + 1
	mut n, mut up := scaled(f, count - point)
	mut s := if n.signum == 0 { '' } else { n.str() }
	if s.len != count {
		// the logarithm was off by one
		point += s.len - count
		n, up = scaled(f, count - point)
	}
	s = if up { (n + big.one_int).str() } else { n.str() }
	if s.len > count {
		// rounding made one more digit
		point++
		s = s[..count]
	}
	return Decimal{s, point}
}

// shortest_digits has the fewest digits that read back as the same float.
fn shortest_digits(f f64) Decimal {
	if f == 0 {
		return Decimal{'0', 1}
	}
	s := value.float_repr(f)
	mant := s.all_before('e')
	exp := if s.contains('e') { s.all_after('e').int() } else { 0 }
	whole := mant.all_before('.')
	digits := whole + if mant.contains('.') { mant.all_after('.') } else { '' }
	trimmed := digits.trim_left('0')
	point := whole.len + exp - (digits.len - trimmed.len)
	return Decimal{trimmed.trim_right('0'), point}
}

fn exponent(exp int, upper bool) string {
	e := if upper { 'E' } else { 'e' }
	n := if exp < 0 { -exp } else { exp }
	return '${e}${if exp < 0 { '-' } else { '+' }}${n:02}'
}

// float_digits formats the absolute value of a float: `kind` is one of e, f, g, their upper case
// variants, and r for repr(). `alt` keeps the point and the zeros after it, and `dot0` adds a
// ".0" to what looks like an integer.
fn float_digits(x f64, kind u8, precision int, alt bool, dot0 bool) string {
	f := math.abs(x)
	upper := kind.is_capital()
	if math.is_nan(f) {
		return if upper { 'NAN' } else { 'nan' }
	}
	if math.is_inf(f, 0) {
		return if upper { 'INF' } else { 'inf' }
	}
	mut s := ''
	match kind | 0x20 {
		`f` {
			d := fixed_digits(f, precision)
			s = place(d, precision)
			if alt && precision == 0 {
				s += '.'
			}
		}
		`e` {
			d := significant_digits(f, precision + 1)
			s = d.digits[..1]
			if precision > 0 || alt {
				s += '.' + d.digits[1..]
			}
			s += exponent(if f == 0 { 0 } else { d.point - 1 }, upper)
		}
		else {
			mut count := if precision == 0 { 1 } else { precision }
			d := if kind == `r` { shortest_digits(f) } else { significant_digits(f, count) }
			if kind == `r` {
				count = 17
			}
			limit := if kind == `r` {
				16
			} else if dot0 {
				count - 1
			} else {
				count
			}
			digits := if alt && kind != `r` {
				d.digits
			} else {
				d.digits.trim_right('0')
			}
			if d.point <= -4 || d.point > limit {
				s = d.digits[..1]
				if digits.len > 1 {
					s += '.' + digits[1..]
				} else if alt {
					s += '.'
				}
				s += exponent(d.point - 1, upper)
			} else {
				places := if digits.len > d.point { digits.len - d.point } else { 0 }
				s = place(Decimal{digits, d.point}, places)
				if places == 0 {
					if dot0 {
						s += '.0'
					} else if alt {
						s += '.'
					}
				}
			}
		}
	}

	return s
}

// place writes the digits with a point and that many places after it.
fn place(d Decimal, places int) string {
	mut sb := strings.new_builder(32)
	if d.point <= 0 || d.digits == '' {
		sb.write_u8(`0`)
	} else if d.point >= d.digits.len {
		sb.write_string(d.digits)
		sb.write_string('0'.repeat(d.point - d.digits.len))
	} else {
		sb.write_string(d.digits[..d.point])
	}
	if places > 0 {
		mut frac := if d.digits == '' {
			''
		} else if d.point < 0 {
			'0'.repeat(-d.point) + d.digits
		} else if d.point < d.digits.len {
			d.digits[d.point..]
		} else {
			''
		}
		if frac.len < places {
			frac += '0'.repeat(places - frac.len)
		}
		sb.write_u8(`.`)
		sb.write_string(frac[..places])
	}
	return sb.str()
}

// round_float is round(x, places).
pub fn round_float(x f64, places i64) !f64 {
	if math.is_nan(x) || math.is_inf(x, 0) || x == 0 || places > 323 {
		return x
	}
	if places < -308 {
		return math.copysign(0.0, x)
	}
	n := round_scaled(math.abs(x), int(places)).str()
	f := '${n}e${-places}'.f64()
	if math.is_inf(f, 0) {
		return overflow('rounded value too large to represent')
	}
	return math.copysign(f, x)
}

// round_half_even is round(x) as a float.
fn round_half_even(x f64) f64 {
	mut r := math.round(x)
	if math.abs(x - r) == 0.5 {
		r = 2.0 * math.round(x / 2.0)
	}
	return r
}

// --------------------------------------------------------------------
// complex numbers

struct Complex {
	value.Plain
	re f64
	im f64
}

fn complex_value(re f64, im f64) Value {
	return native(&Complex{
		Plain: value.Plain{
			type_: 'complex'
		}
		re:    re
		im:    im
	})
}

fn as_complex(x Value) ?Complex {
	if n := x.as_native() {
		if n is Complex {
			return *n
		}
	}
	return none
}

fn is_complex(x Value) bool {
	return as_complex(x) != none
}

// parse_complex reads '1+2j', or one of its parts, in parentheses or not.
fn parse_complex(text string) ?Complex {
	mut s := Str{text, false}.strip(none_, true, true) or { return none }
	if s.starts_with('(') && s.ends_with(')') {
		s = Str{s[1..s.len - 1], false}.strip(none_, true, true) or { return none }
	}
	if s == '' || Str{s, false}.words(1, false).len > 1 {
		return none
	}
	if s[s.len - 1] !in [`j`, `J`] {
		return Complex{
			re: value.parse_float(s)?
		}
	}
	s = s[..s.len - 1]
	// where the imaginary part begins: at the last sign that is not that of an exponent
	mut i := s.len - 1
	for i > 0 && (s[i] !in [`+`, `-`] || s[i - 1] in [`e`, `E`]) {
		i--
	}
	i = if i < 0 { 0 } else { i }
	im := s[i..]
	return Complex{
		re: if i > 0 { value.parse_float(s[..i])? } else { 0.0 }
		im: if im in ['', '+', '-'] { (im + '1').f64() } else { value.parse_float(im)? }
	}
}

fn to_complex(x Value) ?Complex {
	if x.is_number() {
		return Complex{
			re: x.f64()
		}
	}
	return as_complex(x)
}

fn (c Complex) repr() string {
	im := trim_dot0(value.float_repr(c.im)) + 'j'
	if c.re == 0 && !math.signbit(c.re) {
		return im
	}
	sign := if im[0] in [`-`, `+`] { '' } else { '+' }
	return '(' + trim_dot0(value.float_repr(c.re)) + sign + im + ')'
}

fn trim_dot0(s string) string {
	return if s.ends_with('.0') { s[..s.len - 2] } else { s }
}

fn (c Complex) truthy() bool {
	return c.re != 0 || c.im != 0
}

fn (c Complex) equals(o Value) bool {
	x := to_complex(o) or { return false }
	return x.re == c.re && x.im == c.im
}

fn (c Complex) hash_key() ?string {
	return '${c.re} ${c.im}'
}

fn (c Complex) attr(name string) ?Value {
	return match name {
		'real' {
			v(c.re)
		}
		'imag' {
			v(c.im)
		}
		'conjugate' {
			func('conjugate', fn [c] (args []Value, kw Value) !Value {
				return complex_value(c.re, -c.im)
			})
		}
		else {
			none
		}
	}
}

fn complex_op(op string, a Complex, b Complex) !Value {
	match op {
		'+' {
			return complex_value(a.re + b.re, a.im + b.im)
		}
		'-' {
			return complex_value(a.re - b.re, a.im - b.im)
		}
		'*' {
			p := multiply_complex(a, b)
			return complex_value(p.re, p.im)
		}
		'/' {
			q := divide_complex(a, b) or { return zero_division('complex division by zero') }
			return complex_value(q.re, q.im)
		}
		'**' {
			return complex_pow(a, b)!
		}
		else {
			return new_error('NotImplemented', '')
		}
	}
}

fn divide_complex(a Complex, b Complex) ?Complex {
	if math.abs(b.re) >= math.abs(b.im) {
		if b.re == 0 {
			return none
		}
		ratio := b.im / b.re
		d := b.re + b.im * ratio
		return Complex{
			re: (a.re + a.im * ratio) / d
			im: (a.im - a.re * ratio) / d
		}
	}
	ratio := b.re / b.im
	d := b.re * ratio + b.im
	return Complex{
		re: (a.re * ratio + a.im) / d
		im: (a.im * ratio - a.re) / d
	}
}

fn multiply_complex(a Complex, b Complex) Complex {
	return Complex{
		re: a.re * b.re - a.im * b.im
		im: a.re * b.im + a.im * b.re
	}
}

fn complex_pow(a Complex, b Complex) !Value {
	if b.im == 0 && b.re == math.floor(b.re) && math.abs(b.re) <= 100 {
		// by multiplications
		mut n := int(math.abs(b.re))
		mut r := Complex{
			re: 1
		}
		mut p := a
		for n > 0 {
			if n & 1 == 1 {
				r = multiply_complex(r, p)
			}
			n >>= 1
			p = multiply_complex(p, p)
		}
		if b.re <= 0 {
			r = divide_complex(Complex{ re: 1 }, r) or {
				return zero_division('0.0 to a negative or complex power')
			}
		}
		return complex_value(r.re, r.im)
	}
	if b.re == 0 && b.im == 0 {
		return complex_value(1, 0)
	}
	if a.re == 0 && a.im == 0 {
		if b.im != 0 || b.re < 0 {
			return zero_division('0.0 to a negative or complex power')
		}
		return complex_value(0, 0)
	}
	abs := math.hypot(a.re, a.im)
	angle := math.atan2(a.im, a.re)
	mut len := math.pow(abs, b.re)
	mut phase := angle * b.re
	if b.im != 0 {
		len /= math.exp(angle * b.im)
		phase += b.im * math.log(abs)
	}
	return complex_value(len * math.cos(phase), len * math.sin(phase))
}
