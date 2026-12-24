module http

import gallery_dl.value

// Header is one entry of Headers.
pub struct Header {
pub:
	name string
	val  string
	// `val` is Python's None: the header is not sent, and a value set later gets this place.
	null bool
}

// Headers are the headers of a request or a response in the order they were added. Names compare
// without regard to case and keep the spelling they were last set with.
pub struct Headers {
mut:
	entries []Header
}

// HeaderMap is what the `headers` option takes. A None value removes a header of the session.
pub type HeaderMap = Headers | map[string]string | value.Value

// new_headers makes Headers in the order of a map literal.
pub fn new_headers(m map[string]string) Headers {
	mut h := Headers{}
	for name, val in m {
		h.set(name, val)
	}
	return h
}

// headers has the entries of any kind of HeaderMap.
pub fn (m HeaderMap) headers() Headers {
	return match m {
		Headers {
			m
		}
		map[string]string {
			new_headers(m)
		}
		value.Value {
			mut h := Headers{}
			for name, val in m.items() {
				if val.is_none() {
					h.set_none(name)
				} else if val.kind == .bytes {
					h.set(name, decode_latin1(val.s.bytes()))
				} else {
					h.set(name, val.str())
				}
			}
			h
		}
	}
}

// same_name compares ASCII letters without regard to case.
fn same_name(a string, b string) bool {
	if a.len != b.len {
		return false
	}
	for i in 0 .. a.len {
		if a[i] != b[i] && lower(a[i]) != lower(b[i]) {
			return false
		}
	}
	return true
}

@[inline]
fn lower(c u8) u8 {
	return if c >= `A` && c <= `Z` { c | 0x20 } else { c }
}

fn (h &Headers) index(name string) int {
	for i, e in h.entries {
		if same_name(e.name, name) {
			return i
		}
	}
	return -1
}

// get returns the value of a header, or none when it is absent or None.
pub fn (h Headers) get(name string) ?string {
	i := h.index(name)
	if i < 0 || h.entries[i].null {
		return none
	}
	return h.entries[i].val
}

pub fn (h Headers) get_or(name string, def string) string {
	return h.get(name) or { def }
}

// has tells if there is an entry of this name, one with the value None included.
pub fn (h Headers) has(name string) bool {
	return h.index(name) >= 0
}

pub fn (h Headers) keys() []string {
	return h.entries.map(it.name)
}

pub fn (h Headers) items() []Header {
	return h.entries.clone()
}

pub fn (h Headers) len() int {
	return h.entries.len
}

pub fn (h Headers) copy() Headers {
	return Headers{
		entries: h.entries.clone()
	}
}

fn (mut h Headers) put(e Header) {
	i := h.index(e.name)
	if i < 0 {
		h.entries << e
	} else {
		h.entries[i] = e
	}
}

pub fn (mut h Headers) set(name string, val string) {
	h.put(Header{
		name: name
		val:  val
	})
}

// set_none is `headers[name] = None`.
pub fn (mut h Headers) set_none(name string) {
	h.put(Header{
		name: name
		null: true
	})
}

pub fn (mut h Headers) setdefault(name string, val string) {
	if !h.has(name) {
		h.set(name, val)
	}
}

pub fn (mut h Headers) delete(name string) {
	i := h.index(name)
	if i >= 0 {
		h.entries.delete(i)
	}
}

pub fn (mut h Headers) update(o Headers) {
	for e in o.entries {
		h.put(e)
	}
}

pub fn (mut h Headers) clear() {
	h.entries = []
}

// merged are the headers of a request made with `o` in a session with `h`.
fn (h Headers) merged(o Headers) Headers {
	mut m := h.copy()
	m.update(o)
	m.entries = m.entries.filter(!it.null)
	return m
}

// str and attr make a value.Object of headers, whose items are the headers.
pub fn (h Headers) str() string {
	mut items := value.new_dict()
	for e in h.entries {
		items.set(e.name, if e.null { value.none_ } else { value.v(e.val) })
	}
	return items.str()
}

pub fn (h Headers) attr(name string) ?value.Value {
	return value.v(h.get(name)?)
}
