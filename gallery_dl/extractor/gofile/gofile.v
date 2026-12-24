// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://gofile.io/
module gofile

import crypto.sha256
import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, RequestArgs, Site }
import gallery_dl.text
import gallery_dl.value { Value, v }

pub const classes = [
	Class{
		name:          'GofileFolderExtractor'
		category:      'gofile'
		subcategory:   'folder'
		directory_fmt: ['{category}', '{name} ({code})']
		archive_fmt:   '{id}'
		root:          'https://gofile.io'
		pattern:       r'(?:https?://)?(?:www\.)?gofile\.io/d/([^/?#]+)'
		example:       'https://gofile.io/d/ID'
		new:           fn () Site {
			return &GofileFolder{}
		}
	},
]

struct GofileFolder {
	extractor.Extractor
mut:
	api_token string
}

fn (mut x GofileFolder) items() ! {
	recursive := x.config('recursive', v(true)).truthy()
	password := x.config('password')

	mut token := x.config('api-token')
	if !token.truthy() {
		token = x.cache('gofile._create_account', fn [mut x] () !Value {
			return x.create_account()!
		})!
	}
	x.cookies.set('accountToken', token.str(), '.gofile.io')
	x.api_token = token.str()

	folder := x.get_content(x.group(0), password)!
	x.yield_directory(folder)!

	if !folder.get('canAccess').truthy() {
		return exception.authorization('Password required')
	}

	mut contents := [folder]
	mut parent := value.none_
	if folder.has('children') {
		contents = folder.pop('children').values()
		parent = folder
	}

	mut num := 0
	for content in contents {
		content.set('folder', parent)

		typ := content.at('type')!.str()
		if typ == 'file' {
			num++
			content.set('num', num)
			filename, _, extension := text.rpartition(content.at('name')!.str(), '.')
			content.set('filename', filename)
			content.set('extension', extension)
			x.yield_url(content.at('link')!.str(), content)!
		} else if typ == 'folder' {
			id := content.at('id')!.str()
			if recursive {
				content.set('_extractor', 'GofileFolderExtractor')
				x.yield_queue('https://gofile.io/d/' + id, content)!
			} else {
				x.log.debug("Skipping subfolder '${id}'")
			}
		} else {
			x.log.debug("'${content.get('name')}' is of unknown type (${typ})")
		}
	}
}

fn (mut x GofileFolder) request_api(endpoint string, a RequestArgs) !Value {
	response := x.request_json('https://api.gofile.io' + endpoint, a)!

	status := response.at('status')!.str()
	if status != 'ok' {
		if status == 'error-notFound' {
			return exception.not_found('content')
		}
		if status == 'error-passwordRequired' {
			return exception.authorization('Password required')
		}
		return exception.abort('${endpoint} failed (Status: ${status})')
	}

	return response.at('data')!
}

fn (mut x GofileFolder) create_account() !Value {
	x.log.debug('Creating temporary account')
	return x.request_api('/accounts', method: 'POST')!.at('token')!
}

fn (mut x GofileFolder) generate_website_token(lang string) string {
	// https://gofile.io/dist/js/wt.obf.js
	useragent := x.session.headers.get_or('User-Agent', '')
	salt := x.config('salt').or_(v('12af056dacea0b'))
	return sha256.hexhash('${useragent}::${lang}::${x.api_token}::${i64(dt.time() / 14400)}::${salt}')
}

fn (mut x GofileFolder) get_content(content_id string, password Value) !Value {
	params := value.dict({
		'contentFilter': v('')
		'page':          v('1')
		'pageSize':      v('1000')
		'sortField':     v('name')
		'sortDirection': v('1')
		'password':      if password.is_none() {
			value.none_
		} else {
			v(sha256.hexhash(password.str()))
		}
	})
	headers := {
		'Authorization':   'Bearer ' + x.api_token
		'X-Website-Token': x.generate_website_token('en-US')
		'X-BL':            'en-US'
	}
	return x.request_api('/contents/' + content_id, params: params, headers: headers)!
}
