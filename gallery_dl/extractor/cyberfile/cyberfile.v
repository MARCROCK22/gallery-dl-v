// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://cyberfile.me/
module cyberfile

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?cyberfile\.me'

// site is what the classes have in common.
const site = Class{
	category: 'cyberfile'
	root:     'https://cyberfile.me'
}

pub const classes = [
	Class{
		...site
		name:        'CyberfileFolderExtractor'
		subcategory: 'folder'
		pattern:     base_pattern + '/folder/([0-9a-f]+)'
		example:     'https://cyberfile.me/folder/0123456789abcdef/NAME'
		new:         fn () Site {
			return &CyberfileFolder{}
		}
	},
	Class{
		...site
		name:        'CyberfileSharedExtractor'
		subcategory: 'shared'
		pattern:     base_pattern + '/shared/([a-zA-Z0-9]+)'
		example:     'https://cyberfile.me/shared/AbCdEfGhIjK'
		new:         fn () Site {
			return &CyberfileShared{}
		}
	},
	Class{
		...site
		name:          'CyberfileFileExtractor'
		subcategory:   'file'
		directory_fmt: ['{category}', '{uploader}', '{folder}']
		pattern:       base_pattern + '/([a-zA-Z0-9]+)'
		example:       'https://cyberfile.me/AbCdE'
		new:           fn () Site {
			return &CyberfileFile{}
		}
	},
]

struct Cyberfile {
	extractor.Extractor
}

fn (mut x Cyberfile) request_api(endpoint string, data Value) !Value {
	url := x.root + endpoint
	headers := {
		'X-Requested-With': 'XMLHttpRequest'
		'Origin':           x.root
	}
	mut resp := x.request_json(url, method: 'POST', headers: headers, data: data)!

	if resp.get_or('javascript', '').str().contains('albumPasswordModel') {
		url_pw := x.root + '/ajax/folder_password_process'
		_, password := x.get_auth_info(password: true)!
		folder_id := text.extr(resp.at('html')!.str(), '<input type="hidden" value="', '"')
		data_pw := v({
			'folderPassword': password.str()
			'folderId':       folder_id
			'submitme':       '1'
		})
		resp = x.request_json(url_pw, method: 'POST', headers: headers, data: data_pw)!
		if !resp.get('success').truthy() {
			return exception.authorization("'${resp.get('msg')}'")
		}
		resp = x.request_json(url, method: 'POST', headers: headers, data: data)!
	}

	return resp
}

struct CyberfileFolder {
	Cyberfile
}

fn (mut x CyberfileFolder) items() ! {
	folder_hash := x.group(0)
	folder_url := '${x.root}/folder/${folder_hash}'
	folder_num := text.extr(x.request(folder_url)!.text(), "ages('folder', '", "'")

	extract_folders := re.re(r'sharing-url="([^"]+)')
	extract_files := re.re(r'dtfullurl="([^"]+)')
	recursive := x.config('recursive', v(true)).truthy()
	perpage := 600

	data := value.dict({
		'pageType':      v('folder')
		'nodeId':        v(folder_num)
		'pageStart':     v(1)
		'perPage':       v(perpage)
		'filterOrderBy': v('')
	})
	resp := x.request_api('/account/ajax/load_files', data)!
	html := resp.at('html')!.str()

	folder := value.dict({
		'folder_hash': v(folder_hash)
		'folder_num':  v(text.parse_int(folder_num))
		'folder':      resp.at('page_title')!
	})

	for {
		folders := extract_folders.findall(html)
		if recursive && folders.len > 0 {
			folder.set('_extractor', 'CyberfileFolderExtractor')
			for url in folders {
				x.yield_queue(url, folder)!
			}
		}

		files := extract_files.findall(html)
		if files.len > 0 {
			folder.set('_extractor', 'CyberfileFileExtractor')
			for url in files {
				x.yield_queue(url, folder)!
			}
		}

		if folders.len + files.len < perpage {
			return
		}
		data.set('pageStart', data.get('pageStart').int() + 1)
		// upstream does not look at the next page, and goes on with the HTML of the first one
		x.request_api('/account/ajax/load_files', data)!
	}
}

struct CyberfileShared {
	Cyberfile
}

fn (mut x CyberfileShared) items() ! {
	// get 'filehosting' cookie
	x.request('${x.root}/shared/${x.group(0)}', method: 'HEAD')!

	resp := x.request_api('/account/ajax/load_files', v({
		'pageType':      'nonaccountshared'
		'nodeId':        ''
		'pageStart':     '1'
		'perPage':       '500'
		'filterOrderBy': ''
	}))!

	html := resp.at('html')!.str()
	pos := (html.index('<!-- /.navbar-collapse -->') or { -1 }) + 26

	folder := v({
		'_extractor': 'CyberfileFolderExtractor'
	})
	for url in text.extract_iter(html, 'sharing-url="', '"', pos) {
		x.yield_queue(url, folder)!
	}

	file := v({
		'_extractor': 'CyberfileFileExtractor'
	})
	for url in text.extract_iter(html, 'dtfullurl="', '"', pos) {
		x.yield_queue(url, file)!
	}
}

struct CyberfileFile {
	Cyberfile
}

fn (mut x CyberfileFile) items() ! {
	file_id := x.group(0)
	file_num := text.extr(x.request('${x.root}/${file_id}')!.text(), 'owFileInformation(',
		')')

	resp := x.request_api('/account/ajax/file_details', v({
		'u': file_num
	}))!
	mut extr := text.extract_from(resp.at('html')!.str())
	info := text.split_html(extr.get('class="text-section">', '</span>'))
	folder := if info.len > 1 { info[0] } else { '' }

	file := value.dict({
		'file_id':     v(file_id)
		'file_num':    v(text.parse_int(file_num))
		'name':        resp.at('page_title')!
		'folder':      v(folder)
		'uploader':    v(text.strip(value.slice(v(info).idx(-1)!.str(), 2)))
		'size':        v(text.parse_bytes(value.slice(text.remove_html(extr.get('Filesize:',
			'</tr>')), 0, -1)))
		'tags':        v(text.split_html(extr.get('Keywords:', '</tr>')))
		'date':        v(dt.parse(text.remove_html(extr.get('Uploaded:', '</tr>')), '%d/%m/%Y %H:%M:%S'))
		'permissions': v(text.remove_html(extr.get('Permissions:', '</tr>')).split(' &amp; '))
	})

	url := extr.get("openUrl('", "'")
	file.set('file_url', url)
	text.nameext_from_url(file.get('name').or_(v(url)).str(), file)
	x.yield_directory(file)!
	x.yield_url(url, file)!
}
