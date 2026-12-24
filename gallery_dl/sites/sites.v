// The modules of all sites, in the order in which their extractors are tried.
module sites

import gallery_dl.extractor
import gallery_dl.extractor.adultempire
import gallery_dl.extractor.agnph
import gallery_dl.extractor.ahottie
import gallery_dl.extractor.allporncomic
import gallery_dl.extractor.ao3
import gallery_dl.extractor.arcalive
import gallery_dl.extractor.architizer
import gallery_dl.extractor.arena
import gallery_dl.extractor.artstation
import gallery_dl.extractor.aryion
import gallery_dl.extractor.audiochan
import gallery_dl.extractor.bbc
import gallery_dl.extractor.behance
import gallery_dl.extractor.bellazon
import gallery_dl.extractor.bilibili
import gallery_dl.extractor.blogger
import gallery_dl.extractor.bluesky
import gallery_dl.extractor.boosty
import gallery_dl.extractor.booth
import gallery_dl.extractor.bunkr
import gallery_dl.extractor.catbox
import gallery_dl.extractor.cfake
import gallery_dl.extractor.chevereto
import gallery_dl.extractor.cien
import gallery_dl.extractor.civitai
import gallery_dl.extractor.comedywildlifephoto
import gallery_dl.extractor.comick
import gallery_dl.extractor.comicvine
import gallery_dl.extractor.cyberdrop
import gallery_dl.extractor.cyberfile
import gallery_dl.extractor.danbooru
import gallery_dl.extractor.dandadan
import gallery_dl.extractor.dankefuerslesen
import gallery_dl.extractor.desktopography
import gallery_dl.extractor.deviantart
import gallery_dl.extractor.directlink
import gallery_dl.extractor.discord
import gallery_dl.extractor.dynastyscans
import gallery_dl.extractor.e621
import gallery_dl.extractor.eporner
import gallery_dl.extractor.erome
import gallery_dl.extractor.everia
import gallery_dl.extractor.facebook
import gallery_dl.extractor.fanbox
import gallery_dl.extractor.fansly
import gallery_dl.extractor.fantia
import gallery_dl.extractor.fapachi
import gallery_dl.extractor.fapello
import gallery_dl.extractor.fikfap
import gallery_dl.extractor.filester
import gallery_dl.extractor.fitnakedgirls
import gallery_dl.extractor.flickr
import gallery_dl.extractor.foolfuuka
import gallery_dl.extractor.foolslide
import gallery_dl.extractor.foriio
import gallery_dl.extractor.furaffinity
import gallery_dl.extractor.furry34
import gallery_dl.extractor.fuskator
import gallery_dl.extractor.gelbooru
import gallery_dl.extractor.gelbooru_v01
import gallery_dl.extractor.gelbooru_v02
import gallery_dl.extractor.generic
import gallery_dl.extractor.girlsreleased
import gallery_dl.extractor.girlswithmuscle
import gallery_dl.extractor.gofile
import gallery_dl.extractor.hatenablog
import gallery_dl.extractor.hentai2read
import gallery_dl.extractor.hentaicosplays
import gallery_dl.extractor.hentaihere
import gallery_dl.extractor.hiperdex
import gallery_dl.extractor.hotleak
import gallery_dl.extractor.idolcomplex
import gallery_dl.extractor.imagebam
import gallery_dl.extractor.imagechest
import gallery_dl.extractor.imagefap
import gallery_dl.extractor.imagehosts
import gallery_dl.extractor.imagepond
import gallery_dl.extractor.imageshack
import gallery_dl.extractor.imgbb
import gallery_dl.extractor.imgbox
import gallery_dl.extractor.imgpile
import gallery_dl.extractor.imgth
import gallery_dl.extractor.imgur
import gallery_dl.extractor.imhentai
import gallery_dl.extractor.inkbunny
import gallery_dl.extractor.instagram
import gallery_dl.extractor.issuu
import gallery_dl.extractor.itaku
import gallery_dl.extractor.itchio
import gallery_dl.extractor.iwara
import gallery_dl.extractor.joyreactor
import gallery_dl.extractor.jschan
import gallery_dl.extractor.kabeuchi
import gallery_dl.extractor.kaliscan
import gallery_dl.extractor.keenspot
import gallery_dl.extractor.kemono
import gallery_dl.extractor.khinsider
import gallery_dl.extractor.komikcast
import gallery_dl.extractor.koofr
import gallery_dl.extractor.leakgallery
import gallery_dl.extractor.lensdump
import gallery_dl.extractor.lexica
import gallery_dl.extractor.lightroom
import gallery_dl.extractor.listal
import gallery_dl.extractor.livedoor
import gallery_dl.extractor.lofter
import gallery_dl.extractor.lolisafe
import gallery_dl.extractor.luscious
import gallery_dl.extractor.lynxchan
import gallery_dl.extractor.madokami
import gallery_dl.extractor.mangadex
import gallery_dl.extractor.mangafire
import gallery_dl.extractor.mangafox
import gallery_dl.extractor.mangafreak
import gallery_dl.extractor.mangahere
import gallery_dl.extractor.manganelo
import gallery_dl.extractor.mangapark
import gallery_dl.extractor.mangaread
import gallery_dl.extractor.mangareader
import gallery_dl.extractor.mangataro
import gallery_dl.extractor.mangatown
import gallery_dl.extractor.mangoxo
import gallery_dl.extractor.mastodon
import gallery_dl.extractor.misskey
import gallery_dl.extractor.mixdrop
import gallery_dl.extractor.moebooru
import gallery_dl.extractor.motherless
import gallery_dl.extractor.myhentaigallery
import gallery_dl.extractor.myportfolio
import gallery_dl.extractor.naverblog
import gallery_dl.extractor.naverchzzk
import gallery_dl.extractor.naverwebtoon
import gallery_dl.extractor.nekohouse
import gallery_dl.extractor.newgrounds
import gallery_dl.extractor.nijie
import gallery_dl.extractor.nitter
import gallery_dl.extractor.noop
import gallery_dl.extractor.nozomi
import gallery_dl.extractor.nsfwalbum
import gallery_dl.extractor.nudostar
import gallery_dl.extractor.oauth
import gallery_dl.extractor.okporn
import gallery_dl.extractor.paheal
import gallery_dl.extractor.patreon
import gallery_dl.extractor.pexels
import gallery_dl.extractor.philomena
import gallery_dl.extractor.pholder
import gallery_dl.extractor.photovogue
import gallery_dl.extractor.picarto
import gallery_dl.extractor.picazor
import gallery_dl.extractor.pictoa
import gallery_dl.extractor.piczel
import gallery_dl.extractor.pillowfort
import gallery_dl.extractor.pinterest
import gallery_dl.extractor.pixeldrain
import gallery_dl.extractor.pixiv
import gallery_dl.extractor.pixnet
import gallery_dl.extractor.plurk
import gallery_dl.extractor.poipiku
import gallery_dl.extractor.poringa
import gallery_dl.extractor.pornhub
import gallery_dl.extractor.pornpics
import gallery_dl.extractor.pornstarstube
import gallery_dl.extractor.postmill
import gallery_dl.extractor.rawkuma
import gallery_dl.extractor.reactor
import gallery_dl.extractor.readcomiconline
import gallery_dl.extractor.realbooru
import gallery_dl.extractor.recursive
import gallery_dl.extractor.reddit
import gallery_dl.extractor.redgifs
import gallery_dl.extractor.rule34us
import gallery_dl.extractor.rule34vault
import gallery_dl.extractor.rule34xyz
import gallery_dl.extractor.s3ndpics
import gallery_dl.extractor.sankaku
import gallery_dl.extractor.sankakucomplex
import gallery_dl.extractor.scatbooru
import gallery_dl.extractor.scrolller
import gallery_dl.extractor.seiga
import gallery_dl.extractor.senmanga
import gallery_dl.extractor.sexcom
import gallery_dl.extractor.shimmie2
import gallery_dl.extractor.shopify
import gallery_dl.extractor.simplyhentai
import gallery_dl.extractor.sizebooru
import gallery_dl.extractor.skeb
import gallery_dl.extractor.slickpic
import gallery_dl.extractor.slideshare
import gallery_dl.extractor.smugmug
import gallery_dl.extractor.soundgasm
import gallery_dl.extractor.speakerdeck
import gallery_dl.extractor.steamgriddb
import gallery_dl.extractor.subscribestar
import gallery_dl.extractor.sxypix
import gallery_dl.extractor.szurubooru
import gallery_dl.extractor.tapas
import gallery_dl.extractor.tcbscans
import gallery_dl.extractor.telegraph
import gallery_dl.extractor.tenor
import gallery_dl.extractor.thefap
import gallery_dl.extractor.thehentaiworld
import gallery_dl.extractor.tiktok
import gallery_dl.extractor.tmohentai
import gallery_dl.extractor.toyhouse
import gallery_dl.extractor.tumblr
import gallery_dl.extractor.tumblrgallery
import gallery_dl.extractor.tungsten
import gallery_dl.extractor.turbo
import gallery_dl.extractor.twibooru
import gallery_dl.extractor.twitter
import gallery_dl.extractor.unsplash
import gallery_dl.extractor.uploadir
import gallery_dl.extractor.urlgalleries
import gallery_dl.extractor.urlshortener
import gallery_dl.extractor.vanillarock
import gallery_dl.extractor.vichan
import gallery_dl.extractor.vipergirls
import gallery_dl.extractor.vk
import gallery_dl.extractor.vsco
import gallery_dl.extractor.wallhaven
import gallery_dl.extractor.wallpapercave
import gallery_dl.extractor.warosu
import gallery_dl.extractor.weasyl
import gallery_dl.extractor.webmshare
import gallery_dl.extractor.webtoons
import gallery_dl.extractor.weebcentral
import gallery_dl.extractor.weebdex
import gallery_dl.extractor.weibo
import gallery_dl.extractor.whyp
import gallery_dl.extractor.wikiart
import gallery_dl.extractor.wikifeet
import gallery_dl.extractor.wikimedia
import gallery_dl.extractor.x2ch
import gallery_dl.extractor.x2chan
import gallery_dl.extractor.x2chen
import gallery_dl.extractor.x35photo
import gallery_dl.extractor.x3dbooru
import gallery_dl.extractor.x4archive
import gallery_dl.extractor.x4chan
import gallery_dl.extractor.x4chanarchives
import gallery_dl.extractor.x500px
import gallery_dl.extractor.x8chan
import gallery_dl.extractor.x8muses
import gallery_dl.extractor.xasiat
import gallery_dl.extractor.xenforo
import gallery_dl.extractor.xfolio
import gallery_dl.extractor.xhamster
import gallery_dl.extractor.xvideos
import gallery_dl.extractor.yiffverse
import gallery_dl.extractor.yourlesbians
import gallery_dl.extractor.ytdl
import gallery_dl.extractor.zerochan

// load makes the extractors of all sites available.
pub fn load() {
	extractor.add(x2ch.classes)
	extractor.add(x2chan.classes)
	extractor.add(x2chen.classes)
	extractor.add(x35photo.classes)
	extractor.add(x3dbooru.classes)
	extractor.add(x4chan.classes)
	extractor.add(x4archive.classes)
	extractor.add(x4chanarchives.classes)
	extractor.add(x500px.classes)
	extractor.add(x8chan.classes)
	extractor.add(x8muses.classes)
	extractor.add(adultempire.classes)
	extractor.add(agnph.classes)
	extractor.add(ahottie.classes)
	extractor.add(allporncomic.classes)
	extractor.add(ao3.classes)
	extractor.add(arcalive.classes)
	extractor.add(architizer.classes)
	extractor.add(arena.classes)
	extractor.add(artstation.classes)
	extractor.add(aryion.classes)
	extractor.add(audiochan.classes)
	extractor.add(bbc.classes)
	extractor.add(behance.classes)
	extractor.add(bellazon.classes)
	extractor.add(bilibili.classes)
	extractor.add(blogger.classes)
	extractor.add(bluesky.classes)
	extractor.add(boosty.classes)
	extractor.add(booth.classes)
	extractor.add(bunkr.classes)
	extractor.add(catbox.classes)
	extractor.add(cfake.classes)
	extractor.add(chevereto.classes)
	extractor.add(cien.classes)
	extractor.add(civitai.classes)
	extractor.add(comedywildlifephoto.classes)
	extractor.add(comick.classes)
	extractor.add(comicvine.classes)
	extractor.add(cyberdrop.classes)
	extractor.add(cyberfile.classes)
	extractor.add(danbooru.classes)
	extractor.add(dandadan.classes)
	extractor.add(dankefuerslesen.classes)
	extractor.add(desktopography.classes)
	extractor.add(deviantart.classes)
	extractor.add(discord.classes)
	extractor.add(dynastyscans.classes)
	extractor.add(e621.classes)
	extractor.add(eporner.classes)
	extractor.add(erome.classes)
	extractor.add(everia.classes)
	extractor.add(facebook.classes)
	extractor.add(fanbox.classes)
	extractor.add(fansly.classes)
	extractor.add(fantia.classes)
	extractor.add(fapello.classes)
	extractor.add(fapachi.classes)
	extractor.add(fikfap.classes)
	extractor.add(filester.classes)
	extractor.add(fitnakedgirls.classes)
	extractor.add(flickr.classes)
	extractor.add(foriio.classes)
	extractor.add(furaffinity.classes)
	extractor.add(furry34.classes)
	extractor.add(fuskator.classes)
	extractor.add(gelbooru.classes)
	extractor.add(gelbooru_v01.classes)
	extractor.add(gelbooru_v02.classes)
	extractor.add(girlsreleased.classes)
	extractor.add(girlswithmuscle.classes)
	extractor.add(gofile.classes)
	extractor.add(hatenablog.classes)
	extractor.add(hentai2read.classes)
	extractor.add(hentaicosplays.classes)
	extractor.add(hentaihere.classes)
	extractor.add(hiperdex.classes)
	extractor.add(hotleak.classes)
	extractor.add(idolcomplex.classes)
	extractor.add(imagebam.classes)
	extractor.add(imagechest.classes)
	extractor.add(imagefap.classes)
	extractor.add(imagepond.classes)
	extractor.add(imageshack.classes)
	extractor.add(imgbb.classes)
	extractor.add(imgbox.classes)
	extractor.add(imgpile.classes)
	extractor.add(imgth.classes)
	extractor.add(imgur.classes)
	extractor.add(imhentai.classes)
	extractor.add(inkbunny.classes)
	extractor.add(instagram.classes)
	extractor.add(issuu.classes)
	extractor.add(itaku.classes)
	extractor.add(itchio.classes)
	extractor.add(iwara.classes)
	extractor.add(joyreactor.classes)
	extractor.add(jschan.classes)
	extractor.add(kabeuchi.classes)
	extractor.add(kaliscan.classes)
	extractor.add(keenspot.classes)
	extractor.add(kemono.classes)
	extractor.add(khinsider.classes)
	extractor.add(komikcast.classes)
	extractor.add(koofr.classes)
	extractor.add(leakgallery.classes)
	extractor.add(lensdump.classes)
	extractor.add(lexica.classes)
	extractor.add(lightroom.classes)
	extractor.add(listal.classes)
	extractor.add(livedoor.classes)
	extractor.add(lofter.classes)
	extractor.add(luscious.classes)
	extractor.add(lynxchan.classes)
	extractor.add(madokami.classes)
	extractor.add(mangadex.classes)
	extractor.add(mangafire.classes)
	extractor.add(mangafox.classes)
	extractor.add(mangafreak.classes)
	extractor.add(mangahere.classes)
	extractor.add(manganelo.classes)
	extractor.add(mangapark.classes)
	extractor.add(mangaread.classes)
	extractor.add(mangareader.classes)
	extractor.add(mangataro.classes)
	extractor.add(mangatown.classes)
	extractor.add(mangoxo.classes)
	extractor.add(misskey.classes)
	extractor.add(mixdrop.classes)
	extractor.add(motherless.classes)
	extractor.add(myhentaigallery.classes)
	extractor.add(myportfolio.classes)
	extractor.add(naverblog.classes)
	extractor.add(naverchzzk.classes)
	extractor.add(naverwebtoon.classes)
	extractor.add(nekohouse.classes)
	extractor.add(newgrounds.classes)
	extractor.add(nijie.classes)
	extractor.add(nitter.classes)
	extractor.add(nozomi.classes)
	extractor.add(nsfwalbum.classes)
	extractor.add(nudostar.classes)
	extractor.add(okporn.classes)
	extractor.add(paheal.classes)
	extractor.add(patreon.classes)
	extractor.add(pexels.classes)
	extractor.add(philomena.classes)
	extractor.add(pholder.classes)
	extractor.add(photovogue.classes)
	extractor.add(picarto.classes)
	extractor.add(picazor.classes)
	extractor.add(pictoa.classes)
	extractor.add(piczel.classes)
	extractor.add(pillowfort.classes)
	extractor.add(pinterest.classes)
	extractor.add(pixeldrain.classes)
	extractor.add(pixiv.classes)
	extractor.add(pixnet.classes)
	extractor.add(plurk.classes)
	extractor.add(poipiku.classes)
	extractor.add(poringa.classes)
	extractor.add(pornhub.classes)
	extractor.add(pornpics.classes)
	extractor.add(pornstarstube.classes)
	extractor.add(postmill.classes)
	extractor.add(rawkuma.classes)
	extractor.add(reactor.classes)
	extractor.add(readcomiconline.classes)
	extractor.add(realbooru.classes)
	extractor.add(reddit.classes)
	extractor.add(redgifs.classes)
	extractor.add(rule34us.classes)
	extractor.add(rule34vault.classes)
	extractor.add(rule34xyz.classes)
	extractor.add(s3ndpics.classes)
	extractor.add(sankaku.classes)
	extractor.add(sankakucomplex.classes)
	extractor.add(scatbooru.classes)
	extractor.add(scrolller.classes)
	extractor.add(seiga.classes)
	extractor.add(senmanga.classes)
	extractor.add(sexcom.classes)
	extractor.add(shimmie2.classes)
	extractor.add(simplyhentai.classes)
	extractor.add(sizebooru.classes)
	extractor.add(skeb.classes)
	extractor.add(slickpic.classes)
	extractor.add(slideshare.classes)
	extractor.add(smugmug.classes)
	extractor.add(soundgasm.classes)
	extractor.add(speakerdeck.classes)
	extractor.add(steamgriddb.classes)
	extractor.add(subscribestar.classes)
	extractor.add(sxypix.classes)
	extractor.add(szurubooru.classes)
	extractor.add(tapas.classes)
	extractor.add(tcbscans.classes)
	extractor.add(telegraph.classes)
	extractor.add(tenor.classes)
	extractor.add(thefap.classes)
	extractor.add(thehentaiworld.classes)
	extractor.add(tiktok.classes)
	extractor.add(tmohentai.classes)
	extractor.add(toyhouse.classes)
	extractor.add(tumblr.classes)
	extractor.add(tumblrgallery.classes)
	extractor.add(tungsten.classes)
	extractor.add(turbo.classes)
	extractor.add(twibooru.classes)
	extractor.add(twitter.classes)
	extractor.add(urlgalleries.classes)
	extractor.add(unsplash.classes)
	extractor.add(uploadir.classes)
	extractor.add(urlshortener.classes)
	extractor.add(vanillarock.classes)
	extractor.add(vichan.classes)
	extractor.add(vipergirls.classes)
	extractor.add(vk.classes)
	extractor.add(vsco.classes)
	extractor.add(wallhaven.classes)
	extractor.add(wallpapercave.classes)
	extractor.add(warosu.classes)
	extractor.add(weasyl.classes)
	extractor.add(webmshare.classes)
	extractor.add(webtoons.classes)
	extractor.add(weebcentral.classes)
	extractor.add(weebdex.classes)
	extractor.add(weibo.classes)
	extractor.add(whyp.classes)
	extractor.add(wikiart.classes)
	extractor.add(wikifeet.classes)
	extractor.add(wikimedia.classes)
	extractor.add(xasiat.classes)
	extractor.add(xenforo.classes)
	extractor.add(xfolio.classes)
	extractor.add(xhamster.classes)
	extractor.add(xvideos.classes)
	extractor.add(yiffverse.classes)
	extractor.add(yourlesbians.classes)
	extractor.add(zerochan.classes)
	extractor.add(moebooru.classes)
	extractor.add(foolfuuka.classes)
	extractor.add(foolslide.classes)
	extractor.add(mastodon.classes)
	extractor.add(shopify.classes)
	extractor.add(lolisafe.classes)
	extractor.add(imagehosts.classes)
	extractor.add(directlink.classes)
	extractor.add(recursive.classes)
	extractor.add(oauth.classes)
	extractor.add(noop.classes)
	extractor.add(ytdl.classes)
	extractor.add(generic.classes)
}
