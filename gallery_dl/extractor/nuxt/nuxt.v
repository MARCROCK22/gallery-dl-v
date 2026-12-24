// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// The data of pages made with Nuxt, whose objects refer to each other by their numbers.
//
// Adapted from yt-dlp's 'devalue' implementation.
// https://github.com/yt-dlp/yt-dlp/blob/master/yt_dlp/utils/jslib/devalue.py
module nuxt

import math
import gallery_dl.dt
import gallery_dl.expr
import gallery_dl.logging
import gallery_dl.util
import gallery_dl.value { Value, new_dict, new_error, new_list, v }

const array_types = {
	'Int8Array':         `b`
	'Uint8Array':        `B`
	'Uint8ClampedArray': `B`
	'Int16Array':        `h`
	'Uint16Array':       `H`
	'Int32Array':        `i`
	'Uint32Array':       `I`
	'Float32Array':      `f`
	'Float64Array':      `d`
	'BigInt64Array':     `l`
	'BigUint64Array':    `L`
	'ArrayBuffer':       `B`
}

// revivers are types whose value is the one that they refer to, and whether that is JSON.
const revivers = {
	'EmptyShallowRef': true
	'EmptyRef':        true
	'NuxtError':       false
	'ShallowRef':      false
	'ShallowReactive': false
	'Ref':             false
	'Reactive':        false
	'skipHydrate':     false
}

// Step puts the value with the number `source` in a place of a list or dict.
struct Step {
	target Value
	index  Value
	source Value
	// revive is the type whose reviver gets the value that is in this place, instead.
	revive string
}

fn (s Step) set(x Value) ! {
	if s.target.is_list() {
		s.target.set_idx(int(s.index.int()), x)!
	} else {
		s.target.set_key(s.index, x)!
	}
}

fn (s Step) revived() !Value {
	x := if s.target.is_list() {
		s.target.idx(int(s.index.int()))!
	} else {
		key := s.index.hash_key()!
		if !s.target.has(key) {
			return new_error('KeyError', s.index.repr())
		}
		s.target.get(key)
	}
	if !revivers[s.revive] {
		return x
	}
	if !x.is_str() {
		return new_error('TypeError', 'expected string or bytes-like object')
	}
	return util.json_loads(x.s)!
}

// resolve is the object that has the number 0.
pub fn resolve(data_ Value) !Value {
	mut data := data_
	mut resolved := {
		v(-1).hash_key()!: value.none_
		v(-2).hash_key()!: value.none_
		v(-3).hash_key()!: v(math.nan())
		v(-4).hash_key()!: v(math.inf(1))
		v(-5).hash_key()!: v(math.inf(-1))
		v(-6).hash_key()!: v(-0.0)
	}

	retval := v([value.none_])
	mut stack := [Step{
		target: retval
		index:  v(0)
		source: v(0)
	}]

	for stack.len > 0 {
		step := stack.pop()
		target, index, source := step.target, step.index, step.source

		if step.revive != '' {
			x := step.revived() or {
				log(new_error('TypeError', 'failed to parse ${source} as ${value.str_repr(step.revive)}: ${value.error_name(err)}: ${err.msg()}'))
				value.none_
			}
			step.set(x)!
			continue
		}
		key := source.hash_key()!
		if known := resolved[key] {
			step.set(known)!
			continue
		}
		if source.compare(v(0))! < 0 {
			log(new_error('IndexError', 'invalid index: ${source.repr()}'))
			continue
		}

		x := item(data, source) or {
			log(err)
			continue
		}

		mut result := x
		if x.is_list() {
			items := x.arr()
			if items.len > 0 && items[0].is_str() {
				typ := items[0].s
				if typ in revivers {
					ref := x.idx(1)!
					if ref == source {
						// avoid infinite loop
						log(new_error('IndexError', '${value.str_repr(typ)} cannot point to itself (index: ${source})'))
						continue
					}
					stack << Step{
						target: target
						index:  index
						source: ref
						revive: typ
					}
					stack << Step{
						target: target
						index:  index
						source: ref
					}
					continue
				}
				match typ {
					'Date' {
						// upstream has an error for an invalid date, which parse_iso() never raises
						result = v(dt.parse_iso(x.idx(1)!))
					}
					'Set' {
						result = v([]Value{len: items.len - 1, init: value.none_})
						for i, ref in items[1..] {
							stack << Step{
								target: result
								index:  v(i)
								source: ref
							}
						}
					}
					'Map' {
						result = new_list()
						for i := 1; i < items.len; i += 2 {
							pair := v([value.none_, value.none_])
							stack << Step{
								target: pair
								index:  v(0)
								source: items[i]
							}
							stack << Step{
								target: pair
								index:  v(1)
								source: x.idx(i + 1)!
							}
							result.push(pair)
						}
					}
					'RegExp' {
						result = expr.compile_regex(x.idx(1)!)!
					}
					'Object' {
						result = x.idx(1)!
					}
					'BigInt' {
						result = x.idx(1)!.to_int()!
					}
					'null' {
						result = new_dict()
						for i := 1; i < items.len; i += 2 {
							stack << Step{
								target: result
								index:  items[i]
								source: x.idx(i + 1)!
							}
						}
					}
					else {
						if code := array_types[typ] {
							// upstream looks for all other values in these bytes from here on, too
							raw := util.b64rdecode(x.idx(1)!.to_str()!)!
							data = value.bytes(raw)
							result = numbers(code, raw)!
						} else {
							log(new_error('TypeError', 'invalid type at ${source}: ${value.str_repr(typ)}'))
							result = value.none_
						}
					}
				}
			} else {
				result = v([]Value{len: items.len, init: value.none_})
				for i, ref in items {
					stack << Step{
						target: result
						index:  v(i)
						source: ref
					}
				}
			}
		} else if x.is_dict() {
			result = new_dict()
			for name, ref in x.items() {
				stack << Step{
					target: result
					index:  v(name)
					source: ref
				}
			}
		}

		step.set(result)!
		resolved[key] = result
	}

	return retval.idx(0)!
}

fn item(data Value, source Value) !Value {
	if data.is_list() && !source.is_int() {
		return new_error('TypeError', 'list indices must be integers or slices, not ${source.type_name()}')
	}
	i := source.int()
	if i > max_int {
		return new_error('IndexError', 'list index out of range')
	}
	if data.kind == .bytes {
		raw := data.to_bytes()
		return if i < raw.len {
			v(int(raw[i]))
		} else {
			new_error('IndexError', 'index out of range')
		}
	}
	return data.idx(int(i))!
}

// numbers is Python's array.array(code, raw).tolist(), with the lowest byte of a number first.
fn numbers(code rune, raw []u8) !Value {
	size := match code {
		`b`, `B` { 1 }
		`h`, `H` { 2 }
		`i`, `I`, `f` { 4 }
		else { 8 }
	}

	if raw.len % size != 0 {
		return new_error('ValueError', 'bytes length not a multiple of item size')
	}
	list := new_list()
	for pos := 0; pos < raw.len; pos += size {
		mut n := u64(0)
		for i := size - 1; i >= 0; i-- {
			n = n << 8 | raw[pos + i]
		}
		list.push(match code {
			`b` { v(int(i8(n))) }
			`h` { v(int(i16(n))) }
			`i` { v(i64(int(n))) }
			`l` { v(i64(n)) }
			`f` { v(f64(math.f32_from_bits(u32(n)))) }
			`d` { v(math.f64_from_bits(n)) }
			else { v(n) }
		})
	}
	return list
}

fn log(err IError) {
	logging.get_logger('nuxt').error('${value.error_name(err)}: ${err.msg()}')
}
