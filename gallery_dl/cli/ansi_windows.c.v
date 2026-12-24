module cli

// enable_ansi makes the console understand escape sequences: ENABLE_VIRTUAL_TERMINAL_PROCESSING.
fn enable_ansi() {
	for id in [-11, -12] {
		// stdout and stderr
		handle := C.GetStdHandle(id)
		mut mode := u32(0)
		C.GetConsoleMode(handle, &mode)
		if mode & 0x4 == 0 {
			C.SetConsoleMode(handle, mode | 0x4)
		}
	}
}
