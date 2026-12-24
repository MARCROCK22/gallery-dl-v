// The user's own functions in V. A script becomes a program, which V compiles once, and which gets the
// metadata of one file after the other.
module script

import crypto.sha1
import os
import gallery_dl.cache
import gallery_dl.channel
import gallery_dl.interrupt
import gallery_dl.logging
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, new_error }

const serve_source = $embed_file('gdl_script/serve.c.v').to_string()

// Script is a function of a script. Its program starts with the first call, and again after it has ended.
@[heap]
pub struct Script {
	name    string
	program string
mut:
	channel &channel.Channel = unsafe { nil }
}

// open compiles a script: `<file>:<function>`.
pub fn open(spec string, log &logging.Logger) !&Script {
	path, _, function := text.rpartition(spec, ':')
	if path == '' || function == '' || !function.bytes().all(it.is_alnum() || it == `_`) {
		return new_error('ValueError', "'${spec}' is not '<file>:<function>'")
	}
	return &Script{
		name:    spec
		program: compile(util.expand_path(path), function, log)!
	}
}

fn compile(path string, function string, log &logging.Logger) !string {
	extension := os.file_ext(path)
	if extension !in ['.v', '.vsh'] {
		return new_error('ValueError', "'${path}' is no .v or .vsh file")
	}
	source := wrap(util.read_file(path)!, function, extension == '.vsh')

	directory := os.join_path(cache.directory()!, 'scripts')
	prefix := sha1.hexhash('${os.real_path(path)}:${function}')[..16] + '-'
	name := prefix + sha1.hexhash(serve_source + source)[..16]
	program := os.join_path(directory, if util.windows { name + '.exe' } else { name })
	if os.exists(program) {
		return program
	}
	compiler := os.find_abs_path_of_executable('v') or {
		return new_error('FileNotFoundError', "V is needed to compile '${path}', and it is not installed")
	}
	log.info("Compiling '${path}'")

	build := os.join_path(directory, '${name}.${os.getpid()}')
	os.mkdir_all(os.join_path(build, 'gdl_script'))!
	defer {
		os.rmdir_all(build) or {}
	}
	os.write_file(os.join_path(build, 'gdl_script', 'serve.c.v'), serve_source)!
	copy := os.join_path(build, 'script' + extension)
	os.write_file(copy, source)!
	output := os.join_path(build, os.file_name(program))
	result := os.exec([compiler, '-skip-running', '-o', output, copy])
	if result.exit_code != 0 {
		// without V's advice about the directory of the file
		lines := result.output.replace(copy, path).split_into_lines().filter(!it.contains(build))
		return new_error('RuntimeError', "V cannot compile '${path}':\n" + lines.join('\n').trim_space())
	}
	// those of what the script was before
	for old in os.ls(directory)!.filter(it.starts_with(prefix)) {
		file := os.join_path(directory, old)
		if os.is_file(file) {
			os.rm(file) or {}
		}
	}
	os.rename(output, program) or {
		if !os.exists(program) {
			return err
		}
	}
	return program
}

// wrap makes a program of a script. Its lines keep their numbers.
fn wrap(source string, function string, is_vsh bool) string {
	mut lines := source.split('\n')
	i := lines.map(it.trim_space()).index('module main')
	if i >= 0 {
		lines[i] = 'module main; import gdl_script'
	} else {
		first := if lines[0].starts_with('#!') && lines.len > 1 { 1 } else { 0 }
		lines[first] = 'import gdl_script; ' + lines[first]
	}
	call := 'gdl_script.serve(${function})'
	lines << if is_vsh { call } else { 'fn main() { ${call} }' }
	return lines.join('\n') + '\n'
}

// call calls the function with a dict. It returns the items that the function has set, and the keys that
// it has deleted.
pub fn (mut s Script) call(meta Value) !(Value, []string) {
	if isnil(s.channel) || s.channel.ended {
		s.channel = channel.start(s.name, s.program, fn (input string, output string) []string {
			return [input, output]
		}, interrupt.check)!
	}
	s.channel.write(value.json_dumps(meta))
	line := s.channel.read_line() or {
		if !s.channel.ended {
			// its answer would be taken for the next one
			s.channel.close()
		}
		return err
	}
	reply := value.json_loads(line)!
	if reply.has('error') {
		return new_error('RuntimeError', reply.get('error').s)
	}
	return reply.get('changed'), reply.get('removed').strings()
}
