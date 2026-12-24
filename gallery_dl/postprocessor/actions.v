// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

module postprocessor

import gallery_dl.actions
import gallery_dl.hooks
import gallery_dl.path
import gallery_dl.value

// ActionsPP triggers actions.
@[heap]
struct ActionsPP {
	Common
	action actions.Action @[required]
}

fn new_actions(mut job hooks.Job, options value.Value) !PostProcessor {
	p := &ActionsPP{
		Common: new_common(job, 'actions')
		action: actions.parse(options.get('mode').or_(options.get('action')))!
	}
	register_events(mut job, options, 'prepare', fn [p, mut job] (mut _ path.PathFormat) ! {
		mut args := actions.Args{
			status: job.status
			kwdict: job.kwdict
		}
		p.action(mut args)!
	})!
	return p
}
