// Copyright 2014-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Common classes and constants used by downloader modules.
module downloader

import gallery_dl.config
import gallery_dl.extractor
import gallery_dl.fs
import gallery_dl.hooks
import gallery_dl.http
import gallery_dl.logging
import gallery_dl.output
import gallery_dl.path
import gallery_dl.util
import gallery_dl.value { Value, new_dict }

// DownloaderBase is what all downloaders have.
pub struct DownloaderBase {
pub:
	scheme string
pub mut:
	log     &logging.Logger = unsafe { nil }
	opts    Value // the options for this downloader that the site has
	out     &output.Output = unsafe { nil }
	session &http.Session  = unsafe { nil }
	part    bool
	partdir ?path.PartDirectory
	proxies map[string]string
}

// new_base is DownloaderBase.__init__().
pub fn new_base(scheme string, mut job hooks.Job) !DownloaderBase {
	extr := job.extractor
	mut d := DownloaderBase{
		scheme: scheme
		log:    job.get_logger('downloader.' + scheme)
	}
	d.opts = d.extractor_config(extr)!
	if d.opts.truthy() && !d.opts.is_dict() {
		return value.new_error('AttributeError', "'${d.opts.type_name()}' object has no attribute 'get'")
	}

	d.out = job.out
	d.session = extr.session
	d.part = d.config('part', value.v(true)).truthy()
	partdir := d.config('part-directory')

	if partdir.truthy() {
		if partdir.is_dict() {
			mut conditions := []path.PartCondition{}
			for expr, pdir in partdir.items() {
				conditions << path.PartCondition{
					condition: if expr != '' { util.compile_filter(value.v(expr))! } else { always }
					directory: expand_path(pdir)!
				}
			}
			d.partdir = path.PartDirectory{
				conditional: true
				conditions:  conditions
			}
		} else {
			directory := expand_path(partdir)!
			fs.makedirs_exist_ok(directory)!
			d.partdir = path.PartDirectory{
				directory: directory
			}
		}
	}

	d.proxies = if proxies := d.config_opt('proxy') {
		extractor.proxies_of(util.build_proxy_map(proxies, d.log))
	} else {
		extr.proxies
	}
	return d
}

fn always(kwdict value.Value) !bool {
	return true
}

fn expand_path(x Value) !string {
	if !x.is_str() {
		return value.new_error('TypeError', 'expected str, bytes or os.PathLike object, not ${x.type_name()}')
	}
	return util.expand_path(x.s)
}

// config interpolates the downloader config value for 'key'.
pub fn (d &DownloaderBase) config(key string, default ...Value) Value {
	return d.config_opt(key) or { default[0] or { value.none_ } }
}

// config_opt is config(); none if the option is not set.
pub fn (d &DownloaderBase) config_opt(key string) ?Value {
	if d.opts.has(key) && !config.root.has(key) {
		return d.opts.get(key)
	}
	return config.interpolate_opt(['downloader', d.scheme], key)
}

fn (d &DownloaderBase) extractor_config(extr &extractor.Extractor) !Value {
	if extr.cfgpaths.len == 0 {
		return d.extractor_opts(extr.cfgpath[1], extr.cfgpath[2])!
	}

	opts := new_dict()
	for i := extr.cfgpaths.len - 1; i >= 0; i-- {
		opts.update(d.extractor_opts(extr.cfgpaths[i][0], extr.cfgpaths[i][1])!)
	}
	return opts
}

fn (d &DownloaderBase) extractor_opts(category string, subcategory string) !Value {
	cfg := config.get(['extractor'], category)
	if !cfg.truthy() {
		return value.none_
	}
	if !cfg.is_dict() {
		return value.new_error('AttributeError', "'${cfg.type_name()}' object has no attribute 'get'")
	}

	copts := cfg.get(d.scheme)
	if !cfg.has(subcategory) {
		return copts
	}
	sub := cfg.get(subcategory)
	if !sub.is_dict() {
		d.report_config_error(subcategory, sub)
		return copts
	}
	sopts := sub.get(d.scheme)
	if !copts.truthy() {
		return sopts
	}
	if !sopts.truthy() {
		return copts
	}
	if !copts.is_dict() || !sopts.is_dict() {
		d.report_config_error(subcategory, sub)
		return copts
	}
	return copts.merge(sopts)
}

fn (d &DownloaderBase) report_config_error(subcategory string, x Value) {
	logging.get_logger('config').warning("Subcategory '${subcategory}' set to '${util.json_dumps(x).trim('"')}' instead of object")
}
