// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Post-processing modules
module postprocessor

import gallery_dl.hooks
import gallery_dl.value

// PostProcessor is what a job keeps of a postprocessor; the rest happens in its hooks.
pub interface PostProcessor {
	repr() string // the name of its class
}

// Constructor makes a postprocessor, which registers its hooks in the job.
pub type Constructor = fn (mut job hooks.Job, options value.Value) !PostProcessor

// find returns the constructor of the postprocessor with the given name.
pub fn find(name string) ?Constructor {
	return match name {
		'actions' { new_actions }
		'classify' { new_classify }
		'compare' { new_compare }
		'directory' { new_directory }
		'exec' { new_exec }
		'hash' { new_hash }
		'metadata' { new_metadata }
		'mtime' { new_mtime }
		'python' { new_python }
		'rename' { new_rename }
		'ugoira' { new_ugoira }
		'v' { new_v }
		'zip' { new_zip }
		else { none }
	}
}
