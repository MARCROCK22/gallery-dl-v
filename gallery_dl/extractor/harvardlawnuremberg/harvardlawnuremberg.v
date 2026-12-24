// Copyright 2026 Mike Fährmann & varenc
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractor for https://nuremberg.law.harvard.edu/
module harvardlawnuremberg

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          'HarvardlawnurembergDocumentExtractor'
		category:      'harvardlawnuremberg'
		subcategory:   'document'
		directory_fmt: ['{category}', '{document_id} {slug}']
		filename_fmt:  '{document_id}_{num:>03}.{extension}'
		archive_fmt:   '{document_id}_{num}'
		root:          'https://nuremberg.law.harvard.edu'
		pattern:       r'(?:https?://)?nuremberg\.law\.harvard\.edu/documents/(\d+)-([^/?#]+)'
		example:       'https://nuremberg.law.harvard.edu/documents/12345-SLUG'
		new:           extractor.unported
	},
]
