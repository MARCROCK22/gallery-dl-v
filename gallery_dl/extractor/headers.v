module extractor

// The headers that browsers send. '{}' is the platform; a header without a value is not sent, and
// keeps its place in the order.
const headers_firefox_153 = [
	['User-Agent', 'Mozilla/5.0 ({}; rv:153.0) Gecko/20100101 Firefox/153.0'],
	['Accept', 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8'],
	['Accept-Language', 'en-US,en;q=0.9'],
	['Accept-Encoding', ''],
	['Referer', ''],
	['Content-Type', ''],
	['Content-Length', ''],
	['Origin', ''],
	['Alt-Used', ''],
	['Connection', 'keep-alive'],
	['Cookie', ''],
	['Upgrade-Insecure-Requests', '1'],
	['Sec-Fetch-Dest', 'document'],
	['Sec-Fetch-Mode', 'navigate'],
	['Sec-Fetch-Site', 'same-site'],
	['Priority', 'u=0, i'],
	['TE', 'trailers'],
]

const headers_firefox_140 = [
	['User-Agent', 'Mozilla/5.0 ({}; rv:140.0) Gecko/20100101 Firefox/140.0'],
	['Accept', 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8'],
	['Accept-Language', 'en-US,en;q=0.5'],
	['Accept-Encoding', ''],
	['Connection', 'keep-alive'],
	['Content-Type', ''],
	['Content-Length', ''],
	['Referer', ''],
	['Origin', ''],
	['Cookie', ''],
	['Sec-Fetch-Dest', 'empty'],
	['Sec-Fetch-Mode', 'cors'],
	['Sec-Fetch-Site', 'same-origin'],
	['TE', 'trailers'],
]

const headers_firefox_128 = [
	['User-Agent', 'Mozilla/5.0 ({}; rv:128.0) Gecko/20100101 Firefox/128.0'],
	['Accept',
		'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,image/png,image/svg+xml,*/*;q=0.8'],
	['Accept-Language', 'en-US,en;q=0.5'],
	['Accept-Encoding', ''],
	['Referer', ''],
	['Connection', 'keep-alive'],
	['Upgrade-Insecure-Requests', '1'],
	['Cookie', ''],
	['Sec-Fetch-Dest', 'empty'],
	['Sec-Fetch-Mode', 'no-cors'],
	['Sec-Fetch-Site', 'same-origin'],
	['TE', 'trailers'],
]

const headers_chromium_150 = [
	['Connection', 'keep-alive'],
	['sec-ch-ua', '"Not;A=Brand";v="8", "Chromium";v="150"'],
	['sec-ch-ua-mobile', '?0'],
	['sec-ch-ua-platform', '"Windows"'],
	['Upgrade-Insecure-Requests', '1'],
	['User-Agent',
		'Mozilla/5.0 ({}) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/150.0.0.0 Safari/537.36'],
	['Accept',
		'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,image/apng,*/*;q=0.8,application/signed-exchange;v=b3;q=0.7'],
	['Sec-Fetch-Site', 'none'],
	['Sec-Fetch-Mode', 'navigate'],
	['Sec-Fetch-Dest', 'document'],
	['Accept-Encoding', ''],
	['Accept-Language', 'en-US,en;q=0.9'],
]

const headers_chromium_138 = [
	['Connection', 'keep-alive'],
	['sec-ch-ua', '"Not)A;Brand";v="8", "Chromium";v="138"'],
	['sec-ch-ua-mobile', '?0'],
	['sec-ch-ua-platform', '"Linux"'],
	['Upgrade-Insecure-Requests', '1'],
	['User-Agent',
		'Mozilla/5.0 ({}) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/138.0.0.0 Safari/537.36'],
	['Accept',
		'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,image/apng,*/*;q=0.8,application/signed-exchange;v=b3;q=0.7'],
	['Referer', ''],
	['Sec-Fetch-Site', 'same-origin'],
	['Sec-Fetch-Mode', 'no-cors'],
	['Sec-Fetch-Dest', 'empty'],
	['Accept-Encoding', ''],
	['Accept-Language', 'en-US,en;q=0.9'],
]

const headers_chromium_111 = [
	['Connection', 'keep-alive'],
	['Upgrade-Insecure-Requests', '1'],
	['User-Agent',
		'Mozilla/5.0 ({}) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/111.0.0.0 Safari/537.36'],
	['Accept',
		'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,image/apng,*/*;q=0.8,application/signed-exchange;v=b3;q=0.7'],
	['Referer', ''],
	['Sec-Fetch-Site', 'same-origin'],
	['Sec-Fetch-Mode', 'no-cors'],
	['Sec-Fetch-Dest', 'empty'],
	['Accept-Encoding', ''],
	['Accept-Language', 'en-US,en;q=0.9'],
	['cookie', ''],
	['content-length', ''],
]

const header_presets = {
	'firefox':     headers_firefox_153
	'firefox/153': headers_firefox_153
	'firefox/140': headers_firefox_140
	'firefox/128': headers_firefox_128
	'chrome':      headers_chromium_150
	'chrome/150':  headers_chromium_150
	'chrome/138':  headers_chromium_138
	'chrome/111':  headers_chromium_111
}

const ciphers_firefox_153 = [
	'TLS_AES_128_GCM_SHA256',
	'TLS_CHACHA20_POLY1305_SHA256',
	'TLS_AES_256_GCM_SHA384',
	'ECDHE-ECDSA-AES128-GCM-SHA256',
	'ECDHE-RSA-AES128-GCM-SHA256',
	'ECDHE-ECDSA-CHACHA20-POLY1305',
	'ECDHE-RSA-CHACHA20-POLY1305',
	'ECDHE-ECDSA-AES256-GCM-SHA384',
	'ECDHE-RSA-AES256-GCM-SHA384',
	'ECDHE-ECDSA-AES256-SHA',
	'ECDHE-RSA-AES128-SHA',
	'ECDHE-RSA-AES256-SHA',
	'AES128-GCM-SHA256',
	'AES256-GCM-SHA384',
	'AES128-SHA',
	'AES256-SHA',
].join(':')

const ciphers_firefox_140 = [
	'TLS_AES_128_GCM_SHA256',
	'TLS_CHACHA20_POLY1305_SHA256',
	'TLS_AES_256_GCM_SHA384',
	'ECDHE-ECDSA-AES128-GCM-SHA256',
	'ECDHE-RSA-AES128-GCM-SHA256',
	'ECDHE-ECDSA-CHACHA20-POLY1305',
	'ECDHE-RSA-CHACHA20-POLY1305',
	'ECDHE-ECDSA-AES256-GCM-SHA384',
	'ECDHE-RSA-AES256-GCM-SHA384',
	'ECDHE-ECDSA-AES256-SHA',
	'ECDHE-ECDSA-AES128-SHA',
	'ECDHE-RSA-AES128-SHA',
	'ECDHE-RSA-AES256-SHA',
	'AES128-GCM-SHA256',
	'AES256-GCM-SHA384',
	'AES128-SHA',
	'AES256-SHA',
].join(':')

const ciphers_chromium = [
	'TLS_AES_128_GCM_SHA256',
	'TLS_AES_256_GCM_SHA384',
	'TLS_CHACHA20_POLY1305_SHA256',
	'ECDHE-ECDSA-AES128-GCM-SHA256',
	'ECDHE-RSA-AES128-GCM-SHA256',
	'ECDHE-ECDSA-AES256-GCM-SHA384',
	'ECDHE-RSA-AES256-GCM-SHA384',
	'ECDHE-ECDSA-CHACHA20-POLY1305',
	'ECDHE-RSA-CHACHA20-POLY1305',
	'ECDHE-RSA-AES128-SHA',
	'ECDHE-RSA-AES256-SHA',
	'AES128-GCM-SHA256',
	'AES256-GCM-SHA384',
	'AES128-SHA',
	'AES256-SHA',
].join(':')

const cipher_presets = {
	'firefox':     ciphers_firefox_153
	'firefox/153': ciphers_firefox_153
	'firefox/140': ciphers_firefox_140
	'firefox/128': ciphers_firefox_140
	'chrome':      ciphers_chromium
	'chrome/150':  ciphers_chromium
	'chrome/138':  ciphers_chromium
	'chrome/111':  ciphers_chromium
}
