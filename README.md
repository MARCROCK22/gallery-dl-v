# gallery-dl-v

A port of [gallery-dl](https://codeberg.org/mikf/gallery-dl) to the [V programming language](https://vlang.io):
the same command line, the same configuration file, the same extractors and the same output, as a single
native program that needs no Python.

It follows release [1.32.23](https://codeberg.org/mikf/gallery-dl/releases/tag/v1.32.23), with all of its
extractors but eight: `exhentai`, `hdoujin`, `hentaifoundry`, `hentaihand`, `hentainexus`, `hitomi`, `nhentai` and
`schalenetwork`, which gallery-dl [had to take off GitHub](https://github.com/mikf/gallery-dl/discussions/9304). What
else is different is in [docs/differences.md](docs/differences.md).

## Installation

Download the program for your system from the
[releases](https://github.com/MARCROCK22/gallery-dl-v/releases): `gallery-dl.bin` for Linux,
`gallery-dl.exe` for Windows, and `gallery-dl_macos` for macOS. `gallery-dl --update` replaces it with a
newer one. `gallery-dl_data.tar.gz` has the man pages and the completions for bash, zsh and fish.

Optional programs and libraries are the same as for gallery-dl:

- [yt-dlp](https://github.com/yt-dlp/yt-dlp), for the downloader `ytdl` and the sites that need it
- [FFmpeg](https://ffmpeg.org/) or mkvmerge, for the postprocessor `ugoira`
- `python3`, for what is Python itself: yt-dlp, your own Python functions, and Jinja templates
- libpq, for download archives in PostgreSQL
- [V](https://vlang.io), for [your own scripts in V](docs/v-scripts.md)

### Nix

`nix run github:MARCROCK22/gallery-dl-v -- URL` runs it, on Linux and on Macs with Apple silicon. The package comes
with yt-dlp and Jinja.

[Home Manager](https://github.com/nix-community/home-manager) installs it with a configuration in the Nix language.
Add `gallery-dl-v.url = "github:MARCROCK22/gallery-dl-v"` to the inputs of your flake, and then:

```nix
programs.gallery-dl = {
  enable = true;
  package = inputs.gallery-dl-v.packages.${pkgs.stdenv.hostPlatform.system}.default;
  settings = {
    extractor.base-directory = "~/Pictures/gallery-dl/";
    extractor.danbooru.filename = "{id}_{md5}.{extension}";
  };
};
```

`settings` takes everything that a configuration file can have. The two in `docs/` exist in the Nix language as well:
[the one with the defaults](docs/gallery-dl.nix), and [the one with more examples](docs/gallery-dl-example.nix).

Nix sorts the names in a set. That makes a difference for a `filename` or `directory` with conditions, where the first
one that is true counts: there, write conditions of which only one can be true.

### Build it

The program needs a certain commit of V, which the first command builds. A C compiler, git and the header
files of SQLite have to be installed.

```sh
tools/build-v.sh vendor/v
vendor/v/v -prod -o gallery-dl .
```

## Usage

```sh
gallery-dl [OPTIONS]... URLS...
```

```sh
# download images, here from danbooru with the tag 'bonocho'
gallery-dl "https://danbooru.donmai.us/posts?tags=bonocho"

# only print the direct URL of an image on a site that supports authentication
gallery-dl -g -u "<username>" -p "<password>" "https://twitter.com/i/web/status/604341487988576256"

# filter manga chapters by chapter number and language
gallery-dl --chapter-filter "10 <= chapter < 20" -o "lang=fr" "https://mangadex.org/title/59793dd0-a2d8-41a2-9758-8197287a8539"

# search a remote resource for URLs and download images from them
gallery-dl "r:https://pastebin.com/raw/FLwrCYsT"
```

If a site's address is nonstandard for its extractor, prefix the URL with the extractor's name:
`gallery-dl "tumblr:https://sometumblrblog.example"`.

- [Command-line options](docs/options.md)
- [Supported sites](docs/supportedsites.md)
- [Configuration](docs/configuration.rst), a [configuration file with the defaults](docs/gallery-dl.conf), and
  [one with more examples](docs/gallery-dl-example.conf)
- [Format strings](docs/formatting.md)
- [Scripts in V](docs/v-scripts.md) that process the files: only this program has them

gallery-dl looks for its configuration in `/etc/gallery-dl.conf`, `~/.config/gallery-dl/config.json` and
`~/.gallery-dl.conf`, and on Windows in `%APPDATA%\gallery-dl\config.json`,
`%USERPROFILE%\gallery-dl\config.json` and `%USERPROFILE%\gallery-dl.conf`.
`gallery-dl --config-status` shows which of them it has found.

Logging in with a username and password, with cookies (`--cookies`, `--cookies-from-browser`), and with OAuth
(`gallery-dl oauth:SITE`) works as described in
[gallery-dl's README](https://codeberg.org/mikf/gallery-dl#authentication).

## Development

[docs/porting.md](docs/porting.md) explains how Python becomes V here, and how the port is tested: every
extractor gets the same responses as upstream's and has to do the same, and both programs run side by side with
the same arguments. All of it runs in GitHub Actions.

## License

GPL-2.0, as gallery-dl, of which this is a derived work.
Copyright 2014-2026 Mike Fährmann and the contributors of gallery-dl.
