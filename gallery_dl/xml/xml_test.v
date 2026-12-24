module xml

import gallery_dl.value

// The expected values are those of Python's ElementTree.

// show writes an element like XML, but with the namespaces in the names, and nothing escaped.
fn show(e &Element) string {
	mut inner := e.text or { '' }
	for child in e.children {
		inner += show(child)
	}
	mut out := '<${e.tag}'
	for name, val in e.attrib {
		out += ' ${name}="${val}"'
	}
	return out + if inner == '' { '/>' } else { '>${inner}</${e.tag}>' } + (e.tail or { '' })
}

fn result(document string) string {
	return show(fromstring(document) or { return '${value.error_name(err)}: ${err.msg()}' })
}

fn check(expected map[string]string) {
	for document, want in expected {
		assert result(document) == want, document
	}
}

// ids are the attributes `n` of elements.
fn ids(elements []&Element) string {
	return elements.map(it.get('n', '-') or { '' }).join(' ')
}

fn parse(document string) &Element {
	return fromstring(document) or { panic('${document}: ${err.msg()}') }
}

fn test_elements() {
	check({
		'<a/>':                                                           '<a/>'
		'<a></a>':                                                        '<a/>'
		'<a >x</a >':                                                     '<a>x</a>'
		'<a>1<b/>2<c>3</c>4</a>':                                         '<a>1<b/>2<c>3</c>4</a>'
		'<a>1<!--x-->2<?p q?>3<b/>4<!--c-->5</a>':                        '<a>123<b/>45</a>'
		'<a b="1" c = \'"2"\'/>':                                         '<a b="1" c=""2""/>'
		'<a b="1&#10;2\n3\t4\r\n5  6"/>':                                 '<a b="1\n2 3 4 5  6"/>'
		'<a>1\n2\r\n3\r4</a>':                                            '<a>1\n2\n3\n4</a>'
		'<a><![CDATA[<b>&amp;\r\n]] >]]>x<![CDATA[]]></a>':               '<a><b>&amp;\n]] >x</a>'
		'<a><![CDATA[]]]]></a>':                                          '<a>]]</a>'
		'<a>]] ></a>':                                                    '<a>]] ></a>'
		'<é ü="ñ">名😀</é>':                                              '<é ü="ñ">名😀</é>'
		'\ufeff<a/>':                                                     '<a/>'
		'\n<a/>':                                                         '<a/>'
		'<a/>\n<!--c--><?p?>\n':                                          '<a/>'
		'<a>\x7f</a>':                                                    '<a>\x7f</a>'
		'<?xml version="1.0"?><a/>':                                      '<a/>'
		"<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n<a/>": '<a/>'
		'<?xml version="1.0" encoding="shift_jis"?><a>é</a>':             '<a>é</a>'
		'<?xml version="1.0" encoding="made-up"?><a>é</a>':               '<a>é</a>'
		'<?xml-stylesheet href="a"?><a/>':                                '<a/>'
	})
}

fn test_references() {
	check({
		'<a>&lt;&gt;&amp;&quot;&apos;</a>':                 '<a><>&"\'</a>'
		'<a b="&lt;&gt;&amp;&quot;&apos;"/>':               '<a b="<>&"\'"/>'
		'<a>&#65;&#x42;&#x1f600;&#x1F600;&#0065;&#13;</a>': '<a>AB😀😀A\r</a>'
		'<a b="&#13;&#32;&#9;"/>':                          '<a b="\r \t"/>'
		'<a>&#0;</a>':                                      'ParseError: reference to invalid character number: line 1, column 3'
		'<a>&#8;</a>':                                      'ParseError: reference to invalid character number: line 1, column 3'
		'<a>&#xD800;</a>':                                  'ParseError: reference to invalid character number: line 1, column 3'
		'<a>&#xFFFE;</a>':                                  'ParseError: reference to invalid character number: line 1, column 3'
		'<a>&#x110000;</a>':                                'ParseError: reference to invalid character number: line 1, column 3'
		'<a>&#99999999999999999999;</a>':                   'ParseError: reference to invalid character number: line 1, column 3'
		'<a b="&#0;"/>':                                    'ParseError: reference to invalid character number: line 1, column 6'
		'<a>&#;</a>':                                       'ParseError: not well-formed (invalid token): line 1, column 5'
		'<a>&#x;</a>':                                      'ParseError: not well-formed (invalid token): line 1, column 6'
		'<a>&#X41;</a>':                                    'ParseError: not well-formed (invalid token): line 1, column 5'
		'<a>&#xg;</a>':                                     'ParseError: not well-formed (invalid token): line 1, column 6'
		'<a>&#6a;</a>':                                     'ParseError: not well-formed (invalid token): line 1, column 6'
		'<a>&foo;</a>':                                     'ParseError: undefined entity: line 1, column 3'
		'<a b="1" c="&foo;"/>':                             'ParseError: undefined entity: line 1, column 0'
		'<a>&foo</a>':                                      'ParseError: not well-formed (invalid token): line 1, column 7'
		'<a>1 & 2</a>':                                     'ParseError: not well-formed (invalid token): line 1, column 6'
		'<a>&&</a>':                                        'ParseError: not well-formed (invalid token): line 1, column 4'
		'<a>&amp</a>':                                      'ParseError: not well-formed (invalid token): line 1, column 7'
		'<a>&a:b;</a>':                                     'ParseError: not well-formed (invalid token): line 1, column 5'
	})
}

fn test_namespaces() {
	check({
		'<a xmlns="u" xmlns:p="v" p:x="1" y="2"><p:b/><c xmlns=""/><d/></a>': '<{u}a {v}x="1" y="2"><{v}b/><c/><{u}d/></{u}a>'
		'<p:a xmlns:p="u"><p:b xmlns:p="v"/><p:b/></p:a>':                    '<{u}a><{v}b/><{u}b/></{u}a>'
		'<a xml:lang="de"/>':                                                 '<a {http://www.w3.org/XML/1998/namespace}lang="de"/>'
		'<xml:a/>':                                                           '<{http://www.w3.org/XML/1998/namespace}a/>'
		'<a xmlns:xml="http://www.w3.org/XML/1998/namespace" xml:b="1"/>':    '<a {http://www.w3.org/XML/1998/namespace}b="1"/>'
		'<a xmlns="a b&amp;c"/>':                                             '<{a b&c}a/>'
		'<a p:x="1" xmlns:p="u"/>':                                           '<a {u}x="1"/>'
		'<a xmlns:p="u" x="1" p:x="2"/>':                                     '<a x="1" {u}x="2"/>'
		'<p:a/>':                                                             'ParseError: unbound prefix: line 1, column 0'
		'<a p:x="1"/>':                                                       'ParseError: unbound prefix: line 1, column 0'
		'<a><b xmlns:p="u"/><p:c/></a>':                                      'ParseError: unbound prefix: line 1, column 19'
		'<a xmlns:p="u" xmlns:q="u" p:x="1" q:x="2"/>':                       'ParseError: duplicate attribute: line 1, column 0'
		'<a xmlns:p=""/>':                                                    'ParseError: must not undeclare prefix: line 1, column 0'
		'<a xmlns:xml="u"/>':                                                 'ParseError: reserved prefix (xml) must not be undeclared or bound to another namespace name: line 1, column 0'
		'<a xmlns:xmlns="u"/>':                                               'ParseError: reserved prefix (xmlns) must not be declared or undeclared: line 1, column 0'
		'<a xmlns:p="http://www.w3.org/XML/1998/namespace"/>':                'ParseError: prefix must not be bound to one of the reserved namespace names: line 1, column 0'
		'<a xmlns:p="http://www.w3.org/2000/xmlns/"/>':                       'ParseError: prefix must not be bound to one of the reserved namespace names: line 1, column 0'
		'<a xmlns="http://www.w3.org/2000/xmlns/"/>':                         'ParseError: prefix must not be bound to one of the reserved namespace names: line 1, column 0'
		'<a xmlns="a}b"/>':                                                   'ParseError: syntax error: line 1, column 0'
		'<a:b:c/>':                                                           'ParseError: not well-formed (invalid token): line 1, column 4'
		'<:a/>':                                                              'ParseError: not well-formed (invalid token): line 1, column 1'
		'<a:/>':                                                              'ParseError: not well-formed (invalid token): line 1, column 3'
		'<a a:="1"/>':                                                        'ParseError: not well-formed (invalid token): line 1, column 5'
	})
}

fn test_malformed() {
	check({
		'':                                                                'ParseError: no element found: line 1, column 0'
		' ':                                                               'ParseError: no element found: line 1, column 1'
		'\ufeff':                                                          'ParseError: no element found: line 1, column 1'
		'a':                                                               'ParseError: syntax error: line 1, column 0'
		'<':                                                               'ParseError: unclosed token: line 1, column 0'
		'<a':                                                              'ParseError: unclosed token: line 1, column 0'
		'<a>':                                                             'ParseError: no element found: line 1, column 3'
		'<a>x':                                                            'ParseError: no element found: line 1, column 4'
		'<a>x\r':                                                          'ParseError: no element found: line 1, column 4'
		'<a>x\n':                                                          'ParseError: no element found: line 2, column 0'
		'<a>]':                                                            'ParseError: no element found: line 1, column 4'
		'<a>]]':                                                           'ParseError: no element found: line 1, column 5'
		'<a>\n  <b>\n  </c></a>':                                          'ParseError: mismatched tag: line 3, column 4'
		'<a></b>':                                                         'ParseError: mismatched tag: line 1, column 5'
		'<a></ab>':                                                        'ParseError: mismatched tag: line 1, column 5'
		'<ab></a>':                                                        'ParseError: mismatched tag: line 1, column 6'
		'<a/></a>':                                                        'ParseError: not well-formed (invalid token): line 1, column 5'
		'<a/><b/>':                                                        'ParseError: junk after document element: line 1, column 4'
		'<a/>x':                                                           'ParseError: junk after document element: line 1, column 4'
		'<a/>&amp;':                                                       'ParseError: not well-formed (invalid token): line 1, column 4'
		'<a/><?xml version="1.0"?>':                                       'ParseError: junk after document element: line 1, column 4'
		'<a/><!DOCTYPE a>':                                                'ParseError: junk after document element: line 1, column 4'
		'<a/><!--':                                                        'ParseError: unclosed token: line 1, column 4'
		'<a/>\x01':                                                        'ParseError: not well-formed (invalid token): line 1, column 4'
		'<a x="1" x="2"/>':                                                'ParseError: duplicate attribute: line 1, column 9'
		'<a x="1"y="2"/>':                                                 'ParseError: not well-formed (invalid token): line 1, column 8'
		'<a x/>':                                                          'ParseError: not well-formed (invalid token): line 1, column 4'
		'<a x=1/>':                                                        'ParseError: not well-formed (invalid token): line 1, column 5'
		'<a x="<"/>':                                                      'ParseError: not well-formed (invalid token): line 1, column 6'
		'<a x="1/>':                                                       'ParseError: unclosed token: line 1, column 0'
		'< a/>':                                                           'ParseError: not well-formed (invalid token): line 1, column 1'
		'</a>':                                                            'ParseError: not well-formed (invalid token): line 1, column 1'
		'<a/ >':                                                           'ParseError: not well-formed (invalid token): line 1, column 3'
		'<a>\x01</a>':                                                     'ParseError: not well-formed (invalid token): line 1, column 3'
		'<a>\uffff</a>':                                                   'ParseError: not well-formed (invalid token): line 1, column 3'
		'<a>é\r\n\ré\x01</a>':                                             'ParseError: not well-formed (invalid token): line 3, column 1'
		'<a>1]]>2</a>':                                                    'ParseError: not well-formed (invalid token): line 1, column 6'
		'<a><!-- -- --></a>':                                              'ParseError: not well-formed (invalid token): line 1, column 10'
		'<a><!--></a>':                                                    'ParseError: unclosed token: line 1, column 3'
		'<a><!- x --></a>':                                                'ParseError: not well-formed (invalid token): line 1, column 6'
		'<a><!x></a>':                                                     'ParseError: not well-formed (invalid token): line 1, column 5'
		'<a><![CDATA[abc]]</a>':                                           'ParseError: unclosed CDATA section: line 1, column 21'
		'<a><![CDATA[abc':                                                 'ParseError: unclosed CDATA section: line 1, column 15'
		'<a><![CDAT[abc]]></a>':                                           'ParseError: not well-formed (invalid token): line 1, column 10'
		'<a><? p?></a>':                                                   'ParseError: not well-formed (invalid token): line 1, column 5'
		'<a><?XML?></a>':                                                  'ParseError: not well-formed (invalid token): line 1, column 8'
		'<a><?xml version="1.0"?></a>':                                    'ParseError: XML or text declaration not at start of entity: line 1, column 3'
		'<1a/>':                                                           'ParseError: not well-formed (invalid token): line 1, column 1'
		'<a.b-1/>':                                                        '<a.b-1/>'
		'<-a/>':                                                           'ParseError: not well-formed (invalid token): line 1, column 1'
		'<!DOCTYPE html><html><head><meta charset="utf-8"></head></html>': 'ParseError: mismatched tag: line 1, column 51'
		'<!doctype html><html/>':                                          'ParseError: syntax error: line 1, column 0'
		'<html><br></html>':                                               'ParseError: mismatched tag: line 1, column 12'
		'{"error": 1}':                                                    'ParseError: not well-formed (invalid token): line 1, column 0'
		'Too deep! Pull it back some.':                                    'ParseError: syntax error: line 1, column 0'
	})
}

fn test_declarations() {
	check({
		' <?xml version="1.0"?><a/>':                             'ParseError: XML or text declaration not at start of entity: line 1, column 1'
		'<?xml?><a/>':                                            'ParseError: XML declaration not well-formed: line 1, column 5'
		'<?xml ?><a/>':                                           'ParseError: XML declaration not well-formed: line 1, column 5'
		'<?xml version="1.0"':                                    'ParseError: unclosed token: line 1, column 0'
		'<?xml version="1.0"encoding="x"?><a/>':                  'ParseError: XML declaration not well-formed: line 1, column 19'
		'<?xml encoding="x"?><a/>':                               'ParseError: XML declaration not well-formed: line 1, column 6'
		'<?xml version=1.0?><a/>':                                'ParseError: XML declaration not well-formed: line 1, column 14'
		'<?xml version="1.0\'?><a/>':                             'ParseError: XML declaration not well-formed: line 1, column 18'
		'<?xml version="1.0" encoding="1"?><a/>':                 'ParseError: XML declaration not well-formed: line 1, column 30'
		'<?xml version="1.0" encoding=""?><a/>':                  'ParseError: XML declaration not well-formed: line 1, column 30'
		'<?xml version="1.0" standalone="maybe"?><a/>':           'ParseError: XML declaration not well-formed: line 1, column 32'
		'<?xml version="1.0" standalone="no" encoding="x"?><a/>': 'ParseError: XML declaration not well-formed: line 1, column 36'
		'<?xml version="1.0" foo="1"?><a/>':                      'ParseError: XML declaration not well-formed: line 1, column 20'
		'<?xml version="1.0" encoding="x" version="1.0"?><a/>':   'ParseError: XML declaration not well-formed: line 1, column 33'
		'<?xml version="1 0"?><a/>':                              'ParseError: XML declaration not well-formed: line 1, column 16'
		'<?XML version="1.0"?><a/>':                              'ParseError: not well-formed (invalid token): line 1, column 5'
		'<!--c--><?xml version="1.0"?><a/>':                      'ParseError: XML or text declaration not at start of entity: line 1, column 8'
	})
}

fn test_entities() {
	check({
		'<!DOCTYPE a [<!ENTITY e "1<b>2</b>3">]><a>&e;&e;</a>':                                                                               '<a>1<b>2</b>31<b>2</b>3</a>'
		'<!DOCTYPE a [<!ENTITY e "1"><!ENTITY e "2">]><a b="&e;"/>':                                                                          '<a b="1"/>'
		'<!DOCTYPE a [<!ENTITY e "&f;&f;"><!ENTITY f "x">]><a b="&e;">&e;</a>':                                                               '<a b="xx">xx</a>'
		'<!DOCTYPE a [<!ENTITY e "a\r\nb&#10;c">]><a b="&e;">&e;</a>':                                                                        '<a b="a b c">a\nb\nc</a>'
		'<!DOCTYPE a [<!ENTITY lt "x">]><a>&lt;</a>':                                                                                         '<a><</a>'
		'<!DOCTYPE a [<!ENTITY e "&#38;lt;">]><a b="&e;">&e;</a>':                                                                            '<a b="<"><</a>'
		'<!DOCTYPE a [<!ENTITY e "<![CDATA[<x>]]><!--c-->">]><a>&e;</a>':                                                                     '<a><x></a>'
		'<!DOCTYPE a [<!ENTITY e "<p:b/>">]><a xmlns:p="u">&e;</a>':                                                                          '<a><{u}b/></a>'
		'<!DOCTYPE a [<!ENTITY e "&e;">]><a>&e;</a>':                                                                                         'ParseError: recursive entity reference: line 1, column 35'
		'<!DOCTYPE a [<!ENTITY e "&f;"><!ENTITY f "&e;">]><a b="&e;"/>':                                                                      'ParseError: recursive entity reference: line 1, column 49'
		'<!DOCTYPE a [<!ENTITY e "<b>">]><a>&e;</b></a>':                                                                                     'ParseError: asynchronous entity: line 1, column 35'
		'<!DOCTYPE a [<!ENTITY e "</a>">]><a>&e;</a>':                                                                                        'ParseError: asynchronous entity: line 1, column 36'
		'<!DOCTYPE a [<!ENTITY e "<b></c>">]><a>\n&e;</a>':                                                                                   'ParseError: mismatched tag: line 2, column 0'
		'<!DOCTYPE a [<!ENTITY e "<b">]><a>&e;</a>':                                                                                          'ParseError: unclosed token: line 1, column 34'
		'<!DOCTYPE a [<!ENTITY e "&#60;">]><a b="&e;"/>':                                                                                     'ParseError: not well-formed (invalid token): line 1, column 34'
		'<!DOCTYPE a [<!ENTITY e "&nope;">]><a>&e;</a>':                                                                                      'ParseError: undefined entity: line 1, column 38'
		'<!DOCTYPE a [<!ENTITY e SYSTEM "u">]><a>&e;</a>':                                                                                    'ParseError: undefined entity &e;: line 1, column 40'
		'<!DOCTYPE a [<!ENTITY e SYSTEM "u">]><a b="&e;"/>':                                                                                  'ParseError: reference to external entity in attribute: line 1, column 43'
		'<!DOCTYPE a [<!NOTATION n SYSTEM "x"><!ENTITY e PUBLIC "p" "u" NDATA n>]><a>&e;</a>':                                                'ParseError: reference to binary entity: line 1, column 76'
		'<!DOCTYPE a [<!NOTATION n SYSTEM "x"><!ENTITY e SYSTEM "u" NDATA n>]><a b="&e;"/>':                                                  'ParseError: reference to binary entity: line 1, column 75'
		'<!DOCTYPE a [<!ENTITY % e "x">]><a>&e;</a>':                                                                                         'ParseError: undefined entity: line 1, column 35'
		'<!DOCTYPE a [<!ENTITY % e "x">%e;<!ENTITY f "y">]><a>&f;</a>':                                                                       'ParseError: undefined entity &f;: line 1, column 53'
		'<!DOCTYPE a [%e;]><a b="1&f;2"/>':                                                                                                   '<a b="12"/>'
		'<?xml version="1.0" standalone="yes"?><!DOCTYPE a [%e;<!ENTITY f "y">]><a>&f;</a>':                                                  '<a>y</a>'
		'<?xml version="1.0" standalone="yes"?><!DOCTYPE a [%e;]><a>&f;</a>':                                                                 'ParseError: undefined entity: line 1, column 59'
		'<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Strict//EN" "http://www.w3.org/TR/xhtml1/DTD/xhtml1-strict.dtd">\n<html>&nbsp;</html>': 'ParseError: undefined entity &nbsp;: line 2, column 6'
		'<!DOCTYPE html SYSTEM "u"><html a="1&nbsp;2">x</html>':                                                                              '<html a="12">x</html>'
		'<!DOCTYPE html><html>&nbsp;</html>':                                                                                                 'ParseError: undefined entity: line 1, column 21'
		'<!DOCTYPE a [<!ENTITY e "%f;">]><a/>':                                                                                               'ParseError: illegal parameter entity reference: line 1, column 25'
		'<!DOCTYPE a [<!ENTITY e "&#0;">]><a/>':                                                                                              'ParseError: reference to invalid character number: line 1, column 25'
		'<!DOCTYPE a [<!ENTITY e "&">]><a/>':                                                                                                 'ParseError: not well-formed (invalid token): line 1, column 25'
		'<!DOCTYPE a [<!ENTITY e>]><a/>':                                                                                                     'ParseError: syntax error: line 1, column 23'
		'<!DOCTYPE a [<!ENTITY "e">]><a/>':                                                                                                   'ParseError: syntax error: line 1, column 22'
		'<!DOCTYPE a [<!ENTITY e SYSTEM>]><a/>':                                                                                              'ParseError: syntax error: line 1, column 30'
		'<!DOCTYPE a [<!ENTITY e FOO "u">]><a/>':                                                                                             'ParseError: syntax error: line 1, column 24'
		'<!DOCTYPE a [<!ENTITY% e "x">]><a/>':                                                                                                'ParseError: not well-formed (invalid token): line 1, column 21'
		'<!DOCTYPE a [<!ENTITY % e SYSTEM "u" NDATA n>]><a/>':                                                                                'ParseError: syntax error: line 1, column 37'
	})
}

fn test_attribute_lists() {
	check({
		'<!DOCTYPE a [<!ATTLIST a k CDATA "v" l NMTOKENS " 1  2 " m CDATA #IMPLIED n ID #REQUIRED>]><a l="  3   4 " m=" 5  6 " n=" 7  8 "/>': '<a l="3 4" m=" 5  6 " n="7 8" k="v"/>'
		'<!DOCTYPE a [<!ATTLIST a k CDATA "v" l NMTOKENS " 1  2 " o CDATA #FIXED " 9 ">]><a k="w"><b/></a>':                                  '<a k="w" l="1 2" o=" 9 "><b/></a>'
		'<!DOCTYPE a [<!ATTLIST a k (x|y) "x" l NOTATION (n) #IMPLIED k CDATA "z">]><a/>':                                                    '<a k="x"/>'
		'<!DOCTYPE a [<!ATTLIST a xmlns CDATA "u" xmlns:p CDATA "v" p:x CDATA "1">]><a><p:b/></a>':                                           '<{u}a {v}x="1"><{v}b/></{u}a>'
		'<!DOCTYPE a [<!ENTITY e " x "><!ATTLIST a k CDATA "&e;" l ID #IMPLIED>]><a l="&#32;&e;&#32;1"/>':                                    '<a l="x 1" k=" x "/>'
		'<!DOCTYPE a [<!ATTLIST a k CDATA "<">]><a/>':                                                                                        'ParseError: not well-formed (invalid token): line 1, column 34'
		'<!DOCTYPE a [<!ATTLIST a k CDATA "&e;">]><a/>':                                                                                      'ParseError: undefined entity: line 1, column 33'
		'<!DOCTYPE a [<!ATTLIST a k FOO "v">]><a/>':                                                                                          'ParseError: syntax error: line 1, column 27'
		'<!DOCTYPE a [<!ATTLIST a k CDATA>]><a/>':                                                                                            'ParseError: syntax error: line 1, column 32'
		'<!DOCTYPE a [<!ATTLIST a k CDATA #FOO>]><a/>':                                                                                       'ParseError: syntax error: line 1, column 33'
		'<!DOCTYPE a [<!ATTLIST a k (x,y) "x">]><a/>':                                                                                        'ParseError: syntax error: line 1, column 29'
		'<!DOCTYPE a [<!ATTLIST a>]><a/>':                                                                                                    '<a/>'
		'<!DOCTYPE a [<!ATTLIST a k (x|y)? "x">]><a/>':                                                                                       'ParseError: syntax error: line 1, column 31'
	})
}

fn test_doctypes() {
	check({
		'<!DOCTYPE a><a/>':                                                                                                                                         '<a/>'
		'<!DOCTYPE p:a><b/>':                                                                                                                                       '<b/>'
		'<!DOCTYPE a []><a/>':                                                                                                                                      '<a/>'
		'<!DOCTYPE a SYSTEM "x" [ ] ><a/>':                                                                                                                         '<a/>'
		'<!DOCTYPE a PUBLIC "x" "y"><a/>':                                                                                                                          '<a/>'
		'<!DOCTYPE a PUBLIC "x"><a/>':                                                                                                                              'ParseError: syntax error: line 1, column 22'
		'<!DOCTYPE a PUBLIC "x\ty" "y"><a/>':                                                                                                                       'ParseError: illegal character(s) in public id: line 1, column 21'
		'<!DOCTYPE a PUBLIC "é" "y"><a/>':                                                                                                                          'ParseError: illegal character(s) in public id: line 1, column 20'
		'<!DOCTYPE><a/>':                                                                                                                                           'ParseError: not well-formed (invalid token): line 1, column 9'
		'<!DOCTYPE a><!DOCTYPE a><a/>':                                                                                                                             'ParseError: syntax error: line 1, column 12'
		'<!DOCTYPE a':                                                                                                                                              'ParseError: no element found: line 1, column 11'
		'<!DOCTYPE a [':                                                                                                                                            'ParseError: no element found: line 1, column 13'
		'<!DOCTYPE a [<!FOO a>]><a/>':                                                                                                                              'ParseError: syntax error: line 1, column 13'
		'<!DOCTYPE a [x]><a/>':                                                                                                                                     'ParseError: not well-formed (invalid token): line 1, column 14'
		'<!DOCTYPE a [<![INCLUDE[]]>]><a/>':                                                                                                                        'ParseError: syntax error: line 1, column 13'
		'<!DOCTYPE a [<a/>]><a/>':                                                                                                                                  'ParseError: syntax error: line 1, column 13'
		'<!DOCTYPE a %p;><a/>':                                                                                                                                     'ParseError: illegal parameter entity reference: line 1, column 12'
		'<!FOO a><a/>':                                                                                                                                             'ParseError: syntax error: line 1, column 0'
		'<!DOCTYPE a [<!ELEMENT a EMPTY><!ELEMENT b ANY><!ELEMENT c (#PCDATA)><!ELEMENT d (#PCDATA | a | p:b)*><!ELEMENT e (a, (b | c)*, d?)+><!--c--><?p?>]><a/>': '<a/>'
		'<!DOCTYPE a [<!ELEMENT a (b,c|d)>]><a/>':                                                                                                                  'ParseError: syntax error: line 1, column 29'
		'<!DOCTYPE a [<!ELEMENT a (#PCDATA|b)>]><a/>':                                                                                                              'ParseError: syntax error: line 1, column 35'
		'<!DOCTYPE a [<!ELEMENT a ()>]><a/>':                                                                                                                       'ParseError: syntax error: line 1, column 26'
		'<!DOCTYPE a [<!ELEMENT a (b>]><a/>':                                                                                                                       'ParseError: syntax error: line 1, column 27'
		'<!DOCTYPE a [<!ELEMENT a FOO>]><a/>':                                                                                                                      'ParseError: syntax error: line 1, column 25'
		'<!DOCTYPE a [<!ELEMENT a (#FOO)>]><a/>':                                                                                                                   'ParseError: syntax error: line 1, column 26'
		'<!DOCTYPE a [<!ELEMENT a ((b)>]><a/>':                                                                                                                     'ParseError: syntax error: line 1, column 29'
		'<!DOCTYPE a [<!NOTATION n PUBLIC "x"><!NOTATION m PUBLIC "x" "y"><!NOTATION o SYSTEM "y">]><a/>':                                                          '<a/>'
		'<!DOCTYPE a [<!NOTATION n SYSTEM "x" "y">]><a/>':                                                                                                          'ParseError: syntax error: line 1, column 37'
		'<!DOCTYPE a [<!NOTATION n "x">]><a/>':                                                                                                                     'ParseError: syntax error: line 1, column 26'
	})
}

fn test_text_and_tail() {
	root := parse('<a><b></b>x<c><![CDATA[]]></c></a>')
	assert root.text == none
	assert root.tail == none
	b := root.idx(0)!
	assert b.text == none
	assert b.tail or { '' } == 'x'
	c := root.idx(1)!
	assert c.text == none
	assert c.tail == none
}

fn test_long_entity_name() {
	name := 'n'.repeat(150)
	document := '<!DOCTYPE a [<!ENTITY ${name} SYSTEM "u">]><a>&${name};</a>'
	assert result(document) == 'ParseError: undefined entity &${name[..99]}: line 1, column 189'
}

fn test_amplification() {
	mut entities := '<!ENTITY l0 "lollollol0">'
	for i in 1 .. 10 {
		entities += '<!ENTITY l${i} "' + '&l${i - 1};'.repeat(10) + '">'
	}
	message := 'ParseError: limit on input amplification factor (from DTD and entities) breached'
	assert result('<!DOCTYPE a [${entities}]>\n<a>\n&l9;</a>') == '${message}: line 3, column 0'
	assert result('<!DOCTYPE a [${entities}]>\n<a b="&l9;"/>') == '${message}: line 2, column 0'
	assert parse('<!DOCTYPE a [${entities}]>\n<a>&l4;</a>').text or { '' } == 'lollollol0'.repeat(10_000)
}

fn test_many_levels() {
	mut e := parse('<a>'.repeat(5000) + 'x' + '</a>'.repeat(5000))
	for _ in 1 .. 5000 {
		e = e.idx(0)!
	}
	assert e.text or { '' } == 'x'
}

const vr_thread = '<?xml version="1.0" encoding="UTF-8"?>
<thread>
 <forum id="1" title="F" />
 <thread id="12345" title="A &amp; B" />
 <posts count="2">
  <post id="1" number="1" title="one" imagecount="2"><image main_url="https://example.org/1.jpg?a=1&amp;b=2" type="x" /><image main_url="https://example.org/2.jpg" type="x" /></post>
  <post id="2" number="2" title="" imagecount="0" />
 </posts>
</thread>
'

fn test_vipergirls() {
	root := parse(vr_thread)
	assert root.len() == 3
	assert root.text or { '' } == '\n '
	assert root.idx(2)!.tail or { '' } == '\n'
	posts := root.iter('post')
	assert posts.map(it.attrib) == [
		{
			'id':         '1'
			'number':     '1'
			'title':      'one'
			'imagecount': '2'
		},
		{
			'id':         '2'
			'number':     '2'
			'title':      ''
			'imagecount': '0'
		},
	]
	assert posts[0].children.map(it.get('main_url') or { '' }) == [
		'https://example.org/1.jpg?a=1&b=2',
		'https://example.org/2.jpg',
	]
	// the root counts as well
	assert root.iter('thread').len == 2
	assert root.iter().len == 8
	assert root.iter('*').len == 8
	assert root.iter('nothing').len == 0
}

fn test_gelbooru() {
	root := parse('<?xml version="1.0" encoding="UTF-8"?><posts count="2" offset="0"><post height="10" tags=" a b &lt;3 " id="1"/><post height="20" tags="" id="2"/></posts>')
	assert root.tag == 'posts'
	assert root.attrib == {
		'count':  '2'
		'offset': '0'
	}
	assert root.children[0].attrib == {
		'height': '10'
		'tags':   ' a b <3 '
		'id':     '1'
	}
	error := parse('<error>Missing authentication. Go to api.rule34.xxx for more information</error>')
	assert error.tag == 'error'
	assert error.text or { '' } == 'Missing authentication. Go to api.rule34.xxx for more information'
}

fn test_agnph() {
	root := parse('<posts count="1" offset="0">
<post><id type="integer">5</id><file_url>https://example.org/5.png</file_url><source/></post></posts>')
	post := root.idx(0)!
	assert post.children.map(it.tag) == ['id', 'file_url', 'source']
	assert post.children.map(it.text or { 'None' }) == ['5', 'https://example.org/5.png', 'None']
}

const feed = '<?xml version="1.0" encoding="UTF-8"?>
<feed xml:lang="en-US" xmlns="http://www.w3.org/2005/Atom">
  <id>tag:x</id><link rel="alternate"/><link rel="self"/>
  <title>Dynasty Reader » Anthology</title>
  <entry><id/><published/><updated/><link/><title>T &amp; U</title><category term="x"/><content type="xhtml"><div xmlns="http://www.w3.org/1999/xhtml"><p>Author: é</p><p>Scanlator: s</p></div></content></entry>
</feed>'

fn test_dynastyscans() {
	mut root := parse(feed.replace(' xmlns=', ' ns='))
	assert root.attrib == {
		'{http://www.w3.org/XML/1998/namespace}lang': 'en-US'
		'ns':                                         'http://www.w3.org/2005/Atom'
	}
	assert root.children.map(it.tag) == ['id', 'link', 'link', 'title', 'entry']
	assert root.idx(3)!.text or { '' } == 'Dynasty Reader » Anthology'
	content := root.idx(4)!.idx(6)!.idx(0)!
	assert content.children.map(it.text or { '' }) == ['Author: é', 'Scanlator: s']

	root = parse(feed)
	assert root.idx(4)!.tag == '{http://www.w3.org/2005/Atom}entry'
	assert root.idx(4)!.idx(6)!.idx(0)!.tag == '{http://www.w3.org/1999/xhtml}div'
}

fn test_get() {
	e := parse('<a b="1" c=""/>')
	assert e.get('b') or { 'None' } == '1'
	assert e.get('c') or { 'None' } == ''
	assert e.get('d') or { 'None' } == 'None'
	assert e.get('d', 'default') or { 'None' } == 'default'
	assert e.get('b', 'default') or { 'None' } == '1'
}

fn test_idx() {
	e := parse('<a><b/><c/></a>')
	assert e.idx(1)!.tag == 'c'
	assert e.idx(-1)!.tag == 'c'
	assert e.idx(-2)!.tag == 'b'
	for i in [2, -3] {
		if child := e.idx(i) {
			assert false, child.tag
		} else {
			assert value.error_name(err) == 'IndexError'
			assert err.msg() == 'child index out of range'
		}
	}
}

const numbered = '<a xmlns:p="u/v" xmlns:q="w"><b n="1"><c n="2"/><p:c n="3"/></b><p:b n="4"><q:c n="5"/><c n="6"><c n="7">x</c></c></p:b><b n="8">y</b></a>'

fn test_findall() {
	root := parse(numbered)
	for path, want in {
		'b':               '1 8'
		'c':               ''
		'b/c':             '2'
		'*':               '1 4 8'
		'*/c':             '2 6'
		'.':               '-'
		'./b':             '1 8'
		'.//c':            '2 6 7'
		'.//b':            '1 8'
		'.//c/c':          '7'
		'b//c':            '2'
		'.//*':            '1 2 3 4 5 6 7 8'
		'*/*':             '2 3 5 6'
		'{u/v}b':          '4'
		'{u/v}b/c':        '6'
		'.//{u/v}c':       '3'
		'{*}b':            '1 4 8'
		'.//{*}c':         '2 3 5 6 7'
		'{u/v}*':          '4'
		'.//{w}*':         '5'
		'{}*':             '1 8'
		'.//{}*':          '1 2 6 7 8'
		'{*}*':            '1 4 8'
		'b/':              '2 3'
		'x':               ''
		'x/y':             ''
		'':                ''
		'.//{u/v}b//{*}c': '5 6 7'
	} {
		assert ids(root.findall(path)) == want, path
	}
}

fn test_find() {
	root := parse(numbered)
	assert root.find('b')?.get('n')? == '1'
	assert root.find('.//{*}c/c')?.get('n')? == '7'
	assert root.find('x') == none
	assert root.findtext('b')? == ''
	assert root.findtext('.//{u/v}b/c/c')? == 'x'
	assert root.findtext('x') == none
	assert root.findtext('x', 'd')? == 'd'
}

fn test_iter() {
	root := parse(numbered)
	assert ids(root.iter('c')) == '2 6 7'
	assert ids(root.iter()) == '- 1 2 3 4 5 6 7 8'
	assert ids(root.iter('{u/v}b')) == '4'
}
