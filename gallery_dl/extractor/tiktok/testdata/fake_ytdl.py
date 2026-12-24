"""What TiktokPostsExtractor uses of yt-dlp, for tests that need neither yt-dlp
nor a network connection. The name of the user says what is found."""

import http.cookiejar
import json


class YoutubeDL():

    def __init__(self, params):
        self.params = params
        self.cookiejar = http.cookiejar.CookieJar()

    def __enter__(self):
        self.params["logger"].info("enter")
        return self

    def __exit__(self, *_):
        self.params["logger"].info("exit")

    def deprecated_feature(self, msg):
        return msg

    deprecation_warning = deprecated_feature

    def get_info_extractor(self, key):
        return key

    def __extract_info(self, url, ie, download, extra_info, process):
        self.params["logger"].warning(json.dumps([
            url, ie, download, extra_info, process,
            {key: value for key, value in self.params.items()
             if key != "logger" and not key.startswith("__")},
            [[c.name, c.value, c.domain, c.path, c.secure, c.expires]
             for c in self.cookiejar],
        ], sort_keys=True))
        if url.endswith("_error"):
            raise ValueError("no user")
        if url.endswith("_nothing"):
            return {"entries": []}
        return {"entries": ({"url": f"{url}/video/{i}?a=b"} for i in (1, 2, 1))}
