// Copyright 2022-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://soundgasm.net/
module soundgasm

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?soundgasm\.net/u(?:ser)?'

// site is what the classes have in common.
const site = Class{
	category:         'soundgasm'
	directory_fmt:    ['{category}', '{user}']
	filename_fmt:     '{title}.{extension}'
	archive_fmt:      '{user}_{slug}'
	root:             'https://soundgasm.net'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'SoundgasmAudioExtractor'
		subcategory: 'audio'
		pattern:     base_pattern + '/([^/?#]+)/([^/?#]+)'
		example:     'https://soundgasm.net/u/USER/TITLE'
		new:         fn () Site {
			return &SoundgasmAudio{}
		}
	},
	Class{
		...site
		name:        'SoundgasmUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/([^/?#]+)/?\$'
		example:     'https://soundgasm.net/u/USER'
		new:         fn () Site {
			return &SoundgasmUser{}
		}
	},
]

// SoundgasmSite is what SoundgasmExtractor.items() calls.
interface SoundgasmSite {
	Site
mut:
	extract_sound(url string) !Value
	sounds() ![]string
}

struct Soundgasm {
	extractor.Extractor
mut:
	user string
}

// sound_items is SoundgasmExtractor.items().
fn sound_items(mut s SoundgasmSite) ! {
	mut x := s.base()
	for sound_url in s.sounds()! {
		sound := s.extract_sound(sound_url)!
		url := sound.at('url')!.str()
		x.yield_directory(sound)!
		x.yield_url(url, text.nameext_from_url(url, sound))!
	}
}

fn (mut x Soundgasm) extract_sound(url string) !Value {
	mut extr := text.extract_from(x.request(url)!.text())

	parts := text.rsplit(url.trim_right('/'), '/', 2)
	if parts.len < 3 {
		return value.new_error('ValueError', 'not enough values to unpack (expected 3, got ${parts.len})')
	}
	title := text.unescape(extr.get('aria-label="title">', '<'))
	description := text.unescape(text.remove_html(extr.get('class="jp-description">', '</div>')))

	formats := extr.get('"setMedia", {', '}')

	return v({
		'user':        parts[1]
		'slug':        parts[2]
		'title':       title
		'description': description
		'url':         text.extr(formats, ': "', '"')
	})
}

// SoundgasmAudio is for audio clips from soundgasm.net.
struct SoundgasmAudio {
	Soundgasm
mut:
	slug string
}

fn (mut x SoundgasmAudio) setup() ! {
	x.user, x.slug = x.group(0), x.group(1)
}

fn (mut x SoundgasmAudio) items() ! {
	sound_items(mut x)!
}

fn (mut x SoundgasmAudio) sounds() ![]string {
	return ['${x.root}/u/${x.user}/${x.slug}']
}

// SoundgasmUser is for all sounds from a soundgasm user.
struct SoundgasmUser {
	Soundgasm
}

fn (mut x SoundgasmUser) setup() ! {
	x.user = x.group(0)
}

fn (mut x SoundgasmUser) items() ! {
	sound_items(mut x)!
}

fn (mut x SoundgasmUser) sounds() ![]string {
	page := x.request(x.root + '/user/' + x.user)!.text()
	return text.extract_iter(page, 'class="sound-details">', '</a>').map(text.extr(it, '<a href="',
		'"'))
}
