# This program is free software; you can redistribute it and/or modify
# it under the terms of the GNU General Public License version 2 as
# published by the Free Software Foundation.

"""The part of TiktokPostsExtractor that uses the objects of youtube-dl. It
runs in the process of gallery_dl/python."""


def extract_posts(ytdl_instance, profile_url):
    with ytdl_instance as ydl:
        info_dict = ydl._YoutubeDL__extract_info(
            profile_url, ydl.get_info_extractor("TikTokUser"),
            False, {}, True)
        # This should be a list of video and photo post URLs in /video/
        # format.
        return [video["url"].partition("?")[0]
                for video in info_dict["entries"]]
