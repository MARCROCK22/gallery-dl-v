// What gallery-dl uses of Python's random module.
module random

import rand
import rand.seed

@[heap]
struct State {
mut:
	frozen bool
}

const state = &State{}

// freeze makes every function of this module return the lowest of its values, for tests that compare
// the port with upstream.
pub fn freeze(on bool) {
	mut s := unsafe { state }
	s.frozen = on
}

// random returns a number in [0, 1).
pub fn random() f64 {
	return if state.frozen { 0.0 } else { rand.f64() }
}

// uniform returns a number between `a` and `b`.
pub fn uniform(a f64, b f64) f64 {
	return a + (b - a) * random()
}

// randrange returns an integer in [start, stop).
pub fn randrange(start i64, stop i64) i64 {
	if state.frozen {
		return start
	}
	return rand.i64_in_range(start, stop) or { start }
}

// randint returns an integer in [a, b].
pub fn randint(a i64, b i64) i64 {
	return randrange(a, b + 1)
}

// choice returns one of the items, of which there must be one at least.
pub fn choice[T](items []T) T {
	return items[int(randrange(0, items.len))]
}

// randbytes returns `n` random bytes.
pub fn randbytes(n int) []u8 {
	if state.frozen {
		return []u8{len: n}
	}
	return rand.bytes(n) or { []u8{len: n, init: u8(seed.time_seed_32() >> (index % 4 * 8))} }
}
