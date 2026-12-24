// Python's mimetypes: guess_extension(type, strict=False)
module downloader

import os

const known_files = [
	'/etc/mime.types',
	'/etc/httpd/mime.types',
	'/etc/httpd/conf/mime.types',
	'/etc/apache/mime.types',
	'/etc/apache2/mime.types',
	'/usr/local/etc/httpd/conf/mime.types',
	'/usr/local/lib/netscape/mime.types',
	'/usr/local/etc/mime.types',
]

// types_map and common_types of Python 3.10, with the first extension of each type
const standard_types = {
	'application/javascript':        'js'
	'application/json':              'json'
	'application/manifest+json':     'webmanifest'
	'application/msword':            'doc'
	'application/octet-stream':      'bin'
	'application/oda':               'oda'
	'application/pdf':               'pdf'
	'application/pkcs7-mime':        'p7c'
	'application/postscript':        'ps'
	'application/vnd.apple.mpegurl': 'm3u'
	'application/vnd.ms-excel':      'xls'
	'application/vnd.ms-powerpoint': 'ppt'
	'application/wasm':              'wasm'
	'application/x-bcpio':           'bcpio'
	'application/x-cpio':            'cpio'
	'application/x-csh':             'csh'
	'application/x-dvi':             'dvi'
	'application/x-gtar':            'gtar'
	'application/x-hdf':             'hdf'
	'application/x-hdf5':            'h5'
	'application/x-latex':           'latex'
	'application/x-mif':             'mif'
	'application/x-netcdf':          'cdf'
	'application/x-pkcs12':          'p12'
	'application/x-pn-realaudio':    'ram'
	'application/x-python-code':     'pyc'
	'application/x-sh':              'sh'
	'application/x-shar':            'shar'
	'application/x-shockwave-flash': 'swf'
	'application/x-sv4cpio':         'sv4cpio'
	'application/x-sv4crc':          'sv4crc'
	'application/x-tar':             'tar'
	'application/x-tcl':             'tcl'
	'application/x-tex':             'tex'
	'application/x-texinfo':         'texi'
	'application/x-troff':           'roff'
	'application/x-troff-man':       'man'
	'application/x-troff-me':        'me'
	'application/x-troff-ms':        'ms'
	'application/x-ustar':           'ustar'
	'application/x-wais-source':     'src'
	'application/xml':               'xsl'
	'application/zip':               'zip'
	'audio/3gpp':                    '3gp'
	'audio/3gpp2':                   '3g2'
	'audio/aac':                     'aac'
	'audio/basic':                   'au'
	'audio/mpeg':                    'mp3'
	'audio/opus':                    'opus'
	'audio/x-aiff':                  'aif'
	'audio/x-pn-realaudio':          'ra'
	'audio/x-wav':                   'wav'
	'image/x-ms-bmp':                'bmp'
	'image/gif':                     'gif'
	'image/ief':                     'ief'
	'image/jpeg':                    'jpg'
	'image/heic':                    'heic'
	'image/heif':                    'heif'
	'image/png':                     'png'
	'image/svg+xml':                 'svg'
	'image/tiff':                    'tiff'
	'image/vnd.microsoft.icon':      'ico'
	'image/x-cmu-raster':            'ras'
	'image/x-portable-anymap':       'pnm'
	'image/x-portable-bitmap':       'pbm'
	'image/x-portable-graymap':      'pgm'
	'image/x-portable-pixmap':       'ppm'
	'image/x-rgb':                   'rgb'
	'image/x-xbitmap':               'xbm'
	'image/x-xpixmap':               'xpm'
	'image/x-xwindowdump':           'xwd'
	'message/rfc822':                'eml'
	'text/css':                      'css'
	'text/csv':                      'csv'
	'text/html':                     'html'
	'text/plain':                    'txt'
	'text/richtext':                 'rtx'
	'text/tab-separated-values':     'tsv'
	'text/x-python':                 'py'
	'text/x-setext':                 'etx'
	'text/x-sgml':                   'sgm'
	'text/x-vcard':                  'vcf'
	'text/xml':                      'xml'
	'video/mp4':                     'mp4'
	'video/mpeg':                    'mpeg'
	'video/quicktime':               'mov'
	'video/webm':                    'webm'
	'video/x-msvideo':               'avi'
	'video/x-sgi-movie':             'movie'
}

const common_types = {
	'application/rtf': 'rtf'
	'audio/midi':      'midi'
	'image/jpg':       'jpg'
	'image/pict':      'pict'
	'text/xul':        'xul'
}

@[heap]
struct MimeTypes {
mut:
	types map[string]string // by a standard type; empty before the first use
}

const the_mime_types = &MimeTypes{}

// guess_extension is the usual filename extension for a MIME type.
fn guess_extension(mtype string) ?string {
	mut m := unsafe { the_mime_types }
	if m.types.len == 0 {
		m.types = standard_types.clone()
		for mime_type, ext in registry_types() {
			m.add(mime_type, ext)
		}
		for file in known_files {
			if os.is_file(file) {
				m.read(os.read_file(file) or { continue })
			}
		}
	}
	return m.types[mtype] or { common_types[mtype] or { return none } }
}

fn (mut m MimeTypes) add(mtype string, ext string) {
	if mtype !in m.types {
		m.types[mtype] = ext
	}
}

// read reads the text of a mime.types file: lines with a type and its extensions.
fn (mut m MimeTypes) read(content string) {
	for line in content.split_into_lines() {
		words := line.fields()
		if words.len > 1 && !words[0].starts_with('#') && !words[1].starts_with('#') {
			m.add(words[0], words[1])
		}
	}
}
