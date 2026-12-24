// Upstream's test/test_config.py
module config

import os
import gallery_dl.util
import gallery_dl.value { Value, v }

fn ints(a ...int) Value {
	return v(a.map(v(it)))
}

fn before_each() {
	clear()
	set([], 'a', v(1))
	set(['b'], 'a', v(2))
	set(['b', 'b'], 'a', v(3))
	set(['b'], 'c', v('text'))
	set(['b', 'b'], 'c', ints(8, 9))
}

fn test_get() {
	before_each()
	assert get([], 'a') == v(1)
	assert get(['b'], 'a') == v(2)
	assert get(['b', 'b'], 'a') == v(3)

	assert get([], 'c').is_none()
	assert get(['b'], 'c') == v('text')
	assert get(['b', 'b'], 'c') == ints(8, 9)

	assert get(['a'], 'g').is_none()
	assert get(['a', 'a'], 'g').is_none()
	assert get(['e', 'f'], 'g').is_none()
	assert get(['e', 'f'], 'g', v(4)) == v(4)
}

fn test_interpolate() {
	before_each()
	assert interpolate([], 'a') == v(1)
	assert interpolate(['b'], 'a') == v(1)
	assert interpolate(['b', 'b'], 'a') == v(1)

	assert interpolate([], 'c').is_none()
	assert interpolate(['b'], 'c') == v('text')
	assert interpolate(['b', 'b'], 'c') == ints(8, 9)

	assert interpolate(['a'], 'g').is_none()
	assert interpolate(['a', 'a'], 'g').is_none()
	assert interpolate(['e', 'f'], 'g').is_none()
	assert interpolate(['e', 'f'], 'g', v(4)) == v(4)

	assert interpolate(['b'], 'd', v(1)) == v(1)
	assert interpolate(['d'], 'd', v(1)) == v(1)
	set([], 'd', v(2))
	assert interpolate(['b'], 'd', v(1)) == v(2)
	assert interpolate(['d'], 'd', v(1)) == v(2)
	set(['b'], 'd', v(3))
	assert interpolate(['b'], 'd', v(1)) == v(2)
	assert interpolate(['d'], 'd', v(1)) == v(2)
}

fn lookup_after(path []string, val int) Value {
	set(path, 'KEY', v(val))
	return lookup()
}

fn lookup() Value {
	return interpolate_common(['Z1', 'Z2'], [['A1', 'A2'], ['B1'], ['C1', 'C2', 'C3']], 'KEY',
		v('DEFAULT'))
}

fn test_interpolate_common() {
	before_each()
	assert lookup() == v('DEFAULT')
	assert lookup_after(['Z1'], 1) == v(1)
	assert lookup_after(['Z1', 'Z2'], 2) == v(2)
	assert lookup_after(['Z1', 'Z2', 'C1'], 3) == v(3)
	assert lookup_after(['Z1', 'Z2', 'C1', 'C2'], 4) == v(4)
	assert lookup_after(['Z1', 'Z2', 'C1', 'C2', 'C3'], 5) == v(5)
	assert lookup_after(['Z1', 'Z2', 'B1'], 6) == v(6)
	assert lookup_after(['Z1', 'Z2', 'A1'], 7) == v(7)
	assert lookup_after(['Z1', 'Z2', 'A1', 'A2'], 8) == v(8)
	assert lookup_after(['Z1', 'A1', 'A2'], 999) == v(8)
	assert lookup_after(['Z1', 'Z2', 'A1', 'A2', 'A3'], 999) == v(8)
	assert lookup_after([], 9) == v(9)
}

fn test_accumulate() {
	before_each()
	assert v(accumulate([], 'l')) == ints()

	set([], 'l', ints(5, 6))
	set(['c'], 'l', ints(3, 4))
	set(['c', 'c'], 'l', ints(1, 2))
	assert v(accumulate([], 'l')) == ints(5, 6)
	assert v(accumulate(['c'], 'l')) == ints(3, 4, 5, 6)
	assert v(accumulate(['c', 'c'], 'l')) == ints(1, 2, 3, 4, 5, 6)

	set(['c'], 'l', value.none_)
	unset(['c', 'c'], 'l')
	assert v(accumulate([], 'l')) == ints(5, 6)
	assert v(accumulate(['c'], 'l')) == ints(5, 6)
	assert v(accumulate(['c', 'c'], 'l')) == ints(5, 6)

	set([], 'l', v(4))
	set(['c'], 'l', ints(2, 3))
	set(['c', 'c'], 'l', v(1))
	assert v(accumulate([], 'l')) == ints(4)
	assert v(accumulate(['c'], 'l')) == ints(2, 3, 4)
	assert v(accumulate(['c', 'c'], 'l')) == ints(1, 2, 3, 4)

	set(['c'], 'l', value.none_)
	assert v(accumulate([], 'l')) == ints(4)
	assert v(accumulate(['c'], 'l')) == ints(4)
	assert v(accumulate(['c', 'c'], 'l')) == ints(1, 4)
}

fn test_set() {
	before_each()
	set([], 'c', ints(1, 2, 3))
	set(['b'], 'c', ints(1, 2, 3))
	set(['e', 'f'], 'g', v(234))
	assert get([], 'c') == ints(1, 2, 3)
	assert get(['b'], 'c') == ints(1, 2, 3)
	assert get(['e', 'f'], 'g') == v(234)
}

fn test_setdefault() {
	before_each()
	setdefault([], 'c', ints(1, 2, 3))
	setdefault(['b'], 'c', ints(1, 2, 3))
	setdefault(['e', 'f'], 'g', v(234))
	assert get([], 'c') == ints(1, 2, 3)
	assert get(['b'], 'c') == v('text')
	assert get(['e', 'f'], 'g') == v(234)
}

fn test_unset() {
	before_each()
	unset([], 'a')
	unset(['b'], 'c')
	unset(['a'], 'd')
	unset(['b'], 'd')
	unset(['c'], 'd')
	assert get([], 'a').is_none()
	assert get(['b'], 'a') == v(2)
	assert get(['b'], 'c').is_none()
	assert get(['a'], 'd').is_none()
	assert get(['b'], 'd').is_none()
	assert get(['c'], 'd').is_none()
}

fn test_apply() {
	before_each()
	options := [
		Setting{['b'], 'c', ints(1, 2, 3)},
		Setting{['e', 'f'], 'g', v(234)},
		Setting{['e', 'f'], 'g', v(234)},
	]
	assert get(['b'], 'c') == v('text')
	assert get(['e', 'f'], 'g').is_none()

	apply(options, fn () ! {
		assert get(['b'], 'c') == ints(1, 2, 3)
		assert get(['e', 'f'], 'g') == v(234)
	})!

	assert get(['b'], 'c') == v('text')
	assert get(['e', 'f'], 'g').is_none()

	apply(options, fn () ! {
		return error('x')
	}) or { assert err.msg() == 'x' }
	assert get(['b'], 'c') == v('text')
}

fn write_temp(name string, text string) string {
	path := os.join_path(os.vtmp_dir(), 'config_test_${os.getpid()}_${name}')
	os.write_file(path, text) or { panic(err) }
	return path
}

fn test_load() {
	path1 := write_temp('cfg1', '{"a": 1, "b": {"a": 2, "c": "text"}}')
	path2 := write_temp('cfg2', '{"a": 7, "b": {"a": 8, "e": "foo"}}')
	path3 := write_temp('cfg3', '{"a": 9, "subconfigs": ["${path2.replace('\\', '\\\\')}"]}')
	path4 := write_temp('cfg4', '{"a": 9,')
	defer {
		for path in [path1, path2, path3, path4] {
			os.rm(path) or {}
		}
	}

	clear()
	load([path1])!
	assert get([], 'a') == v(1)
	assert get(['b'], 'a') == v(2)
	assert get(['b'], 'c') == v('text')

	load([path2])!
	assert get([], 'a') == v(7)
	assert get(['b'], 'a') == v(8)
	assert get(['b'], 'c') == v('text')
	assert get(['b'], 'e') == v('foo')

	clear()
	load([path1, path2])!
	assert get([], 'a') == v(7)
	assert get(['b'], 'a') == v(8)
	assert get(['b'], 'c') == v('text')
	assert get(['b'], 'e') == v('foo')

	clear()
	load([path3])!
	assert get([], 'a') == v(7)
	assert get(['b'], 'e') == v('foo')
	assert path2 in files()

	// files that cannot be used
	mut status := 0
	load([path1 + '-missing'])!
	load([path1 + '-missing'], strict: true) or { status = err.code() }
	assert status == 1
	load([path4])!
	load([path4], strict: true) or { status = err.code() }
	assert status == 2
	os.setenv('GDL_CONFIG_STRICT', '1', true)
	defer {
		os.unsetenv('GDL_CONFIG_STRICT')
	}
	status = 0
	load([path1 + '-missing'])!
	load([path4]) or { status = err.code() }
	assert status == 2
}

fn test_types() {
	yaml_ := loads_yaml('extractor:\n  base-directory: ~/x\n  danbooru:\n    ugoira: true\n    n: 5\n    list: [a, b]\n')!
	assert yaml_.at('extractor', 'base-directory')! == v('~/x')
	assert yaml_.at('extractor', 'danbooru', 'ugoira')! == v(true)
	assert yaml_.at('extractor', 'danbooru', 'n')! == v(5)
	assert yaml_.at('extractor', 'danbooru', 'list')! == v(['a', 'b'])

	toml_ := loads_toml('[extractor]\nbase-directory = "~/x"\n[extractor.danbooru]\nugoira = true\nn = 5\nf = 1.5\nlist = ["a", "b"]\n')!
	assert toml_.at('extractor', 'base-directory')! == v('~/x')
	assert toml_.at('extractor', 'danbooru', 'ugoira')! == v(true)
	assert toml_.at('extractor', 'danbooru', 'n')! == v(5)
	assert toml_.at('extractor', 'danbooru', 'f')! == v(1.5)
	assert toml_.at('extractor', 'danbooru', 'list')! == v(['a', 'b'])

	mut name := ''
	default('ini') or { name = err.msg() }
	assert name == "Unsupported config file type 'ini'"
}

fn test_remap_categories() {
	clear()
	set(['extractor', 'pixiv'], 'x', v(1))
	set(['extractor', 'naver'], 'x', v(2))
	set(['extractor', 'naver-blog'], 'x', v(3))
	set(['extractor', 'naver'], 'y', v(4))
	remap_categories()
	assert get(['extractor'], 'pixiv-novel').same(get(['extractor'], 'pixiv'))
	assert get(['extractor'], 'naver-blog').repr() == "{'x': 3, 'y': 4}"
	assert get(['extractor'], 'naver').repr() == "{'x': 2, 'y': 4}"

	clear()
	set(['extractor', 'pixiv'], 'x', v(1))
	set(['extractor'], 'config-map', value.dict({
		'pixiv': v('foo')
	}))
	remap_categories()
	assert get(['extractor', 'foo'], 'x') == v(1)
	assert get(['extractor', 'pixiv-novel'], 'x').is_none()

	clear()
	set(['extractor', 'pixiv'], 'x', v(1))
	set(['extractor'], 'config-map', value.json_loads('[["pixiv", "nijie"], ["pixiv", "foo"]]')!)
	remap_categories()
	assert get(['extractor', 'nijie'], 'x') == v(1)
	assert get(['extractor', 'foo'], 'x') == v(1)
	assert get(['extractor', 'pixiv-novel'], 'x').is_none()
	clear()
}

fn test_config_files() {
	for name in ['gallery-dl.conf', 'gallery-dl-example.conf'] {
		path := os.join_path(@VMODROOT, 'docs', name)
		if os.exists(path) {
			conf := util.json_loads(os.read_file(path)!)!
			assert conf.kind == .dict
			assert conf.truthy()
		}
	}
}

// The files in docs/ are valid.
fn test_docs() {
	docs := os.join_path(os.dir(os.dir(os.dir(@FILE))), 'docs')
	for name in ['gallery-dl.conf', 'gallery-dl-example.conf'] {
		cfg := util.json_loads(os.read_file(os.join_path(docs, name))!)!
		assert cfg.kind == .dict && cfg.truthy(), name
	}
}
