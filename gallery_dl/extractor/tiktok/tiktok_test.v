module tiktok

import gallery_dl.value

// test_module_of has errors of Python and their attribute `name`.
fn test_module_of() {
	for e in [
		['ModuleNotFoundError', "No module named 'youtube_dl'", 'youtube_dl'],
		['ModuleNotFoundError', "No module named 'json.nothing'", 'json.nothing'],
		['ModuleNotFoundError', "No module named 'a.b'; 'a' is not a package", 'a.b'],
		['ImportError', "cannot import name 'missing' from 'json' (/usr/lib/python3/json/__init__.py)",
			'json'],
		['ImportError',
			"cannot import name 'x' from partially initialized module 'a4' (most likely due to a circular import) (/a4.py)",
			'a4'],
		['ImportError', 'custom', 'None'],
		['SyntaxError', 'invalid syntax (a.py, line 1)', ''],
		['IndentationError', 'expected an indented block (a.py, line 2)', ''],
	] {
		assert module_of(value.new_error(e[0], e[1])) == e[2]
	}
}
