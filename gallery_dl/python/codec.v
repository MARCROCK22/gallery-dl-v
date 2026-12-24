module python

import encoding.hex
import gallery_dl.value { Value, new_error, v }

// Codec reads and writes the values of one request. What is not JSON is a list that begins with a
// name for its type; class Codec in server.py lists them.
struct Codec {
mut:
	containers []Value // lists, dicts and sets, which both sides number in the same order
	numbers    map[voidptr]int
	objects    []Value // what only this side can do something with: functions, ...
}

fn tagged(tag string, items ...Value) Value {
	mut a := [v(tag)]
	a << items
	return value.list(a)
}

fn (mut c Codec) encode(x Value) Value {
	match x.kind {
		.null, .boolean, .integer, .bigint, .float, .text {
			return x
		}
		.custom_none {
			return tagged('none')
		}
		.bytes {
			return tagged('b', v(x.s.bytes().hex()))
		}
		.list, .dict, .set {
			if x.is_frozenset() {
				return tagged('f', ...c.encode_all(x.iter() or { [] }))
			}
			if n := c.numbers[x.ref] {
				return tagged('@', v(n))
			}
			c.numbers[x.ref] = c.containers.len
			c.containers << x
			if x.kind != .dict {
				return tagged(if x.kind == .list { 'l' } else { 's' }, ...c.encode_all(x.iter() or {
					[]
				}))
			}
			mut items := []Value{}
			vals := x.values()
			for i, key in x.key_values() {
				items << key
				items << vals[i]
			}
			return tagged('d', ...c.encode_all(items))
		}
		.tuple {
			names := x.field_names()
			if names.len > 0 {
				mut items := [v(x.type_name()), v(names)]
				items << c.encode_all(x.arr())
				return tagged('n', ...items)
			}
			return tagged('t', ...c.encode_all(x.arr()))
		}
		.datetime {
			d := x.datetime()
			if d.invalid {
				return tagged('dt')
			}
			offset := if n := d.offset { v(n) } else { value.none_ }
			return tagged('dt', v(d.year), v(d.month), v(d.day), v(d.hour), v(d.minute),
				v(d.second), v(d.microsecond), offset)
		}
		.timedelta {
			days, seconds, micros := x.timedelta().parts()
			return tagged('td', v(days), v(seconds), v(micros))
		}
		.native {
			n := x.as_native() or { value.Plain{} }
			if n is Remote {
				return tagged('o', v(n.number))
			}
		}
		.func, .iterator, .object {}
	}

	c.objects << x
	return tagged('v', v(c.objects.len - 1), v(x.repr()))
}

fn (mut c Codec) encode_all(items []Value) []Value {
	mut out := []Value{cap: items.len}
	for x in items {
		out << c.encode(x)
	}
	return out
}

fn (mut c Codec) decode(x Value) !Value {
	if !x.is_list() {
		return x
	}
	a := x.arr()
	tag := a[0].s
	match tag {
		'@' {
			return c.containers[int(a[1].int())]
		}
		'l', 'd', 's' {
			res := match tag {
				'l' { value.new_list() }
				'd' { value.new_dict() }
				else { value.new_set([])! }
			}

			c.containers << res
			c.fill(res, a[1..])!
			return res
		}
		't' {
			return value.tuple(c.decode_all(a[1..])!)
		}
		'f' {
			return value.new_frozenset(c.decode_all(a[1..])!)!
		}
		'n' {
			return value.named_tuple(a[1].s, a[2].strings(), c.decode_all(a[3..])!)
		}
		'b' {
			return value.bytes(hex.decode(a[1].s)!)
		}
		'none' {
			return value.custom_none
		}
		'dt' {
			if a.len == 1 {
				return v(value.invalid_datetime)
			}
			n := a.map(int(it.int()))
			d := value.new_datetime(n[1], n[2], n[3], n[4], n[5], n[6], n[7])!
			if a[8].is_none() {
				return v(d)
			}
			return v(value.DateTime{
				...d
				offset: n[8]
			})
		}
		'td' {
			return v(value.TimeDelta{
				micros: (a[1].int() * 86400 + a[2].int()) * 1000000 + a[3].int()
			})
		}
		'o' {
			return remote(int(a[1].int()), a[2].s)
		}
		'i' {
			it := remote(int(a[1].int()), a[2].s)
			return value.iterator(a[2].s, fn [it] () !Value {
				return ask('next', it) or {
					return if value.error_name(err) == 'StopIteration' {
						value.stop_iteration()
					} else {
						err
					}
				}
			})
		}
		'v' {
			// one that an earlier call has left behind is gone
			return c.objects[int(a[1].int())] or { value.none_ }
		}
		else {
			return new_error('ValueError', "unknown type '${tag}'")
		}
	}
}

fn (mut c Codec) decode_all(items []Value) ![]Value {
	mut out := []Value{cap: items.len}
	for x in items {
		out << c.decode(x)!
	}
	return out
}

// fill puts items into an empty list, dict or set.
fn (mut c Codec) fill(x Value, items []Value) ! {
	vals := c.decode_all(items)!
	match x.kind {
		.list {
			for e in vals {
				x.push(e)
			}
		}
		.dict {
			for i := 0; i + 1 < vals.len; i += 2 {
				x.set_key(vals[i], vals[i + 1])!
			}
		}
		else {
			for e in vals {
				x.add(e)!
			}
		}
	}
}

// apply does what a function has done to its arguments: `changes` are the numbers of lists, dicts
// and sets, and what they have in them now.
fn (mut c Codec) apply(changes []Value) ! {
	for i := 0; i + 1 < changes.len; i += 2 {
		x := c.containers[int(changes[i].int())]
		x.clear()
		c.fill(x, changes[i + 1].arr()[1..])!
	}
}
