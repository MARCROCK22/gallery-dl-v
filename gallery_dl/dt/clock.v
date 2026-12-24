module dt

import time as systime

@[heap]
struct Clock {
mut:
	frozen bool
	now    f64
	slept  []f64
}

const the_clock = &Clock{}

// freeze stops the clock at a timestamp, and makes sleep() return at once: for tests.
pub fn freeze(ts f64) {
	mut c := unsafe { the_clock }
	c.frozen = true
	c.now = ts
	c.slept = []
}

// unfreeze lets the clock run again.
pub fn unfreeze() {
	mut c := unsafe { the_clock }
	c.frozen = false
}

// slept has the arguments of the calls of sleep() since freeze().
pub fn slept() []f64 {
	return the_clock.slept
}

// time is Python's time.time().
pub fn time() f64 {
	if the_clock.frozen {
		return the_clock.now
	}
	return f64(systime.now().unix_micro()) / 1_000_000
}

// sleep is Python's time.sleep().
pub fn sleep(seconds f64) {
	if the_clock.frozen {
		mut c := unsafe { the_clock }
		c.slept << seconds
		return
	}
	if seconds > 0 {
		systime.sleep(systime.Duration(i64(seconds * 1_000_000_000)))
	}
}
