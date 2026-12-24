// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.weasyl.com/
module weasyl

import gallery_dl.extractor { Class }
import gallery_dl.util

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
		new:         extractor.unported
	},
	Class{
		...site
		name:        'WeasylSubmissionsExtractor'
		subcategory: 'submissions'
		pattern:     base_pattern + r'(?:~|submissions/)([\w~-]+)/?$'
		example:     'https://www.weasyl.com/submissions/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'WeasylFolderExtractor'
		subcategory:   'folder'
		directory_fmt: ['{category}', '{owner_login}', '{folder_name}']
		pattern:       base_pattern + r'submissions/([\w~-]+)\?folderid=(\d+)'
		example:       'https://www.weasyl.com/submissions/USER?folderid=12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:         'WeasylJournalExtractor'
		subcategory:  'journal'
		filename_fmt: '{journalid} {title}.{extension}'
		archive_fmt:  '{journalid}'
		pattern:      base_pattern + r'journal/(\d+)'
		example:      'https://www.weasyl.com/journal/12345'
		new:          extractor.unported
	},
	Class{
		...site
		name:         'WeasylJournalsExtractor'
		subcategory:  'journals'
		filename_fmt: '{journalid} {title}.{extension}'
		archive_fmt:  '{journalid}'
		pattern:      base_pattern + r'journals/([\w~-]+)'
		example:      'https://www.weasyl.com/journals/USER'
		new:          extractor.unported
	},
	Class{
		...site
		name:          'WeasylFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', '{user}', 'Favorites']
		pattern:       base_pattern + r'favorites(?:\?userid=(\d+)|/([^/?#]+))'
		example:       'https://www.weasyl.com/favorites?userid=12345'
		new:           extractor.unported
	},
]
