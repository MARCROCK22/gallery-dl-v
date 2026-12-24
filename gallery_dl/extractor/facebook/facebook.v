// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.facebook.com/
module facebook

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:[\w-]+\.)?facebook\.com'

// site is what the classes have in common.
const site = Class{
	category:      'facebook'
	directory_fmt: ['{category}', '{username}', '{title}{set_id:? (/)/}']
	filename_fmt:  '{id}.{extension}'
	archive_fmt:   '{id}.{extension}'
	root:          'https://www.facebook.com'
}

pub const classes = [
	Class{
		...site
		name:        'FacebookPhotoExtractor'
		subcategory: 'photo'
		pattern:     base_pattern + r'/(?:[^/?#]+/photos/[^/?#]+/|photo(?:.php)?/?\?(?:[^&#]+&)*fbid=)([^/?&#]+)[^/?#]*(?<!&setextract)$'
		example:     'https://www.facebook.com/photo/?fbid=PHOTO_ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FacebookSetExtractor'
		subcategory: 'set'
		pattern:     base_pattern + r'/(?:(?:media/set|photo)/?\?(?:[^&#]+&)*set=([^&#]+)[^/?#]*(?<!&setextract)$|[^/?#]+/posts/([^/?#]+)|photo/\?(?:[^&#]+&)*fbid=([^/?&#]+)&set=([^/?&#]+)&setextract|(?:groups/)?(?:[^/?#]+/)?(?:permalink|posts)(?:\.php)?(?:/(\d+)|\?\w+=([^/?#]+))|events/[^/?#]+/\??post_id=(\d+))'
		example:     'https://www.facebook.com/media/set/?set=SET_ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'FacebookVideoExtractor'
		subcategory:   'video'
		directory_fmt: ['{category}', '{username}', '{subcategory}']
		pattern:       base_pattern + r'/(?:[^/?#]+/videos/|watch/?\?v=)([^/?&#]+)'
		example:       'https://www.facebook.com/watch/?v=VIDEO_ID'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'FacebookInfoExtractor'
		subcategory:   'info'
		directory_fmt: ['{category}', '{username}']
		pattern:       base_pattern + r'/(?!media/|photo/|photo.php|watch/|permalink.php)(?:profile\.php\?id=|people/[^/?#]+/)?([^/?&#]+)/info'
		example:       'https://www.facebook.com/USERNAME/info'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'FacebookAlbumsExtractor'
		subcategory: 'albums'
		pattern:     base_pattern + r'/(?!media/|photo/|photo.php|watch/|permalink.php)(?:profile\.php\?id=|people/[^/?#]+/)?([^/?&#]+)/photos_albums(?:/([^/?#]+))?'
		example:     'https://www.facebook.com/USERNAME/photos_albums'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FacebookPhotosExtractor'
		subcategory: 'photos'
		pattern:     base_pattern + r'/(?!media/|photo/|photo.php|watch/|permalink.php)(?:profile\.php\?id=|people/[^/?#]+/)?([^/?&#]+)/photos(?:_by)?'
		example:     'https://www.facebook.com/USERNAME/photos'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FacebookAvatarExtractor'
		subcategory: 'avatar'
		pattern:     base_pattern + r'/(?!media/|photo/|photo.php|watch/|permalink.php)(?:profile\.php\?id=|people/[^/?#]+/)?([^/?&#]+)/avatar'
		example:     'https://www.facebook.com/USERNAME/avatar'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FacebookUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     base_pattern + r'/(?!media/|photo/|photo.php|watch/|permalink.php)(?:profile\.php\?id=|people/[^/?#]+/)?([^/?&#]+)/?(?:$|\?|#)'
		example:     'https://www.facebook.com/USERNAME'
		new:         extractor.unported
	},
]
