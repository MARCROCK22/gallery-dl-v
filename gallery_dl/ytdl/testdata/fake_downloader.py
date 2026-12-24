"""fake_ytdl.py with what the ytdl downloader uses. Instead of a video, a file
gets what youtube-dl has been told.

The option 'infos' has what is found for the last part of a URL. In it,
    extract   what happens in extract_info(), call after call, and
    process   in process_info(): null, a message, or an exception
    progress  is for the progress hooks
The option 'kind' is "middle" or "old" for older versions of youtube-dl.
"""

import json
import os
import types

import fake_ytdl
from fake_ytdl import (  # noqa: F401
    YoutubeDLError, exception, extractor, parseOpts, std_headers, version)

DEFAULT_OUTTMPL = "%(title)s-%(id)s.%(ext)s"


class FFmpegVideoRemuxerPP():

    def __init__(self, downloader, preferedformat):
        self.name = f"<{downloader.__class__.__name__} to {preferedformat}>"

    def __repr__(self):
        return self.name


postprocessor = types.SimpleNamespace(
    FFmpegVideoRemuxerPP=FFmpegVideoRemuxerPP)


class GenericIE(str):

    def _generic_id(self, url):
        return url[url.rfind("/")+1:]

    def __getattr__(self, name):
        """'_[extract|parse]_[m3u8|mpd]_formats[_and_subtitles]'"""
        if name.endswith("_formats") if self.old else \
                name.endswith("_formats_and_subtitles"):
            def formats(*args, **kwargs):
                args = [getattr(arg, "tag", arg) for arg in args]
                fmts = [{"ext": ext, "url": f"https://example.org/{ext}",
                         "args": args, "kwargs": kwargs}
                        for ext in ("webm", "mp4")]
                return fmts if self.old else (fmts, {"en": []})
            return formats
        raise AttributeError(name)


class YoutubeDL(fake_ytdl.YoutubeDL):

    def __init__(self, params):
        self.infos = params.pop("infos", {})
        self.kind = params.pop("kind", "new")
        self.hooks = []
        if self.kind == "middle":
            self.outtmpl_dict = {}
        elif self.kind == "new":
            self._parse_outtmpl = None
        fake_ytdl.YoutubeDL.__init__(self, params)

    def get_info_extractor(self, key):
        ie = GenericIE(key)
        ie.old = self.kind == "old"
        return ie

    def add_progress_hook(self, hook):
        self.hooks.append(hook)

    def outtmpl(self):
        if self.kind == "middle":
            return self.outtmpl_dict["default"]
        if self.kind == "old":
            return self.params["outtmpl"]
        return self.params["outtmpl"]["default"]

    def step(self, info, name):
        steps = info.get(name)
        step = steps.pop(0) if steps else None
        if isinstance(step, list):
            name, message = step
            if name == "YoutubeDLError":
                raise YoutubeDLError(message)
            raise getattr(__import__("builtins"), name)(message)
        if step:
            self.params["logger"].error(step)
        return not step

    def extract_info(self, url, download=True, ie_key=None):
        assert not download
        info = self.infos.get(url[url.rfind("/")+1:])
        if info and not self.step(info, "extract"):
            return None
        return info

    def process_ie_result(self, info, download=True):
        assert not download
        fmt = info["formats"][-1]
        info["ext"] = fmt["ext"]
        info["url"] = fmt["url"]
        return info

    def prepare_filename(self, info):
        info["prepared"] = True
        return self.outtmpl() % info

    def process_info(self, info):
        if log := self.params.get("logger"):
            log.debug("[download] Destination")
            log.debug("no brackets")
            log.warning("WARNING: a warning")
            log.warning("another one")
        info.setdefault("playlist_index", 0)
        info["_filename"] = path = self.outtmpl() % info
        if not self.step(info, "process"):
            return
        for progress in info.get("progress", ()):
            for hook in self.hooks:
                hook(progress)

        os.makedirs(os.path.dirname(path), exist_ok=True)
        if info.get("extractor_key"):
            info["filepath"] = path
        with open(path, "w") as fp:
            json.dump({
                "info": info,
                "params": {key: value for key, value in self.params.items()
                           if key != "logger" and key[:2] != "__"},
                "cookies": [[c.name, c.value, c.domain, c.path]
                            for c in self.cookiejar],
            }, fp, default=repr, sort_keys=True)
