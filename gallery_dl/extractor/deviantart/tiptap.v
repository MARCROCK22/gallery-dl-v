// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

module deviantart

import strings
import gallery_dl.logging
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value }

// tiptap_to_html makes HTML of the markup of the editor.
fn tiptap_to_html(markup string) !string {
	mut html := strings.new_builder(1024)

	html.write_string('<div data-editor-viewer="1" class="_83r8m _2CKTq _3NjDa mDnFl">')
	data := util.json_loads(markup)!
	for block in data.at('document', 'content')!.iter()! {
		process_content(mut html, block)!
	}
	html.write_string('</div>')

	return html.str()
}

// or_empty is `x or ""`.
fn or_empty(x Value) string {
	return if x.truthy() { x.str() } else { '' }
}

// escaped is text.escape(x).
fn escaped(x Value) !string {
	return text.escape(x.as_str('replace')!)
}

fn process_content(mut html strings.Builder, content Value) ! {
	type_ := content.at('type')!.str()

	match type_ {
		'paragraph' {
			children := content.get('content')
			if children.truthy() {
				html.write_string('<p style="')

				attrs := content.get('attrs')
				if attrs.truthy() {
					align := get(attrs, 'textAlign')!
					if align.truthy() {
						html.write_string('text-align:')
						html.write_string(align.to_str()!)
						html.write_string(';')
					}
					process_indentation(mut html, attrs)
					html.write_string('">')
				} else {
					html.write_string('margin-inline-start:0px">')
				}

				for block in children.iter()! {
					process_content(mut html, block)!
				}
				html.write_string('</p>')
			} else {
				html.write_string('<p class="empty-p"><br/></p>')
			}
		}
		'text' {
			process_text(mut html, content)!
		}
		'heading' {
			attrs := content.at('attrs')!
			level := get(attrs, 'level')!.or_(value.v('3')).str()

			html.write_string('<h')
			html.write_string(level)
			html.write_string(' style="text-align:')
			html.write_string(attrs.get('textAlign').or_(value.v('left')).to_str()!)
			html.write_string('">')
			html.write_string('<span style="')
			process_indentation(mut html, attrs)
			html.write_string('">')
			process_children(mut html, content)!
			html.write_string('</span></h')
			html.write_string(level)
			html.write_string('>')
		}
		'listItem', 'bulletList', 'orderedList', 'blockquote' {
			tag := match type_ {
				'listItem' { 'li' }
				'bulletList' { 'ul' }
				'orderedList' { 'ol' }
				else { 'blockquote' }
			}

			html.write_string('<${tag}>')
			process_children(mut html, content)!
			html.write_string('</${tag}>')
		}
		'anchor' {
			attrs := content.at('attrs')!
			html.write_string('<a id="')
			html.write_string(get(attrs, 'id')!.or_(value.v('')).to_str()!)
			html.write_string('" data-testid="anchor"></a>')
		}
		'hardBreak' {
			html.write_string('<br/><br/>')
		}
		'horizontalRule' {
			html.write_string('<hr/>')
		}
		'da-deviation' {
			process_deviation(mut html, content)!
		}
		'da-mention' {
			user := content.at('attrs', 'user', 'username')!.as_str('lower')!
			html.write_string('<a href="https://www.deviantart.com/')
			html.write_string(text.lower(user))
			html.write_string('" data-da-type="da-mention" data-user="">@<!-- -->')
			html.write_string(user)
			html.write_string('</a>')
		}
		'da-gif' {
			attrs := content.at('attrs')!
			width := or_empty(get(attrs, 'width')!)
			height := or_empty(attrs.get('height'))
			url := escaped(attrs.get('url').or_(value.v('')))!

			html.write_string('<div data-da-type="da-gif" data-width="')
			html.write_string(width)
			html.write_string('" data-height="')
			html.write_string(height)
			html.write_string('" data-alignment="')
			html.write_string(attrs.get('alignment').or_(value.v('')).to_str()!)
			html.write_string('" data-url="')
			html.write_string(url)
			html.write_string('" class="t61qu"><video role="img" autoPlay="" muted="" loop="" style="pointer-events:none" controlsList="nofullscreen" playsInline="" aria-label="gif" data-da-type="da-gif" width="')
			html.write_string(width)
			html.write_string('" height="')
			html.write_string(height)
			html.write_string('" src="')
			html.write_string(url)
			html.write_string('" class="_1Fkk6"></video></div>')
		}
		'da-video' {
			src := escaped(get(content.at('attrs')!, 'src')!.or_(value.v('')))!
			html.write_string('<div data-testid="video" data-da-type="da-video" data-src="')
			html.write_string(src)
			html.write_string('" class="_1Uxvs"><div data-canfs="yes" data-testid="video-inner" class="main-video" style="width:780px;height:438px"><div style="width:780px;height:438px"><video src="')
			html.write_string(src)
			html.write_string('" style="width:100%;height:100%;" preload="auto" controls=""></video></div></div></div>')
		}
		'da-poll' {
			attrs := content.at('attrs')!
			html.write_string('<div class="surface-tertiary ds-surface-tertiary it8jUA" data-da-type="da-poll" data-poll-id="${attrs.at('pollId')!}" data-version="${attrs.at('version')!}" role="group"><div class="zdtYXB">')
			for element in content.at('content')!.iter()! {
				process_poll(mut html, element)!
			}
			html.write_string('</div></div>')
		}
		else {
			logging.get_logger('tiptap').warning("Unsupported content type '${type_}'")
		}
	}
}

fn process_poll(mut html strings.Builder, content Value) ! {
	type_ := content.at('type')!.str()

	if type_ == 'da-poll-question' {
		html.write_string('<div class="sVKe97" data-da-type="da-poll-question">')
		for element in content.at('content')!.iter()! {
			process_content(mut html, element)!
		}
		html.write_string('</div>')
	} else if type_ == 'da-poll-answer' {
		html.write_string('<div class="rHP9pk KMlBpr" data-da-type="da-poll-answer" data-answer-id="${content.at('attrs', 'answerId')!}"><div class="yU6XHu">')
		for element in content.at('content')!.iter()! {
			process_content(mut html, element)!
		}
		html.write_string('</div></div>')
	}
}

fn process_text(mut html strings.Builder, content Value) ! {
	marks := content.get('marks')
	if !marks.truthy() {
		html.write_string(escaped(content.at('text')!)!)
		return
	}

	mut close := []string{}
	for mark in marks.iter()! {
		type_ := mark.at('type')!.str()
		if type_ == 'link' {
			attrs := mark.get('attrs').or_(value.new_dict())
			html.write_string('<a href="')
			html.write_string(escaped(get(attrs, 'href')!.or_(value.v('')))!)
			if attrs.has('target') {
				html.write_string('" target="')
				html.write_string(attrs.at('target')!.to_str()!)
			}
			html.write_string('" rel="')
			html.write_string(attrs.get('rel').or_(value.v('noopener noreferrer nofollow ugc')).to_str()!)
			html.write_string('">')
			close << '</a>'
		} else if type_ == 'bold' {
			html.write_string('<strong>')
			close << '</strong>'
		} else if type_ == 'italic' {
			html.write_string('<em>')
			close << '</em>'
		} else if type_ == 'underline' {
			html.write_string('<u>')
			close << '</u>'
		} else if type_ == 'strike' {
			html.write_string('<s>')
			close << '</s>'
		} else if type_ == 'textStyle' && mark.len() <= 1 {
		} else {
			logging.get_logger('tiptap').warning("Unsupported text marker '${type_}'")
		}
	}
	html.write_string(escaped(content.at('text')!)!)
	html.write_string(close.reverse().join(''))
}

fn process_children(mut html strings.Builder, content Value) ! {
	children := content.get('content')
	if children.truthy() {
		for block in children.iter()! {
			process_content(mut html, block)!
		}
	}
}

fn process_indentation(mut html strings.Builder, attrs Value) {
	property := if attrs.get('indentType') == value.v('line') {
		'text-indent'
	} else {
		'margin-inline-start'
	}
	indentation := attrs.get('indentation')
	size := if indentation.is_float() {
		value.float_repr(indentation.f64() * 24)
	} else if indentation.is_str() {
		indentation.str().repeat(24)
	} else {
		(indentation.int() * 24).str()
	}
	html.write_string('${property}:${size}px')
}

fn process_deviation(mut html strings.Builder, content Value) ! {
	dev := content.at('attrs', 'deviation')!
	media := get(dev, 'media')!.or_(value.tuple([]))

	html.write_string('<div class="jjNX2">')
	html.write_string('<figure class="Qf-HY" data-da-type="da-deviation" data-deviation="" data-width="" data-link="" data-alignment="center">')

	if has(media, 'baseUri')! {
		url, formats := eclipse_media(media, 'preview')!
		full := formats.at('fullview')!

		html.write_string('<a href="')
		html.write_string(escaped(dev.at('url')!)!)
		html.write_string('" class="_3ouD5" style="margin:0 auto;display:flex;align-items:center;justify-content:center;overflow:hidden;width:780px;height:')
		html.write_string(value.float_repr(aspect(full.at('h')!, full.at('w')!)!))
		html.write_string('px">')

		html.write_string('<img src="')
		html.write_string(text.escape(url))
		html.write_string('" alt="')
		html.write_string(escaped(dev.at('title')!)!)
		html.write_string('" style="width:100%;max-width:100%;display:block"/>')
		html.write_string('</a>')
	} else if dev.has('textContent') {
		html.write_string('<div class="_32Hs4" style="width:350px">')

		html.write_string('<a href="')
		html.write_string(escaped(dev.at('url')!)!)
		html.write_string('" class="_3ouD5">')

		html.write_string('<section class="Q91qI aG7Yi" style="width:350px;height:313px"><div class="_16ECM _1xMkk" aria-hidden="true"><svg height="100%" viewBox="0 0 15 12" preserveAspectRatio="xMidYMin slice" fill-rule="evenodd"><linearGradient x1="87.8481761%" y1="16.3690766%" x2="45.4107524%" y2="71.4898596%" id="app-root-3"><stop stop-color="#00FF62" offset="0%"></stop><stop stop-color="#3197EF" stop-opacity="0" offset="100%"></stop></linearGradient><text class="_2uqbc" fill="url(#app-root-3)" text-anchor="end" x="15" y="11">J</text></svg></div><div class="_1xz9u">Literature</div><h3 class="_2WvKD">')
		html.write_string(escaped(dev.at('title')!)!)
		html.write_string('</h3><div class="_2CPLm">')
		html.write_string(escaped(dev.at('textContent', 'excerpt')!)!)
		html.write_string('</div></section></a></div>')
	}

	html.write_string('</figure></div>')
}

// aspect is `780 * h / w`: the height of an image that is 780 pixels wide.
fn aspect(h Value, w Value) !f64 {
	if w.f64() == 0 {
		return value.new_error('ZeroDivisionError', 'division by zero')
	}
	return 780 * h.f64() / w.f64()
}
