module postprocessor

import gallery_dl.exception
import gallery_dl.hooks
import gallery_dl.interrupt
import gallery_dl.path
import gallery_dl.script
import gallery_dl.value { Value, new_dict, v }

// VPP runs functions in V. gallery-dl has no such postprocessor: see docs/v-scripts.md.
@[heap]
struct VPP {
	Common
	function string
mut:
	script &script.Script
}

fn new_v(mut job hooks.Job, options Value) !PostProcessor {
	common := new_common(job, 'v')
	function := path_of(options.at('function')!)!
	mut p := &VPP{
		Common:   common
		function: function
		script:   script.open(function, common.log)!
	}
	register_events(mut job, options, 'after', fn [mut p] (mut pathfmt path.PathFormat) ! {
		p.run(pathfmt)!
	})!
	if p.archive_init(job, options)! {
		p.archive_register(mut job)!
	}
	return p
}

fn (mut p VPP) run(pathfmt &path.PathFormat) ! {
	kwdict := pathfmt.kwdict
	mut archive := p.archive
	if !isnil(archive) && archive.check(kwdict)! {
		return
	}

	paths := {
		'_directory': pathfmt.directory
		'_filename':  pathfmt.filename
		'_temppath':  pathfmt.temppath
		'_path':      pathfmt.path
	}
	meta := new_dict()
	for key, val in kwdict.items() {
		if !key.starts_with('_') {
			meta.set(key, val)
		}
	}
	for key, val in paths {
		meta.set(key, v(val))
	}

	changed, removed := p.script.call(meta) or {
		if !is_exception(err) {
			return err
		}
		p.log.error("'${p.function}' failed (${exception.name(err)}: ${err.msg()})")
		interrupt.check()!
		return
	}
	for key, val in changed.items() {
		if key !in paths {
			kwdict.set(key, val)
		}
	}
	for key in removed {
		if key !in paths {
			kwdict.delete(key)
		}
	}
	if !isnil(archive) {
		archive.add(kwdict)!
	}
}
