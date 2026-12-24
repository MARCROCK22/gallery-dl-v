// Other programs that this one talks to in lines, through two pipes besides their standard input and output.
module channel

import os
import gallery_dl.interrupt
import gallery_dl.value

// Channel is a program that is running. It ends with this one, when it can read no more lines.
@[heap]
pub struct Channel {
	name string
	wake fn () ! = unsafe { nil } // called before it waits for something to read
mut:
	process &os.Process = unsafe { nil }
	input   int // where the lines go
	output  int
	unread  string
pub mut:
	ended bool
}

// start starts a program, which messages call `name`. `args` are its arguments: they get what the program
// needs to open the pipe that it reads, and the one that it writes.
pub fn start(name string, program string, args fn (input string, output string) []string, wake fn () !) !&Channel {
	requests := os.pipe()!
	replies := os.pipe()!
	keep_from_children(requests.write_fd)
	keep_from_children(replies.read_fd)

	mut c := &Channel{
		name:    name
		wake:    wake
		process: os.new_process(program)
		input:   requests.write_fd
		output:  replies.read_fd
	}
	c.process.set_args(args(for_child(requests.read_fd), for_child(replies.write_fd)))
	c.process.run()
	os.fd_close(requests.read_fd)
	os.fd_close(replies.write_fd)

	// as in Python, where writing to a process that has ended is an error and not the end
	$if !windows {
		os.signal_opt(.pipe, fn (_ os.Signal) {})!
	}
	return c
}

// write sends a line.
pub fn (c &Channel) write(line string) {
	os.fd_write(c.input, line + '\n')
}

// read_line waits for a line. It fails when the program has ended, or with the error of `wake`.
pub fn (mut c Channel) read_line() !string {
	mut parts := [c.unread]
	for {
		if i := parts.last().index('\n') {
			last := parts.pop()
			c.unread = last[i + 1..]
			return parts.join('') + last[..i]
		}
		c.wake()!
		if interrupt.is_active() && !wait(c.output) {
			continue
		}
		chunk, n := os.fd_read(c.output, 65536)
		if n <= 0 {
			break
		}
		parts << chunk
	}
	c.close()
	c.process.wait()
	return value.new_error('RuntimeError', '${c.name} has ended with status ${c.process.code}')
}

// close lets the program end.
pub fn (mut c Channel) close() {
	c.ended = true
	os.fd_close(c.input)
	os.fd_close(c.output)
}
