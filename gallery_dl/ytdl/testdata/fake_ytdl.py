"""What gallery-dl uses of yt-dlp, for tests that need neither yt-dlp nor a
network connection. The path of a URL says what is found there."""

import http.cookiejar
import types


class YoutubeDLError(Exception):
    pass


class InfoExtractor():

    @classmethod
    def ie_key(cls):
        return cls.__name__[:-2]

    @classmethod
    def suitable(cls, url):
        return url.startswith(cls.root)


class VideoIE(InfoExtractor):
    root = "https://video.example/"


class PlaylistIE(InfoExtractor):
    root = "https://playlist.example/"


class GenericIE(InfoExtractor):
    root = ""


CLASSES = [VideoIE, PlaylistIE, GenericIE]
extractor = types.SimpleNamespace(gen_extractor_classes=lambda: CLASSES)
version = types.SimpleNamespace(__version__="2026.01.01")
std_headers = {"User-Agent": "fake"}


class YoutubeDL():

    def __init__(self, params):
        self.params = params
        self.cookiejar = http.cookiejar.CookieJar()
        if log := params.get("logger"):
            log.debug("[debug] created")
            log.warning("a warning")

    def deprecated_feature(self, msg):
        return msg

    deprecation_warning = deprecated_feature

    def get_info_extractor(self, key):
        return key

    def __extract_info(self, url, ie, download, extra_info, process):
        name = url[url.rfind("/")+1:]
        if ie == "Playlist":
            return {"_type": "playlist", "entries": self.entries(name)}
        if name == "none":
            return None
        if name == "error":
            raise YoutubeDLError("no video")
        if name == "stop":
            raise exception().StopExtraction()

        info = {
            "id"           : name,
            "title"        : f"Video {name}",
            "extractor_key": ie,
            "formats"      : [{"ext": "mp4", "url": f"{url}.mp4"}],
        }
        if name != "neither":
            info["webpage_url"] = url
            if name != "page":
                info["url"] = f"{url}.mp4"
        if name == "params":
            info["ie_arguments"] = (download, extra_info, process)
            info["params"] = {
                key: value
                for key, value in self.params.items()
                if key != "logger" and not key.startswith("__")
            }
            info["deprecated"] = self.deprecated_feature("feature")
            info["cookies"] = [
                [c.name, c.value, c.domain, c.path, c.secure, c.expires]
                for c in self.cookiejar
            ]
        return info

    def extract_info(self, url, download=True, ie_key=None):
        return self.__extract_info(
            url, ie_key or "Generic", download, {}, True)

    def entries(self, name):
        root = "https://video.example/"
        yield {"id": "1", "title": "One", "url": root + "1.mp4"}
        yield None
        yield {"_type": "url", "url": root + "2", "ie_key": "Video"}
        yield {"_type": "url_transparent", "url": root + "none"}
        if name != "good":
            yield {"_type": "url", "url": f"{root}{name}"}
        yield {"entries": [
            {"id": "3", "title": "Three", "url": root + "3.mp4"},
            {"_type": "url", "url": "https://playlist.example/good",
             "ie_key": "Video"},
        ]}


def exception():
    from gallery_dl import exception
    return exception


def parseOpts(argv):
    raise SystemExit(2)
