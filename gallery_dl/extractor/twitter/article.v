// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Twitter article utilities
module twitter

import gallery_dl.logging
import gallery_dl.text
import gallery_dl.value { Value, new_dict }

// article_to_document makes a page of an article. `content` is its article_to_html(), if that is there
// already.
fn article_to_document(article Value, content string) !string {
	title := text.escape(article.at('title')!.str())
	cover := article.at('cover_media', 'media_info')!
	src := text.escape(image_base(cover.at('original_img_url')!)! + 'orig')

	return '<!DOCTYPE html>
<html dir="ltr" lang="en">
  <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>${title}</title>
    <style>${article_stylesheet}    </style>
    <link rel="stylesheet" href="style.css">
  </head>
  <body>
  <img src="${src}" class="cover" alt="${title}">
  <h1>${title}</h1>

' + (if content != '' {
		content
	} else {
		article_to_html(article)!
	}) + '  </body>
</html>
'
}

fn article_to_html(article Value) !string {
	content := article.at('content_state')!
	entities := new_dict()
	for entity in content.at('entityMap')!.iter()! {
		entities.set(entity.at('key')!.str(), entity.at('value')!)
	}
	media := new_dict()
	for entity in article.at('media_entities')!.iter()! {
		media.set(entity.at('media_id')!.str(), entity.at('media_info')!)
	}

	mut html := []string{}
	mut index := 0
	blocks := content.at('blocks')!.iter()!
	for index < blocks.len {
		index = process_block(mut html, blocks, index, entities, media)!
	}
	return html.join('')
}

// process_block adds the HTML of a block, and returns the index of the next one.
fn process_block(mut html []string, blocks []Value, index int, entities Value, media Value) !int {
	mut i := index
	mut block := blocks[i]
	typ := block.at('type')!.str()

	html << '<section class="${typ}" id="${block.at('key')!}">\n'
	if typ == 'unstyled' {
		process_entities(mut html, block, entities, media)!
		process_text(mut html, block)!
		html << '\n'
	} else if typ == 'atomic' {
		process_entities(mut html, block, entities, media)!
	} else if typ.ends_with('ordered-list-item') {
		html << '<${typ[..1]}l>\n'
		for {
			html << '  <li>'
			process_text(mut html, block)!
			html << '</li>\n'

			block = blocks[i + 1] or { break }
			if block.get('type').str() != typ {
				break
			}
			i++
		}
		html << '</${typ[..1]}l>\n'
	} else {
		logging.get_logger('twitter.article').warning('Unsupported block type ${value.str_repr(typ)}')
	}

	html << '</section>\n\n'
	return i + 1
}

fn process_entities(mut html []string, block Value, entities Value, media Value) ! {
	ranges := block.get('entityRanges')
	if ranges.truthy() {
		for range in ranges.iter()! {
			process_entity(mut html, block, entities.at(range.at('key')!.str())!, media)!
		}
	}
}

fn process_entity(mut html []string, block Value, entity Value, media Value) ! {
	if entity.is_none() {
		return
	}
	typ := entity.at('type')!.str()

	match typ {
		'MEDIA' {
			data := entity.at('data')!
			mut medias := []Value{}
			for m in data.at('mediaItems')!.iter()! {
				medias << media.at(m.at('mediaId')!.str())!
			}
			for img in medias {
				src := text.escape(image_base(img.at('original_img_url')!)! + 'orig')
				html << '<img src="${src}">\n'
			}
			caption := data.get('caption')
			if caption.truthy() {
				html << '<span class="caption">${text.escape(caption.str())}</span>\n'
			}
		}
		'DIVIDER' {
			html << '<hr>\n'
		}
		'TWEMOJI' {}
		'LATEX' {
			html << '<math xmlns="http://www.w3.org/1998/Math/MathML">
<semantics>
<annotation encoding="application/x-tex">${text.escape(block.at('text')!.str())}</annotation>
</semantics>
</math>
'
		}
		else {
			logging.get_logger('twitter.article').warning('Unsupported entity type ${value.str_repr(typ)}')
		}
	}
}

fn process_text(mut html []string, block Value) ! {
	mut txt := block.at('text')!.str()
	data := block.get('data')
	if data.truthy() {
		mentions := data.get('mentions')
		if mentions.truthy() {
			for r in mentions.iter()! {
				u := text.unescape(r.at('text')!.str())
				txt = replace_range(txt, r, '<a href="https://x.com/@${u}">@${u}</a>')!
			}
		}
		urls := data.get('urls')
		if urls.truthy() {
			for r in urls.iter()! {
				u := text.unescape(r.at('text')!.str())
				txt = replace_range(txt, r, '<a href="${u}">${u}</a>')!
			}
		}
	}
	ranges := block.get('inlineStyleRanges')
	if ranges.truthy() {
		for r in ranges.iter()! {
			el := r.at('style')!.idx(0)!.str().to_lower()
			li := int(r.at('length')!.int())
			ri := li + int(r.at('offset')!.int())
			txt = '${value.slice(txt, 0, li)}<${el}>${value.slice(txt, li, ri)}</${el}>${value.slice(txt, ri)}'
		}
	}
	html << txt
}

// replace_range puts something else in the place of the text from 'fromIndex' to 'toIndex'.
fn replace_range(txt string, r Value, new string) !string {
	from := int(r.at('fromIndex')!.int())
	to := int(r.at('toIndex')!.int())
	return value.slice(txt, 0, from) + new + value.slice(txt, to)
}

const article_stylesheet = '
body{
    width: 598px;
    border: 1px solid rgb(47, 51, 54);
    margin: 0 auto;
    padding: 1em;
    font-family:"TwitterChirpExtendedHeavy","Verdana",-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,Helvetica,Arial,sans-serif;
}
body > section{
    text-align: center;
    font-size: 17px;
    line-height: 28px;
    margin-bottom: 28px;
}
body > section.unstyled{
    text-align: left;
}
ul, ol {
    list-style-position: outside;
    margin-bottom: 28px;
    margin-top: 0;
    padding: 0;
    overflow-wrap: break-word;
    text-align: left;
}
li {
    margin-bottom: 12px;
    margin-left: 30px;
}
.caption{
    display: block;
    font-size: 13px;
    text-align: left;
    color: rgb(145, 150, 154);
}
.emoji{padding: 0.15em;}
.cover{width: 100%;}
img{max-width: 100%;}
h1{font-size: 34px;}
a{color: rgb(231, 233, 234);}
a:hover{color: revert;}
math{display="block";}
'
