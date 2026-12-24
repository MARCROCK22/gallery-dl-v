// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

module postprocessor

import gallery_dl.hooks
import gallery_dl.path
import gallery_dl.value

// DirectoryPP triggers directory format string evaluation.
@[heap]
struct DirectoryPP {
	Common
}

fn new_directory(mut job hooks.Job, options value.Value) !PostProcessor {
	p := &DirectoryPP{
		Common: new_common(job, 'directory')
	}
	register_events(mut job, options, 'prepare', fn (mut pathfmt path.PathFormat) ! {
		pathfmt.set_directory(pathfmt.kwdict)!
	})!
	return p
}
