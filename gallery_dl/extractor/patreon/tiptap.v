// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

module patreon

import gallery_dl.logging
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, v }

fn to_html(markup Value) !string {
	mut html := []string{}

	if !markup.is_str() {
		return value.new_error('TypeError', 'expected string or bytes-like object')
	}
	data := util.json_loads(markup.s)!
	for block in data.at('content')!.iter()! {
		process_content(mut html, block)!
	}

	return html.join('')
}

fn process_content(mut html []string, content Value) ! {
	type_ := content.at('type')!.str()

	match type_ {
		'paragraph' {
			if content.get('content').truthy() {
				html << '<p>'
				process_children(mut html, content)!
				html << '</p>'
			} else {
				html << '<p></p>'
			}
		}
		'text' {
			process_text(mut html, content)!
		}
		'heading' {
			level := content.get('attrs').get('level').or_(v('3')).str()
			html << '<h${level}>'
			process_children(mut html, content)!
			html << '</h${level}>'
		}
		'listItem', 'bulletList', 'orderedList', 'blockquote' {
			tag := match type_ {
				'listItem' { 'li' }
				'bulletList' { 'ul' }
				'orderedList' { 'ol' }
				else { 'blockquote' }
			}
			html << '<${tag}>'
			process_children(mut html, content)!
			html << '</${tag}>'
		}
		'image' {
			attrs := content.get('attrs')
			src := attrs.get('src')
			if src.truthy() {
				html << '<div data-image-container="true"'
				align := attrs.get('alignment')
				if align.truthy() {
					html << ' data-alignment="${escape(align)!}"'
				}
				html << '><figure><img src="${escape(src)!}"'
				mid := attrs.get('media_id')
				if mid.truthy() {
					html << ' data-media-id="${escape(mid)!}"'
				}
				html << '/></figure></div>'
			}
		}
		'link' {
			href := content.get('attrs').get('href')
			if href.truthy() {
				html << '<a href="${escape(href)!}">'
				process_children(mut html, content)!
				html << '</a>'
			}
		}
		'hardBreak' {
			html << '<br/>'
		}
		'horizontalRule' {
			html << '<hr/>'
		}
		else {
			logging.get_logger('tiptap').warning("Unsupported content type '${type_}'")
		}
	}
}

fn process_text(mut html []string, content Value) ! {
	marks := content.get('marks')
	if !marks.truthy() {
		html << escape(content.at('text')!)!
		return
	}

	mut close := []string{}
	for mark in marks.iter()! {
		type_ := mark.at('type')!.str()
		match type_ {
			'link' {
				attrs := mark.get('attrs')
				html << '<a href="'
				html << escape(attrs.get('href').or_(v('')))!
				html << '"'
				if attrs.has('target') {
					html << ' target="${attrs.get('target')}"'
				}
				if attrs.has('rel') {
					html << ' rel="${attrs.get('rel')}"'
				}
				html << '>'
				close << '</a>'
			}
			'bold' {
				html << '<strong>'
				close << '</strong>'
			}
			'italic' {
				html << '<em>'
				close << '</em>'
			}
			'underline' {
				html << '<u>'
				close << '</u>'
			}
			'strike' {
				html << '<s>'
				close << '</s>'
			}
			else {
				if type_ != 'textStyle' || mark.len() > 1 {
					logging.get_logger('tiptap').warning("Unsupported text marker '${type_}'")
				}
			}
		}
	}
	html << escape(content.at('text')!)!
	html << close.reverse()
}

fn process_children(mut html []string, content Value) ! {
	children := content.get('content')
	if children.truthy() {
		for block in children.iter()! {
			process_content(mut html, block)!
		}
	}
}

// process_indentation has no caller, and neither has the one of upstream.
fn process_indentation(mut html []string, attrs Value) {
	itype := if attrs.get('indentType') == v('line') {
		'text-indent'
	} else {
		'margin-inline-start'
	}
	size := attrs.get('indentation').int() * 24
	html << '${itype}:${size}px'
}

// escape is text.escape() for a value that has to be a str.
fn escape(x Value) !string {
	return text.escape(x.as_str('replace')!)
}
