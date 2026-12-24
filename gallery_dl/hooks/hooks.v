// Copyright 2015-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// What the downloaders and postprocessors see of a job, and the hooks that postprocessors add to it.
// `job` fills it in, and so can a test.
module hooks

import gallery_dl.extractor
import gallery_dl.interrupt
import gallery_dl.logging
import gallery_dl.output
import gallery_dl.path
import gallery_dl.util
import gallery_dl.value

pub type Callback = fn (mut pathfmt path.PathFormat) !

@[heap]
pub struct Job {
pub mut:
	extractor &extractor.Extractor = unsafe { nil }
	pathfmt   &path.PathFormat     = unsafe { nil }
	out       &output.Output       = output.null_output()
	// hooks are the callbacks of each event: 'prepare', 'file', 'after', 'post', 'finalize', ...
	hooks map[string][]Callback
	// get_logger is the logger of a name whose records know the job.
	get_logger fn (name string) &logging.Logger = logging.get_logger
	// status and kwdict are those of the job itself, which actions change.
	status &int        = new_status()
	kwdict value.Value = value.new_dict()
}

@[heap]
struct Status {
	value int
}

fn new_status() &int {
	s := &Status{}
	return &s.value
}

// register_hooks adds callbacks to events. The option 'filter' is a condition for them.
pub fn (mut j Job) register_hooks(callbacks map[string]Callback, options ...value.Value) ! {
	filter := if options.len > 0 { options[0].get('filter') } else { value.none_ }
	if !filter.truthy() {
		for event, callback in callbacks {
			j.hooks[event] << callback
		}
		return
	}
	condition := util.compile_filter(filter)!
	for event, callback in callbacks {
		j.hooks[event] << fn [callback, condition] (mut pathfmt path.PathFormat) ! {
			if condition(pathfmt.kwdict)! {
				callback(mut pathfmt)!
			}
		}
	}
}

// run calls the callbacks of an event. It also returns what the actions of a log message have raised.
pub fn (mut j Job) run(event string) ! {
	interrupt.check()!
	for callback in j.hooks[event] {
		callback(mut j.pathfmt) or {
			// it was raised before this
			interrupt.check()!
			return err
		}
		interrupt.check()!
	}
}
