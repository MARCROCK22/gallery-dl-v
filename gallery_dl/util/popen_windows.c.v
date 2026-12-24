module util

import os
import gallery_dl.value

struct ProcessInformation {
mut:
	h_process     voidptr
	h_thread      voidptr
	dw_process_id u32
	dw_thread_id  u32
}

struct StartupInfo {
mut:
	cb                 u32
	lp_reserved        voidptr
	lp_desktop         voidptr
	lp_title           voidptr
	dw_x               u32
	dw_y               u32
	dw_x_size          u32
	dw_y_size          u32
	dw_x_count_chars   u32
	dw_y_count_chars   u32
	dw_fill_attributes u32
	dw_flags           u32
	w_show_window      u16
	cb_reserved2       u16
	lp_reserved2       voidptr
	h_std_input        voidptr
	h_std_output       voidptr
	h_std_error        voidptr
}

struct SecurityAttributes {
	n_length               u32
	lp_security_descriptor voidptr
	b_inherit_handle       i32
}

const startf_useshowwindow = u32(0x1)
const startf_usestdhandles = u32(0x100)

fn start_program(a PopenArgs) !&Popen {
	mut info := StartupInfo{
		cb: sizeof(StartupInfo)
	}
	mut command := if a.shell { a.args[0] } else { list2cmdline(a.args) }
	mut executable := &u16(unsafe { nil })
	if a.shell {
		info.dw_flags |= startf_useshowwindow
		mut comspec := os.getenv('ComSpec')
		if comspec == '' {
			comspec = os.getenv('SystemRoot') + '\\System32\\cmd.exe'
			if !os.is_abs_path(comspec) {
				return value.new_error('FileNotFoundError', 'shell not found: neither %ComSpec% nor %SystemRoot% is set')
			}
		}
		if os.is_abs_path(comspec) {
			executable = comspec.to_wide()
		}
		command = '${comspec} /c "${command}"'
	}

	mut null_handle := unsafe { nil }
	if a.devnull {
		attributes := SecurityAttributes{
			n_length:         sizeof(SecurityAttributes)
			b_inherit_handle: 1
		}
		null_handle = C.CreateFileW('NUL'.to_wide(), u32(C.GENERIC_READ | C.GENERIC_WRITE),
			u32(C.FILE_SHARE_READ | C.FILE_SHARE_WRITE), voidptr(&attributes), u32(C.OPEN_EXISTING), 0,
			unsafe { nil })
		info.dw_flags |= startf_usestdhandles
		info.h_std_input = C.GetStdHandle(u32(C.STD_INPUT_HANDLE))
		info.h_std_output = null_handle
		info.h_std_error = null_handle
		C.SetHandleInformation(info.h_std_input, C.HANDLE_FLAG_INHERIT, C.HANDLE_FLAG_INHERIT)
	}
	mut process := ProcessInformation{}
	ok := C.CreateProcessW(executable, command.to_wide(), unsafe { nil }, unsafe { nil }, a.devnull,
		a.creationflags, unsafe { nil }, unsafe { nil }, voidptr(&info), voidptr(&process))
	code := C.GetLastError()
	if a.devnull {
		C.CloseHandle(null_handle)
	}
	if !ok {
		// Python gives the errno that belongs to the code its class
		name := match code {
			2, 3 { 'FileNotFoundError' }
			5 { 'PermissionError' }
			else { 'OSError' }
		}
		return value.new_error(name, '[WinError ${code}] ${os.get_error_msg(int(code)).trim_space()}')
	}
	C.CloseHandle(process.h_thread)
	return &Popen{
		pid:     int(process.dw_process_id)
		process: process.h_process
	}
}

// poll tells whether the program has ended, and can wait until then.
fn (mut p Popen) poll(block bool) bool {
	if _ := p.returncode {
		return true
	}
	// WAIT_TIMEOUT
	if C.WaitForSingleObject(p.process, if block { -1 } else { 0 }) == 0x102 {
		return false
	}
	mut code := u32(0)
	C.GetExitCodeProcess(p.process, voidptr(&code))
	C.CloseHandle(p.process)
	p.returncode = int(code)
	return true
}
