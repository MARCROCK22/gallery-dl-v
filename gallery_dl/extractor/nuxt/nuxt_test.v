// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.
module nuxt

import gallery_dl.logging
import gallery_dl.value { Value, new_list, v }

fn json(s string) !Value {
	return value.json_loads(s)!
}

fn test_resolve() {
	for input, expected in {
		'[-42]':                                  '-42'
		'["foo!!!"]':                             "'foo!!!'"
		'[{"foo": 1, "x-y": 2}, "bar", "z"]':     "{'x-y': 'z', 'foo': 'bar'}"
		'[[1, 2, 3], "a", "b", "c"]':             "['a', 'b', 'c']"
		'[[]]':                                   '[]'
		'[[-2, 1, -2], "b"]':                     "[None, 'b', None]"
		'[[1, 1], "astring"]':                    "['astring', 'astring']"
		'[[1, 1], null]':                         '[None, None]'
		'[[1, 1], {}]':                           '[{}, {}]'
		'[{}]':                                   '{}'
		'[["null"]]':                             '{}'
		'[["Object", 42]]':                       '42'
		'[["Object", "var"]]':                    "'var'"
		'[["RegExp", "regexp", "gim"]]':          "re.compile('regexp')"
		'[["Date", "2001-09-09T01:46:40.000Z"]]': 'datetime.datetime(2001, 9, 9, 1, 46, 40)'
		'[["Set", 1, 2, 3], 1, 2, 3]':            '[1, 2, 3]'
		'[["Map", 1, 2], "a", "b"]':              "[['a', 'b']]"
		'[["BigInt", "1"]]':                      '1'
		'[["Uint8Array", "AQID"]]':               '[1, 2, 3]'
		'[["ArrayBuffer", "AQID"]]':              '[1, 2, 3]'
		'[true]':                                 'True'
		'[["Object", false]]':                    'False'
		'[null]':                                 'None'
		'[[-1, -3, -4, -5, -6]]':                 '[None, nan, inf, -inf, -0.0]'
		'[["Uint16Array", "AQIDBA=="]]':          '[513, 1027]'
		'[["Int8Array", "/w=="]]':                '[-1]'
		'[["Float32Array", "AACAPw=="]]':         '[1.0]'
		'[["Ref", 1], "x"]':                      "'x'"
		'[["ShallowReactive", 1], {"a": 2}, 3]':  "{'a': 3}"
		'[["EmptyRef", 1], "[1,2]"]':             '[1, 2]'
		'[["NuxtError", 1], {"a": 2}, "z"]':      "{'a': 'z'}"
	} {
		assert resolve(json(input)!)!.repr() == expected, input
	}
}

fn test_errors() {
	messages := new_list()
	mut root := logging.root()
	root.add_handler(&logging.Handler{
		format: fn (r &logging.Record) !string {
			return '${r.name} ${r.levelname} ${r.message}'
		}
		write:  fn [messages] (line string) ! {
			messages.push(line)
		}
	})
	for input, expected in {
		'""':                                               ['None',
			'nuxt error IndexError: string index out of range']
		'42':                                               ['None',
			"nuxt error TypeError: 'int' object is not subscriptable"]
		'true':                                             ['None',
			"nuxt error TypeError: 'bool' object is not subscriptable"]
		'null':                                             ['None',
			"nuxt error TypeError: 'NoneType' object is not subscriptable"]
		'{}':                                               ['None', 'nuxt error KeyError: 0']
		'[]':                                               ['None',
			'nuxt error IndexError: list index out of range']
		'[[1, 2, 3, 4, 5, 6, 7, -7], 1, 2, 3, 4, 5, 6, 7]': [
			'[1, 2, 3, 4, 5, 6, 7, None]',
			'nuxt error IndexError: invalid index: -7',
		]
		'[["EmptyShallowRef", 1], "_"]':                    ['None',
			"nuxt error TypeError: failed to parse 1 as 'EmptyShallowRef': JSONDecodeError: Expecting value: line 1 column 1 (char 0)"]
		'[["Foo", 1], "x"]':                                ['None',
			"nuxt error TypeError: invalid type at 0: 'Foo'"]
		'[{"a": 5}]':                                       ['{}',
			'nuxt error IndexError: list index out of range']
	} {
		assert resolve(json(input)!)!.repr() == expected[0], input
		assert messages.arr() == [v(expected[1])], input
		messages.pop_idx(0)!
	}
}

fn test_cyclical() {
	mut x := resolve(json('[["Map", 1, 0], "self"]')!)!
	assert x.idx(0)!.idx(0)! == v('self')
	assert x.idx(0)!.idx(1)!.same(x)

	x = resolve(json('[["Set", 0, 1], 42]')!)!
	assert x.idx(1)! == v(42)
	assert x.idx(0)!.same(x)

	x = resolve(json('[[0]]')!)!
	assert x.idx(0)!.same(x)

	x = resolve(json('[{"self": 0}]')!)!
	assert x.get('self').same(x)

	x = resolve(json('[["null", "self", 0]]')!)!
	assert x.get('self').same(x)

	x = resolve(json('[[1, 2], {"second": 2}, {"first": 1}]')!)!
	assert x.idx(0)!.same(x.idx(1)!.get('first'))
	assert x.idx(1)!.same(x.idx(0)!.get('second'))
}
