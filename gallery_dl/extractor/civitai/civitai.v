// Copyright 2024-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.civitai.com/
module civitai

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?civitai\.com'

// site is what the classes have in common.
const site = Class{
	category:         'civitai'
	directory_fmt:    ['{category}', '{user[username]}', 'images']
	filename_fmt:     '{file[id]}.{extension}'
	archive_fmt:      '{file[uuid]}'
	root:             'https://civitai.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:          'CivitaiModelExtractor'
		subcategory:   'model'
		directory_fmt: ['{category}', '{user[username]}', '{model[id]}{model[name]:? //}',
			'{version[id]}{version[name]:? //}']
		pattern:       base_pattern + r'/models/(\d+)(?:/?\?modelVersionId=(\d+))?'
		example:       'https://civitai.com/models/12345/TITLE'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'CivitaiImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'/images/(\d+)'
		example:     'https://civitai.com/images/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'CivitaiCollectionExtractor'
		subcategory:   'collection'
		directory_fmt: ['{category}', '{user_collection[username]}', 'collections',
			'{collection[id]}{collection[name]:? //}']
		pattern:       base_pattern + r'/collections/(\d+)'
		example:       'https://civitai.com/collections/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'CivitaiPostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{username|user[username]}', 'posts',
			'{post[id]}{post[title]:? //}']
		pattern:       base_pattern + r'/posts/(\d+)'
		example:       'https://civitai.com/posts/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'CivitaiTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + '/tag/([^/?&#]+)'
		example:     'https://civitai.com/tag/TAG'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'CivitaiSearchModelsExtractor'
		subcategory: 'search-models'
		pattern:     base_pattern + r'/search/models\?([^#]+)'
		example:     'https://civitai.com/search/models?query=QUERY'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'CivitaiSearchImagesExtractor'
		subcategory: 'search-images'
		pattern:     base_pattern + r'/search/images\?([^#]+)'
		example:     'https://civitai.com/search/images?query=QUERY'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'CivitaiModelsExtractor'
		subcategory: 'models'
		pattern:     base_pattern + r'/models(?:/?\?([^#]+))?(?:$|#)'
		example:     'https://civitai.com/models'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'CivitaiImagesExtractor'
		subcategory: 'images'
		pattern:     base_pattern + r'/images(?:/?\?([^#]+))?(?:$|#)'
		example:     'https://civitai.com/images'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'CivitaiVideosExtractor'
		subcategory: 'videos'
		pattern:     base_pattern + r'/videos(?:/?\?([^#]+))?(?:$|#)'
		example:     'https://civitai.com/videos'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'CivitaiPostsExtractor'
		subcategory: 'posts'
		pattern:     base_pattern + r'/posts(?:/?\?([^#]+))?(?:$|#)'
		example:     'https://civitai.com/posts'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'CivitaiUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     base_pattern + r'/user/([^/?#]+)/?(?:$|\?|#)'
		example:     'https://civitai.com/user/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'CivitaiUserModelsExtractor'
		subcategory: 'user-models'
		pattern:     base_pattern + r'/user/([^/?#]+)/models/?(?:\?([^#]+))?'
		example:     'https://civitai.com/user/USER/models'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'CivitaiUserPostsExtractor'
		subcategory:   'user-posts'
		directory_fmt: ['{category}', '{username|user[username]}', 'posts',
			'{post[id]}{post[title]:? //}']
		pattern:       base_pattern + r'/user/([^/?#]+)/posts/?(?:\?([^#]+))?'
		example:       'https://civitai.com/user/USER/posts'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'CivitaiUserImagesExtractor'
		subcategory: 'user-images'
		pattern:     base_pattern + r'/user/([^/?#]+)/images/?(?:\?([^#]+))?'
		example:     'https://civitai.com/user/USER/images'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'CivitaiUserVideosExtractor'
		subcategory:   'user-videos'
		directory_fmt: ['{category}', '{username|user[username]}', 'videos']
		pattern:       base_pattern + r'/user/([^/?#]+)/videos/?(?:\?([^#]+))?'
		example:       'https://civitai.com/user/USER/videos'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'CivitaiUserCollectionsExtractor'
		subcategory: 'user-collections'
		pattern:     base_pattern + r'/user/([^/?#]+)/collections/?(?:\?([^#]+))?'
		example:     'https://civitai.com/user/USER/collections'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'CivitaiGeneratedExtractor'
		subcategory:   'generated'
		directory_fmt: ['{category}', 'generated']
		filename_fmt:  '{filename}.{extension}'
		pattern:       base_pattern + '/generate'
		example:       'https://civitai.com/generate'
		new:           extractor.unported
	},
]
