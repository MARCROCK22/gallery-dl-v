module twitter

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.http
import gallery_dl.logging
import gallery_dl.random
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_list, v }

const rest_params = dict({
	'include_profile_interstitial_type':    v('1')
	'include_blocking':                     v('1')
	'include_blocked_by':                   v('1')
	'include_followed_by':                  v('1')
	'include_want_retweets':                v('1')
	'include_mute_edge':                    v('1')
	'include_can_dm':                       v('1')
	'include_can_media_tag':                v('1')
	'include_ext_is_blue_verified':         v('1')
	'include_ext_verified_type':            v('1')
	'include_ext_profile_image_shape':      v('1')
	'skip_status':                          v('1')
	'cards_platform':                       v('Web-12')
	'include_cards':                        v('1')
	'include_ext_alt_text':                 v('true')
	'include_ext_limited_action_results':   v('true')
	'include_quote_count':                  v('true')
	'include_reply_count':                  v('1')
	'tweet_mode':                           v('extended')
	'include_ext_views':                    v('true')
	'include_entities':                     v('true')
	'include_user_entities':                v('true')
	'include_ext_media_color':              v('true')
	'include_ext_media_availability':       v('true')
	'include_ext_sensitive_media_warning':  v('true')
	'include_ext_trusted_friends_metadata': v('true')
	'send_error_codes':                     v('true')
	'simple_quoted_tweet':                  v('true')
	'cursor':                               value.none_
	'count':                                v('20')
	'ext':                                  v('mediaStats,highlightedLabel,parodyCommentaryFanLabel,voiceInfo,birdwatchPivot,superFollowMetadata,unmentionInfo,editControl,article')
})

const user_features = dict({
	'hidden_profile_subscriptions_enabled':                              v(true)
	'payments_enabled':                                                  v(false)
	'rweb_xchat_enabled':                                                v(false)
	'profile_label_improvements_pcf_label_in_post_enabled':              v(true)
	'rweb_tipjar_consumption_enabled':                                   v(true)
	'verified_phone_label_enabled':                                      v(false)
	'highlights_tweets_tab_ui_enabled':                                  v(true)
	'responsive_web_twitter_article_notes_tab_enabled':                  v(true)
	'subscriptions_feature_can_gift_premium':                            v(true)
	'creator_subscriptions_tweet_preview_api_enabled':                   v(true)
	'responsive_web_graphql_skip_user_profile_image_extensions_enabled': v(false)
	'responsive_web_graphql_timeline_navigation_enabled':                v(true)
})

const pagination_features = dict({
	'rweb_video_screen_enabled':                                               v(false)
	'payments_enabled':                                                        v(false)
	'rweb_xchat_enabled':                                                      v(false)
	'profile_label_improvements_pcf_label_in_post_enabled':                    v(true)
	'rweb_tipjar_consumption_enabled':                                         v(true)
	'verified_phone_label_enabled':                                            v(false)
	'creator_subscriptions_tweet_preview_api_enabled':                         v(true)
	'responsive_web_graphql_timeline_navigation_enabled':                      v(true)
	'responsive_web_graphql_skip_user_profile_image_extensions_enabled':       v(false)
	'premium_content_api_read_enabled':                                        v(false)
	'communities_web_enable_tweet_community_results_fetch':                    v(true)
	'c9s_tweet_anatomy_moderator_badge_enabled':                               v(true)
	'responsive_web_grok_analyze_button_fetch_trends_enabled':                 v(false)
	'responsive_web_grok_analyze_post_followups_enabled':                      v(true)
	'responsive_web_jetfuel_frame':                                            v(true)
	'responsive_web_grok_share_attachment_enabled':                            v(true)
	'articles_preview_enabled':                                                v(true)
	'responsive_web_edit_tweet_api_enabled':                                   v(true)
	'graphql_is_translatable_rweb_tweet_is_translatable_enabled':              v(true)
	'view_counts_everywhere_api_enabled':                                      v(true)
	'longform_notetweets_consumption_enabled':                                 v(true)
	'responsive_web_twitter_article_tweet_consumption_enabled':                v(true)
	'tweet_awards_web_tipping_enabled':                                        v(false)
	'responsive_web_grok_show_grok_translated_post':                           v(false)
	'responsive_web_grok_analysis_button_from_backend':                        v(true)
	'creator_subscriptions_quote_tweet_preview_enabled':                       v(false)
	'freedom_of_speech_not_reach_fetch_enabled':                               v(true)
	'standardized_nudges_misinfo':                                             v(true)
	'tweet_with_visibility_results_prefer_gql_limited_actions_policy_enabled': v(true)
	'longform_notetweets_rich_text_read_enabled':                              v(true)
	'longform_notetweets_inline_media_enabled':                                v(true)
	'responsive_web_grok_image_annotation_enabled':                            v(true)
	'responsive_web_grok_imagine_annotation_enabled':                          v(true)
	'responsive_web_grok_community_note_auto_translation_is_enabled':          v(false)
	'responsive_web_enhance_cards_enabled':                                    v(false)
})

const article_toggles = dict({
	'withArticleRichContentState': v(true)
	'withArticlePlainText':        v(false)
	'withGrokAnalyze':             v(false)
	'withDisallowedReplyControls': v(false)
})

const timeline_toggles = dict({
	'withArticlePlainText': v(false)
})

// SharedState is what upstream keeps in the class TwitterAPI itself.
@[heap]
struct SharedState {
mut:
	client_transaction ?ClientTransaction
}

const shared_state = &SharedState{}

@[heap]
struct TwitterAPI {
	root    string = 'https://x.com/i/api'
	headers Value
mut:
	extractor     &Twitter
	log           &logging.Logger
	nsfw_warning  bool = true
	ratelimit_amt i64  = 1
	var_date_prev Value
}

fn new_api(mut x Twitter) &TwitterAPI {
	csrf := x.config('csrf')
	mut csrf_token := ''
	if csrf.is_none() || csrf == v('cookies') {
		csrf_token = x.cookies.get_or('ct0', '', x.cookies_domain)
	}
	if csrf_token == '' {
		csrf_token = util.generate_token()
		x.cookies.set('ct0', csrf_token, x.cookies_domain)
	}

	auth_token := x.cookies.get_or('auth_token', '', x.cookies_domain)

	return &TwitterAPI{
		extractor: x.twitter()
		log:       x.log
		headers:   dict({
			'Accept':                    v('*/*')
			'Referer':                   v(x.root + '/')
			'content-type':              v('application/json')
			'x-guest-token':             value.none_
			'x-twitter-auth-type':       if auth_token != '' {
				v('OAuth2Session')
			} else {
				value.none_
			}
			'x-csrf-token':              v(csrf_token)
			'x-twitter-client-language': v('en')
			'x-twitter-active-user':     v('yes')
			'x-client-transaction-id':   value.none_
			'Sec-Fetch-Dest':            v('empty')
			'Sec-Fetch-Mode':            v('cors')
			'Sec-Fetch-Site':            v('same-origin')
			'authorization':             v('Bearer AAAAAAAAAAAAAAAAAAAAANRILgAAAAAAnNwIzUejRCOuH5E6I8xnZz4puTs%3D1Zv7ttfk8LF81IUq16cHjhLTvJu4FA33AGWWjCpTnA')
		})
	}
}

// authenticated tells whether the requests are those of a user, and not of a guest.
fn (a &TwitterAPI) authenticated() bool {
	return a.headers.get('x-twitter-auth-type').truthy()
}

fn (mut a TwitterAPI) tweet_result_by_rest_id(tweet_id string) !Value {
	features := pagination_features.copy()
	features.delete('rweb_video_screen_enabled')
	params := dict({
		'variables':    v(util.json_dumps(dict({
			'tweetId':                v(tweet_id)
			'withCommunity':          v(false)
			'includePromotedContent': v(false)
			'withVoice':              v(false)
		})))
		'features':     v(util.json_dumps(features))
		'fieldToggles': v(util.json_dumps(article_toggles))
	})
	mut tweet := a.call('/graphql/qxWQxcMLiTPcavz9Qy5hwQ/TweetResultByRestId', params)!.at('data',
		'tweetResult', 'result')!
	if tweet.has('tweet') {
		tweet = tweet.at('tweet')!
	}

	if tweet.get('__typename') == v('TweetUnavailable') {
		reason := tweet.get('reason').str()
		if reason in ['NsfwViewerHasNoStatedAge', 'NsfwLoggedOut'] {
			return exception.auth_required([], message: 'NSFW Tweet')
		}
		if reason == 'Protected' {
			return exception.auth_required([], message: 'Protected Tweet')
		}
		return exception.abort("Tweet unavailable ('${reason}')")
	}

	return tweet
}

fn (mut a TwitterAPI) tweet_detail(tweet_id string, emit Emit) ! {
	a.pagination_tweets('/graphql/iFEr5AcP121Og4wx9Yqo3w/TweetDetail', dict({
		'focalTweetId':                           v(tweet_id)
		'referrer':                               v('profile')
		'with_rux_injections':                    v(false)
		//  'rankingMode': v('Relevance')
		'includePromotedContent':                 v(false)
		'withCommunity':                          v(true)
		'withQuickPromoteEligibilityTweetFields': v(false)
		'withBirdwatchNotes':                     v(true)
		'withVoice':                              v(true)
	}), emit,
		path:          ['threaded_conversation_with_injections_v2']
		field_toggles: article_toggles
	)!
}

fn (mut a TwitterAPI) user_tweets(screen_name string, emit Emit) ! {
	a.pagination_tweets('/graphql/E8Wq-_jFSaU7hxVcuOPR9g/UserTweets', dict({
		'userId':                                 a.user_id_by_screen_name(screen_name)!
		'count':                                  a.extractor.config('limit', v(50))
		'includePromotedContent':                 v(false)
		'withQuickPromoteEligibilityTweetFields': v(false)
		'withVoice':                              v(true)
	}), emit,
		field_toggles: timeline_toggles
	)!
}

fn (mut a TwitterAPI) user_tweets_and_replies(screen_name string, emit Emit) ! {
	a.pagination_tweets('/graphql/-O3QOHrVn1aOm_cF5wyTCQ/UserTweetsAndReplies', dict({
		'userId':                 a.user_id_by_screen_name(screen_name)!
		'count':                  a.extractor.config('limit', v(50))
		'includePromotedContent': v(false)
		'withCommunity':          v(true)
		'withVoice':              v(true)
	}), emit,
		field_toggles: timeline_toggles
	)!
}

fn (mut a TwitterAPI) user_highlights(screen_name string, emit Emit) ! {
	a.pagination_tweets('/graphql/gmHw9geMTncZ7jeLLUUNOw/UserHighlightsTweets', dict({
		'userId':                 a.user_id_by_screen_name(screen_name)!
		'count':                  a.extractor.config('limit', v(50))
		'includePromotedContent': v(false)
		'withVoice':              v(true)
	}), emit,
		field_toggles: timeline_toggles
	)!
}

fn (mut a TwitterAPI) user_media(screen_name string, emit Emit) ! {
	a.pagination_tweets('/graphql/jCRhbOzdgOHp6u9H4g2tEg/UserMedia', dict({
		'userId':                 a.user_id_by_screen_name(screen_name)!
		'count':                  a.extractor.config('limit', v(50))
		'includePromotedContent': v(false)
		'withClientEventToken':   v(false)
		'withBirdwatchNotes':     v(false)
		'withVoice':              v(true)
	}), emit,
		field_toggles: timeline_toggles
	)!
}

fn (mut a TwitterAPI) user_likes(screen_name string, emit Emit) ! {
	a.pagination_tweets('/graphql/TGEKkJG_meudeaFcqaxM-Q/Likes', dict({
		'userId':                 a.user_id_by_screen_name(screen_name)!
		'count':                  a.extractor.config('limit', v(50))
		'includePromotedContent': v(false)
		'withClientEventToken':   v(false)
		'withBirdwatchNotes':     v(false)
		'withVoice':              v(true)
	}), emit,
		field_toggles: timeline_toggles
	)!
}

fn (mut a TwitterAPI) user_bookmarks(emit Emit) ! {
	a.pagination_tweets('/graphql/pLtjrO4ubNh996M_Cubwsg/Bookmarks', dict({
		'count':                  a.extractor.config('limit', v(50))
		'includePromotedContent': v(false)
	}), emit,
		path:        ['bookmark_timeline_v2', 'timeline']
		stop_tweets: 128
	)!
}

fn (mut a TwitterAPI) search_timeline(query string, emit Emit) ! {
	results := a.extractor.config('search-results')
	mut product := 'Latest'
	if results.truthy() {
		name := results.as_str('lower')!
		product = text.capitalize(match text.lower(name) {
			'top' { 'Top' }
			'live' { 'Latest' }
			'user' { 'People' }
			'media' { 'Media' }
			'list' { 'Lists' }
			else { name }
		})
	}

	variables := dict({
		'rawQuery':              v(query)
		'count':                 a.extractor.config('search-limit', v(20))
		'querySource':           v('typed_query')
		'product':               v(product)
		'withGrokTranslatedBio': v(false)
	})

	update := match a.extractor.config('search-pagination', v('max_id')).str() {
		'max_id', 'maxid', 'id' {
			UpdateVariables.max_id
		}
		'until', 'date', 'datetime', 'dt' {
			a.var_date_prev = value.none_
			UpdateVariables.date
		}
		else {
			UpdateVariables.cursor
		}
	}

	stop_tweets := a.extractor.config('search-stop')

	a.pagination_tweets('/graphql/4fpceYZ6-YQCx_JSl_Cn_A/SearchTimeline', variables, emit,
		path:             ['search_by_raw_query', 'search_timeline', 'timeline']
		stop_tweets:      if stop_tweets.is_none() || stop_tweets == v('auto') {
			i64(3)
		} else {
			stop_tweets.to_int()!.int()
		}
		update_variables: update
	)!
}

fn (mut a TwitterAPI) community_query(community_id string) !Value {
	return a.call('/graphql/2W09l7nD7ZbxGQHXvfB22w/CommunityQuery', dict({
		'variables': v(util.json_dumps(dict({
			'communityId': v(community_id)
		})))
		'features':  v(util.json_dumps(dict({
			'c9s_list_members_action_api_enabled': v(false)
			'c9s_superc9s_indication_enabled':     v(false)
		})))
	}))!.at('data', 'communityResults', 'result')!
}

fn (mut a TwitterAPI) community_tweets_timeline(community_id string, emit Emit) ! {
	a.pagination_tweets('/graphql/Nyt-88UX4-pPCImZNUl9RQ/CommunityTweetsTimeline', dict({
		'communityId':     v(community_id)
		'count':           a.extractor.config('limit', v(50))
		'displayLocation': v('Community')
		'rankingMode':     v('Recency')
		'withCommunity':   v(true)
	}), emit,
		path: ['communityResults', 'result', 'ranked_community_timeline', 'timeline']
	)!
}

fn (mut a TwitterAPI) community_media_timeline(community_id string, emit Emit) ! {
	a.pagination_tweets('/graphql/ZniZ7AAK_VVu1xtSx1V-gQ/CommunityMediaTimeline', dict({
		'communityId':   v(community_id)
		'count':         a.extractor.config('limit', v(50))
		'withCommunity': v(true)
	}), emit,
		path: ['communityResults', 'result', 'community_media_timeline', 'timeline']
	)!
}

fn (mut a TwitterAPI) communities_main_page_timeline(emit Emit) ! {
	a.pagination_tweets('/graphql/p048a9n3hTPppQyK7FQTFw/CommunitiesMainPageTimeline', dict({
		'count':         a.extractor.config('limit', v(50))
		'withCommunity': v(true)
	}), emit,
		path: ['viewer', 'communities_timeline', 'timeline']
	)!
}

fn (mut a TwitterAPI) home_timeline(emit Emit) ! {
	a.pagination_tweets('/graphql/DXmgQYmIft1oLP6vMkJixw/HomeTimeline', dict({
		'count':                  a.extractor.config('limit', v(50))
		'includePromotedContent': v(false)
		'latestControlAvailable': v(true)
		'withCommunity':          v(true)
	}), emit,
		path: ['home', 'home_timeline_urt']
	)!
}

fn (mut a TwitterAPI) home_latest_timeline(emit Emit) ! {
	a.pagination_tweets('/graphql/SFxmNKWfN9ySJcXG_tjX8g/HomeLatestTimeline', dict({
		'count':                  a.extractor.config('limit', v(50))
		'includePromotedContent': v(false)
		'latestControlAvailable': v(true)
	}), emit,
		path: ['home', 'home_timeline_urt']
	)!
}

fn (mut a TwitterAPI) live_event_timeline(event_id string, emit Emit) ! {
	params := rest_params.copy()
	params.set('timeline_id', 'recap')
	params.set('urt', 'true')
	params.set('get_annotations', 'true')
	a.pagination_rest('/2/live_event/timeline/${event_id}.json', params, emit)!
}

fn (mut a TwitterAPI) live_event(event_id string) !Value {
	params := rest_params.copy()
	params.set('count', '0')
	params.set('urt', 'true')
	return a.call('/1.1/live_event/1/${event_id}/timeline.json', params)!.at('twitter_objects',
		'live_events', event_id)!
}

fn (mut a TwitterAPI) list_latest_tweets_timeline(list_id string, emit Emit) ! {
	a.pagination_tweets('/graphql/06JtmwM8k_1cthpFZITVVA/ListLatestTweetsTimeline', dict({
		'listId': v(list_id)
		'count':  a.extractor.config('limit', v(50))
	}), emit,
		path: ['list', 'tweets_timeline', 'timeline']
	)!
}

fn (mut a TwitterAPI) list_members(list_id string, emit Emit) ! {
	a.pagination_users('/graphql/naea_MSad4pOb-D6_oVv_g/ListMembers', dict({
		'listId': v(list_id)
		'count':  v(100)
	}), ['list', 'members_timeline', 'timeline'], emit)!
}

fn (mut a TwitterAPI) friends_following_list(user_id string) !Value {
	return a.call('/1.1/friends/following/list.json', dict({
		'include_profile_interstitial_type': v('1')
		'include_blocking':                  v('1')
		'include_blocked_by':                v('1')
		'include_followed_by':               v('1')
		'include_want_retweets':             v('1')
		'include_mute_edge':                 v('1')
		'include_can_dm':                    v('1')
		'include_can_media_tag':             v('1')
		'include_ext_is_blue_verified':      v('1')
		'include_ext_verified_type':         v('1')
		'include_ext_profile_image_shape':   v('1')
		'skip_status':                       v('1')
		'cursor':                            v('-1')
		'user_id':                           v(user_id)
		'count':                             v('3')
		'with_total_count':                  v('true')
	}))!
}

fn (mut a TwitterAPI) notifications_devicefollow(emit Emit) ! {
	params := rest_params.copy()
	params.set('count', a.extractor.config('limit', v(50)))
	a.pagination_rest('/2/notifications/device_follow.json', params, emit)!
}

fn (mut a TwitterAPI) user_followers(screen_name string, emit Emit) ! {
	a.users_of('/graphql/i6PPdIMm1MO7CpAqjau7sw/Followers', screen_name, emit)!
}

fn (mut a TwitterAPI) user_followers_verified(screen_name string, emit Emit) ! {
	a.users_of('/graphql/fxEl9kp1Tgolqkq8_Lo3sg/BlueVerifiedFollowers', screen_name, emit)!
}

fn (mut a TwitterAPI) user_following(screen_name string, emit Emit) ! {
	a.users_of('/graphql/SaWqzw0TFAWMx1nXWjXoaQ/Following', screen_name, emit)!
}

fn (mut a TwitterAPI) users_of(endpoint string, screen_name string, emit Emit) ! {
	a.pagination_users(endpoint, dict({
		'userId':                 a.user_id_by_screen_name(screen_name)!
		'count':                  v(100)
		'includePromotedContent': v(false)
		'withGrokTranslatedBio':  v(false)
	}), ['user', 'result', 'timeline', 'timeline'], emit)!
}

fn (mut a TwitterAPI) user_by_rest_id(rest_id string) !Value {
	return a.call('/graphql/8r5oa_2vD0WkhIAOkY4TTA/UserByRestId', dict({
		'variables': v(util.json_dumps(dict({
			'userId': v(rest_id)
		})))
		'features':  v(util.json_dumps(user_features))
	}))!.at('data', 'user', 'result')!
}

fn (mut a TwitterAPI) user_by_screen_name(screen_name string) !Value {
	features := user_features.copy()
	features.set('subscriptions_verification_info_is_identity_verified_enabled', true)
	features.set('subscriptions_verification_info_verified_since_enabled', true)
	return a.call('/graphql/ck5KkZ8t5cOmoLssopN99Q/UserByScreenName', dict({
		'variables':    v(util.json_dumps(dict({
			'screen_name':           v(screen_name)
			'withGrokTranslatedBio': v(false)
		})))
		'features':     v(util.json_dumps(features))
		'fieldToggles': v(util.json_dumps(dict({
			'withAuxiliaryUserLabels': v(true)
		})))
	}))!.at('data', 'user', 'result')!
}

fn (mut a TwitterAPI) user_about_account(screen_name string) !Value {
	return a.call('/graphql/zs_jFPFT78rBpXv9Z3U2YQ/AboutAccountQuery', dict({
		'variables': v(util.json_dumps(dict({
			'screenName': v(screen_name)
		})))
	}))!.at('data', 'user_result_by_screen_name', 'result')!
}

// cached_user is the user with a screen name, or 'id:' and an ID.
fn (mut a TwitterAPI) cached_user(screen_name string) !Value {
	if screen_name.starts_with('id:') {
		rest_id := screen_name[3..]
		return a.extractor.cache('twitter.user_by_rest_id-${rest_id}', fn [mut a, rest_id] () !Value {
			return a.user_by_rest_id(rest_id)!
		})!
	}
	return a.extractor.cache('twitter.user_by_screen_name-${screen_name}', fn [mut a, screen_name] () !Value {
		return a.user_by_screen_name(screen_name)!
	})!
}

fn (mut a TwitterAPI) user_id_by_screen_name(screen_name string) !Value {
	mut user := value.none_
	return a.assign_user_named(screen_name, mut user) or {
		if !is_key_error(err) {
			return err
		}
		if user.get('__typename') == v('UserUnavailable') {
			return exception.raw(.not_found, user.at('message')!.str())
		}
		return exception.not_found('user')
	}
}

fn (mut a TwitterAPI) assign_user_named(screen_name string, mut user Value) !Value {
	user = a.cached_user(screen_name)!
	a.extractor.assign_user(user)!
	return user.at('rest_id')!
}

fn (mut a TwitterAPI) guest_token() !Value {
	a.log.info('Requesting guest token')
	return v(a.call('/1.1/guest/activate.json', value.none_,
		method: 'POST'
		auth:   false
		root:   'https://api.x.com'
	)!.at('guest_token')!.str())
}

fn (mut a TwitterAPI) authenticate_guest() ! {
	guest_token := a.extractor.cache('twitter._guest_token', fn [mut a] () !Value {
		return a.guest_token()!
	},
		exp: 3600
		mem: false
	)!
	if guest_token != a.headers.get('x-guest-token') {
		a.headers.set('x-guest-token', guest_token)
		a.extractor.cookies.set('gt', guest_token.str(), a.extractor.cookies_domain)
	}
}

fn (mut a TwitterAPI) client_transaction() !Value {
	a.log.info('Initializing client transaction keys')

	ct := new_client_transaction(mut a.extractor)!

	// update 'x-csrf-token' header (#7467)
	if csrf_token := a.extractor.cookies.get('ct0', a.extractor.cookies_domain) {
		a.headers.set('x-csrf-token', csrf_token)
	}

	return ct.value()
}

fn (mut a TwitterAPI) transaction_id(url string, method string) ! {
	mut state := unsafe { shared_state }
	ct := state.client_transaction or {
		keys := a.extractor.cache('twitter._client_transaction', fn [mut a] () !Value {
			return a.client_transaction()!
		},
			exp: 10_800
			mem: false
		)!
		client_transaction_of(keys)!
	}
	state.client_transaction = ct
	path := url[url.index_after_('/', 8)..]
	a.headers.set('x-client-transaction-id', ct.generate_transaction_id(method, path))
}

@[params]
struct CallArgs {
	method string = 'GET'
	auth   bool   = true
	root   string // '' for that of the API
}

fn (mut a TwitterAPI) call(endpoint string, params Value, o CallArgs) !Value {
	url := (if o.root == '' { a.root } else { o.root }) + endpoint
	mut x := a.extractor

	for {
		if o.auth {
			if a.authenticated() {
				a.transaction_id(url, o.method)!
			} else {
				a.authenticate_guest()!
			}
		}

		response := x.request(url,
			method:  o.method
			params:  params
			headers: a.headers
			fatal:   .none_
		)!

		// update 'x-csrf-token' header (#1170)
		if csrf_token := response.cookies.get('ct0') {
			a.headers.set('x-csrf-token', csrf_token)
		}

		remaining := v(response.headers.get_or('x-rate-limit-remaining', '6')).to_int()!.int()
		if remaining < 6 && remaining <= random.randrange(1, 6) {
			a.handle_ratelimit(response)!
			continue
		}

		data := response.json() or {
			dict({
				'errors': v([
					dict({
						'message': v(response.text())
					}),
				])
			})
		}

		errors := data.get('errors')
		if !errors.truthy() {
			return data
		}

		mut retry := false
		for e in errors.iter()! {
			msg := e.get('message').or_(v('Unspecified')).str()
			a.log.debug("API error: '${msg}'")

			if msg.contains('this account is temporarily locked') {
				locked := 'Account temporarily locked'
				if x.config('locked') != v('wait') {
					return exception.authorization(locked)
				}
				a.log.warning(locked)
				x.input('Press ENTER to retry.')!
				retry = true
			} else if msg.contains('Could not authenticate you') {
				return exception.abort("'${msg}'")
			} else if text.lower(msg).starts_with('timeout') {
				retry = true
			}
		}

		mut status := response.status
		if retry {
			if a.authenticated() {
				a.log.debug('Retrying API request')
				continue
			}
			// fall through to "Login Required"
			status = 404
		}

		if status < 400 {
			return data
		} else if status in [403, 404] && !a.authenticated() {
			return exception.auth_required(['authenticated cookies'], resource: 'timeline')
		} else if status == 429 {
			a.handle_ratelimit(response)!
			continue
		}

		// error
		reasons := joined_messages(errors) or { errors.str() }
		return exception.abort('${status} ${response.reason} (${reasons})')
	}
	return error('unreachable')
}

fn joined_messages(errors Value) !string {
	mut messages := []string{}
	for e in errors.iter()! {
		message := e.at('message')!
		if !message.is_str() {
			return value.new_error('TypeError', 'expected str instance, ${message.full_type_name()} found')
		}
		messages << message.s
	}
	return messages.join(', ')
}

const rest_cursors = ['cursor-bottom-', 'sq-cursor-bottom']

fn (mut a TwitterAPI) pagination_rest(endpoint string, params Value, emit Emit) ! {
	mut x := a.extractor
	first_cursor := x.init_cursor()
	if first_cursor.truthy() {
		params.set('cursor', first_cursor)
	}
	original_retweets := x.retweets == v('original')

	for {
		data := a.call(endpoint, params)!

		instructions := data.at('timeline', 'instructions')!
		if !instructions.truthy() {
			x.update_cursor(value.none_)
			return
		}

		tweets := data.at('globalObjects', 'tweets')!
		users := data.at('globalObjects', 'users')!
		mut last_id := value.none_
		mut cursor := value.none_
		mut tweet_ids := []Value{}
		mut entries := new_list()

		// process instructions
		for instr in instructions.iter()! {
			if instr.has('addEntries') {
				entries = instr.at('addEntries', 'entries')!
			} else if instr.has('replaceEntry') {
				entry := instr.at('replaceEntry', 'entry')!
				if starts_with_any(entry.at('entryId')!.str(), rest_cursors) {
					cursor = entry.at('content', 'operation', 'cursor', 'value')!
				}
			}
		}

		// collect tweet IDs and cursor value
		for entry in entries.iter()! {
			entry_id := entry.at('entryId')!.str()

			if starts_with_any(entry_id, ['tweet-', 'sq-I-t-']) {
				tweet_ids << entry.at('content', 'item', 'content', 'tweet', 'id')!
			} else if entry_id.starts_with('homeConversation-') {
				tweet_ids << entry.at('content', 'timelineModule', 'metadata',
					'conversationMetadata', 'allTweetIds')!.iter()!.reverse()
			} else if starts_with_any(entry_id, rest_cursors) {
				cursor = entry.at('content', 'operation', 'cursor')!
				if !cursor.get_or('stopOnEmptyResponse', true).truthy() {
					// keep going even if there are no tweets
					last_id = v(true)
				}
				cursor = cursor.at('value')!
			} else if entry_id.starts_with('conversationThread-') {
				for item in entry.at('content', 'timelineModule', 'items')!.iter()! {
					item_id := item.at('entryId')!.str()
					if item_id.starts_with('tweet-') {
						tweet_ids << v(item_id[6..])
					}
				}
			}
		}

		// process tweets
		for tweet_id in tweet_ids {
			last_id = tweet_id
			if !tweets.has(tweet_id.str()) {
				a.log.debug('Skipping ${tweet_id} (deleted)')
				continue
			}
			mut tweet := tweets.at(tweet_id.str())!

			if tweet.has('retweeted_status_id_str') {
				retweet := tweets.get(tweet.at('retweeted_status_id_str')!.str())
				if original_retweets {
					if !retweet.truthy() {
						continue
					}
					retweet.set('retweeted_status_id_str', retweet.at('id_str')!)
					retweet.set('_retweet_id_str', tweet.at('id_str')!)
					tweet = retweet
				} else if retweet.truthy() {
					tweet.set('author', users.at(retweet.at('user_id_str')!.str())!)
					if retweet.has('extended_entities') && !tweet.has('extended_entities') {
						tweet.set('extended_entities', retweet.at('extended_entities')!)
					}
				}
			}
			tweet.set('user', users.at(tweet.at('user_id_str')!.str())!)
			emit(tweet)!

			if tweet.has('quoted_status_id_str') {
				mut quoted := tweets.get(tweet.at('quoted_status_id_str')!.str())
				if quoted.truthy() {
					quoted = quoted.copy()
					quoted.set('author', users.at(quoted.at('user_id_str')!.str())!)
					quoted.set('quoted_by', tweet.at('user', 'screen_name')!)
					quoted.set('quoted_by_id_str', tweet.at('id_str')!)
					emit(quoted)!
				}
			}
		}

		// stop on empty response
		if !cursor.truthy() || (!tweets.truthy() && !last_id.truthy()) {
			x.update_cursor(value.none_)
			return
		}
		params.set('cursor', x.update_cursor(cursor))
	}
}

fn starts_with_any(s string, prefixes []string) bool {
	return prefixes.any(s.starts_with(it))
}

// UpdateVariables tells how to get to the next page.
enum UpdateVariables {
	cursor
	max_id // of the search query
	date   // the same with 'until'
}

@[params]
struct PaginationArgs {
	path             []string = ['user', 'result', 'timeline', 'timeline']
	stop_tweets      i64
	update_variables UpdateVariables
	field_toggles    Value
}

// TweetPage is what pagination_tweets() knows of a response.
struct TweetPage {
mut:
	entries Value
	cursor  Value
	pinned  Value // True while the pinned tweet is still to be found, and then its entry
	tweet   Value // the last one; True if the site wants to be asked for more
}

fn (mut a TwitterAPI) pagination_tweets(endpoint string, variables Value, emit Emit, o PaginationArgs) ! {
	mut x := a.extractor
	original_retweets := x.retweets == v('original')
	mut page := TweetPage{
		pinned: if x.pinned { v(true) } else { value.none_ }
	}
	mut stop_tweets := o.stop_tweets
	mut api_retries := ?i64(none)
	mut api_tries := i64(1)

	mut count := variables.get('count')
	if count.is_list() {
		count = count.copy()
		count.reverse()
		a.log.debug("Using 'count: ${count.idx(-1)!}'")
		variables.set('count', count.pop_idx(-1)!)
	} else {
		count = value.none_
	}

	params := dict({
		'variables': value.none_
	})
	first_cursor := x.init_cursor()
	if first_cursor.truthy() {
		variables.set('cursor', first_cursor)
	}
	params.set('features', util.json_dumps(pagination_features))
	if o.field_toggles.truthy() {
		params.set('fieldToggles', util.json_dumps(o.field_toggles))
	}

	for {
		params.set('variables', util.json_dumps(variables))
		data := a.call(endpoint, params)!

		page.read_instructions(data, o.path) or {
			if value.error_name(err) !in ['KeyError', 'IndexError'] {
				return err
			}
			x.log.debug(data.str())

			errors := data.get('errors')
			if errors.truthy() {
				retries := api_retries or {
					n := x.config('retries-api', v(9)).to_int()!.int()
					if n < 0 { i64(max_i64) } else { n }
				}
				api_retries = retries

				mut messages := []string{}
				mut srv := false
				for e in errors.iter()! {
					messages << "- '${e.get('message').or_(e.get('name'))}'"
					if e.get('source') == v('Server') {
						srv = true
					}
				}

				total := if retries == max_i64 { 'inf' } else { (retries + 1).str() }
				a.log.warning('API errors (${api_tries}/${total}):\n${messages.join('\n')}')
				if srv && api_tries <= retries {
					api_tries++
					continue
				}
			}

			if x.user_obj.truthy() {
				user := x.user_obj.at('legacy')!
				if user.get('blocked_by').truthy() {
					if a.authenticated() && x.config('logout').truthy() {
						x.cookies_file = ''
						x.cookies.delete('auth_token')
						a.headers.set('x-twitter-auth-type', value.none_)
						x.log.info('Retrying API request as guest')
						continue
					}
					return exception.authorization('${user.at('screen_name')!} blocked your account')
				} else if user.get('protected').truthy() {
					return exception.authorization("${user.at('screen_name')!}'s Tweets are protected")
				}
			}

			return exception.abort('Unable to retrieve Tweets from this timeline')
		}
		if page.entries.is_none() {
			if !page.cursor.truthy() {
				x.update_cursor(value.none_)
				return
			}
			page.entries = new_list()
		}

		mut tweets := []Value{}
		page.tweet = value.none_
		mut last_tweet := value.none_
		mut checked := false
		mut retry := false
		api_tries = 1

		if page.pinned.is_dict() {
			page.pinned.set('pinned', true)
			tweets << page.pinned
			page.pinned = value.none_
		}

		page.read_entries(mut tweets)!

		if !page.pinned.is_none() {
			if !x.user_obj.is_none() {
				pinned := x.user_obj.at('legacy')!.get('pinned_tweet_ids_str')
				if pinned.truthy() {
					move_pinned(mut tweets, '-tweet-${pinned.idx(0)!}')!
				}
			}
			page.pinned = value.none_
		}

		for entry in tweets {
			found := a.read_tweet(entry, mut page) or {
				if !is_key_error(err) {
					return err
				}
				x.log.debug('Skipping ${tweet_id_of(entry)} (deleted)')
				continue
			}
			if !found {
				continue
			}

			if !checked {
				page.tweet.at('core', 'user_results', 'result') or {
					if !is_key_error(err) {
						return err
					}
					a.log.warning("Received Tweet results without 'core' data ... Retrying")
					retry = true
					break
				}
				checked = true
			}

			legacy := page.tweet.at('legacy')!
			if legacy.has('retweeted_status_result') {
				page.tweet = with_retweet(page.tweet, legacy, original_retweets) or {
					x.log.debug('${page.tweet.get('rest_id')}:  ${exception.name(err)}: ${err.msg()}')
					continue
				}
			}

			emit(page.tweet)!

			if page.tweet.has('quoted_status_result') {
				quoted := quoted_tweet(page.tweet, entry) or {
					if !is_key_error(err) {
						return err
					}
					x.log.debug('Skipping quote of ${page.tweet.get('rest_id')} (deleted)')
					continue
				}
				emit(quoted)!
			}
		}

		if retry {
			continue
		} else if page.tweet.truthy() {
			stop_tweets = o.stop_tweets
			last_tweet = page.tweet
		} else if stop_tweets <= 0 {
			if !count.truthy() {
				x.update_cursor(value.none_)
				return
			}
			a.log.debug("Switching to 'count: ${count.idx(-1)!}'")
			variables.set('count', count.pop_idx(-1)!)
			continue
		} else {
			a.log.debug('No Tweet results (${o.stop_tweets - stop_tweets + 1}/${o.stop_tweets})')
			stop_tweets--
		}

		if !page.cursor.truthy() || page.cursor == variables.get('cursor') {
			a.log.debug('No continuation cursor')
			x.update_cursor(value.none_)
			return
		}

		match o.update_variables {
			.cursor { variables.set('cursor', x.update_cursor(page.cursor)) }
			.max_id { a.update_variables_search_maxid(variables, page.cursor, last_tweet) }
			.date { a.update_variables_search_date(variables, page.cursor, last_tweet) }
		}
	}
}

fn instructions_of(data Value, path []string) !Value {
	return data.at(...path)!.at('instructions')!
}

// read_instructions gets the entries, None if there are none, and the cursor of a timeline.
fn (mut p TweetPage) read_instructions(data Value, path []string) ! {
	instructions := instructions_of(data.at('data')!, path)!

	p.cursor = value.none_
	p.entries = value.none_
	for instr in instructions.iter()! {
		match instr.get('type').str() {
			'TimelineAddEntries' {
				if p.entries.truthy() {
					p.entries.extend(instr.at('entries')!)
				} else {
					p.entries = instr.at('entries')!
				}
			}
			'TimelineAddToModule' {
				p.entries = instr.at('moduleItems')!
			}
			'TimelinePinEntry' {
				if !p.pinned.is_none() {
					p.pinned = instr.at('entry')!
				}
			}
			'TimelineReplaceEntry' {
				entry := instr.at('entry')!
				if entry.at('entryId')!.str().starts_with('cursor-bottom-') {
					p.cursor = entry.at('content', 'value')!
				}
			}
			else {}
		}
	}
}

// read_entries collects the entries of tweets, and the cursor.
fn (mut p TweetPage) read_entries(mut tweets []Value) ! {
	for entry in p.entries.iter()! {
		entry_id := entry.at('entryId')!.str()

		if entry_id.starts_with('tweet-') {
			tweets << entry
		} else if starts_with_any(entry_id, ['profile-grid-', 'search-grid-', 'communities-grid-']) {
			if entry.has('content') {
				tweets << entry.at('content', 'items')!.iter()!
			} else {
				tweets << entry
			}
		} else if starts_with_any(entry_id, ['homeConversation-', 'profile-conversation-',
			'conversationthread-'])
		{
			tweets << entry.at('content', 'items')!.iter()!
		} else if entry_id.starts_with('tombstone-') {
			item := entry.at('content', 'itemContent')!
			item.set('tweet_results', dict({
				'result': dict({
					'tombstone': item.at('tombstoneInfo')!
				})
			}))
			tweets << entry
		} else if entry_id.starts_with('cursor-bottom-') {
			p.cursor = entry.at('content')!
			if p.cursor.has('itemContent') {
				p.cursor = p.cursor.at('itemContent')!
			}
			if !p.cursor.get_or('stopOnEmptyResponse', true).truthy() {
				// keep going even if there are no tweets
				p.tweet = v(true)
			}
			p.cursor = p.cursor.get('value')
		}
	}
}

// move_pinned marks the pinned tweet, and moves it to the front.
fn move_pinned(mut tweets []Value, suffix string) ! {
	mut index := -1
	for i, entry in tweets {
		if entry.at('entryId')!.str().ends_with(suffix) {
			index = i
			break
		}
	}
	if index < 0 {
		return
	}
	entry := tweets[index]
	mark_pinned(entry) or { return }
	tweets.delete(index)
	tweets.prepend(entry)
}

fn mark_pinned(entry Value) ! {
	mut pinned_tweet := item_content(entry)!.at('tweet_results', 'result')!
	if pinned_tweet.has('tweet') {
		pinned_tweet = pinned_tweet.at('tweet')!
	}
	pinned_tweet.set('pinned', true)
}

fn item_content(entry Value) !Value {
	content := entry.get('content')
	return (if content.truthy() { content } else { entry.at('item')! }).at('itemContent')!
}

fn tweet_id_of(entry Value) string {
	return entry.get('entryId').or_(v('')).str().all_after_last('-')
}

// read_tweet takes the tweet out of an entry, and returns false when it is to be skipped.
fn (mut a TwitterAPI) read_tweet(entry Value, mut page TweetPage) !bool {
	item := item_content(entry)!
	if item.has('promotedMetadata') && !a.extractor.ads {
		a.extractor.log.debug('Skipping ${tweet_id_of(entry)} (ad)')
		return false
	}

	page.tweet = item.at('tweet_results', 'result')!
	if page.tweet.has('tombstone') {
		a.process_tombstone(entry, page.tweet.at('tombstone')!)!
		page.tweet = value.none_
		return false
	}

	if page.tweet.has('tweet') {
		page.tweet = page.tweet.at('tweet')!
	}
	page.tweet.at('legacy')!
	page.tweet.set('sortIndex', entry.get('sortIndex'))
	return true
}

// with_retweet gives a retweet the data of its original tweet, or returns that one.
fn with_retweet(tweet Value, legacy Value, original bool) !Value {
	mut retweet := legacy.at('retweeted_status_result', 'result')!
	if retweet.has('tweet') {
		retweet = retweet.at('tweet')!
	}
	if original {
		rest_id := retweet.at('rest_id')!
		retweet.at('legacy')!.set('retweeted_status_id_str', rest_id)
		retweet.set('_retweet_id_str', tweet.at('rest_id')!)
		return retweet
	}

	legacy.set('retweeted_status_id_str', retweet.at('rest_id')!)
	tweet.set('author', retweet.at('core', 'user_results', 'result')!)

	rtlegacy := retweet.at('legacy')!

	if retweet.has('note_tweet') {
		tweet.set('note_tweet', retweet.at('note_tweet')!)
	}

	if rtlegacy.has('extended_entities') && !legacy.has('extended_entities') {
		legacy.set('extended_entities', rtlegacy.at('extended_entities')!)
	}

	if rtlegacy.has('withheld_scope') && !legacy.has('withheld_scope') {
		legacy.set('withheld_scope', rtlegacy.at('withheld_scope')!)
	}

	legacy.set('full_text', rtlegacy.at('full_text')!)
	return tweet
}

fn quoted_tweet(tweet Value, entry Value) !Value {
	quoted := tweet.at('quoted_status_result', 'result')!
	legacy := quoted.at('legacy')!
	legacy.set('quoted_by', tweet.at('core', 'user_results', 'result', 'core', 'screen_name')!)
	legacy.set('quoted_by_id_str', tweet.at('rest_id')!)
	quoted.set('sortIndex', entry.get('sortIndex'))
	return quoted
}

fn (mut a TwitterAPI) pagination_users(endpoint string, variables Value, path []string, emit Emit) ! {
	mut x := a.extractor
	first_cursor := x.init_cursor()
	if first_cursor.truthy() {
		variables.set('cursor', first_cursor)
	}
	params := dict({
		'variables': value.none_
		'features':  v(util.json_dumps(pagination_features))
	})

	for {
		mut cursor := value.none_
		mut last := value.none_
		params.set('variables', util.json_dumps(variables))
		data := a.call(endpoint, params)!.at('data')!

		instructions := instructions_of(data, path) or {
			if !is_key_error(err) {
				return err
			}
			x.update_cursor(value.none_)
			return
		}

		for instr in instructions.iter()! {
			if instr.at('type')! == v('TimelineAddEntries') {
				for entry in instr.at('entries')!.iter()! {
					last = entry
					entry_id := entry.at('entryId')!.str()
					if entry_id.starts_with('user-') {
						user := entry.at('content', 'itemContent', 'user_results', 'result') or {
							if !is_key_error(err) {
								return err
							}
							continue
						}
						if user.has('rest_id') {
							emit(user)!
						}
					} else if entry_id.starts_with('cursor-bottom-') {
						cursor = entry.at('content', 'value')!
					}
				}
			}
		}

		if !cursor.truthy() || starts_with_any(cursor.str(), ['-1|', '0|']) || !last.truthy() {
			x.update_cursor(value.none_)
			return
		}
		variables.set('cursor', x.update_cursor(cursor))
	}
}

fn (mut a TwitterAPI) handle_ratelimit(response &http.Response) ! {
	rl := a.extractor.config('ratelimit')
	if rl == v('abort') {
		return exception.abort('Rate limit exceeded')
	}

	mut until := v(response.headers.get_or('x-rate-limit-reset', ''))
	mut seconds := if until.truthy() { 0.0 } else { 60.0 }

	if rl.is_str() && rl.s.contains(':') {
		kind, _, num := text.partition(rl.s, ':')
		if kind == 'abort' {
			amt := a.ratelimit_amt
			max := text.parse_int(num)
			msg := 'Rate limit exceeded (${amt}/${max})'
			if amt >= max {
				return exception.abort(msg)
			}
			a.log.warning(msg)
			a.ratelimit_amt = amt + 1
		} else if kind == 'wait' {
			until = value.none_
			seconds = text.parse_float(num)
			if seconds == 0 {
				seconds = 60.0
			}
		} else {
			a.log.warning("Unsupported 'ratelimit' setting '${kind}'")
		}
	}

	a.extractor.wait(until: until, seconds: seconds)!
}

fn (mut a TwitterAPI) process_tombstone(entry Value, tombstone Value) ! {
	rich_text := tombstone.get('richText')
	txt := (if rich_text.truthy() { rich_text } else { tombstone.at('text')! }).at('text')!.str()
	tweet_id := entry.at('entryId')!.str().all_after_last('-')

	if txt.starts_with('Age-restricted') {
		if a.nsfw_warning {
			a.nsfw_warning = false
			a.log.warning('"${txt}"')
		}
	}

	a.log.debug("Skipping ${tweet_id} ('${txt}')")
}

fn (mut a TwitterAPI) update_variables_search_maxid(variables Value, cursor Value, tweet Value) {
	a.search_before_id(variables, tweet) or {
		a.log.debug("Failed to update 'max_id' search query (${exception.name(err)}: ${err.msg()}). Falling back to 'cursor' pagination")
		variables.set('cursor', a.extractor.update_cursor(cursor))
	}
}

fn (mut a TwitterAPI) search_before_id(variables Value, tweet Value) ! {
	tweet_id := id_str_of(tweet)!
	max_id := 'max_id:${tweet_id.to_int()!.int() - 1}'
	update_query(variables, r'\bmax_id:\d+', max_id)!
	a.update_cursor_prefix(tweet_id)
	variables.set('cursor', value.none_)
}

fn (mut a TwitterAPI) update_variables_search_date(variables Value, cursor Value, tweet Value) {
	a.search_before_date(variables, cursor, tweet) or {
		a.log.debug("Failed to update 'until' search query (${exception.name(err)}: ${err.msg()}). Falling back to 'cursor' pagination")
		variables.set('cursor', a.extractor.update_cursor(cursor))
	}
}

fn (mut a TwitterAPI) search_before_date(variables Value, cursor Value, tweet Value) ! {
	tweet_id := id_str_of(tweet)!
	date := tweetid_to_datetime(tweet_id.to_int()!.int())

	if v(date) == a.var_date_prev {
		variables.set('cursor', a.extractor.update_cursor(cursor))
		return
	}

	dstr := 'until:${date.year:04}-${date.month:02}-${date.day:02}'
	update_query(variables, r'\buntil:\d{4}-\d{2}-\d{2}', dstr)!
	a.update_cursor_prefix(tweet_id)
	variables.set('cursor', value.none_)
	a.var_date_prev = v(date)
}

fn id_str_of(tweet Value) !Value {
	id_str := tweet.get('id_str')
	return if id_str.truthy() { id_str } else { tweet.at('legacy', 'id_str')! }
}

// update_query replaces a term of the search query, or adds it.
fn update_query(variables Value, pattern string, term string) ! {
	old := variables.at('rawQuery')!.str()
	query, n := re.re(pattern).subn(term, old)
	variables.set('rawQuery', if n > 0 { query } else { '${old} ${term}' })
}

fn (mut a TwitterAPI) update_cursor_prefix(tweet_id Value) {
	prefix := a.extractor.cursor_prefix
	if prefix != '' {
		a.extractor.cursor_prefix = '${prefix.all_before('_')}_${tweet_id}/'
	}
}

fn tweetid_to_datetime(tweet_id i64) value.DateTime {
	return dt.parse_ts(f64((tweet_id >> 22) + 1_288_834_974_657) / 1000)
}
