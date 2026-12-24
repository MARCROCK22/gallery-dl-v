// Copyright 2023-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

module postprocessor

import gallery_dl.formatter
import gallery_dl.hooks
import gallery_dl.path
import gallery_dl.python
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value

// PythonPP runs Python functions.
@[heap]
struct PythonPP {
	Common
mut:
	// V bug: https://github.com/vlang/v/issues/35888 (value.Value instead of Value)
	function fn (kwdict value.Value) !value.Value = unsafe { nil }
}

fn new_python(mut job hooks.Job, options value.Value) !PostProcessor {
	mut p := &PythonPP{
		Common: new_common(job, 'python')
	}

	mode := options.get('mode')
	if mode == value.v('eval') || (!mode.truthy() && options.get('expression').truthy()) {
		expression := options.at('expression')!
		if !expression.is_str() {
			return value.new_error('TypeError', 'compile() arg 1 must be a string, bytes or AST object')
		}
		p.function = util.compile_expression(expression.s)!
	} else {
		spec := options.at('function')!
		module_name, _, function_name := text.rpartition(spec.as_str('rpartition')!, ':')
		module_ := python.import_file(module_name)!
		function := module_.get(function_name)!
		args := options.get('args')
		kwargs := options.get('kwargs')
		mut formats := []&formatter.Formatter{}
		if args.truthy() {
			for arg in args.iter()! {
				formats << parse_format(arg)!
			}
		}
		mut named := map[string]&formatter.Formatter{}
		if kwargs.is_dict() {
			for name, arg in kwargs.items() {
				named[name] = parse_format(arg)!
			}
		} else if kwargs.truthy() {
			for pair in kwargs.iter()! {
				named[pair.idx(0)!.str()] = parse_format(pair.idx(1)!)!
			}
		}
		p.function = fn [function, formats, named] (kwdict value.Value) !value.Value {
			mut args := [kwdict]
			for format in formats {
				args << format.format_map(kwdict)!
			}
			kwargs := value.new_dict()
			for name, format in named {
				kwargs.set(name, format.format_map(kwdict)!)
			}
			return function.call_kw(args, kwargs)!
		}
	}

	has_archive := p.archive_init(job, options)!

	register_events(mut job, options, 'file', if has_archive {
		hooks.Callback(fn [mut p] (mut pathfmt path.PathFormat) ! {
			p.run_archive(pathfmt.kwdict)!
		})
	} else {
		hooks.Callback(fn [p] (mut pathfmt path.PathFormat) ! {
			p.function(pathfmt.kwdict)!
		})
	})!

	if has_archive {
		p.archive_register(mut job)!
	}
	return p
}

fn (mut p PythonPP) run_archive(kwdict value.Value) ! {
	if p.archive.check(kwdict)! {
		return
	}
	p.function(kwdict)!
	p.archive.add(kwdict)!
}
