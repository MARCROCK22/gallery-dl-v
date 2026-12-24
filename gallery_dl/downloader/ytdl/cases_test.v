module ytdl

import os
import gallery_dl.config
import gallery_dl.downloader
import gallery_dl.exception
import gallery_dl.extractor
import gallery_dl.extractor.ytdl as ytdl_extractor
import gallery_dl.hooks
import gallery_dl.logging
import gallery_dl.output
import gallery_dl.path
import gallery_dl.re
import gallery_dl.util
import gallery_dl.value { Value, dict, new_dict, new_list, v }

// The cases of tools/gen-ytdl-tests.py, which has what upstream does in them, and says what their
// parts are.

const data_dir = os.join_path(@VMODROOT, 'gallery_dl', 'downloader', 'ytdl', 'testdata')
const fake_module = os.join_path(@VMODROOT, 'gallery_dl', 'ytdl', 'testdata', 'fake_downloader.py')

fn testsuite_begin() {
	// there is neither yt-dlp nor youtube-dl
	os.setenv('PYTHONPATH', os.join_path(data_dir, 'broken'), true)
	os.setenv('PYTHONDONTWRITEBYTECODE', '1', true)
}

fn read_data(name string) !Value {
	return value.json_loads(os.read_file(os.join_path(data_dir, name))!)!
}

// plain replaces objects with their text.
fn plain(x Value) Value {
	if x.is_dict() {
		res := new_dict()
		for key, val in x.items() {
			res.set(key, plain(val))
		}
		return res
	}
	return match x.kind {
		.list, .tuple { value.list(x.arr().map(plain(it))) }
		.object { v(x.repr()) }
		else { x }
	}
}

// Run is what happens in a case.
@[heap]
struct Run {
	dir string
mut:
	events  []Value
	files   map[string]string
	current Value
}

// clean removes from a value what is different every time.
fn (r &Run) clean(x Value) !Value {
	return value.json_loads(value.json_dumps(plain(x)).replace(r.dir, 'DIR').replace(@VMODROOT,
		'ROOT'))!
}

fn (mut r Run) add(event ...Value) ! {
	r.events << r.clean(value.list(event))!
}

fn (mut r Run) emit(record &logging.Record) ! {
	if record.name.all_before('.') in ['downloader', 'ytdl'] {
		if record.exc_text != '' {
			r.add(v('log'), v(record.name), v('traceback'), v(''))!
		} else {
			r.add(v('log'), v(record.name), v(record.levelname), v(record.message))!
		}
	}
}

fn failure(err IError) Value {
	return v('${exception.name(err)}: ${err.msg()}')
}

fn set_flag(flag Value) {
	mut flags := util.flags()
	flags.set('download', flag)
}

fn (mut r Run) run(c Value) ! {
	for opts in c.get('config').arr() {
		opt := value.json_loads(value.json_dumps(opts).replace('DIR', r.dir).replace('FAKE',
			fake_module))!
		config.set(opt.idx(0)!.strings(), opt.idx(1)!.s, opt.idx(2)!)
	}
	config.set([], 'base-directory', v(r.dir))

	if c.has('files') {
		cls := &extractor.Class{
			name:        'TestExtractor'
			category:    'test'
			subcategory: 'sub'
			pattern:     'test:'
		}
		mut site := cls.make(re.re('test:').match_('test:') or { panic('no match') })!
		mut job := r.job(mut site)!
		mut dl := new_downloader(mut job) or {
			r.add(v('init'), failure(err))!
			return
		}
		for file in c.get('files').arr() {
			r.current = file
			kwdict := dict({
				'category':    v('test')
				'subcategory': v('sub')
				'filename':    v('file')
				'extension':   value.none_
			})
			kwdict.update(file.get('kwdict'))
			r.download(mut dl, mut job.pathfmt, 'ytdl:' + file.get('url').s, kwdict)!
		}
	}
	if c.has('extractor') {
		r.current = new_dict()
		mut site := ytdl_extractor.classes[0].from_url(c.get('extractor').s)!
		mut job := r.job(mut site)!
		mut dl := new_downloader(mut job) or {
			r.add(v('init'), failure(err))!
			return
		}
		mut self := unsafe { &r }
		extr := job.extractor
		extractor.run(mut site, fn [mut self, mut dl, mut job, extr] (msg extractor.Message, url string, kwdict Value) ! {
			if msg == .url {
				kwdict.set('category', extr.category)
				kwdict.set('subcategory', extr.subcategory)
				self.download(mut dl, mut job.pathfmt, url, kwdict)!
			}
		})!
	}
}

fn (mut r Run) job(mut site extractor.Site) !&hooks.Job {
	extractor.prepare(mut site)!
	mut x := site.base()
	mut self := unsafe { &r }
	return &hooks.Job{
		extractor: x
		pathfmt:   path.new_path_format(x)!
		out:       &output.Output{
			start:    fn [mut self] (name string) ! {
				self.add(v('start'), v(name))!
				if self.current.has('start') {
					set_flag(self.current.get('start'))
				}
			}
			progress: fn [mut self] (total i64, done i64, speed i64) ! {
				self.add(v('progress'), if total < 0 { value.none_ } else { v(total) }, v(done),
					v(speed))!
			}
		}
	}
}

fn new_downloader(mut job hooks.Job) !downloader.Downloader {
	cls := downloader.find('ytdl') or { return error('no class for ytdl') }
	return cls.new(mut job)!
}

fn (mut r Run) download(mut dl downloader.Downloader, mut pathfmt path.PathFormat, url string, kwdict Value) ! {
	for name, text in r.current.get('before').items() {
		full := '${r.dir}/${name}'
		os.mkdir_all(os.dir(full))!
		os.write_file(full, text.s)!
	}
	set_flag(r.current.get('flag'))

	pathfmt.set_directory(kwdict)!
	pathfmt.set_filename(kwdict)!
	if pathfmt.extension != '' {
		pathfmt.build_path()!
	}
	result := if success := dl.download(url, mut pathfmt) { v(success) } else { failure(err) }

	set_flag(value.none_)
	r.add(v('result'), result)!
	r.add(v('path'), v(pathfmt.path), v(pathfmt.temppath), if pathfmt.extension == '' {
		value.none_
	} else {
		v(pathfmt.extension)
	})!
	r.add(v('kwdict'), kwdict)!
	r.add(v('files'), r.new_files()!)!
}

// new_files are the files that were not there before, or not with this content.
fn (mut r Run) new_files() !Value {
	mut names := []string{}
	mut names_ref := &names
	os.walk(r.dir, fn [mut names_ref] (name string) {
		names_ref << name
	})
	files := new_dict()
	for name in names {
		text := os.read_file(name)!
		if name !in r.files || r.files[name] != text {
			r.files[name] = text
			files.set(name[r.dir.len + 1..], if text.starts_with('{') {
				value.json_loads(text)!
			} else {
				v(text)
			})
		}
	}
	return files
}

fn test_cases() ! {
	mut root := logging.root()
	root.level = logging.debug
	base := os.join_path(os.temp_dir(), 'gdl-ytdl-${os.getpid()}')
	expected := read_data('expect.json')!
	mut wrong := 0
	for i, c in read_data('cases.json')!.arr() {
		name := c.get('name').s
		config.clear()
		mut r := &Run{
			dir: '${base}-${i}'
		}
		os.mkdir_all(r.dir)!
		handler := &logging.Handler{
			format: fn [mut r] (record &logging.Record) !string {
				r.emit(record)!
				return ''
			}
			write:  fn (line string) ! {}
		}
		root.add_handler(handler)
		r.run(c) or { r.add(v('error'), failure(err))! }
		root.remove_handler(handler)
		os.rmdir_all(r.dir)!

		events := expected.get(name)
		if v(r.events) != events {
			wrong++
			eprintln('--- ${name}')
			for j in 0 .. int_max(r.events.len, events.arr().len) {
				got := r.events[j] or { value.none_ }
				want := events.arr()[j] or { value.none_ }
				if got != want {
					eprintln('  got  ${value.json_dumps(got)}\n  want ${value.json_dumps(want)}')
				}
			}
		}
	}
	root.level = logging.warning
	assert wrong == 0
}
