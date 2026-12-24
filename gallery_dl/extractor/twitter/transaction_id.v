// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Adapted from iSarabjitDhiman/XClientTransaction
// https://github.com/iSarabjitDhiman/XClientTransaction

// References:
// https://antibot.blog/posts/1741552025433
// https://antibot.blog/posts/1741552092462
// https://antibot.blog/posts/1741552163416
module twitter

import crypto.sha256
import encoding.base64
import math
import gallery_dl.dt
import gallery_dl.expr
import gallery_dl.random
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Value, v }

// ClientTransaction makes the 'x-client-transaction-id' headers.
struct ClientTransaction {
	key_bytes     []u8
	animation_key string
}

// client_transaction_of is the ClientTransaction that value() has made a Value of.
fn client_transaction_of(state Value) !ClientTransaction {
	return ClientTransaction{
		key_bytes:     base64.decode(state.idx(0)!.str())
		animation_key: state.idx(1)!.str()
	}
}

// value is what the cache can keep.
fn (c ClientTransaction) value() Value {
	return v([base64.encode(c.key_bytes), c.animation_key])
}

fn new_client_transaction(mut x Twitter) !ClientTransaction {
	homepage := x.request('https://x.com/')!.text()

	key := extract_verification_key(homepage)
	if key == '' {
		x.log.error("Failed to extract 'twitter-site-verification' key")
	}

	ondemand_pos := homepage.index('"ondemand.s"') or { -1 }
	ondemand_key := text.rextr(homepage, ',', ':', pos: ondemand_pos)
	mut ondemand_s, end := text.extract(homepage, ondemand_key + ':"', '"', ondemand_pos)
	if end == ondemand_pos {
		ondemand_s = 'None'
	}

	indices := x.cache('utils.twitter_transaction_id._extract_indices-${ondemand_s}', fn [mut x, ondemand_s] () !Value {
		return extract_indices(ondemand_s, mut x)!
	},
		mem: false
	)!.arr().map(int(it.int()))
	if indices.len == 0 {
		x.log.error('Failed to extract KEY_BYTE indices')
	}

	frames := extract_frames(homepage)
	if frames.len == 0 {
		x.log.error('Failed to extract animation frame data')
	}

	key_bytes := a2b_base64(key)!
	return ClientTransaction{
		key_bytes:     key_bytes
		animation_key: calculate_animation_key(frames, indices, key_bytes)!
	}
}

fn extract_verification_key(homepage string) string {
	// without the name, upstream looks from the last character
	pos := homepage.index('name="twitter-site-verification"') or { int_max(homepage.len - 1, 0) }
	beg := homepage[..pos].last_index('<') or { return '' }
	end := text.index(homepage, '>', pos) or { homepage.len - 1 }
	return text.extr(homepage[beg..end], 'content="', '"')
}

fn extract_indices(ondemand_s string, mut x Twitter) !Value {
	url := 'https://abs.twimg.com/responsive-web/client-web/ondemand.s.${ondemand_s}a.js'
	page := x.request(url)!.text()
	pattern := re.re(r'\(\w\[(\d\d?)\],\s*16\)')
	return v(pattern.findall(page).map(v(it.int())))
}

fn extract_frames(homepage string) []string {
	return text.extract_iter(homepage, 'id="loading-x-anim-', '</svg>')
}

const total_time = 4096.0

// calculate_animation_key gets the index of the row and those of the key bytes in one list.
fn calculate_animation_key(frames []string, indices []int, key_bytes []u8) !string {
	row_index := at(indices, 0)!

	frame := at(frames, int(at(key_bytes, 5)! % 4))!
	array := generate_2d_array(frame)
	frame_row := at(array, int(at(key_bytes, row_index)! % 16))!

	mut frame_time := i64(1)
	for index in indices[1..] {
		frame_time *= i64(at(key_bytes, index)! % 16)
	}
	target_time := round_js(f64(frame_time) / 10) * 10 / total_time

	return animate(frame_row, target_time)!
}

fn generate_2d_array(frame string) [][]f64 {
	split := re.re(r'[^\d]+')
	paths := text.extr(frame, '</path><path d="', '"')#[9..]
	return paths.split('C').map(split.split(it).filter(it != '').map(it.f64()))
}

fn animate(frames []f64, target_time f64) !string {
	if frames.any(math.is_inf(it, 1)) {
		return value.new_error('OverflowError', 'int too large to convert to float')
	}
	mut curve := []f64{}
	for index, frame in frames#[7..] {
		curve << round2(scale(frame, is_odd(index), 1.0))!
	}
	cubic := cubic_value(curve, target_time)!

	mut result := ''
	for i in 0 .. 3 {
		color := interpolate_value(cubic, frames[i], frames[i + 3])
		result += i64(text.round_half_even(math.clamp(color, 0.0, 255.0))).hex()
	}

	rotation_b := math.floor(scale(frames[6], 60.0, 360.0))
	rotation := interpolate_value(cubic, 0.0, rotation_b)
	for num in rotation_matrix_2d(rotation) {
		result += float_to_hex(math.abs(round2(num)!))
	}
	result += '00'
	return result.replace('.', '').replace('-', '')
}

const transaction_keyword = 'obfiowerehiring'
const transaction_rndnum = u8(3)

fn (c ClientTransaction) generate_transaction_id(method string, path string) string {
	nowf := dt.time()
	nowi := i64(nowf)
	now := nowi - 1682924400
	bytes_time := [u8(now & 0xff), u8((now >> 8) & 0xff), u8((now >> 16) & 0xff),
		u8((now >> 24) & 0xff)]

	payload := '${method}!${path}!${now}${transaction_keyword}${c.animation_key}'
	bytes_hash := sha256.sum(payload.bytes())[..16]

	num := u8((random.randrange(0, 16) << 4) + i64((nowf - f64(nowi)) * 16.0))
	mut result := [u8(0)]
	result << c.key_bytes
	result << bytes_time
	result << bytes_hash
	result << transaction_rndnum
	return base64.encode(result.map(it ^ num)).trim_right('=')
}

// Cubic Curve

fn cubic_value(curve []f64, t f64) !f64 {
	if t <= 0.0 {
		val := if at(curve, 0)! > 0.0 {
			at(curve, 1)! / curve[0]
		} else if at(curve, 1)! == 0.0 && at(curve, 2)! > 0.0 {
			at(curve, 3)! / curve[2]
		} else {
			0.0
		}
		return val * t
	}

	at(curve, 2)!
	if t >= 1.0 {
		val := if curve[2] < 1.0 {
			(at(curve, 3)! - 1.0) / (curve[2] - 1.0)
		} else if curve[2] == 1.0 && curve[0] < 1.0 {
			(curve[1] - 1.0) / (curve[0] - 1.0)
		} else {
			0.0
		}
		return 1.0 + val * (t - 1.0)
	}

	at(curve, 3)!
	mut start := 0.0
	mut end := 1.0
	mut mid := 0.0
	for start < end {
		mid = (start + end) / 2.0
		est := cubic_calculate(curve[0], curve[2], mid)
		if math.abs(t - est) < 0.00001 {
			return cubic_calculate(curve[1], curve[3], mid)
		}
		if est < t {
			start = mid
		} else {
			end = mid
		}
	}
	return cubic_calculate(curve[1], curve[3], mid)
}

fn cubic_calculate(a f64, b f64, m f64) f64 {
	m1 := 1.0 - m
	return 3.0 * a * m1 * m1 * m + 3.0 * b * m1 * m * m + m * m * m
}

// Interpolation

fn interpolate_value(x f64, a f64, b f64) f64 {
	return a * (1.0 - x) + b * x
}

// Rotation

fn rotation_matrix_2d(deg f64) []f64 {
	rad := math.radians(deg)
	cos := math.cos(rad)
	sin := math.sin(rad)
	return [cos, -sin, sin, cos]
}

// Utilities

fn float_to_hex(numf f64) string {
	numi := i64(numf)
	mut fraction := numf - f64(numi)
	if fraction == 0 {
		return numi.hex()
	}

	mut result := numi.hex() + '.'
	for fraction > 0.0 {
		fraction *= 16.0
		integer := int(fraction)
		fraction -= f64(integer)
		result += integer.hex()
	}
	return result
}

fn is_odd(num int) f64 {
	return if num % 2 != 0 { -1.0 } else { 0.0 }
}

fn round_js(num f64) f64 {
	floor := math.floor(num)
	return if (num - floor) < 0.5 { floor } else { math.ceil(num) }
}

fn scale(val f64, value_min f64, value_max f64) f64 {
	return val * (value_max - value_min) / 255.0 + value_min
}

// round2 is Python's round(num, 2).
fn round2(num f64) !f64 {
	return expr.round_float(num, 2)!
}

// at is Python's a[i], for an index that is not negative.
fn at[T](a []T, i int) !T {
	if i >= a.len {
		return value.new_error('IndexError', 'list index out of range')
	}
	return a[i]
}

const base64_digits = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'

// a2b_base64 is binascii.a2b_base64(s): it skips everything that is not a digit, also a '=' that
// ends nothing.
fn a2b_base64(s string) ![]u8 {
	mut out := []u8{}
	mut digits := 0
	mut pads := 0
	mut left := u32(0)
	for ch in s {
		quad := digits % 4
		if ch == `=` {
			if quad >= 2 {
				pads++
				if quad + pads >= 4 {
					return out
				}
			}
			continue
		}
		digit := base64_digits.index_u8(ch)
		if digit < 0 {
			continue
		}
		pads = 0
		digits++
		left = (left << 6) | u32(digit)
		if quad > 0 {
			out << u8(left >> (6 - 2 * quad))
		}
	}
	if digits % 4 == 1 {
		return value.new_error('Error', 'Invalid base64-encoded string: number of data characters (${digits}) cannot be 1 more than a multiple of 4')
	}
	if digits % 4 != 0 {
		return value.new_error('Error', 'Incorrect padding')
	}
	return out
}
