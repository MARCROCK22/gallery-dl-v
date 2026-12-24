// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

module postprocessor

import gallery_dl.actions
import gallery_dl.formatter
import gallery_dl.hooks
import gallery_dl.interrupt
import gallery_dl.path
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, new_error, v }

// Command is a text for the shell, or the arguments of a program.
struct Command {
	is_list bool
	text    string
	args    []&formatter.Formatter
}

// ExecPP runs external processes.
@[heap]
struct ExecPP {
	Common
	async         bool
	output        bool
	verbose       bool
	session       bool
	creationflags u32
mut:
	commands       []Command
	action_success ?actions.Action
	action_error   ?actions.Action
	action_args    actions.Args
}

fn quote(s string) string {
	if util.windows {
		return '"' + s.replace('"', '\\"') + '"'
	}
	return util.shell_quote(s)
}

fn new_exec(mut job hooks.Job, options Value) !PostProcessor {
	common := new_common(job, 'exec')
	mut commands := []Command{}
	cmds := options.get('commands')
	many := cmds.truthy()
	if many {
		for cmd in cmds.iter()! {
			commands << prepare_cmd(cmd)!
		}
	} else {
		commands << prepare_cmd(options.at('command')!)!
	}

	session := options.get('session').truthy()
	mut p := &ExecPP{
		Common:        common
		commands:      commands
		async:         !many && options.get('async').truthy()
		output:        options.get_or('output', true).truthy()
		verbose:       options.get_or('verbose', true).truthy()
		session:       session && !util.windows
		creationflags: if session && util.windows { util.create_new_process_group } else { 0 }
	}

	s := options.get('success')
	e := options.get('error')
	if s.truthy() || e.truthy() {
		if !s.is_none() {
			p.action_success = actions.parse(s)!
		}
		if !e.is_none() {
			p.action_error = actions.parse(e)!
		}
		p.action_args = actions.Args{
			status: job.status
			kwdict: job.kwdict
		}
	}

	register_events(mut job, options, 'after', if many {
		hooks.Callback(fn [mut p] (mut pathfmt path.PathFormat) ! {
			p.exec_many(pathfmt)!
		})
	} else {
		hooks.Callback(fn [mut p] (mut pathfmt path.PathFormat) ! {
			p.exec_command(p.commands[0], pathfmt)!
		})
	})!

	if p.archive_init(job, options)! {
		p.archive_register(mut job)!
	}
	return p
}

fn prepare_cmd(cmd Value) !Command {
	if cmd.is_str() {
		return Command{
			text: cmd.s
		}
	}
	mut args := []&formatter.Formatter{}
	for arg in cmd.iter()! {
		args << parse_format(arg)!
	}
	return Command{
		is_list: true
		args:    args
	}
}

fn (mut p ExecPP) exec_command(command Command, pathfmt &path.PathFormat) !int {
	kwdict := pathfmt.kwdict
	mut archive := p.archive
	if !isnil(archive) && archive.check(kwdict)! {
		return 0
	}

	retcode := if command.is_list {
		p.exec_list(command, pathfmt)!
	} else {
		p.exec_string(command, pathfmt)!
	}

	// upstream has the process itself as the status of a command that it does not wait for, which is not 0
	if !isnil(archive) && retcode == 0 && !p.async {
		archive.add(kwdict)!
	}
	return retcode
}

fn (mut p ExecPP) exec_list(command Command, pathfmt &path.PathFormat) !int {
	kwdict := pathfmt.kwdict

	kwdict.set('_directory', pathfmt.directory)
	kwdict.set('_filename', pathfmt.filename)
	kwdict.set('_temppath', pathfmt.temppath)
	kwdict.set('_path', pathfmt.path)
	if util.windows {
		kwdict.set('_directory_unc', pathfmt.realdirectory)
		kwdict.set('_path_unc', pathfmt.realpath)
	}

	mut args := []Value{}
	for arg in command.args {
		args << arg.format_map(kwdict)!
	}
	if args.len == 0 {
		return new_error('IndexError', 'list index out of range')
	}
	args[0] = v(util.expand_user(path_of(args[0])!))
	shown := if p.verbose { v(args) } else { args[0] }
	return p.exec(args, false, shown.str())!
}

fn (mut p ExecPP) exec_string(command Command, pathfmt &path.PathFormat) !int {
	sub := re.re(r'(?i)\{(_directory(?:_unc)?|_filename|_(?:temp)?path(?:_unc)?|)\}')
	args := sub.sub_fn(fn [pathfmt] (m re.Match) string {
		return quote(match m.group(1).to_lower() {
			'_path_unc' { pathfmt.realpath }
			'_temppath', '_temppath_unc' { pathfmt.temppath }
			'_directory' { pathfmt.directory }
			'_directory_unc' { pathfmt.realdirectory }
			'_filename' { pathfmt.filename }
			else { pathfmt.path }
		})
	}, command.text)

	mut shown := args
	if !p.verbose {
		shown, _, _ = text.partition(args, ' ')
	}
	return p.exec([v(args)], true, shown)!
}

fn (mut p ExecPP) exec_many(pathfmt &path.PathFormat) !int {
	mut archive := p.archive
	if !isnil(archive) {
		if archive.check(pathfmt.kwdict)! {
			return 0
		}
		// upstream does not set it again when a command fails to start
		p.archive = unsafe { nil }
	}

	mut retcode := 0
	for command in p.commands {
		retcode = p.exec_command(command, pathfmt)!
		if retcode != 0 {
			// non-zero exit status
			break
		}
	}

	if !isnil(archive) {
		p.archive = archive
		if retcode == 0 {
			archive.add(pathfmt.kwdict)!
		}
	}
	return retcode
}

fn (mut p ExecPP) exec(args []Value, shell bool, shown string) !int {
	mut child := p.popen(args, shell, shown)!
	if p.async {
		return 0
	}
	retcode := child.wait()!
	if retcode != 0 {
		p.log.warning("'${shown}' returned with non-zero exit status (${retcode})")
		interrupt.check()!
		if action := p.action_error {
			action(mut p.action_args)!
		}
	} else if action := p.action_success {
		action(mut p.action_args)!
	}
	return retcode
}

fn (p &ExecPP) popen(args []Value, shell bool, shown string) !&util.Popen {
	p.log.debug("Running '${shown}'")
	interrupt.check()!
	return util.popen(
		args:              arguments(args)!
		shell:             shell
		devnull:           !p.output
		creationflags:     p.creationflags
		start_new_session: p.session
	)!
}

// arguments are the strings that a program takes.
fn arguments(args []Value) ![]string {
	mut res := []string{cap: args.len}
	for arg in args {
		res << path_of(arg)!
	}
	return res
}
