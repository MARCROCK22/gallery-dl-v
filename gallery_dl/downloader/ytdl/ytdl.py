# Copyright 2018-2026 Mike Fährmann
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of the GNU General Public License version 2 as
# published by the Free Software Foundation.

"""The parts of gallery-dl's ytdl downloader that use the objects of
youtube-dl. They run in the process of gallery_dl/python."""

from _gallery_dl_ytdl import InfoDict, import_default
from xml.etree import ElementTree
from http.cookiejar import Cookie


def import_module(name, log_error):
    try:
        return import_default() if name is None else import_file(name)
    except (ImportError, SyntaxError) as exc:
        if exc.__context__:
            log_error("Cannot import yt-dlp or youtube-dl")
        else:
            log_error(f"Cannot import module '{getattr(exc, 'name', '')}'")
        raise


def prepare(ytdl_instance, progress, report_progress, report_error):
    if progress is not None:
        ytdl_instance.add_progress_hook(
            ProgressHook(progress, report_progress))
    ytdl_instance.params["logger"] = LoggerAdapter(report_error, ytdl_instance)


class ProgressHook():

    def __init__(self, progress, report):
        self.progress = progress
        self.report = report

    def __call__(self, info):
        if info["status"] == "downloading" and \
                info["elapsed"] >= self.progress:
            total = info.get("total_bytes") or info.get("total_bytes_estimate")
            speed = info.get("speed")
            self.report(
                None if total is None else int(total),
                info["downloaded_bytes"],
                int(speed) if speed else 0,
            )


class LoggerAdapter():
    __slots__ = ("report_error", "log")

    def __init__(self, report_error, ytdl_instance):
        self.report_error = report_error
        self.log = ytdl_instance.params.get("logger")

    def debug(self, msg):
        if self.log is not None:
            if msg[0] == "[":
                msg = msg[msg.find("]")+2:]
            self.log.debug(msg)

    def warning(self, msg):
        if self.log is not None:
            if "WARNING:" in msg:
                msg = msg[msg.find(" ")+1:]
            self.log.warning(msg)

    def error(self, msg):
        if "ERROR:" in msg:
            msg = msg[msg.find(" ")+1:]
        self.report_error(msg)


def set_ratelimit(ytdl_instance, rate):
    ytdl_instance.params["ratelimit"] = rate


def set_outtmpl(ytdl_instance, outtmpl):
    try:
        ytdl_instance._parse_outtmpl
    except AttributeError:
        try:
            ytdl_instance.outtmpl_dict["default"] = outtmpl
        except AttributeError:
            ytdl_instance.params["outtmpl"] = outtmpl
    else:
        ytdl_instance.params["outtmpl"] = {"default": outtmpl}


def prepare_filename(ytdl_instance, info):
    return ytdl_instance.prepare_filename(info.data)


def process_info(ytdl_instance, info):
    ytdl_instance.process_info(info.data)


def entries(info):
    for entry in info.data["entries"]:
        if entry:
            yield InfoDict(entry)


def entry(info, index):
    return InfoDict(info.data["entries"][index])


def extract_url(ytdl, url):
    info_dict = ytdl.extract_info(url, download=False)
    return InfoDict(info_dict) if info_dict else None


def extract_manifest(ytdl, url, kwdict, postprocessor):
    extr = ytdl.get_info_extractor("Generic")
    video_id = extr._generic_id(url)

    if cookies := kwdict.get("_ytdl_manifest_cookies"):
        if isinstance(cookies, dict):
            cookies = cookies.items()
        set_cookie = ytdl.cookiejar.set_cookie
        for name, value in cookies:
            set_cookie(Cookie(
                0, name, value, None, False,
                "", False, False, "/", False,
                False, None, False, None, None, {},
            ))

    type = kwdict["_ytdl_manifest"]
    data = kwdict.get("_ytdl_manifest_data")
    remux = kwdict.get("_ytdl_manifest_remux")
    headers = kwdict.get("_ytdl_manifest_headers")
    if type == "hls":
        ext = "ytdl" if remux else "mp4"
        protocol = "m3u8_native"

        if data is None:
            try:
                fmts, subs = extr._extract_m3u8_formats_and_subtitles(
                    url, video_id, ext, protocol, headers=headers)
            except AttributeError:
                fmts = extr._extract_m3u8_formats(
                    url, video_id, ext, protocol, headers=headers)
                subs = None
        else:
            try:
                fmts, subs = extr._parse_m3u8_formats_and_subtitles(
                    data, url, ext, protocol, headers=headers)
            except AttributeError:
                fmts = extr._parse_m3u8_formats(
                    data, url, ext, protocol, headers=headers)
                subs = None

    elif type == "dash":
        if data is None:
            try:
                fmts, subs = extr._extract_mpd_formats_and_subtitles(
                    url, video_id, headers=headers)
            except AttributeError:
                fmts = extr._extract_mpd_formats(
                    url, video_id, headers=headers)
                subs = None
        else:
            if isinstance(data, str):
                data = ElementTree.fromstring(data)
            try:
                fmts, subs = extr._parse_mpd_formats_and_subtitles(
                    data, mpd_id="dash")
            except AttributeError:
                fmts = extr._parse_mpd_formats(
                    data, mpd_id="dash")
                subs = None

    else:
        raise ValueError(f"Unsupported manifest type '{type}'")

    if headers:
        for fmt in fmts:
            fmt["http_headers"] = headers

    info_dict = {
        "extractor": "",
        "id"       : video_id,
        "title"    : video_id,
        "formats"  : fmts,
        "subtitles": subs,
    }
    info_dict = ytdl.process_ie_result(info_dict, download=False)

    if remux:
        info_dict["__postprocessors"] = [
            postprocessor.FFmpegVideoRemuxerPP(ytdl, remux)]

    return InfoDict(info_dict) if info_dict else None
