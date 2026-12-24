module http

import gallery_dl.value

pub enum ErrorKind {
	request // any other RequestException
	connection
	proxy
	ssl
	timeout // to connect or to read, see is_connection_error()
	chunked_encoding
	content_decoding
	too_many_redirects
	missing_schema
	invalid_schema
	invalid_url
	invalid_proxy_url
	invalid_header
	stream_consumed
}

// HttpError is a RequestException of requests.
pub struct HttpError {
	Error
pub:
	kind    ErrorKind
	name    string // the class in requests, such as ConnectionError
	message string // str(exc)
	// The class and the last argument of `exc.args[0].reason`, the error of urllib3 that made the
	// request fail. Both are empty when the exception has none.
	cause  string
	reason string
}

pub fn (e &HttpError) msg() string {
	return e.message
}

// is_request_error tells if `except requests.exceptions.RequestException` would catch an error.
pub fn is_request_error(err IError) bool {
	return err is HttpError
}

// is_connection_error tells if `except requests.exceptions.ConnectionError` would catch this.
pub fn (e &HttpError) is_connection_error() bool {
	return e.kind in [.connection, .proxy, .ssl] || e.name == 'ConnectTimeout'
}

// is_timeout tells if `except requests.exceptions.Timeout` would catch this.
pub fn (e &HttpError) is_timeout() bool {
	return e.kind == .timeout
}

fn new_error(kind ErrorKind, message string) IError {
	return &HttpError{
		kind:    kind
		name:    match kind {
			.request { 'RequestException' }
			.connection { 'ConnectionError' }
			.proxy { 'ProxyError' }
			.ssl { 'SSLError' }
			.timeout { 'ReadTimeout' }
			.chunked_encoding { 'ChunkedEncodingError' }
			.content_decoding { 'ContentDecodingError' }
			.too_many_redirects { 'TooManyRedirects' }
			.missing_schema { 'MissingSchema' }
			.invalid_schema { 'InvalidSchema' }
			.invalid_url { 'InvalidURL' }
			.invalid_proxy_url { 'InvalidProxyURL' }
			.invalid_header { 'InvalidHeader' }
			.stream_consumed { 'StreamConsumedError' }
		}
		message: message
	}
}

// NetKind tells what becomes of an error of the layers below requests.
enum NetKind {
	os        // OSError and the exceptions of http.client
	timed_out // socket.timeout
	// These have no response, and are the reason of urllib3's MaxRetryError.
	name_resolution
	new_connection
	connect_timeout
	ssl
	proxy
	// These break off a response.
	protocol
	decode
}

// NetError is an exception of Python's library, urllib3 or zlib.
struct NetError {
	Error
	kind    NetKind
	message string // its last argument, as a string
	repr    string
}

fn (e &NetError) msg() string {
	return e.message
}

fn net_error(kind NetKind, message string, repr string) IError {
	return &NetError{
		kind:    kind
		message: message
		repr:    repr
	}
}

// http_exception is an exception of http.client with one argument.
fn http_exception(name string, message string) IError {
	return net_error(.os, message, '${name}(${value.str_repr(message)})')
}

fn value_error(message string) IError {
	return value.new_error('ValueError', message)
}

fn py_error(name string, message string) IError {
	return value.new_error(name, message)
}
