module main

// the names of categories that are not only capitalized
const category_names = {
	'2chan':                 'Futaba Channel'
	'35photo':               '35PHOTO'
	'4archive':              '4Archive'
	'4chanarchives':         '4ChanAArchives'
	'adultempire':           'Adult Empire'
	'adultphotosets':        'AdultPhotoSets'
	'agnph':                 'AGNPH'
	'ahottie':               'AHottie'
	'aibooru':               'AIBooru'
	'allgirlbooru':          'All girl'
	'allporncomic':          'AllPornComic'
	'animepictures':         'Anime pictures and wallpapers'
	'ao3':                   'Archive of Our Own'
	'archivedmoe':           'Archived.Moe'
	'archiveofsins':         'Archive of Sins'
	'arena':                 'Are.na'
	'artfight':              'Art Fight'
	'artstation':            'ArtStation'
	'aryion':                "Eka's Portal"
	'asurascans':            'Asura Scans'
	'atfbooru':              'ATFBooru'
	'atfforum':              'All The Fallen'
	'azurlanewiki':          'Azur Lane Wiki'
	'b4k':                   'arch.b4k.dev'
	'bakashots':             'BakaCOMPARE'
	'baraag':                'baraag'
	'batcave':               'BatCave.biz'
	'batoto':                'BATO.TO'
	'bbc':                   'BBC'
	'bilibili':              'BiliBili'
	'blacktowhite':          'BlacktoWhite'
	'booth':                 'BOOTH'
	'bunkr':                 'BUNKR'
	'celebforum':            'celebforum'
	'cfake':                 'Celebrity Fakes'
	'cgcosplay':             'CG Cosplay'
	'cien':                  'Ci-en'
	'cohost':                'cohost!'
	'comedywildlifephoto':   'Comedy Wildlife Photography Awards'
	'comicartfans':          'Comic Art Fans'
	'comicvine':             'Comic Vine'
	'coomerfans':            'Coomer Fans'
	'cyberfile':             'CyberFile'
	'dankefuerslesen':       'Danke fürs Lesen'
	'dcinside':              'DCinside'
	'deviantart':            'DeviantArt'
	'drawfriends':           'Draw Friends'
	'dynastyscans':          'Dynasty Reader'
	'e621':                  'e621'
	'e926':                  'e926'
	'e6ai':                  'e6AI'
	'erome':                 'EroMe'
	'eporner':               'EPORNER'
	'eshuushuu':             'e-shuushuu'
	'everia':                'Everia.club'
	'fallenangels':          'Fallen Angels Scans'
	'fanbox':                'pixivFANBOX'
	'fappic':                'Fappic.com'
	'fashionnova':           'Fashion Nova'
	'fastpic':               'FastPic'
	'fikfap':                'FikFap'
	'filester':              'filester.me'
	'fitnakedgirls':         'FitNakedGirls'
	'foriio':                'foriio'
	'framedsc':              'FRAMED. Screenshot Community'
	'furaffinity':           'Fur Affinity'
	'furry34':               'Furry 34'
	'ganknow':               'Gank'
	'girlswithmuscle':       'Girls with Muscle'
	'Girlsreleased':         '-GR-'
	'goonbox':               'GoonBox'
	'gurochan':              'GUROchan'
	'harvardlawnuremberg':   'Harvard Law School Nuremberg Trials Project'
	'hatenablog':            'HatenaBlog'
	'hbrowse':               'HBrowse'
	'hentai2read':           'Hentai2Read'
	'hentaicosplay':         'Hentai Cosplay'
	'hentaienvy':            'HentaiEnvy'
	'hentaiera':             'HentaiEra'
	'hentaifox':             'HentaiFox'
	'hentaihere':            'HentaiHere'
	'hentaiimg':             'Hentai Image'
	'hentairox':             'HentaiRox'
	'hentaizap':             'HentaiZap'
	'hiperdex':              'HiperDEX'
	'hmofa':                 'hmofa gallery'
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
	'imdb':                  'IMDb'
	'imgkiwi':               'IMG.Kiwi'
	'imglike':               'Foxglove Vault'
	'imgpile':               'imgpile'
	'imgpv':                 'IMGPV'
	'imgtaxi':               'ImgTaxi.com'
	'imgth':                 'imgth'
	'imgur':                 'imgur'
	'imgwallet':             'ImgWallet.com'
	'imhentai':              'IMHentai'
	'imxto':                 'IMX.to'
	'joyreactor':            'JoyReactor'
	'jpgfish':               'JPG Fish'
	'kabeuchi':              'かべうち'
	'kaliscan':              'KaliScan'
	'khinsider':             'KHInsider'
	'leftybooru':            'leftybooru'
	'mangafire':             'MangaFire'
	'mangafreak':            'MangaFreak'
	'mangareader':           'MangaReader'
	'mangataro':             'MangaTaro'
	'mgewiki':               'Monster Girl Encyclopedia Wiki'
	'onlyhaven':             'OnlyHaven'
	's3ndpics':              'S3ND'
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
	'mgrenders':             'MG Anime Renders'
	'micmicidol':            'MIC MIC IDOL'
	'mixdrop':               'MixDrop'
	'myhentaigallery':       'My Hentai Gallery'
	'myportfolio':           'Adobe Portfolio'
	'natomanga':             'MangaNato'
	'naver-blog':            'Naver Blog'
	'naver-chzzk':           'CHZZK'
	'naver-webtoon':         'Naver Webtoon'
	'nelomanga':             'MangaNelo'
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
	'porngifpic':            'PornGifPic'
	'pornimage':             'Porn Image'
	'pornpics':              'PornPics.com'
	'pornreactor':           'PornReactor'
	'pornstarstube':         'PORNSTARS.TUBE'
	'postimg':               'Postimages'
	'prequelfanart':         'Prequel Fanart'
	'rbt':                   'RebeccaBlackTech'
	'redgifs':               'RedGIFs'
	'ricardoadacor':         'Ricardo Milos Database'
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
	'shareimage':            'Share-Image'
	'silverpic':             'SilverPic.com'
	'simpcity':              'SimpCity Forums'
	'simplyhentai':          'Simply Hentai'
	'sizebooru':             'Size Booru'
	'slickpic':              'SlickPic'
	'slideshare':            'SlideShare'
	'smugmug':               'SmugMug'
	'socialmediagirlsforum': 'Social Media Girls Forums'
	'sofurry':               'SoFurry'
	'speakerdeck':           'Speaker Deck'
	'steamcommunity':        'Steam Community'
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
	'thefappeningforum':     'The Fappening Forum'
	'thehentai':             'The Hentai'
	'thehentaiworld':        'The Hentai World'
	'thirsthub':             'ThirstHub'
	'tiktok':                'TikTok'
	'titsintops':            'Tits In Tops Forum'
	'tmohentai':             'TMOHentai'
	'tumblrgallery':         'TumblrGallery'
	'turboimagehost':        'TurboImageHost.com'
	'turbo':                 'turbo.cr'
	'tw6':                   'JAEGER SIXTH'
	'vanillarock':           'もえぴりあ'
	'vanlifetrader':         'Vanlife Trader'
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
	'whitekitten':           'kitty-booru'
	'wikiart':               'WikiArt.org'
	'wikigg':                'wiki.gg'
	'wikimediacommons':      'Wikimedia Commons'
	'xamvn':                 'XamVN'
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
	'dm':              'DMs'
	'direct-messages': 'DMs'
	'direct-link':     'Direct Links'
	'following':       'Followed Users'
	'related-pin':     'related Pins'
	'related-board':   ''
}

// the same for the subcategories of a category or basecategory. Those without a text are not listed.
const special_subcategory_names = {
	'500px':          {
		'groups': 'Photo Groups'
		'post':   'Photos | Videos'
	}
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
	'aryion':         {
		'messagepage': 'Message Page Submissions'
		'watch':       'Watched Users'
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
	'civitai':        {
		'models':        'Model Listings'
		'images':        'Image Listings'
		'videos':        'Video Listings'
		'posts':         'Post Listings'
		'search-models': 'Model Searches'
		'search-images': 'Image Searches'
		'user-images':   'User Images | Image Reactions'
		'user-videos':   'User Videos | Video Reactions'
		'generated':     'Generated Files'
	}
	'coomer':         {
		'discord':        ''
		'discord-server': ''
		'posts':          ''
	}
	'cosplayrule34':  {
		'listing': 'Models | Cosplays | Fandoms | Categories | Searches'
		'posts':   'Frontpage Posts'
		'top':     'Top Pages'
	}
	'cyberfile':      {
		'shared': 'Shares'
	}
	'Danbooru':       {
		'favgroup': 'Favorite Groups'
		'random':   'Random Posts'
	}
	'deviantart':     {
		'stash':       'Sta.sh'
		'status':      'Status Updates'
		'watch-posts': ''
	}
	'discord':        {
		'direct-message': ''
	}
	'eshuushuu':      {
		'recommended': 'Recommended Posts'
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
	'ganknow':        {
		'user': 'User Posts'
	}
	'fapello':        {
		'path': 'Videos | Trending Posts | Popular Videos | Top Models'
	}
	'furaffinity':    {
		'journals':    'Journal Listings'
		'submissions': 'New Submissions'
	}
	'hatenablog':     {
		'archive': 'Archive'
		'entry':   'Individual Posts'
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
	'onlyhaven':      {
		'posts':    'Post Listings'
		'user-dms': 'User DMs'
	}
	'pawchive':       {
		'posts': 'Post Listings'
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
		'asset': 'Avatars | Banners'
		'gif':   'GIFs'
		'gifs':  'User GIFs'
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
	'snapchat':       {
		'story':     ''
		'spotlight': ''
	}
	'steamcommunity': {
		'game': 'Game Media'
		'user': 'User Media'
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
		'image': 'individual Images | Search Results'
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
		'article': 'Articles | Categories | Files'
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
	'kokonotsuba':    'Kokonotsuba Imageboards'
	'lolisafe':       'lolisafe and chibisafe'
	'lynxchan':       'LynxChan Imageboards'
	'manganelo':      'MangaNelo and Mirror Sites'
	'moebooru':       'Moebooru and MyImouto'
	'szurubooru':     'szurubooru Instances'
	'urlshortener':   'URL Shorteners'
	'vichan':         'vichan Imageboards'
	'xenforo':        'XenForo Forums'
}

// the URLs of sites that have several, and of instances without one
const instance_urls = {
	'blogspot':      ['https://www.blogger.com/']
	'wikimedia':     ['https://www.wikimedia.org/']
	'2ch':           ['https://2ch.su/', 'https://2ch.org/', 'https://2ch.life/', 'https://2ch.hk/']
	'8chan':         ['https://8chan.moe/', 'https://8chan.st/', 'https://8chan.cc/']
	'ao3':           ['https://archiveofourown.org/', 'https://ao3.org/']
	'cien':          ['https://ci-en.net/', 'https://ci-en.dlsite.com/']
	'civitai':       ['https://civitai.com/', 'https://civitai.red/']
	'hatenablog':    ['https://hatena.blog/']
	'idolcomplex':   ['https://www.idolcomplex.com/', 'https://idol.sankakucomplex.com/',
		'https://iapi.sankakucomplex.com/']
	'iwara':         ['https://www.iwara.tv/', 'https://www.iwara.ai/']
	'joyreactor':    ['https://joyreactor.com/', 'https://joyreactor.cc/']
	'kagane':        ['https://kagane.si/', 'https://kagane.cx/', 'https://kagane.moe/',
		'https://kagane.net/']
	'konachan':      ['https://konachan.com/', 'https://konachan.net/']
	'koofer':        ['https://koofr.eu/', 'https://app.koofr.net/']
	'mgrenders':     ['https://a.mg-renders.net/', 'https://h.mg-renders.net/']
	'picazor':       ['https://picazor.com/', 'https://picazor.one/']
	'sankaku':       ['https://sankaku.app/', 'https://www.sankakucomplex.com/',
		'https://chan.sankakucomplex.com/']
	'subscribestar': ['https://www.subscribestar.com/', 'https://www.subscribestar.adult/']
	'twitter':       ['https://x.com/', 'https://twitter.com/']
	'vk':            ['https://vk.ru/', 'https://vk.com/']
}

// how a site supports to log in
const authentication = {
	'aibooru':         'Supported'
	'ao3':             'Supported'
	'aryion':          'Supported'
	'atfbooru':        'Supported'
	'baraag':          '<a href="https://codeberg.org/mikf/gallery-dl#oauth">OAuth</a>'
	'batcave':         '<a href="https://codeberg.org/mikf/gallery-dl#cookies">Cookies</a>'
	'bluesky':         'Supported'
	'booruvar':        'Supported'
	'boosty':          '<a href="https://codeberg.org/mikf/gallery-dl#cookies">Cookies</a>'
	'coomer':          'Supported'
	'danbooru':        'Supported'
	'derpibooru':      '<a href="https://gdl-org.github.io/docs/configuration.html#extractor-derpibooru-api-key">API Key</a>'
	'deviantart':      '<a href="https://codeberg.org/mikf/gallery-dl#oauth">OAuth</a>'
	'e621':            'Supported'
	'e6ai':            'Supported'
	'e926':            'Supported'
	'facebook':        '<a href="https://codeberg.org/mikf/gallery-dl#cookies">Cookies</a>'
	'fanbox':          '<a href="https://codeberg.org/mikf/gallery-dl#cookies">Cookies</a>'
	'fantia':          '<a href="https://codeberg.org/mikf/gallery-dl#cookies">Cookies</a>'
	'flickr':          '<a href="https://codeberg.org/mikf/gallery-dl#oauth">OAuth</a>'
	'furaffinity':     '<a href="https://codeberg.org/mikf/gallery-dl#cookies">Cookies</a>'
	'ganknow':         '<a href="https://codeberg.org/mikf/gallery-dl#cookies">Cookies</a>'
	'furbooru':        'API Key'
	'girlswithmuscle': 'Supported'
	'horne':           'Required'
	'idolcomplex':     'Supported'
	'imgbb':           'Supported'
	'inkbunny':        'Supported'
	'instagram':       '<a href="https://codeberg.org/mikf/gallery-dl#cookies">Cookies</a>'
	'iwara':           'Supported'
	'kemono':          'Supported'
	'madokami':        'Required'
	'mangadex':        'Supported'
	'mangoxo':         'Supported'
	'mastodon.social': '<a href="https://codeberg.org/mikf/gallery-dl#oauth">OAuth</a>'
	'newgrounds':      'Supported'
	'nijie':           'Required'
	'nudostarforum':   'Supported'
	'patreon':         '<a href="https://codeberg.org/mikf/gallery-dl#cookies">Cookies</a>'
	'pawchive':        'Supported'
	'pawoo':           '<a href="https://codeberg.org/mikf/gallery-dl#oauth">OAuth</a>'
	'pillowfort':      'Supported'
	'pinterest':       '<a href="https://codeberg.org/mikf/gallery-dl#cookies">Cookies</a>'
	'pixiv':           '<a href="https://codeberg.org/mikf/gallery-dl#oauth">OAuth</a>'
	'pixiv-novel':     '<a href="https://codeberg.org/mikf/gallery-dl#oauth">OAuth</a>'
	'poipiku':         'Supported'
	'ponybooru':       'API Key'
	'reddit':          '<a href="https://codeberg.org/mikf/gallery-dl#oauth">OAuth</a>'
	'rule34world':     'Supported'
	'rule34xyz':       'Supported'
	'sankaku':         'Supported'
	'scrolller':       'Supported'
	'seiga':           'Supported'
	'simpcity':        'Supported'
	'smugmug':         '<a href="https://codeberg.org/mikf/gallery-dl#oauth">OAuth</a>'
	'subscribestar':   'Supported'
	'tapas':           'Supported'
	'tiktok':          '<a href="https://codeberg.org/mikf/gallery-dl#cookies">Cookies</a>'
	'tsumino':         'Supported'
	'tumblr':          '<a href="https://codeberg.org/mikf/gallery-dl#oauth">OAuth</a>'
	'twitter':         '<a href="https://codeberg.org/mikf/gallery-dl#cookies">Cookies</a>'
	'vipergirls':      'Supported'
	'wallhaven':       '<a href="https://gdl-org.github.io/docs/configuration.html#extractor-wallhaven-api-key">API Key</a>'
	'weasyl':          '<a href="https://gdl-org.github.io/docs/configuration.html#extractor-weasyl-api-key">API Key</a>'
	'xamvn':           'Supported'
	'zerochan':        'Supported'
}

const ignored = ['directlink', 'oauth', 'recursive', 'test', 'ytdl', 'generic', 'noop']
