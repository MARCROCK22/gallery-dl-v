// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://discord.com/
module discord

import math.big
import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.http
import gallery_dl.text
import gallery_dl.value { DateTime, Emit, Value, dict, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?discord\.com'

// site is what the classes have in common.
const site = Class{
	category:      'discord'
	directory_fmt: ['{category}', '{server_id}_{server}', '{channel_id}_{channel}']
	filename_fmt:  '{message_id}_{num:>02}_{filename[:220]}.{extension}'
	archive_fmt:   '{message_id}_{num}'
	root:          'https://discord.com'
}

pub const classes = [
	Class{
		...site
		name:        'DiscordChannelExtractor'
		subcategory: 'channel'
		pattern:     base_pattern + r'/channels/(\d+)/(?:\d+/threads/)?(\d+)/?$'
		example:     'https://discord.com/channels/1234567890/9876543210'
		new:         fn () Site {
			return &DiscordChannel{}
		}
	},
	Class{
		...site
		name:        'DiscordMessageExtractor'
		subcategory: 'message'
		pattern:     base_pattern + r'/channels/(\d+)/(\d+)/(\d+)/?$'
		example:     'https://discord.com/channels/1234567890/9876543210/2468013579'
		new:         fn () Site {
			return &DiscordMessage{}
		}
	},
	Class{
		...site
		name:          'DiscordServerAssetsExtractor'
		subcategory:   'server-assets'
		directory_fmt: ['{category}', '{server_id}_{server}', 'Assets', '{label}']
		filename_fmt:  '{name} ({id}).{extension}'
		archive_fmt:   'asset_{server_id}_{id}'
		pattern:       base_pattern + r'/channels/(\d+)/(?:assets?|files)(?:/([\w-]+))?/?$'
		example:       'https://discord.com/channels/1234567890/assets'
		new:           fn () Site {
			return &DiscordServerAssets{}
		}
	},
	Class{
		...site
		name:        'DiscordServerSearchExtractor'
		subcategory: 'server-search'
		pattern:     base_pattern + r'/channels/(\d+)/search/?\?([^#]+)'
		example:     'https://discord.com/channels/1234567890/search?QUERY'
		new:         fn () Site {
			return &DiscordServerSearch{}
		}
	},
	Class{
		...site
		name:        'DiscordServerExtractor'
		subcategory: 'server'
		pattern:     base_pattern + r'/channels/(\d+)/?$'
		example:     'https://discord.com/channels/1234567890'
		new:         fn () Site {
			return &DiscordServer{}
		}
	},
	Class{
		...site
		name:          'DiscordDirectMessagesExtractor'
		subcategory:   'direct-messages'
		directory_fmt: ['{category}', 'Direct Messages', '{channel_id}_{recipients:J,}']
		pattern:       base_pattern + r'/channels/@me/(\d+)/?$'
		example:       'https://discord.com/channels/@me/1234567890'
		new:           fn () Site {
			return &DiscordDirectMessages{}
		}
	},
	Class{
		...site
		name:          'DiscordDirectMessageExtractor'
		subcategory:   'direct-message'
		directory_fmt: ['{category}', 'Direct Messages', '{channel_id}_{recipients:J,}']
		pattern:       base_pattern + r'/channels/@me/(\d+)/(\d+)/?$'
		example:       'https://discord.com/channels/@me/1234567890/9876543210'
		new:           fn () Site {
			return &DiscordDirectMessage{}
		}
	},
]

// server_channels_metadata has the channels of all extractors: upstream keeps them in the class.
const server_channels_metadata = new_dict()

// Discord is the base of the Discord extractors.
struct Discord {
	extractor.Extractor
mut:
	token           Value
	enabled_embeds  Value
	enabled_threads bool
	api             &DiscordAPI = unsafe { nil }
	max_id          Value
	server_metadata Value = new_dict()
}

fn (mut x Discord) discord() &Discord {
	return unsafe { &x }
}

fn (mut x Discord) init() ! {
	x.token = x.config('token')
	x.enabled_embeds = x.config('embeds', v(['image', 'gifv', 'video']))
	x.enabled_threads = x.config('threads', v(true)).truthy()
	x.api = new_api(mut x)
	x.max_id = value.none_
}

// is_one_of tells whether a value is one of these numbers.
fn is_one_of(x Value, numbers ...i64) bool {
	return x.is_int() && x.int() in numbers
}

fn extract_message_text(message Value) !string {
	mut text_content := [message.at('content')!]

	for embed in message.at('embeds')!.iter()! {
		if embed.at('type')! == v('rich') {
			if name := embed.at('author', 'name') {
				text_content << name
			}
			text_content << embed.get_or('title', '')
			text_content << embed.get_or('description', '')

			for field in embed.get_or('fields', new_list()).iter()! {
				text_content << field.get_or('name', '')
				text_content << field.get_or('value', '')
			}

			if footer := embed.at('footer', 'text') {
				text_content << footer
			}
		}
	}

	if message.get('poll').truthy() {
		text_content << message.at('poll', 'question', 'text')!
		for answer in message.at('poll', 'answers')!.iter()! {
			text_content << answer.at('poll_media', 'text')!
		}
	}

	return text_content.filter(it.truthy()).map(it.str()).join('\n')
}

fn (mut x Discord) extract_message(message Value) ! {
	// https://discord.com/developers/docs/resources/message#message-object-message-types
	if !is_one_of(message.at('type')!, 0, 19, 21) {
		return
	}
	message_metadata := new_dict()
	message_metadata.update(x.server_metadata)
	message_metadata.update(server_channels_metadata.at(message.at('channel_id')!.str())!)
	author := message.at('author')!
	author_id := author.at('id')!
	author_files := new_list()
	files := new_list()
	message_metadata.update(dict({
		'author':       author.at('username')!
		'author_id':    author_id
		'author_files': author_files
		'message':      v(extract_message_text(message)!)
		'message_id':   message.at('id')!
		'date':         v(dt.parse_iso(message.at('timestamp')!))
		'files':        files
	}))

	for icon in [['avatar', 'avatars'], ['banner', 'banners']] {
		icon_type, icon_path := icon[0], icon[1]
		if author.get(icon_type).truthy() {
			author_files.push(dict({
				'url':       v('https://cdn.discordapp.com/${icon_path}/${author_id}/${author.get(icon_type)}.png?size=4096')
				'filename':  v(icon_type)
				'extension': v('png')
			}))
		}
	}

	mut message_snapshots := [message]
	for msg in message.get_or('message_snapshots', new_list()).iter()! {
		snapshot := msg.at('message')!
		if is_one_of(snapshot.at('type')!, 0, 19, 21) {
			message_snapshots << snapshot
		}
	}

	for snapshot in message_snapshots {
		for attachment in snapshot.at('attachments')!.iter()! {
			files.push(dict({
				'url':  attachment.at('url')!
				'type': v('attachment')
			}))
		}

		for embed in snapshot.at('embeds')!.iter()! {
			if x.enabled_embeds.contains(embed.at('type')!) {
				for field in ['video', 'image', 'thumbnail'] {
					if !embed.has(field) {
						continue
					}
					url := embed.at(field)!.get('proxy_url')
					if !url.is_none() {
						files.push(dict({
							'url':  url
							'type': v('embed')
						}))
						break
					}
				}
			}
		}

		for i, file in files.arr() {
			text.nameext_from_url(file.at('url')!.str(), file)
			file.set('num', i + 1)
		}

		x.yield_directory(message_metadata)!

		for file in files.arr() {
			x.yield_url(file.at('url')!.str(), message_metadata.merge(file))!
		}
	}
}

fn (mut x Discord) extract_search(server_id string, params Value) ! {
	x.api.get_search_messages(server_id, params, fn [mut x] (messages Value) ! {
		for message in messages.iter()! {
			channel_id := message.at('channel_id')!.str()
			if !server_channels_metadata.has(channel_id) {
				x.parse_channel(x.api.get_channel(channel_id)!)!
			}
			x.extract_message(message)!
		}
	})!
}

fn (mut x Discord) extract_channel_text(channel_id string) ! {
	x.api.get_channel_messages(channel_id, fn [mut x] (message Value) ! {
		x.extract_message(message)!
	})!
}

fn (mut x Discord) extract_channel_threads(channel_id string) ! {
	x.api.get_channel_threads(channel_id, fn [mut x] (thread Value) ! {
		id := x.parse_channel(thread)!.at('channel_id')!.str()
		x.extract_channel_text(id)!
	})!
}

// extract_channel sends the messages of a channel. When it is `safe`, one that the user may not read
// is no error.
fn (mut x Discord) extract_channel(channel_id string, safe bool) ! {
	x.extract_channel_(channel_id, safe) or {
		if exc := exception.get(err) {
			if exc.kind.is_a(.http) && exc.status == 403 && safe {
				return
			}
		}
		return err
	}
}

fn (mut x Discord) extract_channel_(channel_id string, safe bool) ! {
	if !server_channels_metadata.has(channel_id) {
		x.parse_channel(x.api.get_channel(channel_id)!)!
	}

	channel_type := server_channels_metadata.at(channel_id, 'channel_type')!

	// https://discord.com/developers/docs/resources/channel#channel-object-channel-types
	if is_one_of(channel_type, 0, 5) {
		x.extract_channel_text(channel_id)!
		if x.enabled_threads {
			x.extract_channel_threads(channel_id)!
		}
	} else if is_one_of(channel_type, 1, 3, 10, 11, 12) {
		x.extract_channel_text(channel_id)!
	} else if is_one_of(channel_type, 15, 16) {
		x.extract_channel_threads(channel_id)!
	} else if is_one_of(channel_type, 4) {
		for channel in server_channels_metadata.values() {
			if channel.at('parent_id')! == v(channel_id) {
				x.extract_channel(channel.at('channel_id')!.str(), true)!
			}
		}
	} else if !safe {
		return exception.abort('This channel type is not supported.')
	}
}

fn (mut x Discord) parse_channel(channel Value) !Value {
	parent_id := channel.get('parent_id')
	channel_metadata := dict({
		'channel':       channel.get_or('name', '')
		'channel_id':    channel.get('id')
		'channel_type':  channel.get('type')
		'channel_topic': channel.get_or('topic', '')
		'parent_id':     parent_id
		'is_thread':     v(channel.has('thread_metadata'))
	})

	if server_channels_metadata.contains(parent_id) {
		parent_metadata := server_channels_metadata.at(parent_id.str())!
		channel_metadata.set('parent', parent_metadata.at('channel')!)
		channel_metadata.set('parent_type', parent_metadata.at('channel_type')!)
	}

	if is_one_of(channel_metadata.at('channel_type')!, 1, 3) {
		recipients := new_list()
		recipients_id := new_list()
		for user in channel.at('recipients')!.iter()! {
			recipients.push(user.at('username')!)
			recipients_id.push(user.at('id')!)
		}
		channel_metadata.set('channel', 'DMs')
		channel_metadata.set('recipients', recipients)
		channel_metadata.set('recipients_id', recipients_id)
	}

	server_channels_metadata.set_key(channel_metadata.at('channel_id')!, channel_metadata)!
	return channel_metadata
}

fn (mut x Discord) parse_server(server Value) !Value {
	x.server_metadata = dict({
		'server':       server.at('name')!
		'server_id':    server.at('id')!
		'owner_id':     server.at('owner_id')!
		'server_files': collect_server_assets(server, '')!
	})

	return x.server_metadata
}

fn collect_server_assets(server Value, asset_type string) !Value {
	list := new_list()
	if asset_type != '' && asset_type != 'general' {
		assets := server.get(asset_type)
		if assets.truthy() {
			for asset in assets.iter()! {
				id := asset.at('id')!
				name := asset.at('name')!
				list.push(asset.merge(dict({
					'url':       v('https://cdn.discordapp.com/${asset_type}/${id}.png?size=4096')
					'label':     v(asset_type)
					'filename':  v('${name} (${id})')
					'extension': v('png')
				})))
			}
		}
	} else {
		for asset in [
			['icon', 'icons'],
			['banner', 'banners'],
			['splash', 'splashes'],
			['discovery_splash', 'discovery-splashes'],
		] {
			name, path := asset[0], asset[1]
			asset_id := server.get(name)
			if asset_id.truthy() {
				id := '${server.at('id')!}/${asset_id}'
				list.push(dict({
					'url':       v('https://cdn.discordapp.com/${path}/${id}.png?size=4096')
					'id':        v(id)
					'label':     v('')
					'name':      v(name)
					'filename':  v(name)
					'extension': v('png')
				}))
			}
		}
	}
	return list
}

fn (mut x Discord) build_server_and_channels(server_id string) ! {
	x.parse_server(x.api.get_server(server_id)!)!

	// categories first
	mut categories := []Value{}
	mut channels := []Value{}
	for channel in x.api.get_server_channels(server_id)!.iter()! {
		if channel.at('type')! == v(4) {
			categories << channel
		} else {
			channels << channel
		}
	}
	categories << channels
	for channel in categories {
		x.parse_channel(channel)!
	}
}

struct DiscordChannel {
	Discord
}

fn (mut x DiscordChannel) items() ! {
	server_id, channel_id := x.group(0), x.group(1)

	x.build_server_and_channels(server_id)!

	x.extract_channel(channel_id, false)!
}

struct DiscordMessage {
	Discord
}

fn (mut x DiscordMessage) items() ! {
	server_id, channel_id, message_id := x.group(0), x.group(1), x.group(2)

	x.build_server_and_channels(server_id)!

	if !server_channels_metadata.has(channel_id) {
		x.parse_channel(x.api.get_channel(channel_id)!)!
	}

	x.extract_message(x.api.get_message(channel_id, message_id)!)!
}

struct DiscordServerAssets {
	Discord
}

fn (mut x DiscordServerAssets) items() ! {
	server := x.api.get_server(x.group(0))!
	parsed := x.parse_server(server)!

	asset_types := if x.has_group(1) {
		x.group(1).split(',')
	} else {
		['', 'emojis', 'stickers']
	}

	for asset_type in asset_types {
		assets := collect_server_assets(server, asset_type)!
		parsed.set('count', assets.len())
		parsed.set('label', asset_type)
		x.yield_directory(parsed)!
		for asset in assets.arr() {
			asset.update(parsed)
			x.yield_url(asset.at('url')!.str(), asset)!
		}
	}
}

struct DiscordServerSearch {
	Discord
}

fn (mut x DiscordServerSearch) items() ! {
	server_id, query := x.group(0), x.group(1)
	server := x.api.get_server(server_id)!
	x.kwdict.update(x.parse_server(server)!)

	params := text.parse_query_list(query, ['from', 'in', 'has', 'mentions', 'author_id', 'channel_id'])
	params.set('sort_by', 'timestamp')
	params.set('sort_order', 'desc')
	if params.has('from') {
		params.set('author_id', params.pop('from'))
	}
	if params.has('in') {
		params.set('channel_id', params.pop('in'))
	}
	if !x.max_id.is_none() {
		params.set('max_id', x.max_id)
	}

	x.extract_search(server_id, params)!
}

// skip_date returns None in upstream: the messages are not known to be older.
fn (mut x DiscordServerSearch) skip_date(date DateTime) !bool {
	// https://docs.discord.com/developers/reference#snowflakes
	ms := (i64(dt.to_ts(date)) - 1_420_070_400) * 1000
	x.max_id = value.from_big(big.integer_from_i64(ms) * big.integer_from_int(1 << 22))
	return false
}

struct DiscordServer {
	Discord
}

fn (mut x DiscordServer) items() ! {
	server_id := x.group(0)
	x.build_server_and_channels(server_id)!

	base := '${x.root}/channels/${server_id}/'
	for channel in server_channels_metadata.values() {
		if is_one_of(channel.at('channel_type')!, 0, 5, 15, 16) {
			channel.set('_extractor', 'DiscordChannelExtractor')
			url := base + channel.at('channel_id')!.to_str()!
			x.yield_queue(url, channel)!
		}
	}
}

struct DiscordDirectMessages {
	Discord
}

fn (mut x DiscordDirectMessages) items() ! {
	x.extract_channel(x.group(0), false)!
}

struct DiscordDirectMessage {
	Discord
}

fn (mut x DiscordDirectMessage) items() ! {
	channel_id, message_id := x.group(0), x.group(1)

	x.parse_channel(x.api.get_channel(channel_id)!)!

	x.extract_message(x.api.get_message(channel_id, message_id)!)!
}

// DiscordAPI is an interface for the Discord API v10.
//
// https://discord.com/developers/docs/reference
@[heap]
struct DiscordAPI {
	root    string
	headers http.Headers
mut:
	extractor &Discord
}

fn new_api(mut x Discord) &DiscordAPI {
	mut headers := http.Headers{}
	if !x.token.is_none() {
		headers.set('Authorization', x.token.str())
	}
	return &DiscordAPI{
		extractor: x.discord()
		root:      x.root + '/api/v10'
		headers:   headers
	}
}

// get_server gets server information.
fn (mut a DiscordAPI) get_server(server_id string) !Value {
	return a.cached_call('/guilds/${server_id}')!
}

// get_server_channels gets server channels.
fn (mut a DiscordAPI) get_server_channels(server_id string) !Value {
	return a.cached_call('/guilds/${server_id}/channels')!
}

// get_channel gets channel information.
fn (mut a DiscordAPI) get_channel(channel_id string) !Value {
	return a.call('/channels/${channel_id}', value.none_)!
}

// get_channel_threads gets channel threads.
fn (mut a DiscordAPI) get_channel_threads(channel_id string, emit Emit) ! {
	threads_batch := 25

	pagination(threads_batch, emit, fn [mut a, channel_id, threads_batch] (offset int) !Value {
		return a.call('/channels/${channel_id}/threads/search', dict({
			'sort_by':    v('last_message_time')
			'sort_order': v('desc')
			'limit':      v(threads_batch)
			'offset':     v(offset)
		}))!.get_or('threads', new_list())
	})!
}

// get_channel_messages gets channel messages.
fn (mut a DiscordAPI) get_channel_messages(channel_id string, emit Emit) ! {
	messages_batch := 100

	params := dict({
		'limit':  v(messages_batch)
		'before': value.none_
	})
	pagination(messages_batch, emit, fn [mut a, channel_id, params] (_ int) !Value {
		messages := a.call('/channels/${channel_id}/messages', params)!
		if messages.truthy() {
			params.set('before', messages.idx(-1)!.at('id')!)
		}
		return messages
	})!
}

// get_search_messages gets search messages.
fn (mut a DiscordAPI) get_search_messages(server_id string, params Value, emit Emit) ! {
	messages_batch := 25

	url := '/guilds/${server_id}/messages/search'
	pagination(messages_batch, emit, fn [mut a, url, params] (_ int) !Value {
		messages := a.call(url, params)!.at('messages')!

		mut max_id := i64(0)
		for msgs in messages.iter()! {
			for msg in msgs.iter()! {
				mid := msg.at('id')!.to_int()!.int()
				if max_id > mid || max_id == 0 {
					max_id = mid
				}
			}
		}
		params.set('max_id', max_id)

		return messages
	})!
}

// get_message gets message information.
fn (mut a DiscordAPI) get_message(channel_id string, message_id string) !Value {
	return a.call('/channels/${channel_id}/messages', dict({
		'limit':  v(1)
		'around': v(message_id)
	}))!.idx(0)!
}

fn (mut a DiscordAPI) cached_call(endpoint string) !Value {
	return a.extractor.cache('discord._call-${endpoint}', fn [mut a, endpoint] () !Value {
		return a.call(endpoint, value.none_)!
	})!
}

fn (mut a DiscordAPI) call(endpoint string, params Value) !Value {
	response := a.extractor.request(a.root + endpoint, params: params, headers: a.headers) or {
		if exc := exception.get(err) {
			if exc.kind.is_a(.http) && exc.status == 401 {
				return invalid_token()
			}
		}
		return err
	}
	return response.json()!
}

fn pagination(batch int, emit Emit, method fn (offset int) !Value) ! {
	mut offset := 0
	for {
		data := method(offset)!.iter()!
		for item in data {
			emit(item)!
		}
		if data.len < batch {
			return
		}
		offset += data.len
	}
}

fn invalid_token() IError {
	return exception.authentication('Invalid or missing token.
Please provide a valid token following these instructions:

1) Open Discord in your browser (https://discord.com/app);
2) Open your browser\'s Developer Tools (F12) and switch to the Network panel;
3) Reload the page and select any request going to https://discord.com/api/...;
4) In the "Headers" tab, look for an entry beginning with "Authorization: ";
5) Right-click the entry and click "Copy Value";
6) Paste the token in your configuration file under "extractor.discord.token",
or run this command with the -o "token=[your token]" argument.')
}
