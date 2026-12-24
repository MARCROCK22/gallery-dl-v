// Copyright 2014-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Common types and functions used by the modules of the sites.
//
// A Class is what upstream's extractor classes have as class attributes, and an Extractor the state
// of an instance. The struct of a site embeds Extractor and has the methods: it is a Site.
module extractor

import gallery_dl.config
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { DateTime, Value }

// Class describes an extractor: a table of them is what the module of a site exports.
pub struct Class {
pub mut:
	name                 string // of upstream's class
	category             string
	subcategory          string
	basecategory         string
	basesubcategory      string
	categorytransfer     bool
	parent               bool
	directory_fmt        []string = ['{category}']
	filename_fmt         string   = '{filename}.{extension}'
	archive_fmt          string
	root                 string
	cookies_domain       string
	no_cookies           bool // upstream's cookies_domain = None
	referer              bool = true
	ciphers              string
	tls12                bool = true
	browser              string
	useragent            string = util.useragent_firefox
	geobypass            string
	download_interval    string // seconds, or a range of them: '0.5-1.5'
	request_interval     string
	request_interval_min f64
	request_interval_429 string = '60.0'
	// pattern is what the URLs match. It follows the one of the family, if there is one.
	pattern string
	family  &Family = unsafe { nil }
	// pattern_fn gives the pattern where it depends on an option. `pattern` is that without options.
	pattern_fn   ?fn () string
	example      string
	dispatch     bool   // upstream's Dispatch
	chapterclass string // of a manga: the name of the class for its chapters
	reverse      bool       = true // of a manga: the site lists the last chapter first
	enum_key     string     = 'num'  // of a gallery: what has the number of a file
	enum_start   int        = 1      // the number of its first file: upstream's `start`
	async_mode   bool // upstream gets the messages in a thread, unless the option 'async' says no
	new          fn () Site = unported
}

// Instance is a site of a family.
pub struct Instance {
pub:
	category string
	root     string // '' to take it from the URL
	pattern  string // '' for the host of the root
	info     Value  // what else upstream's dict has, for config_instance()
}

// Family are the sites that share their extractors: upstream's BaseExtractor.update().
@[heap]
pub struct Family {
pub:
	basecategory string
pub mut:
	instances []Instance
mut:
	pattern string
	ready   bool
}

// new_family makes a Family for the constant of a module.
pub fn new_family(basecategory string, instances []Instance) &Family {
	return &Family{
		basecategory: basecategory
		instances:    instances
	}
}

// update adds the instances of the configuration, and gives the start of the patterns.
fn (mut f Family) update() string {
	if f.ready {
		return f.pattern
	}
	f.ready = true
	extra := config.get(['extractor'], f.basecategory)
	if extra.kind == .dict {
		for category, info in extra.items() {
			if info.kind != .dict || !info.has('root') {
				continue
			}
			instance := Instance{
				category: category
				root:     if info.get('root').truthy() { info.get('root').str() } else { '' }
				pattern:  if info.get('pattern').truthy() { info.get('pattern').str() } else { '' }
				info:     info
			}
			mut known := false
			for i, old in f.instances {
				if old.category == category {
					f.instances[i] = instance
					known = true
				}
			}
			if !known {
				f.instances << instance
			}
		}
	}

	mut patterns := []string{}
	for i, instance in f.instances {
		root := instance.root.trim_right('/')
		pattern := if instance.pattern != '' {
			instance.pattern
		} else {
			re.escape(root.all_after('://'))
		}
		patterns << pattern + '()'
		f.instances[i] = Instance{
			...instance
			root: root
		}
	}
	f.pattern = '(?:${f.basecategory}:(https?://[^/?#]+)|(?:https?://)?(?:${patterns.join('|')}))'
	return f.pattern
}

// full_pattern is the complete regular expression of a class.
pub fn (c &Class) full_pattern() string {
	if pattern_fn := c.pattern_fn {
		return pattern_fn()
	}
	if isnil(c.family) {
		return c.pattern
	}
	mut family := unsafe { c.family }
	return family.update() + c.pattern
}

// match_ matches a URL against the pattern.
pub fn (c &Class) match_(url string) ?re.Match {
	return re.re(c.full_pattern()).match_(url)
}

// names are the names of the class, for util.build_extractor_filter().
pub fn (c &Class) names() util.Names {
	return util.Names{
		category:     c.category
		subcategory:  c.subcategory
		basecategory: c.basecategory
	}
}

// Site is an extractor. Extractor has all of these methods, so that a site only defines those that
// its upstream class does.
pub interface Site {
mut:
	base() &Extractor
	// setup is __init__(self, match)
	setup() !
	// initialize is what happens before the first request; upstream's initialize() of a subclass
	initialize() !
	// init is _init()
	init() !
	login() !
	items() !
	finalize(status int) !
	// These skip as many files, posts or children as they can, and return how many it were.
	skip_files(num int) !int
	skip_posts(num int) !int
	skip_children(num int) !int
	// skip_date makes the extractor start with what is older than a date, if it can.
	skip_date(date DateTime) !bool
	// import_blacklist are the tags that the user of the site does not want to see; none where that
	// is not possible. A site that can do it logs 'Importing account blacklist' first.
	import_blacklist() !Value
}

// --------------------------------------------------------------------
// registry

@[heap]
struct Registry {
mut:
	classes []&Class
	by_name map[string]&Class
	modules []Module
}

// Module are the classes of a site.
struct Module {
	name    string
	classes []&Class
}

const registry = &Registry{}

fn classes_() &Registry {
	return unsafe { registry }
}

// add adds classes to the list of available extractors.
pub fn add(classes []Class) {
	mut r := classes_()
	for c in classes {
		cls := &Class{
			...c
		}
		r.classes << cls
		r.by_name[c.name] = cls
	}
}

// add_module adds the classes of a site.
pub fn add_module(name string, classes []Class) {
	mut r := classes_()
	start := r.classes.len
	add(classes)
	r.modules << Module{
		name:    name
		classes: r.classes[start..].clone()
	}
}

// modules are the names of the sites, in the order in which their extractors are tried.
pub fn modules() []string {
	return classes_().modules.map(it.name)
}

// set_modules leaves only the extractors of some sites, in this order ("modules").
pub fn set_modules(names []string) ! {
	mut r := classes_()
	mut modules := []Module{}
	for name in names {
		found := r.modules.filter(it.name == name)
		if found.len == 0 {
			return value.new_error('ModuleNotFoundError', "No module named 'gallery_dl.extractor.${name}'")
		}
		modules << found[0]
	}
	r.modules = modules
	r.classes = []
	r.by_name = map[string]&Class{}
	for m in modules {
		for cls in m.classes {
			r.classes << cls
			r.by_name[cls.name] = cls
		}
	}
}

// classes are all available extractor classes, in the order in which they are tried.
pub fn classes() []&Class {
	return classes_().classes
}

// extractors are all available extractor classes, sorted by name.
pub fn extractors() []&Class {
	mut res := classes_().classes.clone()
	res.sort(a.name < b.name)
	return res
}

// class_named is the class with a name: `extractor.class_named('DanbooruTagExtractor')`.
pub fn class_named(name string) ?&Class {
	return classes_().by_name[name] or { return none }
}

// find finds a suitable extractor for the given URL.
pub fn find(url string) !Site {
	for cls in classes_().classes {
		if m := cls.match_(url) {
			return cls.make(m)!
		}
	}
	return exception_no_extractor(url)
}

// from_url makes the extractor of a class for a URL; none when its pattern does not match.
pub fn from_url(name string, url string) !Site {
	cls := class_named(name) or { return value.new_error('NameError', "name '${name}' is not defined") }
	return cls.from_url(url)!
}

// from_url makes the extractor for a URL; an error of kind .no_extractor when the pattern does not
// match.
pub fn (c &Class) from_url(url string) !Site {
	m := c.match_(url) or { return exception_no_extractor(url) }
	return c.make(m)!
}

// make makes the extractor for a match of the pattern.
pub fn (c &Class) make(m re.Match) !Site {
	mut site := c.new()
	mut x := site.base()
	x.bind(c, m)
	site.setup()!
	return site
}

// init_category sets the category and root of the site of a family that a URL is from.
fn (mut x Extractor) init_category(m re.Match) {
	if m.has(1) {
		x.root = m.group(1)
		_, _, x.category = text.partition(x.root, '://')
		return
	}
	for i, instance in x.family.instances {
		if m.has(i + 2) {
			x.category = instance.category
			x.root = if instance.root != '' {
				instance.root
			} else {
				text.root_from_url(m.group(0))
			}
			x.instance_info = instance.info
			return
		}
	}
}
