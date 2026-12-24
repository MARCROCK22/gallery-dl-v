// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// VRF generation utils
//
// adapted from dazedcat19/FMD2
// https://github.com/dazedcat19/FMD2/blob/master/lua/modules/MangaFire.lua
module mangafire

import encoding.base64
import gallery_dl.text

fn generate_vrf(input string) string {
	mut data := text.quote(input).bytes()

	for r in rounds {
		data = transform(rc4(base64.decode(r.key), data), base64.decode(r.seed),
			base64.decode(r.prefix), r.schedule)
	}

	return base64.url_encode(data)
}

fn transform(input []u8, seed []u8, prefix []u8, schedule []Step) []u8 {
	mut out := []u8{cap: input.len + prefix.len}
	for idx, c in input {
		if idx < prefix.len {
			out << prefix[idx]
		}
		out << schedule[idx % 10].apply(c ^ seed[idx % 32])
	}
	return out
}

fn rc4(key []u8, input []u8) []u8 {
	mut j := 0
	mut s := []int{len: 256, init: index}
	for i in 0 .. 256 {
		j = (j + s[i] + int(key[i % key.len])) & 255
		s[i], s[j] = s[j], s[i]
	}

	mut out := []u8{cap: input.len}
	mut i := 0
	j = 0
	for c in input {
		i = (i + 1) & 255
		j = (j + s[i]) & 255
		s[i], s[j] = s[j], s[i]
		k := s[(s[i] + s[j]) & 255]
		out << u8(int(c) ^ k)
	}
	return out
}

enum Op {
	add
	sub
	xor
	rotl
	rotr
}

struct Step {
	op Op
	n  int
}

fn (s Step) apply(b u8) u8 {
	c := int(b)
	return u8(match s.op {
		.add { c + s.n }
		.sub { c - s.n + 256 }
		.xor { c ^ s.n }
		.rotl { (c << s.n) | (c >> (8 - s.n)) }
		.rotr { (c >> s.n) | (c << (8 - s.n)) }
	} & 255)
}

struct Round {
	key      string
	seed     string
	prefix   string
	schedule []Step
}

const rounds = [
	Round{
		key:      'FgxyJUQDPUGSzwbAq/ToWn4/e8jYzvabE+dLMb1XU1o='
		seed:     'yH6MXnMEcDVWO/9a6P9W92BAh1eRLVFxFlWTHUqQ474='
		prefix:   'l9PavRg='
		schedule: [Step{.sub, 223}, Step{.rotr, 4}, Step{.rotr, 4}, Step{.add, 234}, Step{.rotr, 7},
			Step{.rotr, 2}, Step{.rotr, 7}, Step{.sub, 223}, Step{.rotr, 7}, Step{.rotr, 6}]
	},
	Round{
		key:      'CQx3CLwswJAnM1VxOqX+y+f3eUns03ulxv8Z+0gUyik='
		seed:     'RK7y4dZ0azs9Uqz+bbFB46Bx2K9EHg74ndxknY9uknA='
		prefix:   'Ml2v7ag1Jg=='
		schedule: [Step{.add, 19}, Step{.rotr, 7}, Step{.add, 19}, Step{.rotr, 6}, Step{.add, 19},
			Step{.rotr, 1}, Step{.add, 19}, Step{.rotr, 6}, Step{.rotr, 7}, Step{.rotr, 4}]
	},
	Round{
		key:      'fAS+otFLkKsKAJzu3yU+rGOlbbFVq+u+LaS6+s1eCJs='
		seed:     'rqr9HeTQOg8TlFiIGZpJaxcvAaKHwMwrkqojJCpcvoc='
		prefix:   'i/Va0UxrbMo='
		schedule: [Step{.sub, 223}, Step{.rotr, 1}, Step{.add, 19}, Step{.sub, 223}, Step{.rotl, 2},
			Step{.sub, 223}, Step{.add, 19}, Step{.rotl, 1}, Step{.rotl, 2}, Step{.rotl, 1}]
	},
	Round{
		key:      'Oy45fQVK9kq9019+VysXVlz1F9S1YwYKgXyzGlZrijo='
		seed:     '/4GPpmZXYpn5RpkP7FC/dt8SXz7W30nUZTe8wb+3xmU='
		prefix:   'WFjKAHGEkQM='
		schedule: [Step{.add, 19}, Step{.rotl, 1}, Step{.rotl, 1}, Step{.rotr, 1}, Step{.add, 234},
			Step{.rotl, 1}, Step{.sub, 223}, Step{.rotl, 6}, Step{.rotl, 4}, Step{.rotl, 1}]
	},
	Round{
		key:      'aoDIdXezm2l3HrcnQdkPJTDT8+W6mcl2/02ewBHfPzg='
		seed:     'wsSGSBXKWA9q1oDJpjtJddVxH+evCfL5SO9HZnUDFU8='
		prefix:   '5Rr27rWd'
		schedule: [Step{.rotr, 1}, Step{.rotl, 1}, Step{.rotl, 6}, Step{.rotr, 1}, Step{.rotl, 2},
			Step{.rotr, 4}, Step{.rotl, 1}, Step{.rotl, 1}, Step{.sub, 223}, Step{.rotl, 2}]
	},
]
