// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// generate ROOT [PART...]: write the files that are made from the options and extractors of gallery-dl:
// the parts `completion`, `man`, `options` and `supportedsites`, or all of them. ROOT is the directory
// of the repository. These are upstream's scripts/completion_*.py, man.py, options.py and
// supportedsites.py.
module main

import os
import gallery_dl.sites

fn main() {
	root := os.args[1] or {
		eprintln('usage: generate ROOT [completion] [man] [options] [supportedsites]')
		exit(2)
	}
	mut parts := os.args[2..].clone()
	if parts.len == 0 {
		parts = ['completion', 'man', 'options', 'supportedsites']
	}
	for part in parts {
		match part {
			'completion' {
				write(root, 'data/completion/gallery-dl', completion_bash())!
				write(root, 'data/completion/gallery-dl.fish', completion_fish())!
				write(root, 'data/completion/_gallery-dl', completion_zsh())!
			}
			'man' {
				configuration := os.read_file(os.join_path(root, 'docs', 'configuration.rst'))!
				write(root, 'data/man/gallery-dl.1', gallery_dl_1())!
				write(root, 'data/man/gallery-dl.conf.5', gallery_dl_conf_5(configuration))!
			}
			'options' {
				write(root, 'docs/options.md', options())!
			}
			'supportedsites' {
				sites.load()
				write(root, 'docs/supportedsites.md', supported_sites())!
			}
			else {
				eprintln("generate: unknown part '${part}'")
				exit(2)
			}
		}
	}
}

fn write(root string, name string, content string) ! {
	path := os.join_path(root, ...name.split('/'))
	os.mkdir_all(os.dir(path))!
	os.write_file(path, content)!
	println(name)
}
