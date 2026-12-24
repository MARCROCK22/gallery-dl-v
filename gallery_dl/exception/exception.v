// Copyright 2015-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Errors used by gallery-dl
//
// Upstream's classes are the kinds of one type here, and `Kind.is_a` knows their hierarchy:
//
// gallery_dl
//  ├── extraction
//  │    ├── http
//  │    │    └── challenge
//  │    ├── authorization
//  │    │    └── auth_required
//  │    ├── authentication
//  │    ├── not_found
//  │    └── abort (also a control)
//  ├── input
//  │    ├── format
//  │    │    ├── filename_format
//  │    │    └── directory_format
//  │    ├── filter
//  │    ├── input_file
//  │    └── no_extractor
//  └── control
//       ├── stop
//       ├── abort
//       ├── terminate
//       ├── restart
//       └── stop_download
module exception

import gallery_dl.http
import gallery_dl.value

pub enum Kind {
	gallery_dl
	extraction
	http
	challenge
	authorization
	auth_required
	authentication
	not_found
	input
	format
	filename_format
	directory_format
	filter
	input_file
	no_extractor
	control
	stop
	abort
	terminate
	restart
	stop_download
}

// class_name is the name of upstream's class.
pub fn (k Kind) class_name() string {
	return match k {
		.gallery_dl { 'GalleryDLException' }
		.extraction { 'ExtractionError' }
		.http { 'HttpError' }
		.challenge { 'ChallengeError' }
		.authorization { 'AuthorizationError' }
		.auth_required { 'AuthRequired' }
		.authentication { 'AuthenticationError' }
		.not_found { 'NotFoundError' }
		.input { 'InputError' }
		.format { 'FormatError' }
		.filename_format { 'FilenameFormatError' }
		.directory_format { 'DirectoryFormatError' }
		.filter { 'FilterError' }
		.input_file { 'InputFileError' }
		.no_extractor { 'NoExtractorError' }
		.control { 'ControlException' }
		.stop { 'StopExtraction' }
		.abort { 'AbortExtraction' }
		.terminate { 'TerminateExtraction' }
		.restart { 'RestartExtraction' }
		.stop_download { 'StopDownload' }
	}
}

// kind_of is the kind that upstream's class of this name is.
pub fn kind_of(class_name string) ?Kind {
	$for kind in Kind.values {
		if kind.value.class_name() == class_name {
			return kind.value
		}
	}
	return none
}

fn (k Kind) parent() Kind {
	return match k {
		.http, .authorization, .authentication, .not_found, .abort { .extraction }
		.challenge { .http }
		.auth_required { .authorization }
		.format, .filter, .input_file, .no_extractor { .input }
		.filename_format, .directory_format { .format }
		.stop, .terminate, .restart, .stop_download { .control }
		else { .gallery_dl }
	}
}

// is_a tells whether `except other` catches an exception of the kind.
pub fn (k Kind) is_a(other Kind) bool {
	if k == .abort && other == .control {
		return true
	}
	mut cur := k
	for cur != other {
		if cur == .gallery_dl {
			return false
		}
		cur = cur.parent()
	}
	return true
}

// code is the exit status that the kind of error adds to.
pub fn (k Kind) code() int {
	return match true {
		k.is_a(.challenge) { 8 }
		k.is_a(.authorization), k.is_a(.authentication) { 16 }
		k.is_a(.extraction) { 4 }
		k.is_a(.input) { 32 }
		k.is_a(.control) { 0 }
		else { 1 }
	}
}

// default is the message of an error that is made without one.
fn (k Kind) default() string {
	return match k {
		.http { 'HTTP request failed' }
		.authentication { 'Invalid login credentials' }
		.authorization { 'Insufficient privileges to access this resource' }
		.auth_required { 'Account credentials required' }
		.not_found { 'resource (gallery/image)' }
		.abort { 'None' } // there is no default, and what gets logged is Python's None
		else { '' }
	}
}

fn (k Kind) msgfmt() string {
	return match k {
		.not_found { 'Requested {} could not be found' }
		.filename_format { 'Applying filename format string failed ({})' }
		.directory_format { 'Applying directory format string failed ({})' }
		.filter { 'Evaluating filter expression failed ({})' }
		else { '' }
	}
}

// GalleryDLError is every exception of gallery-dl.
pub struct GalleryDLError {
pub:
	kind    Kind
	message string
	// of kind stop
	target string // '' for the extractor itself
	depth  int = 1
	// of kind http; nil and 0 when there was no response
	response &http.Response = unsafe { nil }
	status   int
}

pub fn (e &GalleryDLError) msg() string {
	return e.message
}

pub fn (e &GalleryDLError) code() int {
	return e.kind.code()
}

// message puts a message together: the default one for '', and in the format of the kind.
fn message(kind Kind, text string) string {
	msg := if text == '' { kind.default() } else { text }
	format := kind.msgfmt()
	return if format == '' { msg } else { format.replace_once('{}', msg) }
}

// new makes an error: `return exception.new(.input, 'Unsupported URL')`.
pub fn new(kind Kind, text string) IError {
	return &GalleryDLError{
		kind:    kind
		message: message(kind, text)
	}
}

// from makes an error out of another one.
pub fn from(kind Kind, err IError) IError {
	return new(kind, '${name(err)}: ${err.msg()}')
}

// raw makes an error whose message is not put into the format of its kind.
pub fn raw(kind Kind, text string) IError {
	return &GalleryDLError{
		kind:    kind
		message: if text == '' { kind.default() } else { text }
	}
}

// extraction is ExtractionError(message).
pub fn extraction(text string) IError {
	return new(.extraction, text)
}

// not_found is NotFoundError(resource): `return exception.not_found('gallery')`.
pub fn not_found(resource string) IError {
	return new(.not_found, resource)
}

// http_error is HttpError(message, response).
pub fn http_error(text string, response &http.Response) IError {
	return http_kind(.http, text, response)
}

// challenge is ChallengeError(challenge, response).
pub fn challenge(name string, response &http.Response) IError {
	return http_kind(.challenge, "${name} (${response.status} ${response.reason}) for '${response.url}'",
		response)
}

fn http_kind(kind Kind, text string, response &http.Response) IError {
	if isnil(response) {
		return new(kind, text)
	}
	return &GalleryDLError{
		kind:     kind
		message:  if text == '' {
			"'${response.status} ${response.reason}' for '${response.url}'"
		} else {
			text
		}
		response: response
		status:   response.status
	}
}

// authentication is AuthenticationError(message).
pub fn authentication(text ...string) IError {
	return new(.authentication, text[0] or { '' })
}

// authorization is AuthorizationError(message).
pub fn authorization(text ...string) IError {
	return new(.authorization, text[0] or { '' })
}

@[params]
pub struct AuthRequiredArgs {
pub:
	resource string = 'resource'
	message  string
}

// auth_required is AuthRequired(auth, resource, message); several ways to log in are joined with
// 'or'.
pub fn auth_required(auth []string, a AuthRequiredArgs) IError {
	if auth.len == 0 {
		return new(.auth_required, a.message)
	}
	resource := if a.resource == '' {
		''
	} else if a.resource.contains(' ') {
		' to access ${a.resource}'
	} else {
		' to access this ${a.resource}'
	}
	text := if a.message == '' { '' } else { " ('${a.message}')" }
	return new(.auth_required, '${auth.join(' or ')} needed${resource}${text}')
}

// abort is AbortExtraction(message).
pub fn abort(text ...string) IError {
	return new(.abort, text[0] or { '' })
}

// stop is StopExtraction(target): it ends the current extractor, as many extractors as `target`
// says, or all up to the one of that name.
pub fn stop(target ...string) IError {
	name := target[0] or { '' }
	mut depth := 1
	if name != '' {
		if name.bytes().all(it.is_digit()) {
			return &GalleryDLError{
				kind:  .stop
				depth: name.int()
			}
		}
		depth = 128
	}
	return &GalleryDLError{
		kind:   .stop
		target: name
		depth:  depth
	}
}

// terminate is TerminateExtraction(message).
pub fn terminate(text ...string) IError {
	return new(.terminate, text[0] or { '' })
}

// restart is RestartExtraction(message).
pub fn restart(text ...string) IError {
	return new(.restart, text[0] or { '' })
}

// stop_download is StopDownload().
pub fn stop_download() IError {
	return new(.stop_download, '')
}

// is_a tells whether `except kind` catches an error.
pub fn is_a(err IError, kind Kind) bool {
	if err is GalleryDLError {
		return err.kind.is_a(kind)
	}
	return false
}

// get is the error as an exception of gallery-dl; none for any other error.
pub fn get(err IError) ?GalleryDLError {
	if err is GalleryDLError {
		return err
	}
	return none
}

// name is the name of the class of an error: exc.__class__.__name__.
pub fn name(err IError) string {
	if err is GalleryDLError {
		return err.kind.class_name()
	}
	if err is http.HttpError {
		return err.name
	}
	return value.error_name(err)
}

// Exit is SystemExit(status). With a message, the program prints it to stderr when it ends.
pub struct Exit {
pub:
	status  int
	message ?string
}

pub fn (e &Exit) msg() string {
	return e.message or { e.status.str() }
}

pub fn (e &Exit) code() int {
	return e.status
}

// exit makes the program end with a status.
pub fn exit(status int) IError {
	return &Exit{
		status: status
	}
}

// exit_message makes the program end with a message and the status 1: SystemExit(message).
pub fn exit_message(message string) IError {
	return &Exit{
		status:  1
		message: message
	}
}
