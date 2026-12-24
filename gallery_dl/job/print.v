module job

import gallery_dl.config
import gallery_dl.exception
import gallery_dl.extractor
import gallery_dl.interrupt
import gallery_dl.output
import gallery_dl.util
import gallery_dl.value { Value, v }

// KeywordJob prints available keywords.
@[heap]
pub struct KeywordJob {
	Job
mut:
	private bool
}

pub fn new_keyword_job(url string) !&KeywordJob {
	return keyword_job(extractor.find(url)!, unsafe { nil })!
}

pub fn keyword_job(site extractor.Site, parent &Job) !&KeywordJob {
	mut j := &KeywordJob{
		private: config.get(['output'], 'private').truthy()
	}
	j.setup(site, parent)!
	return j
}

pub fn (mut j KeywordJob) run() !int {
	return run_job(mut j)!
}

pub fn (mut j KeywordJob) handle_url(url string, kwdict Value) ! {
	output.stdout_write('\nKeywords for filenames and --filter:\n------------------------------------\n')!

	if j.metadata_http != '' && url.starts_with('http') {
		response := j.extractor.request(url, method: 'HEAD')!
		kwdict.set(j.metadata_http, util.extract_headers(response))
	}

	j.print_kwdict(kwdict, '', [])!
	return exception.stop()
}

pub fn (mut j KeywordJob) handle_directory(kwdict Value) ! {
	output.stdout_write('Keywords for directory names:\n-----------------------------\n')!
	j.print_kwdict(kwdict, '', [])!
}

pub fn (mut j KeywordJob) handle_queue(url string, kwdict Value) ! {
	mut site, mut found := extractor.unported(), false
	if kwdict.has('_extractor') {
		site, found = child_site(url, kwdict)!
	}

	if !util.filter_dict(kwdict).truthy() {
		j.extractor.log.info('This extractor only spawns other extractors and does not provide any metadata on its own.')

		if found {
			j.extractor.log.info("Showing results for '${url}' instead:\n")
			mut child := keyword_job(site, &j.Job)!
			child.run()!
		} else {
			j.extractor.log.info('Try \'gallery-dl -K "${url}"\' instead.')
		}
	} else {
		output.stdout_write('Keywords for --child-filter:\n----------------------------\n')!
		j.print_kwdict(kwdict, '', [])!
		if found || j.extractor.categorytransfer {
			output.stdout_write('\n')!
			mut child := keyword_job(if found { site } else { extractor.find(url)! }, &j.Job)!
			child.run()!
		}
	}
	return exception.stop()
}

// print_kwdict prints key-value pairs in 'kwdict' with formatting. `outer` are the dicts around it.
fn (j &KeywordJob) print_kwdict(kwdict Value, prefix string, outer []Value) ! {
	write := output.stdout_write
	suffix := if prefix == '' { '' } else { "']" }

	if outer.any(it.same(kwdict)) {
		// ignore circular reference
		write('${prefix.trim_string_right("['")}\n  <circular reference>\n')!
		return
	}
	mut markers := outer.clone()
	markers << kwdict

	for name in kwdict.sorted_keys() {
		if name == '' {
			return value.new_error('IndexError', 'string index out of range')
		}
		if name[0] == `_` && !j.private {
			continue
		}
		key := prefix + name + suffix
		val := kwdict.get(name)

		if val.is_dict() {
			j.print_kwdict(val, key + "['", markers)!
		} else if val.is_list() {
			items := val.arr()
			if items.len == 0 {
				continue
			}
			if items[0].is_dict() {
				j.print_kwdict(items[0], key + "[N]['", markers)!
				continue
			}
			width := items.len.str().len
			write('${key}[N]\n')!
			for i, item in items {
				write('  ${' '.repeat(width - i.str().len)}${i} ${item}\n')!
			}
		} else {
			// string or number
			write('${key}\n  ${val}\n')!
		}
	}
}

// --------------------------------------------------------------------

@[params]
pub struct UrlArgs {
pub:
	depth    int = 1
	maxdepth int = 1 // how many levels of URLs for other extractors to follow
	fallback bool // print fallback URLs, too
}

// UrlJob prints download urls.
@[heap]
pub struct UrlJob {
	Job
	args UrlArgs
}

pub fn new_url_job(url string, a UrlArgs) !&UrlJob {
	return url_job(extractor.find(url)!, unsafe { nil }, a)!
}

pub fn url_job(site extractor.Site, parent &Job, a UrlArgs) !&UrlJob {
	mut j := &UrlJob{
		args: a
	}
	j.setup(site, parent)!
	return j
}

pub fn (mut j UrlJob) run() !int {
	return run_job(mut j)!
}

pub fn (mut j UrlJob) handle_url(url string, kwdict Value) ! {
	output.stdout_write('${url}\n')!
	if j.args.fallback && kwdict.has('_fallback') {
		next := fallback_urls(kwdict.get('_fallback'))!
		for {
			fallback_url := next() or {
				value.stopped(err)!
				break
			}
			output.stdout_write('| ${fallback_url}\n')!
		}
	}
}

pub fn (mut j UrlJob) handle_queue(url string, kwdict Value) ! {
	if j.args.depth >= j.args.maxdepth {
		j.handle_url(url, kwdict)!
		return
	}
	site, found := child_site(url, kwdict)!
	if !found {
		j.write_unsupported(url)
		return
	}
	mut child := url_job(site, &j.Job, UrlArgs{
		...j.args
		depth: j.args.depth + 1
	})!
	j.status |= child.run()!
}

// --------------------------------------------------------------------

// InfoJob prints extractor defaults and settings.
@[heap]
pub struct InfoJob {
	Job
}

pub fn new_info_job(url string) !&InfoJob {
	return info_job(extractor.find(url)!)!
}

pub fn info_job(site extractor.Site) !&InfoJob {
	mut j := &InfoJob{}
	j.setup(site, unsafe { nil })!
	return j
}

pub fn (mut j InfoJob) run() !int {
	x := j.extractor

	if x.basecategory != '' {
		print_multi('Category / Subcategory / Basecategory', x.category, x.subcategory,
			x.basecategory)!
	} else {
		print_multi('Category / Subcategory', x.category, x.subcategory)!
	}

	j.print_config('Filename format', 'filename', v(x.filename_fmt))!
	j.print_config('Directory format', 'directory', v(x.directory_fmt))!
	j.print_config('Archive format', 'archive-format', v(x.archive_fmt))!
	j.print_config('Request interval', 'sleep-request', interval_of(x.request_interval))!
	return 0
}

// interval_of is a request interval as it is in upstream's classes: a number, or a string with a
// range.
fn interval_of(interval string) Value {
	return if interval == '' {
		v(0.0)
	} else if x := value.json_loads(interval) {
		x
	} else {
		v(interval)
	}
}

fn print_multi(title string, values ...string) ! {
	output.stdout_write('${title}\n  ${values.map(util.json_dumps(v(it))).join(' / ')}\n\n')!
}

fn (j &InfoJob) print_config(title string, option string, val Value) ! {
	if custom := j.extractor.config_opt(option) {
		output.stdout_write('${title} (custom):\n  ${util.json_dumps(custom)}\n${title} (default):\n  ${util.json_dumps(val)}\n\n')!
	} else if val.truthy() {
		output.stdout_write('${title} (default):\n  ${util.json_dumps(val)}\n\n')!
	}
}

// --------------------------------------------------------------------

@[params]
pub struct DataArgs {
pub:
	file         ?fn (s string) ! = output.stdout_write // none to only collect the data
	ensure_ascii bool             = true
	// resolve is how many levels of URLs for other extractors to follow. At the end of them, it starts
	// again with `resolve_again`.
	resolve       int
	resolve_again int
}

// DataJob collects extractor results and dumps them.
@[heap]
pub struct DataJob {
	Job
	ascii         bool
	jsonl         bool
	private       bool
	resolve       int
	resolve_again int
mut:
	file ?fn (s string) !
pub mut:
	data      Value = value.new_list()
	data_urls Value = value.new_list()
	data_post Value = value.new_list()
	data_meta Value = value.new_list()
	exception ?IError
}

pub fn new_data_job(url string, a DataArgs) !&DataJob {
	return data_job(extractor.find(url)!, unsafe { nil }, a)!
}

pub fn data_job(site extractor.Site, parent &Job, a DataArgs) !&DataJob {
	mut j := &DataJob{
		file:          a.file
		ascii:         config.get(['output'], 'ascii', v(a.ensure_ascii)).truthy()
		jsonl:         config.get(['output'], 'jsonl', v(false)).truthy()
		private:       config.get(['output'], 'private').truthy()
		resolve:       if a.resolve == 0 { a.resolve_again } else { a.resolve }
		resolve_again: a.resolve_again
	}
	j.setup(site, parent)!
	return j
}

pub fn (mut j DataJob) run() !int {
	j.init(mut j)!

	sleep := util.build_duration_func(j.extractor.config('sleep-extractor'))!
	if sleep.set {
		j.extractor.sleep(sleep.get(), 'extractor')
	}

	// collect data
	dispatch(mut j) or {
		if is_exit(err) {
			interrupt.take()
		} else if !exception.is_a(err, .stop) {
			msg := value.tuple([
				v(-1),
				value.dict({
					'error':   v(exception.name(err))
					'message': v(err.msg())
				}),
			])
			j.out(msg)!
			j.exception = err
			j.data.push(msg)
		}
		false
	}

	// convert numbers to string
	if config.get(['output'], 'num-to-str', v(false)).truthy() {
		for msg in j.data.arr() {
			util.transform_dict(msg.idx(-1)!, fn (x Value) !Value {
				return util.number_to_string(x)
			})!
		}
	}

	if write := j.file {
		if !j.jsonl {
			// dump to 'file'
			write(util.dump_json(j.data, ensure_ascii: j.ascii, indent: 2)) or {}
		}
	}

	return 0
}

fn (j &DataJob) out(msg Value) ! {
	if j.jsonl {
		if write := j.file {
			write(util.json_dumps(msg) + '\n')!
		}
	}
}

fn (j &DataJob) filter(kwdict Value) Value {
	return if j.private { kwdict.copy() } else { util.filter_dict(kwdict) }
}

fn (mut j DataJob) collect(kind extractor.Message, url string, kwdict_ Value) ! {
	kwdict := j.filter(kwdict_)
	msg := value.tuple([v(int(kind)), v(url), kwdict])
	j.out(msg)!
	j.data_urls.push(url)
	j.data_meta.push(kwdict)
	j.data.push(msg)
}

pub fn (mut j DataJob) handle_url(url string, kwdict Value) ! {
	j.collect(.url, url, kwdict)!
}

pub fn (mut j DataJob) handle_directory(kwdict_ Value) ! {
	kwdict := j.filter(kwdict_)
	msg := value.tuple([v(int(extractor.Message.directory)), kwdict])
	j.out(msg)!
	j.data_post.push(kwdict)
	j.data.push(msg)
}

pub fn (mut j DataJob) handle_queue(url string, kwdict Value) ! {
	if j.resolve <= 0 {
		j.collect(.queue, url, kwdict)!
		return
	}
	site, found := child_site(url, kwdict)!
	if !found {
		j.collect(.queue, url, kwdict)!
		return
	}
	mut child := data_job(site, &j.Job,
		file:          none
		ensure_ascii:  j.ascii
		resolve:       j.resolve - 1
		resolve_again: j.resolve_again
	)!
	child.data = j.data
	child.data_urls = j.data_urls
	child.data_post = j.data_post
	child.data_meta = j.data_meta
	if j.jsonl {
		// upstream's child has no file, and fails with an AttributeError
		child.file = j.file
	}
	child.run()!
}
