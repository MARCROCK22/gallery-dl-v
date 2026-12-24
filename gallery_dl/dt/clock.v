module dt

import time as systime
import gallery_dl.interrupt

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

// sleep is Python's time.sleep(). It ends early when interrupt.check() has an error to return.
pub fn sleep(seconds f64) {
	if the_clock.frozen {
		mut c := unsafe { the_clock }
		c.slept << seconds
		return
	}
	if seconds <= 0 {
		return
	}
	end := systime.sys_mono_now() + u64(seconds * 1_000_000_000)
	for !interrupt.is_set() {
		now := systime.sys_mono_now()
		if now >= end {
			break
		}
		left := i64(end - now)
		systime.sleep(systime.Duration(if left > 100_000_000 { i64(100_000_000) } else { left }))
	}
}
