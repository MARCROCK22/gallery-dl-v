// The part of a script in V that talks to gallery-dl. script.open() compiles it together with the script.
module gdl_script

import json2
import os

$if windows {
	#include <io.h>
	#include <windows.h>
}

fn C._open_osfhandle(handle int, flags int) int
fn C.SetHandleInformation(handle voidptr, mask u32, flags u32) bool

// descriptor opens a pipe of gallery-dl's, which the programs that the script starts do not get.
fn descriptor(arg string) int {
	$if windows {
		handle := arg.u64()
		C.SetHandleInformation(voidptr(handle), C.HANDLE_FLAG_INHERIT, 0)
		return C._open_osfhandle(int(handle), 0x8000) // _O_BINARY
	} $else {
		C.fcntl(arg.int(), C.F_SETFD, C.FD_CLOEXEC)
		return arg.int()
	}
}

// serve calls a function of the script with the metadata of one file after the other, and sends back
// what it has changed.
pub fn serve(process fn (mut meta map[string]json2.Any) !) {
	input := descriptor(os.args[1])
	output := descriptor(os.args[2])
	mut unread := ''
	for {
		for !unread.contains('\n') {
			chunk, n := os.fd_read(input, 65536)
			if n <= 0 {
				return
			}
			unread += chunk
		}
		line := unread.all_before('\n')
		unread = unread[line.len + 1..]
		os.fd_write(output, json2.encode(answer(line, process)) + '\n')
	}
}

fn answer(line string, process fn (mut meta map[string]json2.Any) !) map[string]json2.Any {
	mut meta := json2.decode[map[string]json2.Any](line) or { return failure(err) }
	mut before := map[string]string{}
	for key, val in meta {
		before[key] = json2.encode(val)
	}
	process(mut meta) or { return failure(err) }
	mut changed := map[string]json2.Any{}
	for key, val in meta {
		if key !in before || before[key] != json2.encode(val) {
			changed[key] = val
		}
	}
	return {
		'changed': json2.Any(changed)
		'removed': json2.Any(before.keys().filter(it !in meta).map(json2.Any(it)))
	}
}

fn failure(err IError) map[string]json2.Any {
	return {
		'error': json2.Any(err.msg())
	}
}
