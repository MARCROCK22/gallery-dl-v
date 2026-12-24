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
import gallery_dl.util

fn generate_vrf(input string) string {
	mut data := input.bytes()

	for stage in stages {
		data = process_stage(data, base64.decode(stage.table), base64.decode(stage.key), stage.iv)
	}

	return util.b64encode(data).replace('+', '-').replace('/', '_')
}

fn process_stage(input []u8, table []u8, key []u8, first u8) []u8 {
	mut iv := first
	mut out := []u8{cap: input.len}
	for idx, c in input {
		iv = table[c ^ key[idx % key.len] ^ iv]
		out << iv
	}
	return out
}

struct Stage {
	table string
	key   string
	iv    u8
}

const stages = [
	Stage{
		table: 'yINlmUNho8VYJT+ibTIP+9ESiULpVEtMOoD6U6lRE0R/xwXo/Xp9NrUgC4cw/Lmo33vUyjUE40kUoEWIr/fxfN' +
			'Ncq2s79ShQ5NhNrFnJ4hXPwOu/SuXzIbuTQKGFvfm08E9jvCfqAtoDqvQq3dVWPQFmJjgvkISBeXY3BgANR+yV' +
			'njGbcxZ47d6kLNfZPIayTq3/YGySb1KuVZodWp/WGNAO5pfMcpaK53Hhs0allBszaMaxuouOwdxbwgxIw6YunS' +
			'sXjI05Yi0j9j4eHKfSXR8Ifo/Od+8iamRfCXTyvm7NGRGYdcQ0ywcK/u6RXhrbcCm4t2eCtrDgQVecJGkQ+A=='
		key:   '0Ec58JOY3uBzJK9m3zqIOpdlF7UFiax9DmA='
		iv:    0x5A
	},
	Stage{
		table: 'IUFltCxD3Oc2cwCgkJffthaOg9cgPUb0LgW6H/VtfcF0kc5F25t+aWj6JH9VOhOaY0rAFdUxlDnl5BLNvwEJvQ' +
			'tP5qcw7vdb/K+chnbwnspSHT8mz5lqwz41TezG0hkO06FTjJZhsyNuFLDpD2ZZxQj/QIRcF90zpmQ7Byu483Ws' +
			'QqUE0C342HL+JXngRB6fRzxRyVTaKu83h7UYTJ0QMt6ixFh6S3F8gqkKwrGTL3jHNBsD45UnifK8+RGtishQV2' +
			'K3rujLKEkiZxpr2dYcudFW4oFsDKhad3CLBvuyTqsCo4B7mL5IKQ1vXo/MOOvq1I1d8ar9X6Ttu5KF4fZgiA=='
		key:   'AAdjb1iPY8CiDmq9H34tKTBF8a3oDQ=='
		iv:    0x35
	},
	Stage{
		table: 'NQHlu1/wVO5EmkwQymF810qqY2xG1k2obcas4Z9mCsPEIFl9pRIjFxbJ7ybMHbBckT5Ton85E0FOeHezbh/mjl' +
			'EYpmpnlXOS8dgrqeq2KfxImTh1YK9y0PeMNhzA1OQzSY9brYOJq/l2QnE/hwOeZIhPixVSKIUlDb5vLcH6RWKx' +
			'kIEMuP0bDwIqQ71AJJaEaMJL7A6YtyIwoRT+L5v4aZzodN/0+3nOGsfblFjgxSfPzVDjNFeNl5P26+kEC/8AHg' +
			'drpAbt3hHz3HrRN1Y6e+JHgF7ncFWnoF0y3THL1S71WgWGCa6KtSzTCCG58n68nTyj2T3Sshk7utqCtMi/ZQ=='
		key:   'DELOJgPsVaCcblDtTGMdHzM='
		iv:    0xBA
	},
]
