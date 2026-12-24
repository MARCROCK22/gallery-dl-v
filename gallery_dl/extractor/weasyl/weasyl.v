// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.weasyl.com/
module weasyl

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https://)?(?:www\.)?weasyl.com/'

// site is what the classes have in common.
const site = Class{
	category:      'weasyl'
	directory_fmt: ['{category}', '{owner_login}']
	filename_fmt:  '{submitid} {title}.{extension}'
	archive_fmt:   '{submitid}'
	root:          'https://www.weasyl.com'
	useragent:     util.useragent_gallerydl
}

pub const classes = [
	Class{
		...site
		name:        'WeasylSubmissionExtractor'
		subcategory: 'submission'
		pattern:     base_pattern + r'(?:~[\w~-]+/submissions|submission|view)/(\d+)'
		example:     'https://www.weasyl.com/~USER/submissions/12345/TITLE'
		new:         fn () Site {
			return &WeasylSubmission{}
		}
	},
	Class{
		...site
		name:        'WeasylSubmissionsExtractor'
		subcategory: 'submissions'
		pattern:     base_pattern + r'(?:~|submissions/)([\w~-]+)/?$'
		example:     'https://www.weasyl.com/submissions/USER'
		new:         fn () Site {
			return &WeasylSubmissions{}
		}
	},
	Class{
		...site
		name:          'WeasylFolderExtractor'
		subcategory:   'folder'
		directory_fmt: ['{category}', '{owner_login}', '{folder_name}']
		pattern:       base_pattern + r'submissions/([\w~-]+)\?folderid=(\d+)'
		example:       'https://www.weasyl.com/submissions/USER?folderid=12345'
		new:           fn () Site {
			return &WeasylFolder{}
		}
	},
	Class{
		...site
		name:         'WeasylJournalExtractor'
		subcategory:  'journal'
		filename_fmt: '{journalid} {title}.{extension}'
		archive_fmt:  '{journalid}'
		pattern:      base_pattern + r'journal/(\d+)'
		example:      'https://www.weasyl.com/journal/12345'
		new:          fn () Site {
			return &WeasylJournal{}
		}
	},
	Class{
		...site
		name:         'WeasylJournalsExtractor'
		subcategory:  'journals'
		filename_fmt: '{journalid} {title}.{extension}'
		archive_fmt:  '{journalid}'
		pattern:      base_pattern + r'journals/([\w~-]+)'
		example:      'https://www.weasyl.com/journals/USER'
		new:          fn () Site {
			return &WeasylJournals{}
		}
	},
	Class{
		...site
		name:          'WeasylFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', '{user}', 'Favorites']
		pattern:       base_pattern + r'favorites(?:\?userid=(\d+)|/([^/?#]+))'
		example:       'https://www.weasyl.com/favorites?userid=12345'
		new:           fn () Site {
			return &WeasylFavorite{}
		}
	},
]

// Weasyl is the base of the weasyl extractors.
struct Weasyl {
	extractor.Extractor
}

fn populate_submission(data Value) !bool {
	// Some submissions don't have content and can be skipped
	if data.at('media')!.has('submission') {
		url := data.at('media', 'submission')!.idx(0)!.at('url')!
		data.set('url', url)
		data.set('date', dt.parse_iso(value.slice(data.at('posted_at')!.to_str()!, 0, 19)))
		text.nameext_from_url(url.str(), data)
		return true
	}
	return false
}

fn (mut x Weasyl) init() ! {
	api_key := x.config('api-key')
	if api_key.is_none() {
		x.session.headers.set_none('X-Weasyl-API-Key')
	} else {
		x.session.headers.set('X-Weasyl-API-Key', api_key.str())
	}
}

fn (mut x Weasyl) request_submission(submitid string) !Value {
	return x.request_json('${x.root}/api/submissions/${submitid}/view')!
}

fn (mut x Weasyl) retrieve_journal(journalid string) !Value {
	data := x.request_json('${x.root}/api/journals/${journalid}/view')!
	data.set('extension', 'html')
	data.set('html', 'text:' + data.at('content')!.to_str()!)
	data.set('date', dt.parse_iso(data.at('posted_at')!))
	return data
}

// submissions emits the submissions of a user, or of one of their folders. Upstream yields a
// Message.Url for each.
fn (mut x Weasyl) submissions(owner_login string, folderid Value, emit Emit) ! {
	metadata := x.config('metadata').truthy()
	url := '${x.root}/api/users/${owner_login}/gallery'
	params := value.dict({
		'nextid':   value.none_
		'folderid': folderid
	})

	for {
		data := x.request_json(url, params: params)!
		for item in data.at('submissions')!.iter()! {
			submission := if metadata {
				x.request_submission(item.at('submitid')!.str())!
			} else {
				item
			}
			if populate_submission(submission)! {
				submission.set('folderid', folderid)
				// Do any submissions have more than one url? If so
				// a urllist of the submission array urls would work.
				emit(submission)!
			}
		}
		nextid := data.at('nextid')!
		if !nextid.truthy() {
			return
		}
		params.set('nextid', nextid)
	}
}

struct WeasylSubmission {
	Weasyl
mut:
	submitid string
}

fn (mut x WeasylSubmission) setup() ! {
	x.submitid = x.group(0)
}

fn (mut x WeasylSubmission) items() ! {
	data := x.request_submission(x.submitid)!
	if populate_submission(data)! {
		x.yield_directory(data)!
		x.yield_url(data.get('url').str(), data)!
	}
}

struct WeasylSubmissions {
	Weasyl
mut:
	owner_login string
}

fn (mut x WeasylSubmissions) setup() ! {
	x.owner_login = x.group(0)
}

fn (mut x WeasylSubmissions) items() ! {
	x.yield_directory(v({
		'owner_login': x.owner_login
	}))!
	x.submissions(x.owner_login, value.none_, fn [mut x] (data Value) ! {
		x.yield_url(data.get('url').str(), data)!
	})!
}

struct WeasylFolder {
	Weasyl
mut:
	owner_login string
	folderid    string
	started     bool // whether there has been a submission
}

fn (mut x WeasylFolder) setup() ! {
	x.owner_login, x.folderid = x.group(0), x.group(1)
}

fn (mut x WeasylFolder) items() ! {
	x.submissions(x.owner_login, v(x.folderid), fn [mut x] (data Value) ! {
		if !x.started {
			x.started = true
			// Folder names are only on single submission api calls
			details := x.request_submission(data.at('submitid')!.str())!
			x.yield_directory(details)!
		}
		x.yield_url(data.get('url').str(), data)!
	})!
	if !x.started {
		return value.new_error('RuntimeError', 'generator raised StopIteration')
	}
}

struct WeasylJournal {
	Weasyl
mut:
	journalid string
}

fn (mut x WeasylJournal) setup() ! {
	x.journalid = x.group(0)
}

fn (mut x WeasylJournal) items() ! {
	data := x.retrieve_journal(x.journalid)!
	x.yield_directory(data)!
	x.yield_url(data.get('html').str(), data)!
}

struct WeasylJournals {
	Weasyl
mut:
	owner_login string
}

fn (mut x WeasylJournals) setup() ! {
	x.owner_login = x.group(0)
}

fn (mut x WeasylJournals) items() ! {
	x.yield_directory(v({
		'owner_login': x.owner_login
	}))!

	url := '${x.root}/journals/${x.owner_login}'
	page := x.request(url)!.text()
	for journalid in text.extract_iter(page, 'href="/journal/', '/') {
		data := x.retrieve_journal(journalid)!
		x.yield_url(data.get('html').str(), data)!
	}
}

struct WeasylFavorite {
	Weasyl
}

fn (mut x WeasylFavorite) items() ! {
	username := x.group(1)
	mut owner_login := username
	mut lastid := ''
	mut path := if username != '' { '/favorites/' + username } else { '/favorites' }
	mut params := value.dict({
		'userid':  if x.has_group(0) { v(x.group(0)) } else { value.none_ }
		'feature': v('submit')
	})

	for {
		page := x.request(x.root + path, params: params)!.text()
		mut pos := page.index('id="favorites-content"') or {
			return value.new_error('ValueError', 'substring not found')
		}

		if owner_login == '' {
			owner_login = text.extr(page, '<a href="/~', '"')
		}

		for submitid in text.extract_iter(page, '/submissions/', '/', pos) {
			if submitid == lastid {
				continue
			}
			lastid = submitid

			submission := x.request_submission(submitid)!
			if populate_submission(submission)! {
				submission.set('user', owner_login)
				x.yield_directory(submission)!
				x.yield_url(submission.get('url').str(), submission)!
			}
		}

		pos = text.index(page, '">Next (', pos) or { return }
		path = text.unescape(text.rextr(page, 'href="', '"', pos: pos))
		params = value.none_
	}
}
