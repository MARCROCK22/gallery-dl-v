module main

import gallery_dl.argparse
import gallery_dl.option

fn actions() []&argparse.Action {
	return option.build_parser().actions
}

// completion_bash is the completion script for bash.
fn completion_bash() string {
	mut opts := []string{}
	mut diropts := []string{}
	mut fileopts := []string{}
	for action in actions() {
		if action.metavar == 'DEST' {
			diropts << action.option_strings
		} else if action.metavar in ['FILE', 'CFG'] {
			fileopts << action.option_strings
		}
		opts << action.option_strings.filter(it.starts_with('--'))
	}
	return r'_gallery_dl()
{
    local cur prev
    COMPREPLY=()
    cur="${COMP_WORDS[COMP_CWORD]}"
    prev="${COMP_WORDS[COMP_CWORD-1]}"

    if [[ "${prev}" =~ ^(%(fileopts)s)$ ]]; then
        COMPREPLY=( $(compgen -f -- "${cur}") )
    elif [[ "${prev}" =~ ^(%(diropts)s)$ ]]; then
        COMPREPLY=( $(compgen -d -- "${cur}") )
    else
        COMPREPLY=( $(compgen -W "%(opts)s" -- "${cur}") )
    fi
}

complete -F _gallery_dl gallery-dl
'.replace_once('%(fileopts)s',
		fileopts.join('|')).replace_once('%(diropts)s', diropts.join('|')).replace_once('%(opts)s',
		opts.join(' '))
}

// completion_fish is the completion script for fish.
fn completion_fish() string {
	mut out := 'complete -c gallery-dl -x\n'
	for action in actions() {
		if action.option_strings.len == 0 {
			continue
		}
		mut opt := 'complete -c gallery-dl'
		opt += match action.metavar {
			'' { '' }
			'FILE' { ' -r -F' }
			'PATH' { " -x -a '(__fish_complete_directories)'" }
			else { ' -x' }
		}
		for name in action.option_strings {
			opt += if name.starts_with('--') { " -l '${name[2..]}'" } else { " -s '${name[1..]}'" }
		}
		out += opt + " -d '" + action.help.replace("'", '"') + "'\n"
	}
	return out
}

// completion_zsh is the completion script for zsh.
fn completion_zsh() string {
	mut opts := []string{}
	for action in actions() {
		if action.option_strings.len == 0 || action.help == argparse.suppress {
			continue
		}
		mut opt := if action.option_strings.len == 1 {
			action.option_strings[0]
		} else {
			'{' + action.option_strings.join(',') + '}'
		}
		opt += "'[" + action.help.replace_each(["'", r"'\''", '[', r'\[', ']', r'\]']) + "]'"
		if action.metavar != '' {
			opt += ":'<${action.metavar.to_lower()}>'"
			if action.metavar in ['FILE', 'CFG', 'DEST'] {
				opt += ':_files'
			}
		}
		opts << opt
	}
	return r'#compdef gallery-dl

local curcontext="$curcontext"
typeset -A opt_args

local rc=1
_arguments -s -S \
%(opts)s && rc=0

return rc
'.replace_once('%(opts)s',
		opts.join(' \\\n'))
}
