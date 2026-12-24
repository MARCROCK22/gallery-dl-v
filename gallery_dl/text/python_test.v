// What Python 3.10 gives for the functions of its own that this module has.
module text

fn test_unescape() {
	assert unescape('') == ''
	assert unescape('&') == '&'
	assert unescape('&&') == '&&'
	assert unescape('&amp;') == '&'
	assert unescape('&amp') == '&'
	assert unescape('&ampx') == '&x'
	assert unescape('&lt;&gt;') == '<>'
	assert unescape('&notit;') == '¬it;'
	assert unescape('&notin;') == '∉'
	assert unescape('&notinx') == '¬inx'
	assert unescape('&NotEqualTilde;') == '≂̸'
	assert unescape('&#') == '&#'
	assert unescape('&#;') == '&#;'
	assert unescape('&#x') == '&#x'
	assert unescape('&#x;') == '&#x;'
	assert unescape('&#62;') == '>'
	assert unescape('&#62') == '>'
	assert unescape('&#x3e;') == '>'
	assert unescape('&#X3E') == '>'
	assert unescape('&#x3eg') == '>g'
	assert unescape('&#0;') == '�'
	assert unescape('&#128;') == '€'
	assert unescape('&#x9f;') == 'Ÿ'
	assert unescape('&#x81;') == '\u0081'
	assert unescape('&#13;') == '\r'
	assert unescape('&#1;') == ''
	assert unescape('&#xd800;') == '�'
	assert unescape('&#x110000;') == '�'
	assert unescape('&#99999999999999999999;') == '�'
	assert unescape('&#xfffe;') == ''
	assert unescape('&#x1F600;') == '😀'
	assert unescape('&nbsp;x') == '\u00a0x'
	assert unescape('&eacute;t&eacute') == 'été'
	assert unescape('&unknown;') == '&unknown;'
	assert unescape('&un known;') == '&un known;'
	assert unescape('a&b&amp;c') == 'a&b&c'
	assert unescape('&&amp;&') == '&&&'
	assert unescape('&<b>') == '&<b>'
	assert unescape('&é;') == '&é;'
	assert unescape('&aMp;') == '&aMp;'
	assert unescape('&copy2024') == '©2024'
	assert unescape('&fjlig;') == 'fj'
	assert unescape('&CounterClockwiseContourIntegral;') == '∳'
	assert unescape('&aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa') == '&aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
	assert unescape('"&quot;\'&#39;') == '""\'\''
	assert unescape('&amp;lt;') == '&lt;'
	assert unescape('&hellip;&#8230;&#x2026') == '………'
}

fn test_escape() {
	assert escape('') == ''
	assert escape('a&b') == 'a&amp;b'
	assert escape('<a href="x">\'y\'</a>') == '&lt;a href=&quot;x&quot;&gt;&#x27;y&#x27;&lt;/a&gt;'
	assert escape('&amp;') == '&amp;amp;'
}

fn test_quote() {
	assert quote('') == ''
	assert quote('a b') == 'a%20b'
	assert quote('a/b?c=d&e') == 'a/b%3Fc%3Dd%26e'
	assert quote('ä€😀') == '%C3%A4%E2%82%AC%F0%9F%98%80'
	assert quote('~_.-') == '~_.-'
	assert quote('%20') == '%2520'
	assert quote('a+b') == 'a%2Bb'
	assert quote('\n') == '%0A'
	assert quote('100%') == '100%25'
	assert quote("'()*!") == '%27%28%29%2A%21'
	assert quote('', '') == ''
	assert quote('a b', '') == 'a%20b'
	assert quote('a/b?c=d&e', '') == 'a%2Fb%3Fc%3Dd%26e'
	assert quote('ä€😀', '') == '%C3%A4%E2%82%AC%F0%9F%98%80'
	assert quote('~_.-', '') == '~_.-'
	assert quote('%20', '') == '%2520'
	assert quote('a+b', '') == 'a%2Bb'
	assert quote('\n', '') == '%0A'
	assert quote('100%', '') == '100%25'
	assert quote("'()*!", '') == '%27%28%29%2A%21'
	assert quote('', "%/:=&?~#+!\$,;'@()*[]") == ''
	assert quote('a b', "%/:=&?~#+!\$,;'@()*[]") == 'a%20b'
	assert quote('a/b?c=d&e', "%/:=&?~#+!\$,;'@()*[]") == 'a/b?c=d&e'
	assert quote('ä€😀', "%/:=&?~#+!\$,;'@()*[]") == '%C3%A4%E2%82%AC%F0%9F%98%80'
	assert quote('~_.-', "%/:=&?~#+!\$,;'@()*[]") == '~_.-'
	assert quote('%20', "%/:=&?~#+!\$,;'@()*[]") == '%20'
	assert quote('a+b', "%/:=&?~#+!\$,;'@()*[]") == 'a+b'
	assert quote('\n', "%/:=&?~#+!\$,;'@()*[]") == '%0A'
	assert quote('100%', "%/:=&?~#+!\$,;'@()*[]") == '100%'
	assert quote("'()*!", "%/:=&?~#+!\$,;'@()*[]") == "'()*!"
}

fn test_quote_plus() {
	assert quote_plus('') == ''
	assert quote_plus('a b') == 'a+b'
	assert quote_plus('a/b?c=d&e') == 'a%2Fb%3Fc%3Dd%26e'
	assert quote_plus('ä€😀') == '%C3%A4%E2%82%AC%F0%9F%98%80'
	assert quote_plus('~_.-') == '~_.-'
	assert quote_plus('%20') == '%2520'
	assert quote_plus('a+b') == 'a%2Bb'
	assert quote_plus('\n') == '%0A'
	assert quote_plus('100%') == '100%25'
	assert quote_plus("'()*!") == '%27%28%29%2A%21'
}

fn test_unquote() {
	assert unquote('') == ''
	assert unquote('%') == '%'
	assert unquote('%2') == '%2'
	assert unquote('%zz') == '%zz'
	assert unquote('a%20b') == 'a b'
	assert unquote('%E3%81%82') == 'あ'
	assert unquote('%e3%81') == '�'
	assert unquote('%E3%81x') == '�x'
	assert unquote('%ff%fe') == '��'
	assert unquote('ä%C3%A4') == 'ää'
	assert unquote('%F0%9F%98%80') == '😀'
	assert unquote('%ED%A0%80') == '���'
	assert unquote('%F0%9F%98') == '�'
	assert unquote('%C0%80') == '��'
	assert unquote('%F5%80') == '��'
	assert unquote('%E0%80%80') == '���'
	assert unquote('+') == '+'
	assert unquote('%2B+') == '++'
	assert unquote('%00') == '\x00'
	assert unquote('%25%32%30') == '%20'
}

fn test_unquote_plus() {
	assert unquote_plus('a+b%2B') == 'a b+'
	assert unquote_plus('+') == ' '
}

fn test_urljoin() {
	assert urljoin('https://example.org/a/b/c?d=e#f', '') == 'https://example.org/a/b/c?d=e#f'
	assert urljoin('https://example.org/a/b/c?d=e#f', 'g') == 'https://example.org/a/b/g'
	assert urljoin('https://example.org/a/b/c?d=e#f', './g') == 'https://example.org/a/b/g'
	assert urljoin('https://example.org/a/b/c?d=e#f', 'g/') == 'https://example.org/a/b/g/'
	assert urljoin('https://example.org/a/b/c?d=e#f', '/g') == 'https://example.org/g'
	assert urljoin('https://example.org/a/b/c?d=e#f', '//g/h') == 'https://g/h'
	assert urljoin('https://example.org/a/b/c?d=e#f', '?y') == 'https://example.org/a/b/c?y'
	assert urljoin('https://example.org/a/b/c?d=e#f', 'g?y') == 'https://example.org/a/b/g?y'
	assert urljoin('https://example.org/a/b/c?d=e#f', '#s') == 'https://example.org/a/b/c?d=e#s'
	assert urljoin('https://example.org/a/b/c?d=e#f', 'g#s') == 'https://example.org/a/b/g#s'
	assert urljoin('https://example.org/a/b/c?d=e#f', 'g?y#s') == 'https://example.org/a/b/g?y#s'
	assert urljoin('https://example.org/a/b/c?d=e#f', '.') == 'https://example.org/a/b/'
	assert urljoin('https://example.org/a/b/c?d=e#f', './') == 'https://example.org/a/b/'
	assert urljoin('https://example.org/a/b/c?d=e#f', '..') == 'https://example.org/a/'
	assert urljoin('https://example.org/a/b/c?d=e#f', '../') == 'https://example.org/a/'
	assert urljoin('https://example.org/a/b/c?d=e#f', '../g') == 'https://example.org/a/g'
	assert urljoin('https://example.org/a/b/c?d=e#f', '../..') == 'https://example.org/'
	assert urljoin('https://example.org/a/b/c?d=e#f', '../../g') == 'https://example.org/g'
	assert urljoin('https://example.org/a/b/c?d=e#f', '../../../g') == 'https://example.org/g'
	assert urljoin('https://example.org/a/b/c?d=e#f', '/./g') == 'https://example.org/g'
	assert urljoin('https://example.org/a/b/c?d=e#f', '/../g') == 'https://example.org/g'
	assert urljoin('https://example.org/a/b/c?d=e#f', 'g.') == 'https://example.org/a/b/g.'
	assert urljoin('https://example.org/a/b/c?d=e#f', '.g') == 'https://example.org/a/b/.g'
	assert urljoin('https://example.org/a/b/c?d=e#f', '..g') == 'https://example.org/a/b/..g'
	assert urljoin('https://example.org/a/b/c?d=e#f', './../g') == 'https://example.org/a/g'
	assert urljoin('https://example.org/a/b/c?d=e#f', './g/.') == 'https://example.org/a/b/g/'
	assert urljoin('https://example.org/a/b/c?d=e#f', 'g/./h') == 'https://example.org/a/b/g/h'
	assert urljoin('https://example.org/a/b/c?d=e#f', 'g/../h') == 'https://example.org/a/b/h'
	assert urljoin('https://example.org/a/b/c?d=e#f', 'https://other.org/x') == 'https://other.org/x'
	assert urljoin('https://example.org/a/b/c?d=e#f', 'ftp://x/y') == 'ftp://x/y'
	assert urljoin('https://example.org/a/b/c?d=e#f', 'mailto:a@b') == 'mailto:a@b'
	assert urljoin('https://example.org/a/b/c?d=e#f', 'javascript:void(0)') == 'javascript:void(0)'
	assert urljoin('https://example.org/a/b/c?d=e#f', 'http:g') == 'http:g'
	assert urljoin('https://example.org/a/b/c?d=e#f', 'a//b') == 'https://example.org/a/b/a/b'
	assert urljoin('https://example.org/a/b/c?d=e#f', '/a//b') == 'https://example.org/a//b'
	assert urljoin('https://example.org/a/b/c?d=e#f', 'data:image/png;base64,AA==') == 'data:image/png;base64,AA=='
	assert urljoin('https://example.org/a/b/c?d=e#f', 'g:h') == 'g:h'
	assert urljoin('https://example.org/a/b/c?d=e#f', '1:2') == '1:2'
	assert urljoin('https://example.org/a/b/c?d=e#f', '//x') == 'https://x'
	assert urljoin('https://example.org', '') == 'https://example.org'
	assert urljoin('https://example.org', 'g') == 'https://example.org/g'
	assert urljoin('https://example.org', './g') == 'https://example.org/g'
	assert urljoin('https://example.org', 'g/') == 'https://example.org/g/'
	assert urljoin('https://example.org', '/g') == 'https://example.org/g'
	assert urljoin('https://example.org', '//g/h') == 'https://g/h'
	assert urljoin('https://example.org', '?y') == 'https://example.org?y'
	assert urljoin('https://example.org', 'g?y') == 'https://example.org/g?y'
	assert urljoin('https://example.org', '#s') == 'https://example.org#s'
	assert urljoin('https://example.org', 'g#s') == 'https://example.org/g#s'
	assert urljoin('https://example.org', 'g?y#s') == 'https://example.org/g?y#s'
	assert urljoin('https://example.org', '.') == 'https://example.org/'
	assert urljoin('https://example.org', './') == 'https://example.org/'
	assert urljoin('https://example.org', '..') == 'https://example.org/'
	assert urljoin('https://example.org', '../') == 'https://example.org/'
	assert urljoin('https://example.org', '../g') == 'https://example.org/g'
	assert urljoin('https://example.org', '../..') == 'https://example.org/'
	assert urljoin('https://example.org', '../../g') == 'https://example.org/g'
	assert urljoin('https://example.org', '../../../g') == 'https://example.org/g'
	assert urljoin('https://example.org', '/./g') == 'https://example.org/g'
	assert urljoin('https://example.org', '/../g') == 'https://example.org/g'
	assert urljoin('https://example.org', 'g.') == 'https://example.org/g.'
	assert urljoin('https://example.org', '.g') == 'https://example.org/.g'
	assert urljoin('https://example.org', '..g') == 'https://example.org/..g'
	assert urljoin('https://example.org', './../g') == 'https://example.org/g'
	assert urljoin('https://example.org', './g/.') == 'https://example.org/g/'
	assert urljoin('https://example.org', 'g/./h') == 'https://example.org/g/h'
	assert urljoin('https://example.org', 'g/../h') == 'https://example.org/h'
	assert urljoin('https://example.org', 'https://other.org/x') == 'https://other.org/x'
	assert urljoin('https://example.org', 'ftp://x/y') == 'ftp://x/y'
	assert urljoin('https://example.org', 'mailto:a@b') == 'mailto:a@b'
	assert urljoin('https://example.org', 'javascript:void(0)') == 'javascript:void(0)'
	assert urljoin('https://example.org', 'http:g') == 'http:g'
	assert urljoin('https://example.org', 'a//b') == 'https://example.org/a/b'
	assert urljoin('https://example.org', '/a//b') == 'https://example.org/a//b'
	assert urljoin('https://example.org', 'data:image/png;base64,AA==') == 'data:image/png;base64,AA=='
	assert urljoin('https://example.org', 'g:h') == 'g:h'
	assert urljoin('https://example.org', '1:2') == '1:2'
	assert urljoin('https://example.org', '//x') == 'https://x'
	assert urljoin('https://example.org/a/', '') == 'https://example.org/a/'
	assert urljoin('https://example.org/a/', 'g') == 'https://example.org/a/g'
	assert urljoin('https://example.org/a/', './g') == 'https://example.org/a/g'
	assert urljoin('https://example.org/a/', 'g/') == 'https://example.org/a/g/'
	assert urljoin('https://example.org/a/', '/g') == 'https://example.org/g'
	assert urljoin('https://example.org/a/', '//g/h') == 'https://g/h'
	assert urljoin('https://example.org/a/', '?y') == 'https://example.org/a/?y'
	assert urljoin('https://example.org/a/', 'g?y') == 'https://example.org/a/g?y'
	assert urljoin('https://example.org/a/', '#s') == 'https://example.org/a/#s'
	assert urljoin('https://example.org/a/', 'g#s') == 'https://example.org/a/g#s'
	assert urljoin('https://example.org/a/', 'g?y#s') == 'https://example.org/a/g?y#s'
	assert urljoin('https://example.org/a/', '.') == 'https://example.org/a/'
	assert urljoin('https://example.org/a/', './') == 'https://example.org/a/'
	assert urljoin('https://example.org/a/', '..') == 'https://example.org/'
	assert urljoin('https://example.org/a/', '../') == 'https://example.org/'
	assert urljoin('https://example.org/a/', '../g') == 'https://example.org/g'
	assert urljoin('https://example.org/a/', '../..') == 'https://example.org/'
	assert urljoin('https://example.org/a/', '../../g') == 'https://example.org/g'
	assert urljoin('https://example.org/a/', '../../../g') == 'https://example.org/g'
	assert urljoin('https://example.org/a/', '/./g') == 'https://example.org/g'
	assert urljoin('https://example.org/a/', '/../g') == 'https://example.org/g'
	assert urljoin('https://example.org/a/', 'g.') == 'https://example.org/a/g.'
	assert urljoin('https://example.org/a/', '.g') == 'https://example.org/a/.g'
	assert urljoin('https://example.org/a/', '..g') == 'https://example.org/a/..g'
	assert urljoin('https://example.org/a/', './../g') == 'https://example.org/g'
	assert urljoin('https://example.org/a/', './g/.') == 'https://example.org/a/g/'
	assert urljoin('https://example.org/a/', 'g/./h') == 'https://example.org/a/g/h'
	assert urljoin('https://example.org/a/', 'g/../h') == 'https://example.org/a/h'
	assert urljoin('https://example.org/a/', 'https://other.org/x') == 'https://other.org/x'
	assert urljoin('https://example.org/a/', 'ftp://x/y') == 'ftp://x/y'
	assert urljoin('https://example.org/a/', 'mailto:a@b') == 'mailto:a@b'
	assert urljoin('https://example.org/a/', 'javascript:void(0)') == 'javascript:void(0)'
	assert urljoin('https://example.org/a/', 'http:g') == 'http:g'
	assert urljoin('https://example.org/a/', 'a//b') == 'https://example.org/a/a/b'
	assert urljoin('https://example.org/a/', '/a//b') == 'https://example.org/a//b'
	assert urljoin('https://example.org/a/', 'data:image/png;base64,AA==') == 'data:image/png;base64,AA=='
	assert urljoin('https://example.org/a/', 'g:h') == 'g:h'
	assert urljoin('https://example.org/a/', '1:2') == '1:2'
	assert urljoin('https://example.org/a/', '//x') == 'https://x'
	assert urljoin('http://a/b/c/d;p?q', '') == 'http://a/b/c/d;p?q'
	assert urljoin('http://a/b/c/d;p?q', 'g') == 'http://a/b/c/g'
	assert urljoin('http://a/b/c/d;p?q', './g') == 'http://a/b/c/g'
	assert urljoin('http://a/b/c/d;p?q', 'g/') == 'http://a/b/c/g/'
	assert urljoin('http://a/b/c/d;p?q', '/g') == 'http://a/g'
	assert urljoin('http://a/b/c/d;p?q', '//g/h') == 'http://g/h'
	assert urljoin('http://a/b/c/d;p?q', '?y') == 'http://a/b/c/d;p?y'
	assert urljoin('http://a/b/c/d;p?q', 'g?y') == 'http://a/b/c/g?y'
	assert urljoin('http://a/b/c/d;p?q', '#s') == 'http://a/b/c/d;p?q#s'
	assert urljoin('http://a/b/c/d;p?q', 'g#s') == 'http://a/b/c/g#s'
	assert urljoin('http://a/b/c/d;p?q', 'g?y#s') == 'http://a/b/c/g?y#s'
	assert urljoin('http://a/b/c/d;p?q', '.') == 'http://a/b/c/'
	assert urljoin('http://a/b/c/d;p?q', './') == 'http://a/b/c/'
	assert urljoin('http://a/b/c/d;p?q', '..') == 'http://a/b/'
	assert urljoin('http://a/b/c/d;p?q', '../') == 'http://a/b/'
	assert urljoin('http://a/b/c/d;p?q', '../g') == 'http://a/b/g'
	assert urljoin('http://a/b/c/d;p?q', '../..') == 'http://a/'
	assert urljoin('http://a/b/c/d;p?q', '../../g') == 'http://a/g'
	assert urljoin('http://a/b/c/d;p?q', '../../../g') == 'http://a/g'
	assert urljoin('http://a/b/c/d;p?q', '/./g') == 'http://a/g'
	assert urljoin('http://a/b/c/d;p?q', '/../g') == 'http://a/g'
	assert urljoin('http://a/b/c/d;p?q', 'g.') == 'http://a/b/c/g.'
	assert urljoin('http://a/b/c/d;p?q', '.g') == 'http://a/b/c/.g'
	assert urljoin('http://a/b/c/d;p?q', '..g') == 'http://a/b/c/..g'
	assert urljoin('http://a/b/c/d;p?q', './../g') == 'http://a/b/g'
	assert urljoin('http://a/b/c/d;p?q', './g/.') == 'http://a/b/c/g/'
	assert urljoin('http://a/b/c/d;p?q', 'g/./h') == 'http://a/b/c/g/h'
	assert urljoin('http://a/b/c/d;p?q', 'g/../h') == 'http://a/b/c/h'
	assert urljoin('http://a/b/c/d;p?q', 'https://other.org/x') == 'https://other.org/x'
	assert urljoin('http://a/b/c/d;p?q', 'ftp://x/y') == 'ftp://x/y'
	assert urljoin('http://a/b/c/d;p?q', 'mailto:a@b') == 'mailto:a@b'
	assert urljoin('http://a/b/c/d;p?q', 'javascript:void(0)') == 'javascript:void(0)'
	assert urljoin('http://a/b/c/d;p?q', 'http:g') == 'http://a/b/c/g'
	assert urljoin('http://a/b/c/d;p?q', 'a//b') == 'http://a/b/c/a/b'
	assert urljoin('http://a/b/c/d;p?q', '/a//b') == 'http://a/a//b'
	assert urljoin('http://a/b/c/d;p?q', 'data:image/png;base64,AA==') == 'data:image/png;base64,AA=='
	assert urljoin('http://a/b/c/d;p?q', 'g:h') == 'g:h'
	assert urljoin('http://a/b/c/d;p?q', '1:2') == '1:2'
	assert urljoin('http://a/b/c/d;p?q', '//x') == 'http://x'
	assert urljoin('', 'x') == 'x'
	assert urljoin('/a/b', 'c') == '/a/c'
	assert urljoin('a/b', '../../c') == 'c'
}

fn split_url(url string) []string {
	u := urlsplit(url)
	return [u.scheme, u.netloc, u.path, u.query, u.fragment, u.hostname(), u.str()]
}

fn test_urlsplit() {
	assert split_url('') == ['', '', '', '', '', '', '']
	assert split_url('https://User:pw@Example.ORG:8080/a/b?c=d&e#f?g') == ['https',
		'User:pw@Example.ORG:8080', '/a/b', 'c=d&e', 'f?g', 'example.org',
		'https://User:pw@Example.ORG:8080/a/b?c=d&e#f?g']
	assert split_url('//x/y') == ['', 'x', '/y', '', '', 'x', '//x/y']
	assert split_url('/a?b#c') == ['', '', '/a', 'b', 'c', '', '/a?b#c']
	assert split_url('a:b') == ['a', '', 'b', '', '', '', 'a:b']
	assert split_url('http://[::1]:80/') == ['http', '[::1]:80', '/', '', '', '::1', 'http://[::1]:80/']
	assert split_url('https://example.org?x') == ['https', 'example.org', '', 'x', '', 'example.org',
		'https://example.org?x']
	assert split_url('https://example.org#x') == ['https', 'example.org', '', '', 'x', 'example.org',
		'https://example.org#x']
	assert split_url('HTTPS://A') == ['https', 'A', '', '', '', 'a', 'https://A']
	assert split_url('1a:b') == ['1a', '', 'b', '', '', '', '1a:b']
	assert split_url('a b:c') == ['', '', 'a b:c', '', '', '', 'a b:c']
	assert split_url('http:/x') == ['http', '', '/x', '', '', '', 'http:///x']
	assert split_url('http:///x') == ['http', '', '/x', '', '', '', 'http:///x']
	assert split_url('file:///etc/x') == ['file', '', '/etc/x', '', '', '', 'file:///etc/x']
	assert split_url('?') == ['', '', '', '', '', '', '']
	assert split_url('#') == ['', '', '', '', '', '', '']
	assert split_url('x?y?z#a#b') == ['', '', 'x', 'y?z', 'a#b', '', 'x?y?z#a#b']
}

fn test_lower() {
	assert lower('') == ''
	assert lower('abc') == 'abc'
	assert lower('ABC déjà VU') == 'abc déjà vu'
	assert lower('ÀÉÎ') == 'àéî'
	assert lower('straße') == 'straße'
	assert lower('ß') == 'ß'
	assert lower('ǆ ǅ Ǆ') == 'ǆ ǆ ǆ'
	assert lower('ΑΣ ΣΑ ΟΔΟΣ') == 'ας σα οδος'
	assert lower('İstanbul') == 'i\u0307stanbul'
	assert lower('ﬁn ﬂ') == 'ﬁn ﬂ'
	assert lower("they're bill's") == "they're bill's"
	assert lower('x1y2 3d') == 'x1y2 3d'
	assert lower('élan ÉLAN') == 'élan élan'
	assert lower('привет МИР') == 'привет мир'
	assert lower('ŉ ǰ') == 'ŉ ǰ'
	assert lower('ａｂ') == 'ａｂ'
	assert lower('ⅷ') == 'ⅷ'
	assert lower('hello-world_foo bar') == 'hello-world_foo bar'
}

fn test_upper() {
	assert upper('') == ''
	assert upper('abc') == 'ABC'
	assert upper('ABC déjà VU') == 'ABC DÉJÀ VU'
	assert upper('ÀÉÎ') == 'ÀÉÎ'
	assert upper('straße') == 'STRASSE'
	assert upper('ß') == 'SS'
	assert upper('ǆ ǅ Ǆ') == 'Ǆ Ǆ Ǆ'
	assert upper('ΑΣ ΣΑ ΟΔΟΣ') == 'ΑΣ ΣΑ ΟΔΟΣ'
	assert upper('İstanbul') == 'İSTANBUL'
	assert upper('ﬁn ﬂ') == 'FIN FL'
	assert upper("they're bill's") == "THEY'RE BILL'S"
	assert upper('x1y2 3d') == 'X1Y2 3D'
	assert upper('élan ÉLAN') == 'ÉLAN ÉLAN'
	assert upper('привет МИР') == 'ПРИВЕТ МИР'
	assert upper('ŉ ǰ') == 'ʼN J\u030c'
	assert upper('ａｂ') == 'ＡＢ'
	assert upper('ⅷ') == 'Ⅷ'
	assert upper('hello-world_foo bar') == 'HELLO-WORLD_FOO BAR'
}

fn test_capitalize() {
	assert capitalize('') == ''
	assert capitalize('abc') == 'Abc'
	assert capitalize('ABC déjà VU') == 'Abc déjà vu'
	assert capitalize('ÀÉÎ') == 'Àéî'
	assert capitalize('straße') == 'Straße'
	assert capitalize('ß') == 'Ss'
	assert capitalize('ǆ ǅ Ǆ') == 'ǅ ǆ ǆ'
	assert capitalize('ΑΣ ΣΑ ΟΔΟΣ') == 'Ας σα οδος'
	assert capitalize('İstanbul') == 'İstanbul'
	assert capitalize('ﬁn ﬂ') == 'Fin ﬂ'
	assert capitalize("they're bill's") == "They're bill's"
	assert capitalize('x1y2 3d') == 'X1y2 3d'
	assert capitalize('élan ÉLAN') == 'Élan élan'
	assert capitalize('привет МИР') == 'Привет мир'
	assert capitalize('ŉ ǰ') == 'ʼN ǰ'
	assert capitalize('ａｂ') == 'Ａｂ'
	assert capitalize('ⅷ') == 'Ⅷ'
	assert capitalize('hello-world_foo bar') == 'Hello-world_foo bar'
}

fn test_title() {
	assert title('') == ''
	assert title('abc') == 'Abc'
	assert title('ABC déjà VU') == 'Abc Déjà Vu'
	assert title('ÀÉÎ') == 'Àéî'
	assert title('straße') == 'Straße'
	assert title('ß') == 'Ss'
	assert title('ǆ ǅ Ǆ') == 'ǅ ǅ ǅ'
	assert title('ΑΣ ΣΑ ΟΔΟΣ') == 'Ας Σα Οδος'
	assert title('İstanbul') == 'İstanbul'
	assert title('ﬁn ﬂ') == 'Fin Fl'
	assert title("they're bill's") == "They'Re Bill'S"
	assert title('x1y2 3d') == 'X1Y2 3D'
	assert title('élan ÉLAN') == 'Élan Élan'
	assert title('привет МИР') == 'Привет Мир'
	assert title('ŉ ǰ') == 'ʼN J\u030c'
	assert title('ａｂ') == 'Ａｂ'
	assert title('ⅷ') == 'Ⅷ'
	assert title('hello-world_foo bar') == 'Hello-World_Foo Bar'
}

fn test_capwords() {
	assert capwords('') == ''
	assert capwords('abc') == 'Abc'
	assert capwords('ABC déjà VU') == 'Abc Déjà Vu'
	assert capwords('ÀÉÎ') == 'Àéî'
	assert capwords('straße') == 'Straße'
	assert capwords('ß') == 'Ss'
	assert capwords('ǆ ǅ Ǆ') == 'ǅ ǅ ǅ'
	assert capwords('ΑΣ ΣΑ ΟΔΟΣ') == 'Ας Σα Οδος'
	assert capwords('İstanbul') == 'İstanbul'
	assert capwords('ﬁn ﬂ') == 'Fin Fl'
	assert capwords("they're bill's") == "They're Bill's"
	assert capwords('x1y2 3d') == 'X1y2 3d'
	assert capwords('élan ÉLAN') == 'Élan Élan'
	assert capwords('привет МИР') == 'Привет Мир'
	assert capwords('ŉ ǰ') == 'ʼN J\u030c'
	assert capwords('ａｂ') == 'Ａｂ'
	assert capwords('ⅷ') == 'Ⅷ'
	assert capwords('hello-world_foo bar') == 'Hello-world_foo Bar'
}

fn test_strip() {
	assert strip('') == ''
	assert strip(' ') == ''
	assert strip('a') == 'a'
	assert strip('  a b  ') == 'a b'
	assert strip('\t\n a\u00a0b\u3000') == 'a\u00a0b'
	assert strip('\u2003x\u2003y\u2003') == 'x\u2003y'
	assert strip('\x1ca\x1f') == 'a'
	assert strip('\u200bx\u200b') == '\u200bx\u200b'
	assert strip('a\u0085b') == 'a\u0085b'
	assert strip('\ufeffa ') == '\ufeffa'
	assert strip('é ') == 'é'
	assert strip('\u00a0é\u00a0é') == 'é\u00a0é'
}

fn test_lstrip() {
	assert lstrip('') == ''
	assert lstrip(' ') == ''
	assert lstrip('a') == 'a'
	assert lstrip('  a b  ') == 'a b  '
	assert lstrip('\t\n a\u00a0b\u3000') == 'a\u00a0b\u3000'
	assert lstrip('\u2003x\u2003y\u2003') == 'x\u2003y\u2003'
	assert lstrip('\x1ca\x1f') == 'a\x1f'
	assert lstrip('\u200bx\u200b') == '\u200bx\u200b'
	assert lstrip('a\u0085b') == 'a\u0085b'
	assert lstrip('\ufeffa ') == '\ufeffa '
	assert lstrip('é ') == 'é '
	assert lstrip('\u00a0é\u00a0é') == 'é\u00a0é'
}

fn test_rstrip() {
	assert rstrip('') == ''
	assert rstrip(' ') == ''
	assert rstrip('a') == 'a'
	assert rstrip('  a b  ') == '  a b'
	assert rstrip('\t\n a\u00a0b\u3000') == '\t\n a\u00a0b'
	assert rstrip('\u2003x\u2003y\u2003') == '\u2003x\u2003y'
	assert rstrip('\x1ca\x1f') == '\x1ca'
	assert rstrip('\u200bx\u200b') == '\u200bx\u200b'
	assert rstrip('a\u0085b') == 'a\u0085b'
	assert rstrip('\ufeffa ') == '\ufeffa'
	assert rstrip('é ') == 'é'
	assert rstrip('\u00a0é\u00a0é') == '\u00a0é\u00a0é'
}

fn test_split_ws() {
	assert split_ws('') == []
	assert split_ws(' ') == []
	assert split_ws('a') == ['a']
	assert split_ws('  a b  ') == ['a', 'b']
	assert split_ws('\t\n a\u00a0b\u3000') == ['a', 'b']
	assert split_ws('\u2003x\u2003y\u2003') == ['x', 'y']
	assert split_ws('\x1ca\x1f') == ['a']
	assert split_ws('\u200bx\u200b') == ['\u200bx\u200b']
	assert split_ws('a\u0085b') == ['a', 'b']
	assert split_ws('\ufeffa ') == ['\ufeffa']
	assert split_ws('é ') == ['é']
	assert split_ws('\u00a0é\u00a0é') == ['é', 'é']
}

fn test_splitlines() {
	assert splitlines('') == []
	assert splitlines('a') == ['a']
	assert splitlines('a\n') == ['a']
	assert splitlines('a\nb') == ['a', 'b']
	assert splitlines('a\r\nb\rc\n\n') == ['a', 'b', 'c', '']
	assert splitlines('\n') == ['']
	assert splitlines('a\x0bb\x0cc\x1cd\u0085e\u2028f\u2029g') == ['a', 'b', 'c', 'd', 'e', 'f',
		'g']
	assert splitlines('ä\nö') == ['ä', 'ö']
}

fn triple(a string, b string, c string) []string {
	return [a, b, c]
}

fn test_partition() {
	assert triple(partition('a.b.c', '.')) == ['a', '.', 'b.c']
	assert triple(rpartition('a.b.c', '.')) == ['a.b', '.', 'c']
	assert triple(partition('abc', '.')) == ['abc', '', '']
	assert triple(rpartition('abc', '.')) == ['', '', 'abc']
	assert triple(partition('', '.')) == ['', '', '']
	assert triple(rpartition('', '.')) == ['', '', '']
	assert triple(partition('.', '.')) == ['', '.', '']
	assert triple(rpartition('.', '.')) == ['', '.', '']
	assert triple(partition('a.', '.')) == ['a', '.', '']
	assert triple(rpartition('a.', '.')) == ['a', '.', '']
	assert triple(partition('.a', '.')) == ['', '.', 'a']
	assert triple(rpartition('.a', '.')) == ['', '.', 'a']
}

fn test_rsplit() {
	assert rsplit('a.b.c', '.', 1) == ['a.b', 'c']
	assert rsplit('a.b.c', '.', 2) == ['a', 'b', 'c']
	assert rsplit('a.b.c', '.', 5) == ['a', 'b', 'c']
	assert rsplit('abc', '.', 1) == ['abc']
	assert rsplit('', '.', 1) == ['']
	assert rsplit('a.b.', '.', 1) == ['a.b', '']
}
