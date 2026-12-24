module main

import gallery_dl.extractor { Class }

const column_names = ['Site', 'URL', 'Capabilities', 'Authentication']

@[heap]
struct Table {
mut:
	// basecategory, category, and the subcategories
	categories map[string]map[string][]string
	domains    map[string]string
}

// domain returns the domain name associated with an extractor class.
fn domain(cls &Class) string {
	if url := site_urls[cls.category] {
		return url
	}
	if cls.root != '' {
		return cls.root + '/'
	}
	end := cls.example.index_after('/', 8) or { -1 }
	return cls.example[..end + 1]
}

fn capitalize(s string) string {
	return if s == '' { '' } else { s[..1].to_upper() + s[1..].to_lower() }
}

// category_text returns a human-readable representation of a category.
fn category_text(c string) string {
	return category_names[c] or { capitalize(c) }
}

// subcategory_text returns a human-readable representation of a subcategory.
fn subcategory_text(bc string, c string, sc string) string {
	for name in [c, bc] {
		if special := special_subcategory_names[name] {
			if text := special[sc] {
				return text
			}
		}
	}
	if text := subcategory_names[sc] {
		return text
	}

	text := if sc.contains('-') {
		sc.split('-').map(capitalize(it)).join(' ')
	} else {
		capitalize(sc)
	}
	return if text.ends_with('y') {
		text[..text.len - 1] + 'ies'
	} else if text.ends_with('h') {
		text + 'es'
	} else if !text.ends_with('s') && !text.ends_with('edia') {
		text + 's'
	} else {
		text
	}
}

// category_key generates sorting keys by category.
fn category_key(c string) string {
	return category_text(c).to_lower().trim_left('[')
}

fn (mut t Table) add(basecategory string, category string, subcategory string) {
	if basecategory !in t.categories {
		t.categories[basecategory] = map[string][]string{}
	}
	mut names := t.categories[basecategory][category] or { []string{} }
	names << subcategory
	t.categories[basecategory][category] = names
}

fn (mut t Table) copy(basecategory string, from string, to string) {
	t.categories[basecategory][to] = t.categories[basecategory][from] or { []string{} }.clone()
}

// extractor_table is a sorted table of the extractor classes.
fn extractor_table() &Table {
	mut t := &Table{}
	t.categories[''] = map[string][]string{}
	t.domains[''] = ''

	for cls in extractor.classes() {
		if cls.category in ignored {
			continue
		}
		if cls.category != '' {
			t.add(if cls.basecategory == 'imagehost' { cls.basecategory } else { '' }, cls.category,
				cls.subcategory)
			if cls.category !in t.domains {
				t.domains[cls.category] = domain(cls)
			}
			continue
		}
		if isnil(cls.family) || cls.family.instances.len == 0 {
			t.add(cls.basecategory, '', cls.subcategory)
			continue
		}
		for instance in cls.family.instances {
			category := instance.category
			t.add(cls.basecategory, category, cls.subcategory)
			if category in t.domains {
				continue
			}
			t.domains[category] = if instance.root != '' {
				instance.root + '/'
			} else {
				instance_urls[category] or { site_urls[category] or { '' } }.trim_right('/') + '/'
			}
		}
	}

	// sort subcategory lists
	for basecategory, categories in t.categories {
		for category, names in categories {
			mut sorted_ := names.clone()
			sorted_.sort_with_compare(fn (a &string, b &string) int {
				return compare_strings(subcategory_key(*a), subcategory_key(*b))
			})
			t.categories[basecategory][category] = sorted_
		}
	}

	t.domains['pixiv-novel'] += 'novel'

	// add coomer.st
	t.copy('', 'kemono', 'coomer')
	t.domains['coomer'] = 'https://coomer.st/'

	// add wikifeetx.com
	t.copy('', 'wikifeet', 'wikifeetx')
	t.domains['wikifeetx'] = 'https://www.wikifeetx.com/'

	// add rule34.world
	t.copy('', 'rule34xyz', 'rule34world')
	t.domains['rule34world'] = 'https://rule34.world/'

	// imgdrive / imgtaxi / imgwallet
	t.copy('imagehost', 'imgdrive', 'imgtaxi')
	t.copy('imagehost', 'imgdrive', 'imgwallet')
	hosts := t.categories['imagehost'].clone()
	mut sorted := map[string][]string{}
	mut names := hosts.keys()
	names.sort()
	for name in names {
		sorted[name] = hosts[name]
	}
	t.categories['imagehost'] = sorted.move()
	t.domains['postimg'] = 'https://postimages.org/'
	t.domains['imgtaxi'] = 'https://imgtaxi.com/'
	t.domains['imgwallet'] = 'https://imgwallet.com/'

	// add extra e621 extractors
	mut e621 := t.categories['E621']['e621'].clone()
	e621 << t.categories['']['e621']
	t.categories['E621']['e621'] = e621
	t.categories[''].delete('e621')

	return t
}

// subcategory_key generates sorting keys by subcategory.
fn subcategory_key(sc string) string {
	return if sc == 'issue' { 'A' } else { sc }
}

// supported_sites is a document that lists all supported sites.
fn supported_sites() string {
	t := extractor_table()
	mut thead := ['<tr>']
	for name in column_names {
		thead << '    <th>${name}</th>'
	}
	thead << '</tr>'

	mut tbody := []string{}
	for basecategory, categories in t.categories {
		mut names := categories.keys()
		if basecategory != '' && names.len > 0 {
			name := family_names[basecategory] or { capitalize(basecategory) + ' Instances' }
			tbody << '
<tr id="${basecategory}" title="${basecategory}">
    <td colspan="4"><strong>${name}</strong></td>
</tr>'
		} else {
			names.sort_with_compare(fn (a &string, b &string) int {
				return compare_strings(category_key(*a), category_key(*b))
			})
		}
		for category in names {
			mut capabilities := []string{}
			for sc in categories[category] {
				text := subcategory_text(basecategory, category, sc)
				if text != '' {
					capabilities << text
				}
			}
			tbody << '<tr id="${category}" title="${category}">'
			for content in [category_text(category), t.domains[category], capabilities.join(', '),
				authentication[category]] {
				tbody << '    <td>${content}</td>'
			}
			tbody << '</tr>'
		}
	}

	return '# Supported Sites

<!-- auto-generated by ${generator} -->
Consider all listed sites to potentially be NSFW.

<table>
<thead valign="bottom">
${thead.join('\n')}
</thead>
<tbody valign="top">
${tbody.join('\n')}
</tbody>
</table>
'
}
