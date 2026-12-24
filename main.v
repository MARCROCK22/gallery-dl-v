module main

import os
import gallery_dl.cli
import gallery_dl.downloader.ytdl as _
import gallery_dl.sites

fn main() {
	sites.load()
	exit(cli.run(os.args[1..], docs: sites.docs))
}
