// Copyright 2014-2019 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Downloader module for text: URLs
module downloader

import gallery_dl.hooks
import gallery_dl.path

@[heap]
pub struct TextDownloader {
	DownloaderBase
}

fn new_text_downloader(mut job hooks.Job) !Downloader {
	return &TextDownloader{
		DownloaderBase: new_base('text', mut job)!
	}
}

pub fn (mut d TextDownloader) download(url string, mut pathfmt path.PathFormat) !bool {
	if d.part {
		pathfmt.part_enable(d.partdir)!
	}
	d.out.start(pathfmt.path)!
	mut fp, _ := open(pathfmt, 'wb')!
	defer {
		fp.close()
	}
	write(mut fp, url['text:'.len..].bytes())!
	return true
}
