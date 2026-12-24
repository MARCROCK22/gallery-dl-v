# Scripts in V

The postprocessor `v` runs a function of a script in [V](https://vlang.io) for every file. It does what the
postprocessor `python` does with a function in Python, which works here as well.

gallery-dl has no such postprocessor: it does not know a configuration that has one.

It needs [V](https://github.com/vlang/v#installing-v-from-source) 0.5.3 or newer, as `v` in `PATH`. For Nix, this
repository has it: `nix profile install github:MARCROCK22/gallery-dl-v#v`, or
`inputs.gallery-dl-v.packages.${pkgs.stdenv.hostPlatform.system}.v` in `home.packages`. The script is
compiled when it is used for the first time, and again when it has changed. The program is kept next to the
[cache](configuration.rst#cachefile), in `~/.cache/gallery-dl/scripts` or `%APPDATA%\gallery-dl\scripts`.

## A script

```v
// ~/.config/gallery-dl/media.v
import json2
import os

// process makes PNG files smaller, and adds the size of the file to the metadata.
fn process(mut meta map[string]json2.Any) ! {
	path := (meta['_path'] or { return error('no file') }).str()
	if os.file_ext(path) == '.png' {
		result := os.exec(['oxipng', '--quiet', path])
		if result.exit_code != 0 {
			return error(result.output)
		}
	}
	meta['size'] = json2.Any(os.file_size(path))
}
```

```json
{
    "extractor": {
        "postprocessors": [
            {"name": "v", "function": "~/.config/gallery-dl/media.v:process"}
        ]
    }
}
```

- The function has one parameter, `mut meta map[string]json2.Any`, and returns `!`.
- `meta` is the metadata of the file: what `gallery-dl -K URL` shows. A date is a string. These four are always
  there: `_path`, `_directory`, `_filename`, and `_temppath`, where the file is until its download has ended.
- What the function sets or deletes in `meta` is different for everything that comes after it, such as other
  postprocessors. It cannot change the four above.
- An error that it returns is logged, and the download goes on. `meta` is what it was before.
- The script runs until gallery-dl ends: its constants and what it has in memory stay from one file to the next.
- What it prints goes to the terminal.
- It is one file, without `fn main()`. It can import modules of V and those installed with `v install`, but not
  other files next to it.
- A `.vsh` file is a [V shell script](https://docs.vlang.io/other-v-features.html): the functions of `os` need no
  import there.

## Options

| Option | Default | |
| --- | --- | --- |
| `function` | | the script and the name of its function: `<file>:<function>` |
| `event` | `"after"` | when it is called: see [`metadata.event`](configuration.rst#metadataevent) |
| `filter` | | an expression for the files that it is called for |
| `archive` | | a database of the files that it was called for, with the same options as [`python.archive`](configuration.rst#pythonarchive) |

To change what a file is called, use the event `prepare`: the file has no name then.
On the command line: `gallery-dl -P v -O "function=media.v:process" URL`.
