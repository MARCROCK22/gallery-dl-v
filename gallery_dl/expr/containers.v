module expr

import gallery_dl.value { Value, new_error, stop_iteration, v }

// The methods of lists, tuples, dicts and sets.

// sequence_index is the index() method of a list or tuple.
fn sequence_index(x Value, fname string, args []Value, kw Value) !Value {
	a := bind(fname, ['/value', '/start?', '/stop?'], args, kw)!
	items := x.arr()
	start := if given(a[1]) { slice_index(a[1], items.len, 0, 0, items.len)! } else { 0 }
	stop := if given(a[2]) { slice_index(a[2], items.len, 0, 0, items.len)! } else { items.len }
	for i in start .. stop {
		if items[i] == a[0] || is_same(items[i], a[0]) {
			return v(i)
		}
	}
	return value_error(if x.is_list() {
		'${a[0].repr()} is not in list'
	} else {
		'tuple.index(x): x not in tuple'
	})
}

fn list_method(x Value, name string, args []Value, kw Value) !Value {
	full := 'list.${name}'
	match name {
		'append' {
			x.push(bind(full, ['/object'], args, kw)![0])
		}
		'extend' {
			x.extend(value.list(bind(full, ['/iterable'], args, kw)![0].iter()!))
		}
		'insert' {
			a := bind(full, ['/index', '/object'], args, kw)!
			x.insert(int(int_arg(a[0])!), a[1])
		}
		'pop' {
			a := bind(full, ['/index?'], args, kw)!
			i := if given(a[0]) { int(int_arg(a[0])!) } else { -1 }
			n := x.len()
			if n == 0 {
				return new_error('IndexError', 'pop from empty list')
			}
			if i >= n || i < -n {
				return new_error('IndexError', 'pop index out of range')
			}
			return x.pop_idx(i)!
		}
		'remove' {
			a := bind(full, ['/value'], args, kw)!
			for i, e in x.arr() {
				if e == a[0] || is_same(e, a[0]) {
					x.pop_idx(i)!
					return none_
				}
			}
			return value_error('list.remove(x): x not in list')
		}
		'reverse' {
			bind(full, [], args, kw)!
			x.reverse()
		}
		'clear' {
			bind(full, [], args, kw)!
			x.clear()
		}
		'copy' {
			bind(full, [], args, kw)!
			return x.copy()
		}
		'sort' {
			a := bind(full, ['*key?', '*reverse?'], args, kw)!
			sorted := sort_values(x.arr(), a[0], given(a[1]) && a[1].truthy())!
			x.clear()
			x.extend(value.list(sorted))
		}
		'count' {
			a := bind(full, ['/value'], args, kw)!
			return v(x.arr().filter(it == a[0] || is_same(it, a[0])).len)
		}
		else {
			return sequence_index(x, full, args, kw)!
		}
	}

	return none_
}

fn tuple_method(x Value, name string, args []Value, kw Value) !Value {
	match name {
		'count' {
			a := bind('tuple.count', ['/value'], args, kw)!
			return v(x.arr().filter(it == a[0] || is_same(it, a[0])).len)
		}
		'index' {
			return sequence_index(x, 'tuple.index', args, kw)!
		}
		'_asdict' {
			d := value.new_dict()
			for i, field in x.field_names() {
				d.set(field, x.idx(i)!)
			}
			return d
		}
		else {
			mut items := x.arr().clone()
			for field, e in kw.items() {
				i := x.field_names().index(field)
				if i < 0 {
					return value_error('Got unexpected field names: [${value.str_repr(field)}]')
				}
				items[i] = e
			}
			return value.named_tuple(x.type_name(), x.field_names(), items)
		}
	}
}

// fill_dict is dict.update(x): from another dict, or from pairs.
fn fill_dict(d Value, x Value) ! {
	if x.is_dict() {
		d.update(x)
		return
	}
	for i, pair in x.iter()! {
		items := pair.iter() or {
			return type_error('cannot convert dictionary update sequence element #${i} to a sequence')
		}
		if items.len != 2 {
			return value_error('dictionary update sequence element #${i} has length ${items.len}; 2 is required')
		}
		d.set_key(items[0], items[1])!
	}
}

fn dict_fromkeys(name string, args []Value, kw Value) !Value {
	a := bind('fromkeys', ['/iterable', '/value?'], args, kw)!
	d := construct(name, [], value.new_dict())!
	for key in a[0].iter()! {
		d.set_key(key, if given(a[1]) { a[1] } else { none_ })!
	}
	return d
}

fn dict_method(x Value, name string, args []Value, kw Value) !Value {
	full := 'dict.${name}'
	is_counter := x.type_name() == 'Counter'
	match name {
		'clear' {
			bind(full, [], args, kw)!
			x.clear()
		}
		'copy' {
			bind(full, [], args, kw)!
			return x.copy()
		}
		'fromkeys' {
			return dict_fromkeys('dict', args, kw)!
		}
		'get' {
			a := bind(full, ['/key', '/default?'], args, kw)!
			return x.items()[a[0].hash_key()!] or {
				if given(a[1]) {
					a[1]
				} else {
					none_
				}
			}
		}
		'items', 'keys', 'values' {
			bind(full, [], args, kw)!
			return new_view(x, name)
		}
		'pop' {
			a := bind(full, ['/key', '/default?'], args, kw)!
			if x.len() > 0 {
				key := a[0].hash_key()!
				if key in x.items() {
					return x.pop(key)
				}
			}
			if given(a[1]) {
				return a[1]
			}
			return new_error('KeyError', a[0].repr())
		}
		'popitem' {
			a := bind(full, if x.type_name() == 'OrderedDict' {
				['last?']
			} else {
				[]string{}
			}, args, kw)!
			keys := x.key_values()
			if keys.len == 0 {
				return new_error('KeyError', if x.type_name() == 'OrderedDict' {
					"'dictionary is empty'"
				} else {
					"'popitem(): dictionary is empty'"
				})
			}
			key := if a.len == 0 || !given(a[0]) || a[0].truthy() { keys.last() } else { keys[0] }
			return value.tuple([key, x.pop(key.hash_key()!)])
		}
		'setdefault' {
			a := bind(full, ['/key', '/default?'], args, kw)!
			if y := x.items()[a[0].hash_key()!] {
				return y
			}
			val := if given(a[1]) { a[1] } else { none_ }
			x.set_key(a[0], val)!
			return val
		}
		'move_to_end' {
			a := bind(full, ['key', 'last?'], args, kw)!
			key := a[0].hash_key()!
			if key !in x.items() {
				return new_error('KeyError', a[0].repr())
			}
			val := x.pop(key)
			if !given(a[1]) || a[1].truthy() {
				x.set_key(a[0], val)!
			} else {
				old := x.copy()
				x.clear()
				x.set_key(a[0], val)!
				x.update(old)
			}
		}
		'update', 'subtract' {
			a := bind(full, ['/other?'], args, value.new_dict())!
			if is_counter {
				count_into(x, a[0], kw, if name == 'update' { 1 } else { -1 })!
			} else {
				if given(a[0]) {
					fill_dict(x, a[0])!
				}
				x.update(kw)
			}
		}
		'elements' {
			bind('Counter.elements', [], args, kw)!
			keys := x.key_values()
			vals := x.values()
			mut left := &Counter{}
			mut i := &Counter{
				n: -1
			}
			return value.iterator('itertools.chain', fn [keys, vals, mut left, mut i] () !Value {
				for left.n <= 0 {
					i.n++
					if i.n >= keys.len {
						return stop_iteration()
					}
					left.n = int_arg(vals[int(i.n)])!
				}
				left.n--
				return keys[int(i.n)]
			})
		}
		'most_common' {
			a := bind(full, ['n?'], args, kw)!
			key := function('key', ['/pair'], fn (a []Value) !Value {
				return a[0].idx(1)!
			})
			items := sort_values(new_view(x, 'items').iter()!, key, true)!
			if !given(a[0]) || a[0].is_none() {
				return value.list(items)
			}
			n := int_arg(a[0])!
			return value.list(if n < 0 {
				[]Value{}
			} else if n < items.len {
				items[..int(n)].clone()
			} else {
				items
			})
		}
		else {
			// total
			bind('Counter.total', [], args, kw)!
			return sum_of(x.values(), v(0))!
		}
	}

	return none_
}

// count_into adds the counts of a dict, or the elements of anything else, to a Counter.
fn count_into(counter Value, x Value, kw Value, sign int) ! {
	add := fn [counter, sign] (key Value, n Value) ! {
		old := counter.items()[key.hash_key()!] or { v(0) }
		counter.set_key(key, binary(if sign > 0 { '+' } else { '-' }, old, n)!)!
	}
	if given(x) && !x.is_none() {
		if x.is_dict() && counter.len() == 0 && sign > 0 {
			counter.update(x)
		} else if x.is_dict() {
			vals := x.values()
			for i, key in x.key_values() {
				add(key, vals[i])!
			}
		} else {
			for key in x.iter()! {
				add(key, v(1))!
			}
		}
	}
	for key, n in kw.items() {
		add(v(key), n)!
	}
}

// counter_op are the operators of two Counters, which keep the counts above zero only.
fn counter_op(op string, a Value, b Value) !Value {
	out := value.named_dict('Counter', none_)
	mut keys := a.key_values()
	for key in b.key_values() {
		if key.hash_key()! !in a.items() {
			keys << key
		}
	}
	for key in keys {
		k := key.hash_key()!
		x := a.items()[k] or { v(0) }
		y := b.items()[k] or { v(0) }
		n := match op {
			'+', '-' {
				binary(op, x, y)!
			}
			'&' {
				if compare('<', x, y)! { x } else { y }
			}
			else {
				if compare('<', x, y)! { y } else { x }
			}
		}

		if compare('>', n, v(0))! {
			out.set_key(key, n)!
		}
	}
	return out
}

fn set_method(x Value, name string, args []Value, kw Value) !Value {
	full := '${x.type_name()}.${name}'
	match name {
		'add' {
			x.add(bind(full, ['/elem'], args, kw)![0])!
		}
		'discard' {
			x.discard(bind(full, ['/elem'], args, kw)![0])!
		}
		'remove' {
			a := bind(full, ['/elem'], args, kw)!
			if !x.discard(a[0])! {
				return new_error('KeyError', a[0].repr())
			}
		}
		'pop' {
			bind(full, [], args, kw)!
			items := x.iter()!
			if items.len == 0 {
				return new_error('KeyError', "'pop from an empty set'")
			}
			x.discard(items[0])!
			return items[0]
		}
		'clear' {
			bind(full, [], args, kw)!
			x.clear()
		}
		'copy' {
			bind(full, [], args, kw)!
			return x.copy()
		}
		'isdisjoint', 'issubset', 'issuperset' {
			y := value.new_set(bind(full, ['/other'], args, kw)![0].iter()!)!
			return v(match name {
				'isdisjoint' { !x.iter()!.any(y.contains(it)) }
				'issubset' { is_subset(x, y) }
				else { is_subset(y, x) }
			})
		}
		else {
			if kw.len() > 0 {
				return type_error('${full}() takes no keyword arguments')
			}
			op := match name.all_before_last('_update') {
				'union', 'update' { '|' }
				'intersection' { '&' }
				'difference' { '-' }
				else { '^' }
			}

			if op == '^' {
				bind(full, ['/other'], args, kw)!
			}
			mut out := x
			for other in args {
				out = if op == '&' && !other.is_set() {
					mut common := []Value{}
					for e in other.iter()! {
						e.hash_key()!
						if out.contains(e) {
							common << e
						}
					}
					if x.is_frozenset() {
						value.new_frozenset(common)!
					} else {
						value.new_set(common)!
					}
				} else {
					set_op(op, out, value.new_set(other.iter()!)!)!
				}
			}
			if !name.ends_with('update') {
				return if args.len == 0 { x.copy() } else { out }
			}
			if args.len > 0 {
				items := out.iter()!
				x.clear()
				for e in items {
					x.add(e)!
				}
			}
		}
	}

	return none_
}

// --------------------------------------------------------------------
// sorting

struct Keyed {
	key Value
	val Value
}

// sort_values is sorted(items, key=key, reverse=reverse).
fn sort_values(items []Value, key Value, reverse bool) ![]Value {
	mut a := []Keyed{cap: items.len}
	for e in items {
		a << Keyed{if given(key) && !key.is_none() { call_function(key, [e], none_)! } else { e }, e}
	}
	if reverse {
		// so that equal elements stay in order
		a.reverse_in_place()
	}
	a = sort_keyed(a)!
	if reverse {
		a.reverse_in_place()
	}
	return a.map(it.val)
}

const run_size = 64

fn sort_keyed(a []Keyed) ![]Keyed {
	if a.len > run_size {
		x := sort_keyed(a[..a.len / 2])!
		y := sort_keyed(a[a.len / 2..])!
		mut out := []Keyed{cap: a.len}
		mut i := 0
		mut j := 0
		for i < x.len && j < y.len {
			if compare('<', y[j].key, x[i].key)! {
				out << y[j]
				j++
			} else {
				out << x[i]
				i++
			}
		}
		out << x[i..]
		out << y[j..]
		return out
	}
	// what CPython does with a short list, for the same TypeError when two elements do not compare
	mut out := a.clone()
	mut n := 1
	if a.len > 1 {
		down := compare('<', out[1].key, out[0].key)!
		n = 2
		for n < out.len && compare('<', out[n].key, out[n - 1].key)! == down {
			n++
		}
		if down {
			first := out[..n].reverse()
			for i, e in first {
				out[i] = e
			}
		}
	}
	for n < out.len {
		pivot := out[n]
		mut low := 0
		mut high := n
		for low < high {
			mid := (low + high) / 2
			if compare('<', pivot.key, out[mid].key)! {
				high = mid
			} else {
				low = mid + 1
			}
		}
		out.delete(n)
		out.insert(low, pivot)
		n++
	}
	return out
}

// --------------------------------------------------------------------
// collections

fn collections_attr(name string) ?Value {
	return match name {
		'OrderedDict', 'defaultdict', 'Counter' {
			type_object('collections.' + name)
		}
		'namedtuple' {
			func(name, named_tuple_class)
		}
		else {
			none
		}
	}
}

// NamedTupleClass is what collections.namedtuple() makes.
struct NamedTupleClass {
	value.Plain
	name     string
	fields   []string
	defaults []Value
}

fn (c NamedTupleClass) repr() string {
	return "<class '__main__.${c.name}'>"
}

fn (c NamedTupleClass) attr(name string) ?Value {
	return match name {
		'__name__' {
			v(c.name)
		}
		'_fields' {
			value.tuple(c.fields.map(v(it)))
		}
		'_make' {
			function('_make', ['/iterable'], fn [c] (a []Value) !Value {
				return c.call(a[0].iter()!, value.new_dict())!
			})
		}
		else {
			none
		}
	}
}

fn (c NamedTupleClass) call(args []Value, kwargs Value) !Value {
	mut params := []Param{}
	mut defaults := map[string]Value{}
	for i, field in c.fields {
		params << Param{
			name: field
		}
		j := i - (c.fields.len - c.defaults.len)
		if j >= 0 {
			defaults[field] = c.defaults[j]
		}
	}
	mut vars := map[string]Value{}
	bind_lambda(params, defaults, args, kwargs, mut vars) or {
		return type_error('${c.name}.__new__' + err.msg().trim_string_left('<lambda>'))
	}
	return value.named_tuple(c.name, c.fields, c.fields.map(vars[it] or { none_ }))
}

fn named_tuple_class(args []Value, kw Value) !Value {
	a := bind('namedtuple', ['typename', 'field_names', '*rename?', '*defaults?', '*module?'],
		args, kw)!
	fields := if a[1].is_str() {
		Str{a[1].s.replace(',', ' '), false}.words(-1, false)
	} else {
		a[1].iter()!.map(it.str())
	}
	for i, field in fields {
		if !is_identifier(field) {
			return value_error('Type names and field names must be valid identifiers: ${value.str_repr(field)}')
		}
		if field.starts_with('_') {
			return value_error('Field names cannot start with an underscore: ${value.str_repr(field)}')
		}
		if field in fields[..i] {
			return value_error('Encountered duplicate field name: ${value.str_repr(field)}')
		}
	}
	return native(&NamedTupleClass{
		Plain:    value.Plain{
			type_: 'type'
		}
		name:     a[0].str()
		fields:   fields
		defaults: if given(a[3]) && !a[3].is_none() { a[3].iter()! } else { []Value{} }
	})
}

// chain goes through the iterables that an iterator has, one after the other.
fn chain(iterables Value) Value {
	mut current := &Box{}
	return value.iterator('itertools.chain', fn [iterables, mut current] () !Value {
		for {
			if current.x.is_none() {
				current.x = iterate(iterables.next()!)!
			}
			y, ok := next_value(current.x)!
			if ok {
				return y
			}
			current.x = none_
		}
		return stop_iteration()
	})
}

// Box is a value that a closure changes.
@[heap]
struct Box {
mut:
	x    Value
	list []Value
	n    int
	done bool
}
