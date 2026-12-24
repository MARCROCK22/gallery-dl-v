// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://cgcosplay.org/
module cgcosplay

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Value, v }

pub const classes = [
	Class{
		name:             'CgcosplayPostExtractor'
		category:         'cgcosplay'
		subcategory:      'post'
		directory_fmt:    ['{category}', '{post_id} {title}']
		filename_fmt:     '{num:>03} {filename[:180]}.{extension}'
		archive_fmt:      '{post_id}_{num}'
		root:             'https://cgcosplay.org'
		request_interval: '0.5-1.5'
		pattern:          r'(?:https?://)?(?:www\.)?cgcosplay\.org/(\d+)'
		example:          'https://cgcosplay.org/12345/'
		new:              fn () Site {
			return &CgcosplayPost{}
		}
	},
]

const file_pattern = r"(?s)<(?:figure class='gallery-item(.+?)</figure>|iframe([^>]+))"

// CgcosplayPost is for individual cgcosplay posts.
struct CgcosplayPost {
	extractor.Extractor
}

fn (mut x CgcosplayPost) items() ! {
	post_id := x.group(0)
	url := '${x.root}/${post_id}/'
	page := x.request(url, notfound: x.subcategory)!.text()

	mut extr := text.extract_from(page)
	descr := extr.get('name="description" content="', '"')
	mut title := extr.get('<h2', '<')
	if title == '' {
		title = extr.get('<title', '<').replace(' – CG Cosplay', '')
	}
	categories := text.extract_iter(extr.get('itemprop="about"', '</li>'),
		'href="https://cgcosplay.org/category/', '/')
	mut date := extr.get('<time>', '<')
	tags := text.extract_iter(extr.get('itemprop="about"', '</li>'),
		'href="https://cgcosplay.org/tag/', '/')
	date = '${date} ${extr.get('<time>', '<')}'

	data := value.dict({
		'post_id':     v(text.parse_int(post_id))
		'title':       v(text.unescape(text.strip(title[(title.index('>') or { -1 }) + 1..])))
		'date':        v(dt.parse(date, '%B %d, %Y %I:%M %p'))
		'tags':        v(tags.map(text.unquote(it)))
		'categories':  v(categories.map(text.unquote(it)))
		'description': v(text.unescape(descr))
	})

	files := x.files(page)!
	data.set('count', files.len)

	x.yield_directory(data)!
	for i, file in files {
		data.set('num', i + 1)
		file_url := file.at('url')!.str()
		file.update(data)
		x.yield_url(file_url, text.nameext_from_url(file_url, file))!
	}
}

fn (mut x CgcosplayPost) files(page string) ![]Value {
	mut seen := map[string]bool{}
	mut files := []Value{}
	videos := x.config('videos', v(true)).truthy()

	for groups in re.re(file_pattern).findall_groups(page) {
		figure, iframe := groups[0], groups[1]
		if figure != '' {
			// images from the elementor image-gallery widgets
			url := text.extr(figure, 'src="', '"')
			if url.contains('wp-content/uploads/') && url !in seen {
				seen[url] = true
				files << value.dict({
					'url':    v(url)
					'width':  v(text.parse_int(text.extr(figure, 'width="', '"')))
					'height': v(text.parse_int(text.extr(figure, 'height="', '"')))
				})
			}
		} else if videos {
			// iframe video embed
			url := text.extr(iframe, 'src="', '"')
			if url != '' && url !in seen {
				seen[url] = true
				headers := {
					'Referer': x.root + '/'
				}
				embed := x.request(text.unescape(url), headers: headers)!.text()
				m3u8 := text.extr(embed, "var urlPlaylistUrl = '", "'")
				if m3u8 != '' {
					files << value.dict({
						'url':                    v('ytdl:' + m3u8)
						'_ytdl_manifest':         v('hls')
						'_ytdl_manifest_headers': v(headers)
						'_ytdl_extra':            value.dict({
							'http_headers': v(headers)
						})
					})
				}
			}
		}
	}
	return files
}
