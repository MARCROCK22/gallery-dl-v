module expr

import gallery_dl.value { Value, new_error, stop_iteration, v }

// Python's itertools, functools and operator modules.

const itertools_functions = ['accumulate', 'combinations', 'combinations_with_replacement', 'compress',
	'count', 'cycle', 'dropwhile', 'filterfalse', 'groupby', 'islice', 'pairwise', 'permutations',
	'product', 'repeat', 'starmap', 'takewhile', 'tee', 'zip_longest']

// max_repeat is the longest list that a number of repetitions makes.
const max_repeat = 10_000_000

fn itertools_attr(name string) ?Value {
	if name == 'chain' {
		return type_object('itertools.chain')
	}
	if name !in itertools_functions {
		return none
	}
	return func(name, fn [name] (args []Value, kw Value) !Value {
		return itertools_call(name, args, kw)!
	})
}

fn itertools_call(name string, args []Value, kw Value) !Value {
	full := 'itertools.${name}'
	match name {
		'accumulate' {
			a := bind(name, ['iterable', 'func?', '*initial?'], args, kw)!
			it := iterate(a[0])!
			f := if given(a[1]) { a[1] } else { none_ }
			mut state := &Box{}
			if given(a[2]) && !a[2].is_none() {
				state.list << a[2]
			}
			return value.iterator(full, fn [it, f, mut state] () !Value {
				if state.list.len > 0 {
					state.x = state.list.pop()
					state.n = 1
					return state.x
				}
				x := it.next()!
				state.x = if state.n == 0 {
					x
				} else if f.is_none() {
					binary('+', state.x, x)!
				} else {
					call_function(f, [state.x, x], none_) or { return propagate(err) }
				}
				state.n = 1
				return state.x
			})
		}
		'combinations', 'combinations_with_replacement', 'permutations' {
			a := bind(name, if name == 'permutations' {
				['iterable', 'r?']
			} else {
				['iterable', 'r']
			}, args, kw)!
			pool := a[0].iter()!
			mut r := pool.len
			if given(a[1]) && !(a[1].is_none() && name == 'permutations') {
				if name == 'permutations' && !a[1].is_int() {
					return type_error('Expected int as r')
				}
				r = int(int_arg(a[1])!)
			}
			if r < 0 {
				return value_error('r must be non-negative')
			}
			return selections(full, pool, r, name)
		}
		'product' {
			repeats := bind(name, ['*repeat?'], [], kw)![0]
			n := if given(repeats) { int(int_arg(repeats)!) } else { 1 }
			if n < 0 {
				return value_error('repeat argument cannot be negative')
			}
			if args.len > 0 && n > max_repeat / args.len {
				return new_error('MemoryError', '')
			}
			mut pools := [][]Value{}
			for x in args {
				pools << x.iter()!
			}
			mut all := [][]Value{}
			for _ in 0 .. n {
				all << pools
			}
			return products(full, all)
		}
		'compress' {
			a := bind(name, ['data', 'selectors'], args, kw)!
			data := iterate(a[0])!
			selectors := iterate(a[1])!
			return value.iterator(full, fn [data, selectors] () !Value {
				for {
					x := data.next()!
					if selectors.next()!.truthy() {
						return x
					}
				}
				return stop_iteration()
			})
		}
		'count' {
			a := bind(name, ['start?', 'step?'], args, kw)!
			step := if given(a[1]) { a[1] } else { v(1) }
			mut state := &Box{
				x: if given(a[0]) { a[0] } else { v(0) }
			}
			return value.iterator(full, fn [step, mut state] () !Value {
				x := state.x
				state.x = binary('+', x, step)!
				return x
			})
		}
		'cycle' {
			it := iterate(bind(name, ['/iterable'], args, kw)![0])!
			mut state := &Box{}
			return value.iterator(full, fn [it, mut state] () !Value {
				if !state.done {
					x, ok := next_value(it)!
					if ok {
						state.list << x
						return x
					}
					state.done = true
				}
				if state.list.len == 0 {
					return stop_iteration()
				}
				state.n++
				return state.list[(state.n - 1) % state.list.len]
			})
		}
		'takewhile', 'dropwhile' {
			a := bind(name, ['/predicate', '/iterable'], args, kw)!
			f := a[0]
			it := iterate(a[1])!
			is_take := name == 'takewhile'
			mut state := &Box{}
			return value.iterator(full, fn [f, it, is_take, mut state] () !Value {
				if is_take && state.done {
					return stop_iteration()
				}
				for {
					x := it.next()!
					if !state.done {
						ok := call_function(f, [x], none_) or { return propagate(err) }.truthy()
						if !ok {
							state.done = true
						}
						if ok != is_take {
							if is_take {
								return stop_iteration()
							}
							continue
						}
					}
					return x
				}
				return stop_iteration()
			})
		}
		'filterfalse' {
			a := bind(name, ['/function', '/iterable'], args, kw)!
			return filter_values(full, a[0], iterate(a[1])!, false)
		}
		'groupby' {
			a := bind(name, ['iterable', 'key?'], args, kw)!
			mut groups := []Value{}
			mut last := none_
			for x in a[0].iter()! {
				key := if given(a[1]) && !a[1].is_none() {
					call_function(a[1], [x], none_)!
				} else {
					x
				}
				if groups.len == 0 || key != last {
					groups << value.tuple([key, value.new_list()])
					last = key
				}
				groups.last().arr()[1].push(x)
			}
			return iter_list(full, groups.map(value.tuple([it.arr()[0],
				iter_list('itertools._grouper', it.arr()[1].arr())])))
		}
		'islice' {
			a := bind(name, ['/iterable', '/start', '/stop?', '/step?'], args, kw)!
			it := iterate(a[0])!
			mut limits := []i64{}
			for i, x in [if given(a[2]) { a[1] } else { none_ }, if given(a[2]) {
				a[2]
			} else {
				a[1]
			}, a[3]] {
				limits << if !given(x) || x.is_none() {
					[i64(0), max_i64, 1][i]
				} else if x.is_int() && x.kind != .bigint {
					x.num
				} else {
					i64(-1)
				}
				// -1 is what is not a number
				if i == 1 && limits[1] == -1 {
					return value_error('Stop argument for islice() must be None or an integer: 0 <= x <= sys.maxsize.')
				}
			}
			if limits[0] < 0 || limits[1] < 0 {
				return value_error('Indices for islice() must be None or an integer: 0 <= x <= sys.maxsize.')
			}
			if limits[2] < 1 {
				return value_error('Step for islice() must be a positive integer or None.')
			}
			mut at := &Counter{}
			mut next := &Counter{
				n: limits[0]
			}
			return value.iterator(full, fn [it, limits, mut at, mut next] () !Value {
				for next.n < limits[1] {
					x := it.next()!
					at.n++
					if at.n > next.n {
						next.n += limits[2]
						return x
					}
				}
				return stop_iteration()
			})
		}
		'pairwise' {
			it := iterate(bind(name, ['/iterable'], args, kw)![0])!
			mut state := &Box{}
			return value.iterator(full, fn [it, mut state] () !Value {
				if !state.done {
					state.x = it.next()!
					state.done = true
				}
				x := state.x
				state.x = it.next()!
				return value.tuple([x, state.x])
			})
		}
		'repeat' {
			a := bind(name, ['object', 'times?'], args, kw)!
			x := a[0]
			mut left := &Counter{
				n: if given(a[1]) { int_arg(a[1])! } else { -1 }
			}
			endless := !given(a[1])
			return value.iterator(full, fn [x, endless, mut left] () !Value {
				if endless {
					return x
				}
				if left.n <= 0 {
					return stop_iteration()
				}
				left.n--
				return x
			})
		}
		'starmap' {
			a := bind(name, ['/function', '/iterable'], args, kw)!
			f := a[0]
			it := iterate(a[1])!
			return value.iterator(full, fn [f, it] () !Value {
				x := it.next()!
				return call_function(f, x.iter()!, none_) or { return propagate(err) }
			})
		}
		'tee' {
			a := bind(name, ['/iterable', '/n?'], args, kw)!
			items := a[0].iter()!
			n := if given(a[1]) { int_arg(a[1])! } else { 2 }
			if n < 0 {
				return value_error('n must be >= 0')
			}
			if n > max_repeat {
				return new_error('MemoryError', '')
			}
			return value.tuple([]Value{len: int(n), init: iter_list('itertools._tee', items)})
		}
		else {
			// zip_longest
			fill := bind(name, ['*fillvalue?'], [], kw)![0]
			filler := if given(fill) { fill } else { none_ }
			mut lists := [][]Value{}
			mut longest := 0
			for x in args {
				list := x.iter()!
				lists << list
				longest = if list.len > longest { list.len } else { longest }
			}
			mut rows := []Value{cap: longest}
			for i in 0 .. longest {
				mut row := []Value{cap: lists.len}
				for list in lists {
					row << if i < list.len { list[i] } else { filler }
				}
				rows << value.tuple(row)
			}
			return iter_list(full, rows)
		}
	}
}

@[heap]
struct Indices {
mut:
	i       []int
	started bool
	done    bool
}

fn pick(pool []Value, i []int) Value {
	return value.tuple(i.map(pool[it]))
}

// selections goes through the combinations or the permutations of r elements.
fn selections(full string, pool []Value, r int, name string) Value {
	mut state := &Indices{
		i:    []int{len: r, init: if name == 'combinations_with_replacement' { 0 } else { index }}
		done: if name == 'combinations_with_replacement' {
			pool.len == 0 && r > 0
		} else {
			r > pool.len
		}
	}
	return value.iterator(full, fn [pool, r, name, mut state] () !Value {
		if state.done {
			return stop_iteration()
		}
		if !state.started {
			state.started = true
			return pick(pool, state.i)
		}
		n := pool.len
		for j := r - 1; j >= 0; j-- {
			if name == 'permutations' {
				// the next element that the ones before do not have
				mut next := state.i[j] + 1
				for next < n && next in state.i[..j] {
					next++
				}
				if next == n {
					continue
				}
				state.i[j] = next
				for k in j + 1 .. r {
					mut first := 0
					for state.i[..k].contains(first) {
						first++
					}
					state.i[k] = first
				}
				return pick(pool, state.i)
			}
			with_replacement := name == 'combinations_with_replacement'
			if state.i[j] < if with_replacement { n - 1 } else { n - r + j } {
				state.i[j]++
				for k in j + 1 .. r {
					state.i[k] = state.i[k - 1] + if with_replacement { 0 } else { 1 }
				}
				return pick(pool, state.i)
			}
		}
		state.done = true
		return stop_iteration()
	})
}

fn products(full string, pools [][]Value) Value {
	mut state := &Indices{
		i:    []int{len: pools.len}
		done: pools.any(it.len == 0)
	}
	return value.iterator(full, fn [pools, mut state] () !Value {
		if state.done {
			return stop_iteration()
		}
		if state.started {
			mut j := pools.len - 1
			for j >= 0 {
				state.i[j]++
				if state.i[j] < pools[j].len {
					break
				}
				state.i[j] = 0
				j--
			}
			if j < 0 {
				state.done = true
				return stop_iteration()
			}
		}
		state.started = true
		mut row := []Value{cap: pools.len}
		for i, pool in pools {
			row << pool[state.i[i]]
		}
		return value.tuple(row)
	})
}

// --------------------------------------------------------------------
// functools

fn functools_attr(name string) ?Value {
	return match name {
		'reduce' {
			function(name, ['/function', '/iterable', '/initial?'], fn (a []Value) !Value {
				items := a[1].iter()!
				if items.len == 0 && !given(a[2]) {
					return type_error('reduce() of empty iterable with no initial value')
				}
				mut x := if given(a[2]) { a[2] } else { items[0] }
				for e in if given(a[2]) { items } else { items[1..] } {
					x = call_function(a[0], [x, e], none_)!
				}
				return x
			})
		}
		'partial' {
			func(name, fn (args []Value, kw Value) !Value {
				if args.len == 0 {
					return type_error("type 'partial' takes at least one argument")
				}
				if args[0].kind !in [.func, .native, .custom_none] {
					return type_error('the first argument must be callable')
				}
				return native(&Partial{
					Plain: value.Plain{
						type_: 'functools.partial'
					}
					f:     args[0]
					args:  args[1..].clone()
					kw:    kw
				})
			})
		}
		'cmp_to_key' {
			function(name, ['mycmp'], fn (a []Value) !Value {
				f := a[0]
				return function('K', ['obj'], fn [f] (a []Value) !Value {
					return native(&CmpKey{
						Plain: value.Plain{
							type_: 'functools.KeyWrapper'
						}
						f:     f
						x:     a[0]
					})
				})
			})
		}
		'cache', 'lru_cache' {
			// an expression cannot tell whether the result was computed again
			func(name, fn [name] (args []Value, kw Value) !Value {
				if args.len == 1 && args[0].kind in [.func, .native] {
					return args[0]
				}
				return function(name, ['/function'], fn (a []Value) !Value {
					return a[0]
				})
			})
		}
		else {
			none
		}
	}
}

struct Partial {
	value.Plain
	f    Value
	args []Value
	kw   Value
}

fn (p Partial) call(args []Value, kwargs Value) !Value {
	mut all := p.args.clone()
	all << args
	return call_function(p.f, all, p.kw.merge(kwargs))!
}

fn (p Partial) repr() string {
	mut parts := [p.f.repr()]
	parts << p.args.map(it.repr())
	for name, x in p.kw.items() {
		parts << '${name}=${x.repr()}'
	}
	return 'functools.partial(' + parts.join(', ') + ')'
}

fn (p Partial) attr(name string) ?Value {
	return match name {
		'func' { p.f }
		'args' { value.tuple(p.args) }
		'keywords' { p.kw }
		else { none }
	}
}

// CmpKey is what the function of functools.cmp_to_key() makes.
struct CmpKey {
	value.Plain
	f Value
	x Value
}

fn (k CmpKey) compare(o Value) ?int {
	n := o.as_native()?
	if n is CmpKey {
		r := call_function(k.f, [k.x, n.x], none_) or { return none }
		return if compare('<', r, v(0)) or { return none } {
			-1
		} else if r.truthy() {
			1
		} else {
			0
		}
	}
	return none
}

fn (k CmpKey) equals(o Value) bool {
	return (k.compare(o) or { 1 }) == 0
}

// --------------------------------------------------------------------
// operator

const operator_binary = {
	'add':      '+'
	'concat':   '+'
	'and_':     '&'
	'floordiv': '//'
	'lshift':   '<<'
	'matmul':   '@'
	'mod':      '%'
	'mul':      '*'
	'or_':      '|'
	'pow':      '**'
	'rshift':   '>>'
	'sub':      '-'
	'truediv':  '/'
	'xor':      '^'
}

const operator_compare = {
	'eq':     '=='
	'ge':     '>='
	'gt':     '>'
	'is_':    'is'
	'is_not': 'is not'
	'le':     '<='
	'lt':     '<'
	'ne':     '!='
}

const operator_unary = {
	'inv':    '~'
	'invert': '~'
	'neg':    '-'
	'pos':    '+'
}

fn operator_attr(name string) ?Value {
	if op := operator_binary[name] {
		return function(name, ['/a', '/b'], fn [op] (a []Value) !Value {
			return binary(op, a[0], a[1])!
		})
	}
	if op := operator_compare[name] {
		return function(name, ['/a', '/b'], fn [op] (a []Value) !Value {
			return v(compare(op, a[0], a[1])!)
		})
	}
	if op := operator_unary[name] {
		return function(name, ['/a'], fn [op] (a []Value) !Value {
			return unary(op, a[0])!
		})
	}
	return match name {
		'abs' {
			builtin('abs')
		}
		'not_', 'truth' {
			function(name, ['/a'], fn [name] (a []Value) !Value {
				return v(a[0].truthy() == (name == 'truth'))
			})
		}
		'index' {
			function(name, ['/a'], fn (a []Value) !Value {
				return index_of(a[0])!
			})
		}
		'contains' {
			function(name, ['/a', '/b'], fn (a []Value) !Value {
				return v(contains(a[0], a[1])!)
			})
		}
		'getitem' {
			function(name, ['/a', '/b'], fn (a []Value) !Value {
				return getitem(a[0], a[1])!
			})
		}
		'setitem' {
			function(name, ['/a', '/b', '/c'], fn (a []Value) !Value {
				setitem(a[0], a[1], a[2])!
				return none_
			})
		}
		'countOf' {
			function(name, ['/a', '/b'], fn (a []Value) !Value {
				b := a[1]
				return v(a[0].iter()!.filter(it == b).len)
			})
		}
		'indexOf' {
			function(name, ['/a', '/b'], fn (a []Value) !Value {
				for i, e in a[0].iter()! {
					if e == a[1] {
						return v(i)
					}
				}
				return value_error('sequence.index(x): x not in sequence')
			})
		}
		'itemgetter', 'attrgetter', 'methodcaller' {
			func(name, fn [name] (args []Value, kw Value) !Value {
				if args.len == 0 {
					return type_error(if name == 'methodcaller' {
						'methodcaller needs at least one argument, the method name'
					} else {
						'${name} expected 1 argument, got 0'
					})
				}
				if name != 'itemgetter' && !args[0].is_str() {
					return type_error(if name == 'attrgetter' {
						'attribute name must be a string'
					} else {
						'method name must be a string'
					})
				}
				return native(&Getter{
					Plain: value.Plain{
						type_: 'operator.' + name
					}
					name:  name
					args:  args
					kw:    kw
				})
			})
		}
		else {
			none
		}
	}
}

// Getter is what itemgetter(), attrgetter() and methodcaller() make.
struct Getter {
	value.Plain
	name string
	args []Value
	kw   Value
}

fn (g Getter) repr() string {
	return 'operator.${g.name}(' + g.args.map(it.repr()).join(', ') + ')'
}

fn (g Getter) call(args []Value, kwargs Value) !Value {
	x := bind(g.name, ['/obj'], args, kwargs)![0]
	if g.name == 'methodcaller' {
		return call_function(getattr(x, g.args[0].s)!, g.args[1..], g.kw)!
	}
	mut out := []Value{}
	for arg in g.args {
		if g.name == 'itemgetter' {
			out << getitem(x, arg)!
			continue
		}
		mut y := x
		for name in arg.str().split('.') {
			y = getattr(y, name)!
		}
		out << y
	}
	return if out.len == 1 { out[0] } else { value.tuple(out) }
}
