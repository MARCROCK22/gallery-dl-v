module main

import os
import gallery_dl.version

fn main() {
	if '--version' in os.args {
		println(version.version)
	}
}
