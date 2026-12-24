module main

import time
import gallery_dl.re
import gallery_dl.text
import gallery_dl.version

const template_1 = $embed_file('gallery-dl.1').to_string()
const template_conf_5 = $embed_file('gallery-dl.conf.5').to_string()

fn fill(template string, options string) string {
	mut out := template
	for name, val in {
		'date':    time.now().custom_format('YYYY-MM-DD')
		'version': version.version
		'options': options
	} {
		out = out.replace_once('%(${name})s', val)
	}
	return out
}

// gallery_dl_1 is the man page of the program.
fn gallery_dl_1() string {
	mut options := []string{}
	for action in actions() {
		if action.help.starts_with('==') {
			continue
		}
		metavar := if action.metavar == '' { '' } else { r'\f[I]' + action.metavar + r'\f[]' }
		options << '.TP\n.B "' + action.option_strings.join(', ').replace('-', r'\-') + '" ' + metavar +
			'\n' + action.help
	}
	return fill(template_1, options.join('\n'))
}

// gallery_dl_conf_5 is the man page of the configuration file, from docs/configuration.rst.
fn gallery_dl_conf_5(configuration string) string {
	mut content := []string{}
	for name, section in parse_configuration(configuration) {
		content << '.SH ' + name.to_upper()
		for option_name, option in section {
			content << '.SS ' + option_name
			for field, description in option {
				if field in ['Type', 'Default'] {
					content << '.IP "${field}:" ${field.len + 2}'
					content << strip_rst(description, true)
				} else {
					content << '.IP "${field}:" 4'
					content << strip_rst(description, field != 'Example')
				}
			}
		}
	}
	return fill(template_conf_5, content.join('\n'))
}

fn is_underline(line string, c u8) bool {
	return line != '' && line.bytes().all(it == c)
}

// parse_configuration gets the fields of the options of each section.
fn parse_configuration(configuration string) map[string]map[string]map[string]string {
	mut sections := map[string]map[string]map[string]string{}
	mut section_name := ''
	mut options := map[string]map[string]string{}
	mut option_name := ''
	mut fields := map[string]string{}
	mut name := ''
	mut last := '' // the line before this one, which only has no '\n' in an option block
	for raw in configuration.trim_right('\n').split('\n') {
		mut line := raw + '\n'
		if line[0] == `.` {
			continue
		} else if is_underline(raw, `=`) {
			// start of new section
			if section_name != '' && options.len > 0 {
				sections[section_name] = options.move()
			}
			section_name = last.trim_space()
			options = map[string]map[string]string{}
		} else if is_underline(raw, `-`) {
			// start of new option block
			option_name = last.trim_space()
			fields = map[string]string{}
			name = ''
		} else if option_name != '' && fields.len > 0 && raw == '' && last == '' {
			// end of option block
			options[option_name] = fields.clone()
			option_name = ''
			name = ''
		} else if option_name != '' {
			// inside option block
			if line[0].is_letter() {
				name = line.trim_space()
				fields[name] = ''
			} else if name == '' {
				// the title of something else
				option_name = ''
			} else {
				line = text.strip(line)
				if line.starts_with('* ') || line.starts_with('- ') {
					// list item
					line = '.br\n' + line
				} else if line.starts_with('| ') {
					// line block
					line = line[2..] + '\n.br'
				}
				fields[name] += line + '\n'
			}
		}
		last = line
	}
	sections[section_name] = options.move()
	return sections
}

const italic = r'\\f[I]\1\\f[]'

fn strip_rst(content string, extended bool) string {
	mut out := content.replace('\\', '\\\\')
	// ``foo``
	out = re.re(r'``([^`]+)``').sub(if extended { italic } else { r'\1' }, out)
	// |foo|_
	out = re.re(r'\|([^|]+)\|_*').sub(italic, out)
	// `foo <bar>`__
	out = re.re(r'`([^`<]+) <[^>`]+>`_+').sub(italic, out)
	// `foo`_
	out = re.re(r'`([^`]+)`_+').sub(italic, out)
	// `foo`
	out = re.re(r'`([^`]+)`').sub(r'\1', out)
	// foo_
	out = re.re(r'([A-Za-z0-9-]+)_+(?=\s)').sub(italic, out)
	// -------
	return re.re(r'---+').sub('', out)
}
