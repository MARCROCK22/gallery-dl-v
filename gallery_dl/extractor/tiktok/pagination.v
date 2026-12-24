// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// The cursors and requests that go through the pages of TikTok's API
module tiktok

import gallery_dl.dt
import gallery_dl.expr
import gallery_dl.random
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, dict, new_dict, v }

interface PaginationCursor {
	// current_page is the page the cursor is currently pointing to.
	current_page() i64
mut:
	// next_page progresses the cursor to the next page. `data` is the response of the most recent
	// request, and `query_parameters` are all of the query parameters used for it. It returns true
	// if the cursor detects that we've reached the end.
	next_page(data Value, query_parameters Value) !bool
}

struct TiktokTimeCursor {
	name string
	// If we expect the cursor to go up or down as we go to the next page.
	// True for down, false for up.
	reverse      bool
	has_more_key string = 'hasMore'
	cursor_key   string = 'cursor'
	popular      bool
mut:
	cursor i64
}

fn (c &TiktokTimeCursor) current_page() i64 {
	return c.cursor
}

fn (mut c TiktokTimeCursor) next_page(data Value, _ Value) !bool {
	skip_fallback_logic := c.cursor == 0
	mut new_cursor := data.get_or(c.cursor_key, 0).to_int()!.int()
	no_cursor := new_cursor == 0
	if !skip_fallback_logic {
		// If the new cursor doesn't go in the direction we expect, use the
		// fallback logic instead.
		if c.reverse && (new_cursor > c.cursor || no_cursor) {
			new_cursor = c.fallback_cursor(data)
		} else if !c.reverse && (new_cursor < c.cursor || no_cursor) {
			new_cursor = c.fallback_cursor(data)
		}
	} else if no_cursor {
		// upstream wants to raise an ExtractionError: 'Could not extract next cursor'
		return no_exc(c.name)
	}
	c.cursor = new_cursor
	return !data.get(c.has_more_key).truthy()
}

fn (c &TiktokTimeCursor) fallback_cursor(data Value) i64 {
	if c.popular {
		// Don't really know what to do here, all I know is that the cursor
		// for the popular item feed goes down and it does not appear to be
		// based on item list timestamps at all.
		return -50_000
	}
	created := last_create_time(data) or {
		return i64(7) * 86_400_000 * if c.reverse { i64(-1) } else { i64(1) }
	}
	return created * 1000
}

fn last_create_time(data Value) !i64 {
	return data.at('itemList')!.idx(-1)!.at('createTime')!.to_int()!.int()
}

// no_exc is the error of `self.exc` in classes that are no extractors: only those have it.
fn no_exc(name string) IError {
	return value.new_error('AttributeError', "'${name}' object has no attribute 'exc'")
}

fn new_forward_time_cursor() PaginationCursor {
	return &TiktokTimeCursor{
		name: 'TiktokForwardTimeCursor'
	}
}

fn new_backward_time_cursor() PaginationCursor {
	return &TiktokTimeCursor{
		name:    'TiktokBackwardTimeCursor'
		reverse: true
	}
}

fn new_popular_time_cursor() PaginationCursor {
	return &TiktokTimeCursor{
		name:    'TiktokPopularTimeCursor'
		reverse: true
		popular: true
	}
}

fn new_story_time_cursor() PaginationCursor {
	return &TiktokTimeCursor{
		name:         'TiktokStoryTimeCursor'
		has_more_key: 'HasMoreAfter'
		cursor_key:   'MaxCursor'
	}
}

struct TiktokLegacyTimeCursor {
mut:
	cursor i64
}

fn new_legacy_time_cursor() PaginationCursor {
	return &TiktokLegacyTimeCursor{
		cursor: i64(dt.time()) * 1000
	}
}

fn (c &TiktokLegacyTimeCursor) current_page() i64 {
	return c.cursor
}

fn (mut c TiktokLegacyTimeCursor) next_page(data Value, _ Value) !bool {
	old_cursor := c.cursor
	created := last_create_time(data) or { 0 }
	c.cursor = created * 1000
	if c.cursor == 0 || old_cursor == c.cursor {
		// User may not have posted within this ~1 week look back,
		// so manually adjust the cursor.
		c.cursor = old_cursor - i64(7) * 86_400_000
	}
	// In case 'hasMorePrevious' is wrong, break if we have
	// gone back before TikTok existed.
	has_more_previous := data.get('hasMorePrevious')
	return c.cursor < 1472706000000 || !has_more_previous.truthy()
}

struct TiktokItemCursor {
	list_key string = 'itemList'
mut:
	cursor i64
}

fn new_item_cursor(list_key string) PaginationCursor {
	return &TiktokItemCursor{
		list_key: list_key
	}
}

fn (c &TiktokItemCursor) current_page() i64 {
	return c.cursor
}

fn (mut c TiktokItemCursor) next_page(data Value, _ Value) !bool {
	// We should offset the cursor by the number of items in the response.
	// Sometimes less items are returned than what was requested in the
	// count parameter! We could fall back onto the count query parameter
	// but we could miss out on some posts.
	c.cursor += data.get(c.list_key).len()
	if data.has('hasMore') {
		return !data.get('hasMore').truthy()
	}
	return !data.get('HasMoreAfter').truthy()
}

// PaginationRequest has the methods that upstream's subclasses of TiktokPaginationRequest override.
interface PaginationRequest {
mut:
	pagination() &TiktokPaginationRequest

	// validate_query_parameters is used to validate the given parameters for this type of pagination
	// request: an AssertionError if mandatory query parameters are not given, or if they are given in
	// the wrong format.
	//
	// For developer purposes only. You should call the one of TiktokPaginationRequest for most
	// requests as they will usually have a count parameter.
	validate_query_parameters(query_parameters map[string]string) !

	// cursor is the cursor to use for this request, if any.
	cursor(query_parameters map[string]string) ?PaginationCursor

	// extract_items is used to extract data from the response of a request. It returns a dict with
	// each item from the response data, keyed on a unique ID.
	extract_items(data Value) !Value

	// exit_early is used to determine if we should exit early from the request. You have access to
	// the items extracted so far. `url` is the URL associated with the executing request for logging
	// purposes.
	exit_early(mut x Tiktok, url string) bool
}

struct TiktokPaginationRequest {
	name     string // of the class
	endpoint string
mut:
	device_id string
	items     Value
}

fn new_pagination_request(name string, endpoint string) TiktokPaginationRequest {
	return TiktokPaginationRequest{
		name:      name
		endpoint:  endpoint
		device_id: new_device_id()
		items:     new_dict()
	}
}

fn (mut r TiktokPaginationRequest) pagination() &TiktokPaginationRequest {
	return unsafe { &r }
}

// execute performs requests until all pages have been retrieved.
//
// The items retrieved from this request are stored in `items`. Each call to execute() will clear its
// previous value.
//
// Usually extractors want a simple list of URLs. For this, each request has generate_urls().
//
// `url` is the URL associated with this request for logging purposes, and `query_parameters` are the
// query parameters to apply to this request.
//
// It returns true if the request was performed successfully and all items were retrieved, false if no
// items or only some items could be retrieved.
fn execute(mut r PaginationRequest, mut x Tiktok, url string, query_parameters map[string]string) !bool {
	r.validate_query_parameters(query_parameters)!
	mut p := r.pagination()
	p.items = new_dict()
	cursor := r.cursor(query_parameters)
	for page := 1; true; page++ {
		item_count := p.items.len()
		x.log.info('${url}: retrieving ${p.endpoint} page ${page} (${item_count} item${if item_count == 1 {
			''
		} else {
			's'
		}})')
		mut tries := i64(0)
		for {
			finished := execute_page(mut r, mut x, url, cursor, query_parameters) or {
				if tries >= x.retries {
					x.log.error('${url}: failed to retrieve ${p.endpoint} page ${page}')
					x.log.traceback(err)
					return false
				}
				tries++
				x.log.warning('${url}: failed to retrieve ${p.endpoint} page ${page}')
				x.sleep(x.timeout.to_f64()!, 'retry')
				continue
			}
			if finished {
				return true
			}
			// Continue to next page and reset tries counter.
			break
		}
	}
	return true
}

// execute_page retrieves the page of the cursor, and tells whether it is the last one.
fn execute_page(mut r PaginationRequest, mut x Tiktok, url string, cursor_ ?PaginationCursor, query_parameters map[string]string) !bool {
	mut p := r.pagination()
	data, final_parameters := p.request_data(mut x, cursor_, query_parameters)!
	incoming_items := r.extract_items(data)!
	p.detect_duplicate_pages(mut x, url, p.items.keys(), incoming_items.keys())!
	p.items.update(incoming_items)
	mut cursor := cursor_ or {
		// This request has no cursor: return immediately.
		return true
	}
	final_page_reached := cursor.next_page(data, final_parameters)!
	return r.exit_early(mut x, url) || final_page_reached
}

fn check(condition bool) ! {
	if !condition {
		return value.new_error('AssertionError', '')
	}
}

fn (mut r TiktokPaginationRequest) validate_query_parameters(query_parameters map[string]string) ! {
	check('count' in query_parameters)!
	check(query_parameters['count'] != '' && query_parameters['count'].bytes().all(it.is_digit()))!
	check(query_parameters['count'] != '0')!
}

fn (mut r TiktokPaginationRequest) cursor(_ map[string]string) ?PaginationCursor {
	return none
}

fn new_device_id() string {
	return random.randint(7_250_000_000_000_000_000, 7_325_099_899_999_994_577).str()
}

fn (mut r TiktokPaginationRequest) request_data(mut x Tiktok, cursor ?PaginationCursor, query_parameters map[string]string) !(Value, Value) {
	// Implement simple 1 retry mechanism without delays that handles the
	// flaky post/item_list endpoint.
	mut retries := 0
	for {
		url, final_parameters := r.build_api_request_url(cursor, query_parameters)
		mut response := x.request(url)!
		data := util.json_loads(response.text()) or {
			if retries == 1 {
				return err
			}
			x.log.warning('Could not decode response for this page, trying again')
			retries++
			continue
		}
		return data, final_parameters
	}
	return value.none_, value.none_
}

fn (r &TiktokPaginationRequest) build_api_request_url(cursor ?PaginationCursor, extra_parameters map[string]string) (string, Value) {
	mut verify := 'verify_'
	for _ in 0 .. 7 {
		verify += random.choice('0123456789abcdef'.split(''))
	}
	query_parameters := dict({
		'aid':              v('1988')
		'app_language':     v('en')
		'app_name':         v('tiktok_web')
		'browser_language': v('en-US')
		'browser_name':     v('Mozilla')
		'browser_online':   v('true')
		'browser_platform': v('Win32')
		'browser_version':  v('5.0 (Windows)')
		'channel':          v('tiktok_web')
		'cookie_enabled':   v('true')
		'device_id':        v(r.device_id)
		'device_platform':  v('web_pc')
		'focus_state':      v('true')
		'from_page':        v('user')
		'history_len':      v('2')
		'is_fullscreen':    v('false')
		'is_page_visible':  v('true')
		'language':         v('en')
		'os':               v('windows')
		'priority_region':  v('')
		'referer':          v('')
		'region':           v('US')
		'screen_height':    v('1080')
		'screen_width':     v('1920')
		'tz_name':          v('UTC')
		'verifyFp':         v(verify)
		'webcast_language': v('en')
	})
	if c := cursor {
		query_parameters.set('cursor', c.current_page().str())
	}
	for key, val in extra_parameters {
		query_parameters.set(key, val)
	}
	return 'https://www.tiktok.com/api/${r.endpoint}/?${text.build_query(query_parameters)}', query_parameters
}

fn (mut r TiktokPaginationRequest) detect_duplicate_pages(mut x Tiktok, url string, seen_ids []string, incoming_ids []string) ! {
	if incoming_ids.len > 0 && incoming_ids.len == seen_ids.len
		&& incoming_ids.all(it in seen_ids) {
		// TikTok API keeps sending the same page, likely due to
		// a bad device ID. Generate a new one and try again.
		r.device_id = new_device_id()
		x.log.warning('${url}: TikTok API keeps sending the same page. Taking measures to avoid an infinite loop')
		// upstream wants to raise an ExtractionError: 'TikTok API keeps sending the same page'
		return no_exc(r.name)
	}
}

struct TiktokItemListRequest {
	TiktokPaginationRequest
	type_of_items   string
	range_predicate []util.Range
mut:
	exit_early_due_to_no_items bool
}

fn new_item_list_request(name string, endpoint string, type_of_items string, range_predicate []util.Range) TiktokItemListRequest {
	return TiktokItemListRequest{
		TiktokPaginationRequest: new_pagination_request(name, endpoint)
		type_of_items:           type_of_items
		range_predicate:         range_predicate
	}
}

fn (mut r TiktokItemListRequest) extract_items(data Value) !Value {
	items := new_dict()
	if !expr.contains(data, v('itemList'))! {
		if !get(data, 'hasMorePrevious', get(data, 'hasMore')!)!.truthy() {
			r.exit_early_due_to_no_items = true
		}
		return items
	}
	for item in data.at('itemList')!.iter()! {
		items.set_key(item.at('id')!, item)!
	}
	return items
}

fn (mut r TiktokItemListRequest) exit_early(mut x Tiktok, url string) bool {
	if r.exit_early_due_to_no_items {
		x.log.warning('${url}: could not extract any ${r.type_of_items} for this user')
		return true
	}
	if r.range_predicate.len == 0 {
		// No range predicates given.
		return false
	}
	// If our current selection of items can't satisfy the upper bound of
	// the predicate, we must continue extracting them until we can.
	mut stop := r.range_predicate[0].stop
	for range in r.range_predicate {
		if range.stop > stop {
			stop = range.stop
		}
	}
	return r.items.len() > stop - 1
}

// generate_urls converts the items retrieved from the request into URLs, each with its item.
fn (r &TiktokItemListRequest) generate_urls(profile_url string, video Value, photo Value, audio Value) !map[string]Value {
	mut urls := map[string]Value{}
	items := r.items.values()
	for index, id in r.items.key_values() {
		item := items[index]
		if !r.matches_filters(item, index + 1, video, photo, audio)! {
			continue
		}
		// Try to grab the author's unique ID, but don't cause the
		// extraction to fail if we can't, it's not imperative that the
		// URLs include the actual poster's unique ID.
		url := if unique_id := item.at('author', 'uniqueId') {
			'https://www.tiktok.com/@${unique_id}/video/${id}'
		} else {
			if value.error_name(err) != 'KeyError' {
				return err
			}
			// Use the given profile URL as a back up.
			'${profile_url}/video/${id}'
		}
		urls[url] = item
	}
	return urls
}

fn (r &TiktokItemListRequest) matches_filters(item Value, index int, video Value, photo Value, audio Value) !bool {
	// First, check if this index falls within any of our configured ranges.
	// If it doesn't, we filter it out.
	if r.range_predicate.len > 0 && !r.range_predicate.any(it.contains(index)) {
		return false
	}

	// Then, we apply basic video/photo filtering.
	if !item.truthy() {
		return true
	}
	is_image_post := expr.contains(item, v('imagePost'))!
	if !photo.truthy() && !audio.truthy() && is_image_post {
		return false
	}
	if !video.truthy() && !is_image_post {
		return false
	}
	return true
}

// TiktokCreatorItemListRequest is a less flaky version of the post/item_list endpoint that doesn't
// support latest/popular/oldest ordering.
struct TiktokCreatorItemListRequest {
	TiktokItemListRequest
}

fn new_creator_item_list_request(range_predicate []util.Range) &TiktokCreatorItemListRequest {
	return &TiktokCreatorItemListRequest{
		TiktokItemListRequest: new_item_list_request('TiktokCreatorItemListRequest',
			'creator/item_list', 'posts', range_predicate)
	}
}

fn (mut r TiktokCreatorItemListRequest) validate_query_parameters(query_parameters map[string]string) ! {
	r.TiktokPaginationRequest.validate_query_parameters(query_parameters)!
	check('secUid' in query_parameters)!
	check('type' in query_parameters)!
	// Pagination type: 0 == oldest-to-newest, 1 == newest-to-oldest.
	// NOTE: ^ this type parameter doesn't seem to do what yt-dlp thinks it
	//       does. post/item_list is the only way to get an ordered feed
	//       based on latest/popular/oldest.
	check(query_parameters['type'] in ['0', '1'])!
}

fn (mut r TiktokCreatorItemListRequest) cursor(_ map[string]string) ?PaginationCursor {
	return new_legacy_time_cursor()
}

// TiktokPostItemListRequest retrieves posts in latest/popular/oldest ordering.
//
// Very often, this request will just return an empty response, making
// it quite flaky, but the next attempt to make the request usually
// does return a response. For this reason creator/item_list was kept
// as a backup, though it doesn't seem to support ordering.
//
// It also doesn't work without cookies.
struct TiktokPostItemListRequest {
	TiktokItemListRequest
}

fn new_post_item_list_request(range_predicate []util.Range) &TiktokPostItemListRequest {
	return &TiktokPostItemListRequest{
		TiktokItemListRequest: new_item_list_request('TiktokPostItemListRequest', 'post/item_list',
			'posts', range_predicate)
	}
}

fn (mut r TiktokPostItemListRequest) validate_query_parameters(query_parameters map[string]string) ! {
	r.TiktokPaginationRequest.validate_query_parameters(query_parameters)!
	check('secUid' in query_parameters)!
	check('post_item_list_request_type' in query_parameters)!
	// Pagination type:
	// 0 == newest-to-oldest.
	// 1 == popular.
	// 2 == oldest-to-newest.
	check(query_parameters['post_item_list_request_type'] in ['0', '1', '2'])!
	check('needPinnedItemIds' in query_parameters)!
	// If this value is set to "true", and "post_item_list_request_type" is
	// set to "0", pinned posts will always show up first in the resulting
	// itemList. It keeps our logic simpler if we avoid this behavior by
	// setting this parameter to "false" (especially if we were to use a
	// really small "count" value like "1" or "2").
	check(query_parameters['needPinnedItemIds'] == 'false')!
}

fn (mut r TiktokPostItemListRequest) cursor(query_parameters map[string]string) ?PaginationCursor {
	return match query_parameters['post_item_list_request_type'] {
		'2' { new_forward_time_cursor() }
		'1' { new_popular_time_cursor() }
		else { new_backward_time_cursor() }
	}
}

// TiktokFavoriteItemListRequest retrieves a user's liked posts.
//
// Appears to only support descending order, but it can work without
// cookies.
struct TiktokFavoriteItemListRequest {
	TiktokItemListRequest
}

fn new_favorite_item_list_request(range_predicate []util.Range) &TiktokFavoriteItemListRequest {
	return &TiktokFavoriteItemListRequest{
		TiktokItemListRequest: new_item_list_request('TiktokFavoriteItemListRequest',
			'favorite/item_list', 'liked posts', range_predicate)
	}
}

fn (mut r TiktokFavoriteItemListRequest) validate_query_parameters(query_parameters map[string]string) ! {
	r.TiktokPaginationRequest.validate_query_parameters(query_parameters)!
	check('secUid' in query_parameters)!
	check('post_item_list_request_type' in query_parameters)!
	check(query_parameters['post_item_list_request_type'] == '0')!
	check('needPinnedItemIds' in query_parameters)!
	check(query_parameters['needPinnedItemIds'] == 'false')!
}

fn (mut r TiktokFavoriteItemListRequest) cursor(_ map[string]string) ?PaginationCursor {
	return new_popular_time_cursor()
}

// TiktokRepostItemListRequest retrieves a user's reposts.
//
// Appears to only support descending order, but it can work without
// cookies.
struct TiktokRepostItemListRequest {
	TiktokItemListRequest
}

fn new_repost_item_list_request(range_predicate []util.Range) &TiktokRepostItemListRequest {
	return &TiktokRepostItemListRequest{
		TiktokItemListRequest: new_item_list_request('TiktokRepostItemListRequest',
			'repost/item_list', 'reposts', range_predicate)
	}
}

fn (mut r TiktokRepostItemListRequest) validate_query_parameters(query_parameters map[string]string) ! {
	r.TiktokPaginationRequest.validate_query_parameters(query_parameters)!
	check('secUid' in query_parameters)!
	check('post_item_list_request_type' in query_parameters)!
	check(query_parameters['post_item_list_request_type'] == '0')!
	check('needPinnedItemIds' in query_parameters)!
	check(query_parameters['needPinnedItemIds'] == 'false')!
}

fn (mut r TiktokRepostItemListRequest) cursor(_ map[string]string) ?PaginationCursor {
	return new_item_cursor('itemList')
}

// TiktokSavedPostItemListRequest retrieves a user's saved posts.
//
// Appears to only support descending order, but it can work without
// cookies.
struct TiktokSavedPostItemListRequest {
	TiktokItemListRequest
}

fn new_saved_post_item_list_request(range_predicate []util.Range) &TiktokSavedPostItemListRequest {
	return &TiktokSavedPostItemListRequest{
		TiktokItemListRequest: new_item_list_request('TiktokSavedPostItemListRequest',
			'user/collect/item_list', 'saved posts', range_predicate)
	}
}

fn (mut r TiktokSavedPostItemListRequest) validate_query_parameters(query_parameters map[string]string) ! {
	r.TiktokPaginationRequest.validate_query_parameters(query_parameters)!
	check('secUid' in query_parameters)!
	check('post_item_list_request_type' in query_parameters)!
	check(query_parameters['post_item_list_request_type'] == '0')!
	check('needPinnedItemIds' in query_parameters)!
	check(query_parameters['needPinnedItemIds'] == 'false')!
}

fn (mut r TiktokSavedPostItemListRequest) cursor(_ map[string]string) ?PaginationCursor {
	return new_popular_time_cursor()
}

struct TiktokStoryItemListRequest {
	TiktokItemListRequest
}

fn new_story_item_list_request() &TiktokStoryItemListRequest {
	return &TiktokStoryItemListRequest{
		TiktokItemListRequest: new_item_list_request('TiktokStoryItemListRequest',
			'story/item_list', 'stories', [])
	}
}

fn (mut r TiktokStoryItemListRequest) validate_query_parameters(query_parameters map[string]string) ! {
	r.TiktokPaginationRequest.validate_query_parameters(query_parameters)!
	check('authorId' in query_parameters)!
	check('loadBackward' in query_parameters)!
	check(query_parameters['loadBackward'] in ['true', 'false'])!
}

fn (mut r TiktokStoryItemListRequest) cursor(_ map[string]string) ?PaginationCursor {
	return new_story_time_cursor()
}

struct TiktokStoryBatchItemListRequest {
	TiktokItemListRequest
}

fn new_story_batch_item_list_request() &TiktokStoryBatchItemListRequest {
	return &TiktokStoryBatchItemListRequest{
		TiktokItemListRequest: new_item_list_request('TiktokStoryBatchItemListRequest',
			'story/batch/item_list', 'stories', [])
	}
}

fn (mut r TiktokStoryBatchItemListRequest) validate_query_parameters(query_parameters map[string]string) ! {
	// This request type does not need a count parameter so don't invoke
	// TiktokPaginationRequest.validate_query_parameters().
	check('authorIds' in query_parameters)!
	// I'd recommend between 1-10 users at a time, as that's what I see in
	// the webapp.
	author_count := query_parameters['authorIds'].count(',') + 1
	check(author_count >= 1 && author_count <= 10)!
	// Not sure what this parameter does.
	check('storyCallScene' in query_parameters)!
	check(query_parameters['storyCallScene'] == '2')!
}

fn (mut r TiktokStoryBatchItemListRequest) extract_items(data Value) !Value {
	// We need to extract each itemList within the response and combine each
	// of them into a single list of items. If even one of the users doesn't
	// have an item list, "exit early," but continue to gather the rest
	// (this request doesn't use a cursor anyway so there is no concept of
	// exiting early).
	items := new_dict()
	lists := get(data, 'batchStoryItemLists')!
	if !lists.is_list() {
		r.exit_early_due_to_no_items = true
		return items
	}
	for user_stories in lists.arr() {
		items.update(r.TiktokItemListRequest.extract_items(user_stories)!)
	}
	return items
}

struct TiktokStoryUserListRequest {
	TiktokPaginationRequest
mut:
	exit_early_due_to_no_cookies bool
}

fn new_story_user_list_request() &TiktokStoryUserListRequest {
	return &TiktokStoryUserListRequest{
		TiktokPaginationRequest: new_pagination_request('TiktokStoryUserListRequest',
			'story/user_list')
	}
}

fn (mut r TiktokStoryUserListRequest) validate_query_parameters(query_parameters map[string]string) ! {
	r.TiktokPaginationRequest.validate_query_parameters(query_parameters)!
	// Not sure what this parameter does.
	check('storyFeedScene' in query_parameters)!
	check(query_parameters['storyFeedScene'] == '3')!
}

fn (mut r TiktokStoryUserListRequest) cursor(_ map[string]string) ?PaginationCursor {
	return new_item_cursor('storyUsers')
}

fn (mut r TiktokStoryUserListRequest) extract_items(data Value) !Value {
	items := new_dict()
	if !expr.contains(data, v('storyUsers'))! {
		r.exit_early_due_to_no_cookies = true
		return items
	}
	for item in data.at('storyUsers')!.iter()! {
		items.set_key(item.at('user', 'id')!, item.at('user', 'uniqueId')!)!
	}
	return items
}

fn (mut r TiktokStoryUserListRequest) exit_early(mut x Tiktok, _ string) bool {
	if r.exit_early_due_to_no_cookies {
		x.log.error('You must provide cookies to extract the stories of your following list')
	}
	return r.exit_early_due_to_no_cookies
}

struct User {
	id          Value
	profile_url string
}

fn (r &TiktokStoryUserListRequest) generate_urls() []User {
	names := r.items.values()
	mut users := []User{cap: names.len}
	for i, id in r.items.key_values() {
		users << User{
			id:          id
			profile_url: 'https://www.tiktok.com/@${names[i]}'
		}
	}
	return users
}
