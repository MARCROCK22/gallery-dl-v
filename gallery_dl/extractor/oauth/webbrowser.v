module oauth

import os
import time
import gallery_dl.util

// Python's webbrowser module: which browser get() finds, and how open() starts it

enum Kind {
	generic         // started with a command and without remote functionality
	background      // to be started in the background
	unix            // with remote functionality
	konqueror       // the KDE File Manager
	windows_default // what Windows has for URLs
	osascript       // of macOS
}

struct Browser {
	kind Kind
	name string
	args []string = ['%s']
	// remote_args are the arguments for an instance that already runs
	remote_args []string = ['%s']
	// terminal is set for a browser that needs the terminal
	terminal bool
}

struct Browsers {
mut:
	known        map[string]Browser
	order        []string // Preference order of available browsers
	os_preferred string   // The preferred browser
}

// find_browser is webbrowser.get(). There is none without a runnable browser.
fn find_browser() ?Browser {
	mut b := Browsers{}
	b.register_standard_browsers()
	name := b.order[0] or { return none }
	if name.contains('%s') {
		// User gave us a command line, split it into name and args
		cmdline := split_command(name)
		if cmdline.last() == '&' {
			return Browser{
				kind: .background
				name: cmdline[0]
				args: cmdline[1..cmdline.len - 1]
			}
		}
		return Browser{
			name: cmdline[0]
			args: cmdline[1..]
		}
	}
	return b.known[name.to_lower()] or { return none }
}

fn which(name string) bool {
	return os.exists_in_system_path(name)
}

fn (mut b Browsers) register(name string, browser Browser, preferred bool) {
	b.known[name.to_lower()] = browser

	// Preferred browsers go to the front of the list.
	// Need to match to the default browser returned by xdg-settings, which
	// may be of the form e.g. "firefox.desktop".
	if preferred || b.os_preferred.contains(name) {
		b.order.prepend(name)
	} else {
		b.order << name
	}
}

// add registers a browser if it is installed.
fn (mut b Browsers) add(browser Browser) {
	if which(browser.name) {
		b.register(browser.name, browser, false)
	}
}

// synthesize attempts to create a controller for an entry in the BROWSER environment variable from
// an existing one.
fn (b &Browsers) synthesize(browser string) ?Browser {
	cmd := browser.fields()[0] or { return none }
	if !which(cmd) {
		return none
	}
	name := os.base(cmd)
	controller := b.known[name.to_lower()] or { return none }
	// now attempt to clone to fit the new name:
	if name.to_lower() != os.base(controller.name) {
		return none
	}
	return Browser{
		...controller
		name: browser
	}
}

fn (mut b Browsers) register_x_browsers() {
	// use xdg-open if around
	b.add(kind: .background, name: 'xdg-open')

	// Opens an appropriate browser for the URL scheme according to
	// freedesktop.org settings (GNOME, KDE, XFCE, etc.)
	b.add(kind: .background, name: 'gio', args: ['open', '--', '%s'])

	xdg_desktop := os.getenv('XDG_CURRENT_DESKTOP').split(':')

	// The default GNOME3 browser
	if 'GNOME' in xdg_desktop || os.getenv_opt('GNOME_DESKTOP_SESSION_ID') != none {
		b.add(kind: .background, name: 'gvfs-open')
	}

	// The default KDE browser
	if 'KDE' in xdg_desktop || os.getenv_opt('KDE_FULL_SESSION') != none {
		b.add(kind: .konqueror, name: 'kfmclient')
	}

	// Common symbolic link for the default X11 browser
	b.add(kind: .background, name: 'x-www-browser')

	// The Mozilla browsers
	for name in ['firefox', 'iceweasel', 'seamonkey', 'mozilla-firefox', 'mozilla'] {
		b.add(kind: .unix, name: name)
	}

	// Konqueror/kfm, the KDE browser.
	b.add(kind: .konqueror, name: if which('kfm') { 'kfm' } else { 'konqueror' })

	// Gnome's Epiphany
	b.add(kind: .unix, name: 'epiphany', remote_args: ['-n', '%s'])

	// Google Chrome/Chromium browsers, Opera, Microsoft Edge
	for name in ['google-chrome', 'chrome', 'chromium', 'chromium-browser', 'opera', 'microsoft-edge'] {
		b.add(kind: .unix, name: name)
	}
}

fn (mut b Browsers) register_standard_browsers() {
	$if macos {
		b.register('MacOSX', Browser{ kind: .osascript, name: 'default' }, false)
		for name in ['chrome', 'firefox', 'safari'] {
			b.register(name, Browser{ kind: .osascript, name: name }, false)
		}
	}

	if util.windows {
		// First try to use the default Windows browser
		b.register('windows-default', Browser{ kind: .windows_default }, false)

		// Detect some common Windows browsers
		edge := 'Microsoft\\Edge\\Application\\msedge.exe'
		for name in ['firefox', 'seamonkey', 'mozilla', 'chrome', 'opera',
			os.join_path(os.getenv_opt('PROGRAMFILES(x86)') or { 'C:\\Program Files (x86)' }, edge),
			os.join_path(os.getenv_opt('PROGRAMFILES') or { 'C:\\Program Files' }, edge)] {
			b.add(kind: .background, name: name)
		}
	} else {
		// Prefer X browsers if present
		//
		// NOTE: Do not check for X11 browser on macOS,
		// XQuartz installation sets a DISPLAY environment variable and will
		// autostart when someone tries to access the display. Mac users in
		// general don't need an X11 browser.
		if os.user_os() != 'macos'
			&& (os.getenv('DISPLAY') != '' || os.getenv('WAYLAND_DISPLAY') != '') {
			res := os.execute('xdg-settings get default-web-browser 2>/dev/null')
			if res.exit_code == 0 {
				b.os_preferred = res.output.trim_space()
			}
			b.register_x_browsers()
		}

		// Also try console browsers
		if os.getenv('TERM') != '' {
			// Common symbolic link for the default text-based browser
			b.add(name: 'www-browser')
			// The Links/elinks browsers <http://links.twibright.com/>
			b.add(name: 'links')
			b.add(
				kind:        .unix
				name:        'elinks'
				remote_args: ['-remote', 'openURL(%s)']
				terminal:    true
			)
			// The Lynx browser <https://lynx.invisible-island.net/>, <http://lynx.browser.org/>
			b.add(name: 'lynx')
			// The w3m browser <http://w3m.sourceforge.net/>
			b.add(name: 'w3m')
		}
	}

	// OK, now that we know what the default preference orders for each
	// platform are, allow user to override them with the BROWSER variable.
	for cmdline in os.getenv('BROWSER').split(os.path_delimiter).reverse() {
		if cmdline != '' {
			b.register(cmdline, b.synthesize(cmdline) or { Browser{ name: cmdline } }, true)
		}
	}
}

fn with_url(args []string, url string) []string {
	return args.map(it.replace('%s', url))
}

// open shows a page, and tells whether that seems to have worked.
fn (b &Browser) open(url string) bool {
	match b.kind {
		.generic {
			mut p := start(b.name, with_url(b.args, url)) or { return false }
			p.wait()
			return p.code == 0
		}
		.background {
			mut p := start(b.name, with_url(b.args, url), session: true) or { return false }
			return p.is_alive()
		}
		.unix {
			return b.open_remote(url)
		}
		.konqueror {
			if mut p := start('kfmclient', ['openURL', url], quiet: true) {
				p.wait()
				// kfmclient's return code unfortunately has no meaning as it seems
				return true
			}
			if mut p := start('konqueror', ['--silent', url], quiet: true, session: true) {
				if p.is_alive() {
					// Should be running now.
					return true
				}
			}
			mut p := start('kfm', ['-d', url], quiet: true, session: true) or { return false }
			return p.is_alive()
		}
		.windows_default {
			os.open_uri(url) or { return false }
			return true
		}
		.osascript {
			mut script := 'open location "${url}"' // opens in default browser
			if b.name != 'default' {
				script = 'tell application "${b.name}"\nactivate\n${script}\nend'
			}
			return os.exec(['/usr/bin/osascript', '-e', script]).exit_code == 0
		}
	}
}

fn (b &Browser) open_remote(url string) bool {
	mut p := start(b.name, with_url(b.remote_args, url),
		quiet:       true
		keep_stdout: b.terminal
		session:     true
	) or { return false }
	// wait at most five seconds. If the subprocess is not finished, the
	// remote invocation has (hopefully) started a new instance.
	for _ in 0 .. 100 {
		if !p.is_alive() {
			break
		}
		time.sleep(50 * time.millisecond)
	}
	if p.is_alive() || p.code == 0 {
		return true
	}

	// remote invocation failed, try straight way
	p = start(b.name, with_url(b.args, url), quiet: !b.terminal, session: true) or { return false }
	if !b.terminal {
		return p.is_alive()
	}
	p.wait()
	return p.code == 0
}

@[params]
struct StartArgs {
	quiet       bool // without the terminal
	keep_stdout bool // but with its output
	session     bool // Ctrl+C is not for this program
}

fn start(name string, args []string, a StartArgs) !&os.Process {
	path := os.find_abs_path_of_executable(name)!
	mut p := os.new_process(path)
	if a.quiet && !util.windows {
		redirections := '</dev/null 2>/dev/null' + if a.keep_stdout { '' } else { ' >/dev/null' }
		mut shell_args := ['-c', 'exec "$0" "$@" ' + redirections, path]
		shell_args << args
		p = os.new_process('/bin/sh')
		p.set_args(shell_args)
	} else {
		p.set_args(args)
	}
	p.use_setsid = a.session
	p.run()
	return p
}

// split_command is Python's shlex.split().
fn split_command(line string) []string {
	mut words := []string{}
	mut word := []u8{}
	mut inside := false // of a word
	mut quote := u8(0)
	for i := 0; i < line.len; i++ {
		c := line[i]
		if quote != 0 {
			if c == quote {
				quote = 0
			} else if c == `\\` && quote == `"` && i + 1 < line.len && line[i + 1] in [
				`"`,
				`\\`,
			] {
				i++
				word << line[i]
			} else {
				word << c
			}
		} else if c in [` `, `\t`, `\r`, `\n`] {
			if inside {
				words << word.bytestr()
				word.clear()
				inside = false
			}
		} else {
			inside = true
			if c in [`"`, `'`] {
				quote = c
			} else if c == `\\` && i + 1 < line.len {
				i++
				word << line[i]
			} else {
				word << c
			}
		}
	}
	if inside {
		words << word.bytestr()
	}
	return words
}
