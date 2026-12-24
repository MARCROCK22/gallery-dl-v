// Python's mimetypes: the MIME types of file names, from its own table and that of the system.
module mimetypes

import os
import gallery_dl.text

// knownfiles are the files that a system can have its table in.
const knownfiles = [
	'/etc/mime.types',
	'/etc/httpd/mime.types',
	'/etc/httpd/conf/mime.types',
	'/etc/apache/mime.types',
	'/etc/apache2/mime.types',
	'/usr/local/etc/httpd/conf/mime.types',
	'/usr/local/lib/netscape/mime.types',
	'/usr/local/etc/httpd/conf/mime.types',
	'/usr/local/etc/mime.types',
]

const suffix_map = {
	'.svgz': '.svg.gz'
	'.tgz':  '.tar.gz'
	'.taz':  '.tar.gz'
	'.tz':   '.tar.gz'
	'.tbz2': '.tar.bz2'
	'.txz':  '.tar.xz'
}

const encodings = ['.gz', '.Z', '.bz2', '.xz', '.br']

const default_types = {
	'.js':          'application/javascript'
	'.mjs':         'application/javascript'
	'.json':        'application/json'
	'.webmanifest': 'application/manifest+json'
	'.doc':         'application/msword'
	'.dot':         'application/msword'
	'.wiz':         'application/msword'
	'.bin':         'application/octet-stream'
	'.a':           'application/octet-stream'
	'.dll':         'application/octet-stream'
	'.exe':         'application/octet-stream'
	'.o':           'application/octet-stream'
	'.obj':         'application/octet-stream'
	'.so':          'application/octet-stream'
	'.oda':         'application/oda'
	'.pdf':         'application/pdf'
	'.p7c':         'application/pkcs7-mime'
	'.ps':          'application/postscript'
	'.ai':          'application/postscript'
	'.eps':         'application/postscript'
	'.m3u':         'application/vnd.apple.mpegurl'
	'.m3u8':        'application/vnd.apple.mpegurl'
	'.xls':         'application/vnd.ms-excel'
	'.xlb':         'application/vnd.ms-excel'
	'.ppt':         'application/vnd.ms-powerpoint'
	'.pot':         'application/vnd.ms-powerpoint'
	'.ppa':         'application/vnd.ms-powerpoint'
	'.pps':         'application/vnd.ms-powerpoint'
	'.pwz':         'application/vnd.ms-powerpoint'
	'.wasm':        'application/wasm'
	'.bcpio':       'application/x-bcpio'
	'.cpio':        'application/x-cpio'
	'.csh':         'application/x-csh'
	'.dvi':         'application/x-dvi'
	'.gtar':        'application/x-gtar'
	'.hdf':         'application/x-hdf'
	'.h5':          'application/x-hdf5'
	'.latex':       'application/x-latex'
	'.mif':         'application/x-mif'
	'.cdf':         'application/x-netcdf'
	'.nc':          'application/x-netcdf'
	'.p12':         'application/x-pkcs12'
	'.pfx':         'application/x-pkcs12'
	'.ram':         'application/x-pn-realaudio'
	'.pyc':         'application/x-python-code'
	'.pyo':         'application/x-python-code'
	'.sh':          'application/x-sh'
	'.shar':        'application/x-shar'
	'.swf':         'application/x-shockwave-flash'
	'.sv4cpio':     'application/x-sv4cpio'
	'.sv4crc':      'application/x-sv4crc'
	'.tar':         'application/x-tar'
	'.tcl':         'application/x-tcl'
	'.tex':         'application/x-tex'
	'.texi':        'application/x-texinfo'
	'.texinfo':     'application/x-texinfo'
	'.roff':        'application/x-troff'
	'.t':           'application/x-troff'
	'.tr':          'application/x-troff'
	'.man':         'application/x-troff-man'
	'.me':          'application/x-troff-me'
	'.ms':          'application/x-troff-ms'
	'.ustar':       'application/x-ustar'
	'.src':         'application/x-wais-source'
	'.xsl':         'application/xml'
	'.rdf':         'application/xml'
	'.wsdl':        'application/xml'
	'.xpdl':        'application/xml'
	'.zip':         'application/zip'
	'.3gp':         'audio/3gpp'
	'.3gpp':        'audio/3gpp'
	'.3g2':         'audio/3gpp2'
	'.3gpp2':       'audio/3gpp2'
	'.aac':         'audio/aac'
	'.adts':        'audio/aac'
	'.loas':        'audio/aac'
	'.ass':         'audio/aac'
	'.au':          'audio/basic'
	'.snd':         'audio/basic'
	'.mp3':         'audio/mpeg'
	'.mp2':         'audio/mpeg'
	'.opus':        'audio/opus'
	'.aif':         'audio/x-aiff'
	'.aifc':        'audio/x-aiff'
	'.aiff':        'audio/x-aiff'
	'.ra':          'audio/x-pn-realaudio'
	'.wav':         'audio/x-wav'
	'.bmp':         'image/x-ms-bmp'
	'.gif':         'image/gif'
	'.ief':         'image/ief'
	'.jpg':         'image/jpeg'
	'.jpe':         'image/jpeg'
	'.jpeg':        'image/jpeg'
	'.heic':        'image/heic'
	'.heif':        'image/heif'
	'.png':         'image/png'
	'.svg':         'image/svg+xml'
	'.tiff':        'image/tiff'
	'.tif':         'image/tiff'
	'.ico':         'image/vnd.microsoft.icon'
	'.ras':         'image/x-cmu-raster'
	'.pnm':         'image/x-portable-anymap'
	'.pbm':         'image/x-portable-bitmap'
	'.pgm':         'image/x-portable-graymap'
	'.ppm':         'image/x-portable-pixmap'
	'.rgb':         'image/x-rgb'
	'.xbm':         'image/x-xbitmap'
	'.xpm':         'image/x-xpixmap'
	'.xwd':         'image/x-xwindowdump'
	'.eml':         'message/rfc822'
	'.mht':         'message/rfc822'
	'.mhtml':       'message/rfc822'
	'.nws':         'message/rfc822'
	'.css':         'text/css'
	'.csv':         'text/csv'
	'.html':        'text/html'
	'.htm':         'text/html'
	'.txt':         'text/plain'
	'.bat':         'text/plain'
	'.c':           'text/plain'
	'.h':           'text/plain'
	'.ksh':         'text/plain'
	'.pl':          'text/plain'
	'.rtx':         'text/richtext'
	'.tsv':         'text/tab-separated-values'
	'.py':          'text/x-python'
	'.etx':         'text/x-setext'
	'.sgm':         'text/x-sgml'
	'.sgml':        'text/x-sgml'
	'.vcf':         'text/x-vcard'
	'.xml':         'text/xml'
	'.mp4':         'video/mp4'
	'.mpeg':        'video/mpeg'
	'.m1v':         'video/mpeg'
	'.mpa':         'video/mpeg'
	'.mpe':         'video/mpeg'
	'.mpg':         'video/mpeg'
	'.mov':         'video/quicktime'
	'.qt':          'video/quicktime'
	'.webm':        'video/webm'
	'.avi':         'video/x-msvideo'
	'.movie':       'video/x-sgi-movie'
}

// common_types are non-standard types, commonly found in the wild.
const common_types = {
	'.rtf':  'application/rtf'
	'.midi': 'audio/midi'
	'.mid':  'audio/midi'
	'.jpg':  'image/jpg'
	'.pict': 'image/pict'
	'.pct':  'image/pict'
	'.pic':  'image/pict'
	'.xul':  'text/xul'
}

@[heap]
struct Types {
mut:
	ready bool
	m     map[string]string
}

const types = &Types{}

// types_map has the types by their extension. Those of the system replace those of Python.
fn types_map() &Types {
	mut t := unsafe { types }
	if !t.ready {
		t.m = default_types.clone()
		for file in knownfiles {
			if os.is_file(file) {
				t.read(os.read_file(file) or { continue })
			}
		}
		t.ready = true
	}
	return t
}

// read reads a mime.types-format file.
fn (mut t Types) read(content string) {
	for line in content.split_into_lines() {
		words := text.split_ws(line)
		for i, word in words {
			if word[0] == `#` {
				break
			}
			if i > 0 {
				t.m['.' + word] = words[0]
			}
		}
	}
}

// guess_type is guess_type(url, strict=False)[0]: the type of a file by the extension of its name or
// URL, none if that is not known.
pub fn guess_type(url string) ?string {
	mut path := url
	colon := url.index_any('/:')
	if colon > 0 && url[colon] == `:` {
		path = url[colon + 1..]
		if url[..colon].to_lower_ascii() == 'data' {
			// syntax of data URLs:
			// dataurl   := "data:" [ mediatype ] [ ";base64" ] "," data
			// mediatype := [ type "/" subtype ] *( ";" parameter )
			// type/subtype defaults to "text/plain"
			comma := path.index(',')?
			type_ := path[..comma].all_before(';')
			return if type_.contains('=') || !type_.contains('/') { 'text/plain' } else { type_ }
		}
	}

	mut base, mut ext := splitext(path)
	for {
		suffix := suffix_map[text.lower(ext)] or { break }
		base, ext = splitext(base + suffix)
	}
	// this is case sensitive
	if ext in encodings {
		base, ext = splitext(base)
	}
	ext = text.lower(ext)
	return types_map().m[ext] or { common_types[ext] or { return none } }
}

// splitext is Python's posixpath.splitext(): dots at the start of the name do not begin an extension.
fn splitext(path string) (string, string) {
	name := path.all_after_last('/')
	dot := name.last_index_u8(`.`)
	if dot < 0 || name[..dot].trim_left('.') == '' {
		return path, ''
	}
	pos := path.len - name.len + dot
	return path[..pos], path[pos..]
}
