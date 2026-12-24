module main

// the names of categories that are not only capitalized
const category_names = {
	'2chan':                 'Futaba Channel'
	'35photo':               '35PHOTO'
	'adultempire':           'Adult Empire'
	'agnph':                 'AGNPH'
	'ahottie':               'AHottie'
	'aibooru':               'AIBooru'
	'allgirlbooru':          'All girl'
	'allporncomic':          'AllPornComic'
	'ao3':                   'Archive of Our Own'
	'archivedmoe':           'Archived.Moe'
	'archiveofsins':         'Archive of Sins'
	'arena':                 'Are.na'
	'artstation':            'ArtStation'
	'aryion':                "Eka's Portal"
	'atfbooru':              'ATFBooru'
	'atfforum':              'All The Fallen'
	'azurlanewiki':          'Azur Lane Wiki'
	'b4k':                   'arch.b4k.dev'
	'baraag':                'baraag'
	'batoto':                'BATO.TO'
	'bbc':                   'BBC'
	'blacktowhite':          'BlacktoWhite'
	'booth':                 'BOOTH'
	'celebforum':            'celebforum'
	'cfake':                 'Celebrity Fakes'
	'cien':                  'Ci-en'
	'cohost':                'cohost!'
	'comedywildlifephoto':   'Comedy Wildlife Photography Awards'
	'comicvine':             'Comic Vine'
	'cyberfile':             'CyberFile'
	'dankefuerslesen':       'Danke fürs Lesen'
	'deviantart':            'DeviantArt'
	'drawfriends':           'Draw Friends'
	'dynastyscans':          'Dynasty Reader'
	'e621':                  'e621'
	'e926':                  'e926'
	'e6ai':                  'e6AI'
	'erome':                 'EroMe'
	'eporner':               'EPORNER'
	'everia':                'EVERIA.CLUB'
	'fallenangels':          'Fallen Angels Scans'
	'fanbox':                'pixivFANBOX'
	'fappic':                'Fappic.com'
	'fashionnova':           'Fashion Nova'
	'fikfap':                'FikFap'
	'filester':              'filester.me'
	'fitnakedgirls':         'FitNakedGirls'
	'foriio':                'foriio'
	'furaffinity':           'Fur Affinity'
	'furry34':               'Furry 34 com'
	'girlswithmuscle':       'Girls with Muscle'
	'hatenablog':            'HatenaBlog'
	'hbrowse':               'HBrowse'
	'hdoujin':               'HDoujin Galleries'
	'hentai2read':           'Hentai2Read'
	'hentaicosplay':         'Hentai Cosplay'
	'hentaienvy':            'HentaiEnvy'
	'hentaiera':             'HentaiEra'
	'hentaifoundry':         'Hentai Foundry'
	'hentaifox':             'HentaiFox'
	'hentaihand':            'HentaiHand'
	'hentaihere':            'HentaiHere'
	'hentaiimg':             'Hentai Image'
	'hentainexus':           'HentaiNexus'
	'hentairox':             'HentaiRox'
	'hentaizap':             'HentaiZap'
	'hiperdex':              'HiperDEX'
	'hitomi':                'Hitomi.la'
	'horne':                 'horne'
	'idolcomplex':           'Idol Complex'
	'illusioncardsbooru':    'Illusion Game Cards'
	'imagebam':              'ImageBam'
	'imagefap':              'ImageFap'
	'imagepond':             'ImagePond'
	'imageshack':            'ImageShack'
	'imagetwist':            'ImageTwist'
	'imgadult':              'ImgAdult'
	'imgbb':                 'ImgBB'
	'imgbox':                'imgbox'
	'imagechest':            'ImageChest'
	'imgdrive':              'ImgDrive.net'
	'imgkiwi':               'IMG.Kiwi'
	'imglike':               'Nude Celeb'
	'imgpile':               'imgpile'
	'imgpv':                 'IMGPV'
	'imgtaxi':               'ImgTaxi.com'
	'imgth':                 'imgth'
	'imgur':                 'imgur'
	'imgwallet':             'ImgWallet.com'
	'imhentai':              'IMHentai'
	'imxto':                 'IMX.to'
	'joyreactor':            'JoyReactor'
	'itchio':                'itch.io'
	'jpgfish':               'JPG Fish'
	'kabeuchi':              'かべうち'
	'kaliscan':              'KaliScan'
	'mangafire':             'MangaFire'
	'mangafreak':            'MangaFreak'
	'mangareader':           'MangaReader'
	'mangataro':             'MangaTaro'
	'mgewiki':               'Monster Girl Encyclopedia Wiki'
	's3ndpics':              'S3ND'
	'schalenetwork':         'Schale Network'
	'leakgallery':           'Leak Gallery'
	'livedoor':              'livedoor Blog'
	'lofter':                'LOFTER'
	'ohpolly':               'Oh Polly'
	'omgmiamiswimwear':      'Omg Miami Swimwear'
	'mangadex':              'MangaDex'
	'mangafox':              'Manga Fox'
	'mangahere':             'Manga Here'
	'mangakakalot':          'MangaKakalot'
	'mangatown':             'MangaTown'
	'manganato':             'MangaNato'
	'mangapark':             'MangaPark'
	'mangaread':             'MangaRead'
	'mariowiki':             'Super Mario Wiki'
	'mastodon.social':       'mastodon.social'
	'mediawiki':             'MediaWiki'
	'micmicidol':            'MIC MIC IDOL'
	'mixdrop':               'MixDrop'
	'myhentaigallery':       'My Hentai Gallery'
	'myportfolio':           'Adobe Portfolio'
	'natomanga':             'MangaNato'
	'naver-blog':            'Naver Blog'
	'naver-chzzk':           'CHZZK'
	'naver-webtoon':         'Naver Webtoon'
	'nelomanga':             'MangaNelo'
	'nhentai':               'nhentai'
	'nijie':                 'nijie'
	'nozomi':                'Nozomi.la'
	'nozrip':                'GaryC Booru'
	'nsfwalbum':             'NSFWalbum.com'
	'nudostar':              'NudoStar.TV'
	'nudostarforum':         'NudoStar Forums'
	'okporn':                'OK.PORN'
	'paheal':                'Rule 34'
	'pholder':               'pholder'
	'photovogue':            'PhotoVogue'
	'picstate':              'PicState'
	'pidgiwiki':             'PidgiWiki'
	'pixeldrain':            'pixeldrain'
	'pixhost':               'PiXhost'
	'pixiv':                 '[pixiv]'
	'pixiv-novel':           '[pixiv] Novels'
	'pornimage':             'Porn Image'
	'pornpics':              'PornPics.com'
	'pornreactor':           'PornReactor'
	'pornstarstube':         'PORNSTARS.TUBE'
	'postimg':               'Postimages'
	'readcomiconline':       'Read Comic Online'
	'rbt':                   'RebeccaBlackTech'
	'redgifs':               'RedGIFs'
	'rozenarcana':           'Rozen Arcana'
	'rule34':                'Rule 34'
	'rule34hentai':          'Rule34Hentai'
	'rule34us':              'Rule 34'
	'rule34vault':           'R34 Vault'
	'rule34world':           'Rule 34 World'
	'rule34xyz':             'Rule 34 XYZ'
	'sankaku':               'Sankaku Channel'
	'sankakucomplex':        'Sankaku Complex'
	'seiga':                 'Niconico Seiga'
	'senmanga':              'Sen Manga'
	'sensescans':            'Sense-Scans'
	'sexcom':                'Sex.com'
	'silverpic':             'SilverPic.com'
	'simpcity':              'SimpCity Forums'
	'simplyhentai':          'Simply Hentai'
	'sizebooru':             'Size Booru'
	'slickpic':              'SlickPic'
	'slideshare':            'SlideShare'
	'smugmug':               'SmugMug'
	'socialmediagirlsforum': 'Social Media Girls Forums'
	'speakerdeck':           'Speaker Deck'
	'steamgriddb':           'SteamGridDB'
	'subscribestar':         'SubscribeStar'
	'tbib':                  'The Big ImageBoard'
	'tcbscans':              'TCB Scans'
	'tco':                   'Twitter t.co'
	'thatpervert':           'ThatPervert'
	'thebarchive':           'The /b/ Archive'
	'thecollection':         'The /co/llection'
	'thecollectionS':        'The /co/llection'
	'thefap':                'TheFap'
	'thehentaiworld':        'The Hentai World'
	'tiktok':                'TikTok'
	'titsintops':            'Tits In Tops Forum'
	'tmohentai':             'TMOHentai'
	'tumblrgallery':         'TumblrGallery'
	'turboimagehost':        'TurboImageHost.com'
	'turbo':                 'turbo.cr'
	'vanillarock':           'もえぴりあ'
	'vidyart2':              '/v/idyart2'
	'vidyapics':             'Vidya Booru'
	'vipr':                  'Vipr.im'
	'visuabusters':          'VISUABUSTERS'
	'vk':                    'VK'
	'vsco':                  'VSCO'
	'wallpapercave':         'Wallpaper Cave'
	'webmshare':             'webmshare'
	'webtoons':              'WEBTOON'
	'weebcentral':           'Weeb Central'
	'weebdex':               'WeebDex'
	'wikiart':               'WikiArt.org'
	'wikigg':                'wiki.gg'
	'wikimediacommons':      'Wikimedia Commons'
	'xbunkr':                'xBunkr'
	'xhamster':              'xHamster'
	'xvideos':               'XVideos'
	'yandere':               'yande.re'
	'yiffverse':             'Yiff verse'
	'yourlesbians':          'YourLesbians'
}

// what the subcategories have
const subcategory_names = {
	'':                ''
	'art':             'Art'
	'audio':           'Audio'
	'doujin':          'Doujin'
	'home':            'Home Feed'
	'image':           'individual Images'
	'index':           'Site Index'
	'info':            'User Profile Information'
	'issue':           'Comic Issues'
	'manga':           'Manga'
	'media':           'Media Files'
	'people':          'People'
	'popular':         'Popular Images'
	'recent':          'Recent Images'
	'saved':           'Saved Posts'
	'search':          'Search Results'
	'status':          'Images from Statuses'
	'tag':             'Tag Searches'
	'tweets':          ''
	'user':            'User Profiles'
	'watch':           'Watches'
	'direct-messages': 'DMs'
	'following':       'Followed Users'
	'related-pin':     'related Pins'
	'related-board':   ''
}

// the same for the subcategories of a category or basecategory. Those without a text are not listed.
const special_subcategory_names = {
	'arcalive':       {
		'user': 'User Posts'
	}
	'artstation':     {
		'artwork':     'Artwork Listings'
		'collections': ''
	}
	'audiochan':      {
		'audio': 'Audios'
	}
	'bilibili':       {
		'user-articles-favorite': 'User Article Favorites'
	}
	'bluesky':        {
		'posts': ''
	}
	'boosty':         {
		'feed': 'Subscriptions Feed'
	}
	'booth':          {
		'category': 'Item Categories'
	}
	'cfake':          {
		'created': 'Created'
	}
	'civitai':        {
		'models':        'Model Listings'
		'images':        'Image Listings'
		'videos':        'Video Listings'
		'posts':         'Post Listings'
		'search-models': 'Model Searches'
		'search-images': 'Image Searches'
		'user-images':   'User Images, Image Reactions'
		'user-videos':   'User Videos, Video Reactions'
		'generated':     'Generated Files'
	}
	'coomer':         {
		'discord':        ''
		'discord-server': ''
		'posts':          ''
	}
	'cyberfile':      {
		'shared': 'Shares'
	}
	'Danbooru':       {
		'favgroup': 'Favorite Groups'
		'random':   'Random Posts'
	}
	'desktopography': {
		'site': ''
	}
	'deviantart':     {
		'stash':       'Sta.sh'
		'status':      'Status Updates'
		'watch-posts': ''
	}
	'discord':        {
		'direct-message': ''
	}
	'facebook':       {
		'photos': 'Profile Photos'
	}
	'fanbox':         {
		'supporting': 'Supported User Feed'
		'redirect':   'Pixiv Redirects'
	}
	'fantia':         {
		'supporting': 'Supported Creators'
	}
	'fansly':         {
		'lists': 'Account Lists'
	}
	'fapello':        {
		'path': 'Videos, Trending Posts, Popular Videos, Top Models'
	}
	'furaffinity':    {
		'submissions': 'New Submissions'
	}
	'hatenablog':     {
		'archive': 'Archive'
		'entry':   'Individual Posts'
	}
	'hentaifoundry':  {
		'story': ''
	}
	'imgur':          {
		'favorite-folder': 'Favorites Folders'
		'me':              'Personal Posts'
	}
	'inkbunny':       {
		'unread': 'Unread Submissions'
	}
	'instagram':      {
		'posts':        ''
		'tagged':       'Tagged Posts'
		'stories-tray': 'Stories Home Tray'
	}
	'itaku':          {
		'posts': ''
	}
	'kemono':         {
		'discord':        'Discord Servers'
		'discord-server': ''
		'posts':          ''
	}
	'koofr':          {
		'shared': 'Shared Links'
	}
	'leakgallery':    {
		'trending':  'Trending Medias'
		'mostliked': 'Most Liked Posts'
	}
	'lensdump':       {
		'albums': ''
	}
	'mangadex':       {
		'feed':      'Updates Feed'
		'following': 'Library'
		'list':      'MDLists'
	}
	'misskey':        {
		'notes': 'User Notes'
	}
	'nijie':          {
		'followed': 'Followed Users'
		'nuita':    'Nuita History'
	}
	'pinterest':      {
		'board':   ''
		'pinit':   'pin.it Links'
		'created': 'Created Pins'
		'allpins': 'All Pins'
	}
	'pixeldrain':     {
		'folder': 'Filesystems'
	}
	'pixiv':          {
		'followed':   'Follows'
		'me':         'pixiv.me Links'
		'pixivision': 'pixivision'
		'sketch':     'Sketch'
		'unlisted':   'Unlisted Works'
		'work':       'individual Images'
	}
	'poringa':        {
		'post': 'Posts Images'
	}
	'pornhub':        {
		'gifs': ''
	}
	'raddle':         {
		'usersubmissions': 'User Profiles'
		'post':            'Individual Posts'
		'shorturl':        ''
	}
	'redgifs':        {
		'collections': ''
	}
	'sankaku':        {
		'books': 'Book Searches'
	}
	'scrolller':      {
		'user':      'Reddit Users'
		'following': 'Followed Subreddits'
	}
	'sexcom':         {
		'pins': 'User Pins'
		'feed': 'Feed'
	}
	'sizebooru':      {
		'user': 'User Uploads'
	}
	'skeb':           {
		'following':       'Followed Creators'
		'following-users': 'Followed Users'
		'sentrequests':    'Sent Requests'
	}
	'smugmug':        {
		'path': 'Images from Users and Folders'
	}
	'steamgriddb':    {
		'asset': 'Individual Assets'
	}
	'tiktok':         {
		'posts':     'User Posts'
		'vmpost':    'VM Posts'
		'following': 'Followed Users (Stories Only)'
	}
	'tumblr':         {
		'day': 'Days'
	}
	'twitter':        {
		'media':        'Media Timelines'
		'tweets':       ''
		'community':    ''
		'with-replies': ''
		'list-members': 'List Members'
	}
	'vk':             {
		'tagged':    'Tagged Photos'
		'wall-post': 'individual Wall Posts'
	}
	'vsco':           {
		'spaces': ''
	}
	'wallhaven':      {
		'collections': ''
		'uploads':     ''
	}
	'wallpapercave':  {
		'image': 'individual Images, Search Results'
	}
	'weasyl':         {
		'journals':    ''
		'submissions': ''
	}
	'weibo':          {
		'home':     ''
		'newvideo': ''
	}
	'wikiart':        {
		'artists': 'Artist Listings'
	}
	'wikimedia':      {
		'article': 'Articles, Categories, Files'
	}
	'xenforo':        {
		'media-user':     'User Media'
		'media-item':     'Media Files'
		'media-category': 'Media Categories'
		'media-album':    'Albums'
	}
}

// the names of families of sites
const family_names = {
	'E621':           'e621 Instances'
	'foolfuuka':      'FoolFuuka 4chan Archives'
	'foolslide':      'FoOlSlide Instances'
	'gelbooru_v01':   'Gelbooru Beta 0.1.11'
	'gelbooru_v02':   'Gelbooru Beta 0.2'
	'hentaicosplays': 'Hentai Cosplay Instances'
	'imagehost':      'Image Hosting Sites'
	'IMHentai':       'IMHentai and Mirror Sites'
	'jschan':         'jschan Imageboards'
	'lolisafe':       'lolisafe and chibisafe'
	'lynxchan':       'LynxChan Imageboards'
	'manganelo':      'MangaNelo and Mirror Sites'
	'moebooru':       'Moebooru and MyImouto'
	'szurubooru':     'szurubooru Instances'
	'urlshortener':   'URL Shorteners'
	'vichan':         'vichan Imageboards'
	'xenforo':        'XenForo Forums'
}

// the URLs of instances that do not have a single one
const instance_urls = {
	'blogspot':  'https://www.blogger.com/'
	'wikimedia': 'https://www.wikimedia.org/'
}

// how a site supports to log in
const authentication = {
	'aibooru':         'Supported'
	'ao3':             'Supported'
	'aryion':          'Supported'
	'atfbooru':        'Supported'
	'baraag':          '<a href="https://github.com/mikf/gallery-dl#oauth">OAuth</a>'
	'bluesky':         'Supported'
	'booruvar':        'Supported'
	'boosty':          '<a href="https://github.com/mikf/gallery-dl#cookies">Cookies</a>'
	'coomer':          'Supported'
	'danbooru':        'Supported'
	'derpibooru':      '<a href="https://gdl-org.github.io/docs/configuration.html#extractor-derpibooru-api-key">API Key</a>'
	'deviantart':      '<a href="https://github.com/mikf/gallery-dl#oauth">OAuth</a>'
	'e621':            'Supported'
	'e6ai':            'Supported'
	'e926':            'Supported'
	'facebook':        '<a href="https://github.com/mikf/gallery-dl#cookies">Cookies</a>'
	'fanbox':          '<a href="https://github.com/mikf/gallery-dl#cookies">Cookies</a>'
	'fantia':          '<a href="https://github.com/mikf/gallery-dl#cookies">Cookies</a>'
	'flickr':          '<a href="https://github.com/mikf/gallery-dl#oauth">OAuth</a>'
	'furaffinity':     '<a href="https://github.com/mikf/gallery-dl#cookies">Cookies</a>'
	'furbooru':        'API Key'
	'girlswithmuscle': 'Supported'
	'horne':           'Required'
	'idolcomplex':     'Supported'
	'imgbb':           'Supported'
	'inkbunny':        'Supported'
	'instagram':       '<a href="https://github.com/mikf/gallery-dl#cookies">Cookies</a>'
	'iwara':           'Supported'
	'kemono':          'Supported'
	'madokami':        'Required'
	'mangadex':        'Supported'
	'mangoxo':         'Supported'
	'mastodon.social': '<a href="https://github.com/mikf/gallery-dl#oauth">OAuth</a>'
	'newgrounds':      'Supported'
	'nijie':           'Required'
	'nudostarforum':   'Supported'
	'patreon':         '<a href="https://github.com/mikf/gallery-dl#cookies">Cookies</a>'
	'pawoo':           '<a href="https://github.com/mikf/gallery-dl#oauth">OAuth</a>'
	'pillowfort':      'Supported'
	'pinterest':       '<a href="https://github.com/mikf/gallery-dl#cookies">Cookies</a>'
	'pixiv':           '<a href="https://github.com/mikf/gallery-dl#oauth">OAuth</a>'
	'pixiv-novel':     '<a href="https://github.com/mikf/gallery-dl#oauth">OAuth</a>'
	'poipiku':         '<a href="https://github.com/mikf/gallery-dl#cookies">Cookies</a>'
	'ponybooru':       'API Key'
	'reddit':          '<a href="https://github.com/mikf/gallery-dl#oauth">OAuth</a>'
	'rule34world':     'Supported'
	'rule34xyz':       'Supported'
	'sankaku':         'Supported'
	'scrolller':       'Supported'
	'seiga':           'Supported'
	'simpcity':        'Supported'
	'smugmug':         '<a href="https://github.com/mikf/gallery-dl#oauth">OAuth</a>'
	'subscribestar':   'Supported'
	'tapas':           'Supported'
	'tiktok':          '<a href="https://github.com/mikf/gallery-dl#cookies">Cookies</a>'
	'tsumino':         'Supported'
	'tumblr':          '<a href="https://github.com/mikf/gallery-dl#oauth">OAuth</a>'
	'twitter':         '<a href="https://github.com/mikf/gallery-dl#cookies">Cookies</a>'
	'vipergirls':      'Supported'
	'wallhaven':       '<a href="https://gdl-org.github.io/docs/configuration.html#extractor-wallhaven-api-key">API Key</a>'
	'weasyl':          '<a href="https://gdl-org.github.io/docs/configuration.html#extractor-weasyl-api-key">API Key</a>'
	'zerochan':        'Supported'
}

const ignored = ['directlink', 'oauth', 'recursive', 'test', 'ytdl', 'generic', 'noop']
