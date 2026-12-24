module util

import os
import gallery_dl.exception
import gallery_dl.expr
import gallery_dl.text
import gallery_dl.value { DateTime, Value, new_error, v }

// Predicate tells whether to go on with a URL and its metadata.
// V bug: https://github.com/vlang/v/issues/35888 (value.Value instead of Value)
pub type Predicate = fn (url string, kwdict value.Value) !bool

fn always(url string, kwdict Value) !bool {
	return true
}

// predicate_build makes one predicate of several.
pub fn predicate_build(predicates []Predicate) Predicate {
	if predicates.len == 0 {
		return always
	}
	if predicates.len == 1 {
		return predicates[0]
	}
	return fn [predicates] (url string, kwdict Value) !bool {
		for pred in predicates {
			if !pred(url, kwdict)! {
				return false
			}
		}
		return true
	}
}

@[heap]
struct Seen {
mut:
	urls map[string]bool
}

// predicate_unique is true if a URL has not been encountered before.
pub fn predicate_unique() Predicate {
	mut seen := &Seen{}
	return fn [mut seen] (url string, kwdict Value) !bool {
		if url.starts_with('text:') {
			return true
		}
		if url !in seen.urls {
			seen.urls[url] = true
			return true
		}
		return false
	}
}

// predicate_filter is true if the result of an expression is.
pub fn predicate_filter(source Value, target ...string) !Predicate {
	filter := compile_filter(source, name: '<${target[0] or { 'image' }} filter>')!
	return fn [filter] (url string, kwdict Value) !bool {
		return filter(kwdict) or {
			if exception.is_a(err, .gallery_dl) {
				return err
			}
			return exception.from(.filter, err)
		}
	}
}

// predicate_tags is false for metadata with a tag of the blacklist, and with `negate`, true for
// it only.
pub fn predicate_tags(blacklist Value, negate ...bool) !Predicate {
	negated := negate[0] or { false }
	rules := predicate_tags_parse(blacklist)!
	return fn [negated, rules] (url string, kwdict Value) !bool {
		tags := kwdict.get('tags').or_(kwdict.get('tag_string'))
		if !tags.truthy() {
			return true
		}

		mut list := []Value{}
		if tags.is_str() {
			mut taglist := tags.s.split(', ')
			if taglist.len * 16 < tags.len() {
				taglist = tags.s.split(' ')
			}
			list = taglist.map(v(it))
		} else if expr.getitem(tags, v(0))!.is_dict() {
			// pixiv "tags": "original"
			for tagdict in tags.iter()! {
				if !tagdict.is_dict() {
					return new_error('AttributeError', "'${tagdict.full_type_name()}' object has no attribute 'values'")
				}
				list << tagdict.values().filter(it.is_str())
			}
		} else {
			list = tags.iter()!
		}

		mut names := map[string]bool{}
		for tag in list {
			tag.hash_key()!
			if tag.is_str() {
				if tag.s in rules.simple {
					return negated
				}
				names[tag.s] = true
			}
		}
		for checks in rules.complex {
			if checks.all((it.tag in names) != it.absent) {
				return negated
			}
		}
		return !negated
	}
}

// TagCheck is a tag that must be there, or that must not.
struct TagCheck {
	tag    string
	absent bool
}

struct TagRules {
mut:
	simple  map[string]bool
	complex [][]TagCheck // lists of checks that must all be true
}

fn predicate_tags_parse(blacklist Value) !TagRules {
	mut lines := []Value{}
	if blacklist.is_str() {
		path := expand_path(blacklist.s)
		data := if os.is_dir(path) {
			?string(none)
		} else {
			?string(os.read_file(path) or { none })
		}
		if data == none {
			lines = blacklist.s.split(',').map(v(it))
		} else {
			lines = data.replace_each(['\r\n', '\n', '\r', '\n']).split('\n').map(v(it))
		}
	} else {
		lines = blacklist.iter()!
	}

	mut rules := TagRules{}
	for item in lines {
		if !item.is_str() {
			return new_error('AttributeError', "'${item.full_type_name()}' object has no attribute 'strip'")
		}
		mut line := text.strip(item.s)
		if line == '' || line.starts_with('# ') {
			// empty or comment
			continue
		}
		line = text.lower(line)

		if line.contains(' ') {
			mut any := []string{}
			mut all := []TagCheck{}
			for tag in text.split_ws(line) {
				if tag[0] == `~` {
					any << tag[1..]
				} else if tag[0] == `-` {
					all << TagCheck{tag[1..], true}
				} else {
					all << TagCheck{tag, false}
				}
			}
			if any.len == 0 {
				rules.complex << all
			}
			for tag in any {
				mut checks := all.clone()
				checks << TagCheck{tag, false}
				rules.complex << checks
			}
		} else if line[0] == `~` {
			rules.simple[line[1..]] = true
		} else if line[0] == `-` {
			rules.complex << [TagCheck{line[1..], true}]
		} else {
			rules.simple[line] = true
		}
	}
	return rules
}

@[params]
pub struct DateArgs {
pub:
	after DateTime                 = value.invalid_datetime
	skip  fn (date DateTime) !bool = unsafe { nil } // tells the extractor where to begin
}

// predicate_date is true for metadata with a date before `before`; one that is not after `after`
// ends the extraction. An invalid date is no limit.
pub fn predicate_date(before DateTime, a DateArgs) !Predicate {
	upper := v(before)
	if a.after.invalid {
		if a.skip != unsafe { nil } && a.skip(before)! {
			return always
		}
		return fn [upper] (url string, kwdict Value) !bool {
			date := kwdict.get('date')
			return !(date.truthy() && expr.compare('>=', date, upper)!)
		}
	}

	lower := v(a.after)
	if before.invalid || a.after.compare(before) > 0
		|| (a.skip != unsafe { nil } && a.skip(before)!) {
		return fn [lower] (url string, kwdict Value) !bool {
			date := kwdict.get('date')
			if date.truthy() && expr.compare('<=', date, lower)! {
				return exception.stop()
			}
			return true
		}
	}
	return fn [lower, upper] (url string, kwdict Value) !bool {
		date := kwdict.get('date')
		if !date.truthy() {
			return true
		}
		if expr.compare('<=', date, lower)! {
			return exception.stop()
		}
		return expr.compare('<', date, upper)!
	}
}

@[params]
pub struct RangeArgs {
pub:
	skip fn (num int) !int = unsafe { nil } // skips files, and says how many
	flag string // the flag to set at the end of the range, instead of ending the extraction there
}

@[heap]
struct Index {
mut:
	n i64
}

// predicate_range is true if the current index is in the given ranges.
pub fn predicate_range(rangespec Value, a RangeArgs) !Predicate {
	ranges := predicate_range_parse(rangespec)!
	mut index := &Index{}
	mut last := i64(0)
	if ranges.len > 0 {
		// technically wrong for 'step > 2', but good enough for now
		// and evaluating min/max for a large range is slow
		last = ranges[0].stop - 1
		mut first := ranges[0].start
		for r in ranges {
			last = if r.stop - 1 > last { r.stop - 1 } else { last }
			first = if r.start < first { r.start } else { first }
		}
		if a.skip != unsafe { nil } && first > 1 {
			index.n = a.skip(int(first) - 1)!
		}
	}

	flag := a.flag
	return fn [mut index, ranges, last, flag] (url string, kwdict Value) !bool {
		if flag == '' {
			if index.n >= last {
				return exception.stop()
			}
			index.n++
		} else {
			index.n++
			if index.n >= last {
				if index.n > last {
					return exception.stop()
				}
				mut f := flags()
				f.set(flag, v('stop'))
			}
		}
		return ranges.any(it.contains(index.n))
	}
}

// Range is Python's range(start, stop, step).
pub struct Range {
pub:
	start i64
	stop  i64
	step  i64 = 1
}

pub fn (r Range) contains(n i64) bool {
	if r.step > 0 {
		return n >= r.start && n < r.stop && (n - r.start) % r.step == 0
	}
	return n <= r.start && n > r.stop && (r.start - n) % -r.step == 0
}

// predicate_range_parse parses an integer range string and returns the resulting ranges.
//
// '-2,4,6-8,10-'      -> [(1,3), (4,5), (6,9), (10,INTMAX)]
// ' - 3 , 4-  4, 2-6' -> [(1,4), (4,5), (2,7)]
// '1:2,4:8:2'         -> [(1,2), (4,8,2)]
pub fn predicate_range_parse(rangespec Value) ![]Range {
	groups := if rangespec.is_str() {
		rangespec.s.split(',').map(v(it))
	} else if rangespec.is_int() {
		[v(rangespec.str())]
	} else {
		rangespec.iter()!
	}

	mut ranges := []Range{}
	for x in groups {
		if !x.truthy() {
			continue
		}
		if !x.is_str() {
			expr.compare('in', v(':'), x)!
			return new_error('TypeError', "int() argument must be a string, a bytes-like object or a real number, not '${x.full_type_name()}'")
		}
		group := x.s

		if group.contains(':') {
			start, _, rest := text.partition(group, ':')
			stop, _, step := text.partition(rest, ':')
			r := Range{
				start: int_or(start, 1)!
				stop:  int_or(stop, max_i64)!
				step:  int_or(step, 1)!
			}
			if r.step == 0 {
				return new_error('ValueError', 'range() arg 3 must not be zero')
			}
			ranges << r
		} else if group.contains('-') {
			start, _, stop := text.partition(group, '-')
			ranges << Range{
				start: int_or(start, 1)!
				stop:  after(int_or(stop, max_i64)!)
			}
		} else {
			start := parse_i64(group)!
			ranges << Range{
				start: start
				stop:  after(start)
			}
		}
	}
	return ranges
}

fn after(n i64) i64 {
	return if n == max_i64 { n } else { n + 1 }
}

fn int_or(s string, default i64) !i64 {
	return if text.strip(s) == '' { default } else { parse_i64(s)! }
}

// parse_i64 is Python's int(s), or the nearest i64.
fn parse_i64(s string) !i64 {
	n := v(s).to_int()!
	if n.kind == .bigint {
		return if n.s[0] == `-` { min_i64 } else { max_i64 }
	}
	return n.int()
}
