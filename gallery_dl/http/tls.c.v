// TLS 1.2 and 1.3 with the mbedTLS that comes with V. The errors read like those of OpenSSL.
module http

import net.mbedtls
import net.mbedtls.fallback
import os
import gallery_dl.value

fn C.mbedtls_ssl_conf_ciphersuites(conf &C.mbedtls_ssl_config, suites &i32)
fn C.mbedtls_ssl_conf_min_tls_version(conf &C.mbedtls_ssl_config, version i32)
fn C.mbedtls_ssl_set_verify(ssl &C.mbedtls_ssl_context, callback voidptr, ctx voidptr)
fn C.mbedtls_ssl_get_verify_result(ssl &C.mbedtls_ssl_context) u32
fn C.mbedtls_ssl_get_peer_cert(ssl &C.mbedtls_ssl_context) &C.mbedtls_x509_crt

// The cipher suites of mbedTLS, by their name in OpenSSL.
const openssl_ciphers = {
	'ECDHE-ECDSA-AES256-GCM-SHA384':  0xc02c
	'ECDHE-RSA-AES256-GCM-SHA384':    0xc030
	'DHE-RSA-AES256-GCM-SHA384':      0x009f
	'ECDHE-ECDSA-CHACHA20-POLY1305':  0xcca9
	'ECDHE-RSA-CHACHA20-POLY1305':    0xcca8
	'DHE-RSA-CHACHA20-POLY1305':      0xccaa
	'ECDHE-ECDSA-AES256-CCM8':        0xc0af
	'ECDHE-ECDSA-AES256-CCM':         0xc0ad
	'DHE-RSA-AES256-CCM8':            0xc0a3
	'DHE-RSA-AES256-CCM':             0xc09f
	'ECDHE-ECDSA-ARIA256-GCM-SHA384': 0xc05d
	'ECDHE-ARIA256-GCM-SHA384':       0xc061
	'DHE-RSA-ARIA256-GCM-SHA384':     0xc053
	'ECDHE-ECDSA-AES128-GCM-SHA256':  0xc02b
	'ECDHE-RSA-AES128-GCM-SHA256':    0xc02f
	'DHE-RSA-AES128-GCM-SHA256':      0x009e
	'ECDHE-ECDSA-AES128-CCM8':        0xc0ae
	'ECDHE-ECDSA-AES128-CCM':         0xc0ac
	'DHE-RSA-AES128-CCM8':            0xc0a2
	'DHE-RSA-AES128-CCM':             0xc09e
	'ECDHE-ECDSA-ARIA128-GCM-SHA256': 0xc05c
	'ECDHE-ARIA128-GCM-SHA256':       0xc060
	'DHE-RSA-ARIA128-GCM-SHA256':     0xc052
	'ECDHE-ECDSA-AES256-SHA384':      0xc024
	'ECDHE-RSA-AES256-SHA384':        0xc028
	'DHE-RSA-AES256-SHA256':          0x006b
	'ECDHE-ECDSA-CAMELLIA256-SHA384': 0xc073
	'ECDHE-RSA-CAMELLIA256-SHA384':   0xc077
	'DHE-RSA-CAMELLIA256-SHA256':     0x00c4
	'ECDHE-ECDSA-AES128-SHA256':      0xc023
	'ECDHE-RSA-AES128-SHA256':        0xc027
	'DHE-RSA-AES128-SHA256':          0x0067
	'ECDHE-ECDSA-CAMELLIA128-SHA256': 0xc072
	'ECDHE-RSA-CAMELLIA128-SHA256':   0xc076
	'DHE-RSA-CAMELLIA128-SHA256':     0x00be
	'ECDHE-ECDSA-AES256-SHA':         0xc00a
	'ECDHE-RSA-AES256-SHA':           0xc014
	'DHE-RSA-AES256-SHA':             0x0039
	'DHE-RSA-CAMELLIA256-SHA':        0x0088
	'ECDHE-ECDSA-AES128-SHA':         0xc009
	'ECDHE-RSA-AES128-SHA':           0xc013
	'DHE-RSA-AES128-SHA':             0x0033
	'DHE-RSA-CAMELLIA128-SHA':        0x0045
	'AES256-GCM-SHA384':              0x009d
	'AES256-CCM8':                    0xc0a1
	'AES256-CCM':                     0xc09d
	'ARIA256-GCM-SHA384':             0xc051
	'AES128-GCM-SHA256':              0x009c
	'AES128-CCM8':                    0xc0a0
	'AES128-CCM':                     0xc09c
	'ARIA128-GCM-SHA256':             0xc050
	'AES256-SHA256':                  0x003d
	'CAMELLIA256-SHA256':             0x00c0
	'AES128-SHA256':                  0x003c
	'CAMELLIA128-SHA256':             0x00ba
	'AES256-SHA':                     0x0035
	'CAMELLIA256-SHA':                0x0084
	'AES128-SHA':                     0x002f
	'CAMELLIA128-SHA':                0x0041
}

// The suites of TLS 1.3 in the order of OpenSSL, which its cipher list does not change.
const tls13_ciphers = [0x1302, 0x1303, 0x1301]

const err_tls_net_recv = i32(-0x004c)
const err_tls_net_send = i32(-0x004e)
const err_tls_invalid_record = -0x7200
const err_tls_eof = -0x7280
const err_tls_verify = -0x2700
const err_tls_alert = -0x7780
const err_tls_want_write = -0x6880
const err_tls_want_read = -0x6900
const err_tls_close_notify = -0x7880
const err_tls_new_session_ticket = -0x7b00

const tls12_version = i32(0x0303)
const tls13_version = i32(0x0304)

// TlsConfig is what the connections with the same TLS settings share.
@[heap]
struct TlsConfig {
	verify bool
mut:
	conf    C.mbedtls_ssl_config
	ca      C.mbedtls_x509_crt
	entropy C.mbedtls_entropy_context
	drbg    C.mbedtls_ctr_drbg_context
	suites  []i32
	alpn    []voidptr
}

fn new_tls_config(verify bool, ca_bundle string, tls12 bool, ciphers string) !&TlsConfig {
	mut c := &TlsConfig{
		verify: verify
	}
	C.mbedtls_ssl_config_init(&c.conf)
	C.mbedtls_x509_crt_init(&c.ca)
	C.mbedtls_entropy_init(&c.entropy)
	C.mbedtls_ctr_drbg_init(&c.drbg)
	if C.mbedtls_ctr_drbg_seed(&c.drbg, C.mbedtls_entropy_func, &c.entropy, unsafe { nil }, 0) != 0 {
		return tls_error('no random numbers')
	}
	if C.mbedtls_ssl_config_defaults(&c.conf, C.MBEDTLS_SSL_IS_CLIENT,
		C.MBEDTLS_SSL_TRANSPORT_STREAM, C.MBEDTLS_SSL_PRESET_DEFAULT) != 0 {
		return tls_error('no configuration')
	}
	C.mbedtls_ssl_conf_rng(&c.conf, C.mbedtls_ctr_drbg_random, &c.drbg)
	C.mbedtls_ssl_conf_min_tls_version(&c.conf, if tls12 { tls12_version } else { tls13_version })
	c.alpn = [voidptr(c'http/1.1'), unsafe { nil }]
	C.mbedtls_ssl_conf_alpn_protocols(&c.conf, c.alpn.data)

	mut suites := []i32{}
	for name in ciphers.split(':') {
		if id := openssl_ciphers[name] {
			suites << i32(id)
		}
	}
	if suites.len > 0 {
		c.suites = tls13_ciphers.map(i32(it))
		c.suites << suites
		c.suites << 0
		C.mbedtls_ssl_conf_ciphersuites(&c.conf, &i32(c.suites.data))
	}

	if verify {
		pem := load_ca_bundle(ca_bundle)!
		// the length includes the 0 at the end; a positive result counts the certificates that this
		// library cannot read
		if C.mbedtls_x509_crt_parse(&c.ca, pem.str, uint(pem.len + 1)) < 0 {
			return tls_error('[X509: NO_CERTIFICATE_OR_CRL_FOUND] no certificate or crl found')
		}
		C.mbedtls_ssl_conf_ca_chain(&c.conf, &c.ca, unsafe { nil })
		C.mbedtls_ssl_conf_authmode(&c.conf, C.MBEDTLS_SSL_VERIFY_REQUIRED)
	} else {
		C.mbedtls_ssl_conf_authmode(&c.conf, C.MBEDTLS_SSL_VERIFY_NONE)
	}
	return c
}

// load_ca_bundle reads the certificates of a file or a directory. Without a path these are the ones of
// the system, or Mozilla's, which are part of the program like certifi in Python.
fn load_ca_bundle(path string) !string {
	if path == '' {
		fallback.install()
		store := mbedtls.default_ca_store() or { return tls_error(err.msg()) }
		return store.pem
	}
	if !os.exists(path) {
		return py_error('OSError', 'Could not find a suitable TLS CA certificate bundle, invalid path: ${path}')
	}
	if os.is_dir(path) {
		return mbedtls.probe_ca_directories(path).pem
	}
	return os.read_file(path)!
}

// Tls is a TLS connection over another Stream.
@[heap]
struct Tls {
	host string
	conf &TlsConfig
mut:
	lower   Stream
	ssl     C.mbedtls_ssl_context
	failure ?IError // of the Stream below
	closed  bool
	// about the last certificate of the chain, if it is not trusted
	self_signed bool
	depth       int
}

fn new_tls(lower Stream, host string, conf &TlsConfig) !&Tls {
	mut t := &Tls{
		lower: lower
		host:  host
		conf:  conf
	}
	C.mbedtls_ssl_init(&t.ssl)
	t.handshake() or {
		t.close()
		return err
	}
	return t
}

fn (mut t Tls) handshake() ! {
	code := C.mbedtls_ssl_setup(&t.ssl, &t.conf.conf)
	if code != 0 {
		return t.error(int(code))
	}
	// an IP address is no server name, its certificate is verified afterwards
	is_address := is_ipv4(t.host) || t.host.contains_u8(`:`)
	name := if is_address { &char(unsafe { nil }) } else { &char(t.host.str) }
	C.mbedtls_ssl_set_hostname(&t.ssl, name)
	C.mbedtls_ssl_set_verify(&t.ssl, voidptr(tls_verify), voidptr(t))
	C.mbedtls_ssl_set_bio(&t.ssl, unsafe { &C.mbedtls_net_context(voidptr(t)) }, voidptr(tls_send),
		voidptr(tls_recv), unsafe { nil })
	for {
		result := int(C.mbedtls_ssl_handshake(&t.ssl))
		if result == 0 {
			break
		}
		if result !in [err_tls_want_read, err_tls_want_write] {
			return t.error(result)
		}
	}
	if is_address && t.conf.verify {
		mut flags := u32(0)
		C.mbedtls_x509_crt_verify(C.mbedtls_ssl_get_peer_cert(&t.ssl), &t.conf.ca, unsafe { nil },
			&char(t.host.str), &flags, voidptr(tls_verify), voidptr(t))
		if flags != 0 {
			return t.verify_error(flags)
		}
	}
}

fn tls_recv(ctx voidptr, buf &u8, len uint) i32 {
	mut t := unsafe { &Tls(ctx) }
	mut data := unsafe { buf.vbytes(int(len)) }
	n := t.lower.read(mut data) or {
		t.failure = err
		return err_tls_net_recv
	}
	return i32(n)
}

fn tls_send(ctx voidptr, buf &u8, len uint) i32 {
	mut t := unsafe { &Tls(ctx) }
	t.lower.write(unsafe { buf.vbytes(int(len)) }) or {
		t.failure = err
		return err_tls_net_send
	}
	return i32(len)
}

// Asn1Buffer and CertificateHead are the start of mbedtls_x509_crt.
struct Asn1Buffer {
	tag i32
	len uint
	ptr voidptr
}

struct CertificateHead {
	own_buffer i32
	raw        Asn1Buffer
	tbs        Asn1Buffer
	version    i32
	serial     Asn1Buffer
	sig_oid    Asn1Buffer
	issuer     Asn1Buffer
	subject    Asn1Buffer
}

fn tls_verify(ctx voidptr, crt voidptr, depth i32, flags &u32) i32 {
	mut t := unsafe { &Tls(ctx) }
	if unsafe { *flags } & C.MBEDTLS_X509_BADCERT_NOT_TRUSTED != 0 {
		head := unsafe { &CertificateHead(crt) }
		t.depth = int(depth)
		t.self_signed = head.issuer.len == head.subject.len
			&& unsafe { C.memcmp(head.issuer.ptr, head.subject.ptr, head.issuer.len) } == 0
	}
	return 0
}

// tls_error is urllib3's SSLError with an ssl.SSLError.
fn tls_error(message string) IError {
	return net_error(.ssl, message, 'SSLError(SSLError(1, ${value.str_repr(message)}))')
}

fn (t &Tls) verify_error(flags u32) IError {
	reason := if flags & C.MBEDTLS_X509_BADCERT_NOT_TRUSTED != 0 {
		if !t.self_signed {
			'unable to get local issuer certificate'
		} else if t.depth == 0 {
			'self-signed certificate'
		} else {
			'self-signed certificate in certificate chain'
		}
	} else if flags & C.MBEDTLS_X509_BADCERT_CN_MISMATCH != 0 {
		if is_ipv4(t.host) || t.host.contains_u8(`:`) {
			"IP address mismatch, certificate is not valid for '${t.host}'."
		} else {
			"Hostname mismatch, certificate is not valid for '${t.host}'."
		}
	} else if flags & C.MBEDTLS_X509_BADCERT_FUTURE != 0 {
		'certificate is not yet valid'
	} else if flags & C.MBEDTLS_X509_BADCERT_EXPIRED != 0 {
		'certificate has expired'
	} else if flags & C.MBEDTLS_X509_BADCERT_REVOKED != 0 {
		'certificate revoked'
	} else if flags & C.MBEDTLS_X509_BADCERT_BAD_MD != 0 {
		'CA md too weak'
	} else if flags & C.MBEDTLS_X509_BADCERT_BAD_KEY != 0 {
		'EE certificate key too weak'
	} else {
		'unsuitable certificate purpose'
	}
	message := '[SSL: CERTIFICATE_VERIFY_FAILED] certificate verify failed: ${reason}'
	return net_error(.ssl, message, 'SSLError(SSLCertVerificationError(1, ${value.str_repr(message)}))')
}

fn (t &Tls) error(code int) IError {
	if err := t.failure {
		return err
	}
	match code {
		err_tls_verify {
			return t.verify_error(C.mbedtls_ssl_get_verify_result(&t.ssl))
		}
		err_tls_eof {
			message := '[SSL: UNEXPECTED_EOF_WHILE_READING] EOF occurred in violation of protocol'
			return net_error(.ssl, message, "SSLError(SSLEOFError(8, '${message}'))")
		}
		err_tls_invalid_record {
			return tls_error('[SSL: WRONG_VERSION_NUMBER] wrong version number')
		}
		err_tls_alert {
			return tls_error('[SSL: SSLV3_ALERT_HANDSHAKE_FAILURE] sslv3 alert handshake failure')
		}
		else {
			text := C.mbedtls_high_level_strerr(i32(code))
			return tls_error('[SSL] ' + if isnil(text) {
				'error -0x${-code:04x}'
			} else {
				unsafe { cstring_to_vstring(text) }
			})
		}
	}
}

fn (mut t Tls) set_timeout(ms i64) {
	t.lower.set_timeout(ms)
}

fn (t &Tls) idle() bool {
	return !t.closed && t.lower.idle()
}

fn (mut t Tls) read(mut buf []u8) !int {
	for {
		n := int(C.mbedtls_ssl_read(&t.ssl, buf.data, uint(buf.len)))
		if n >= 0 {
			return n
		}
		if n in [err_tls_close_notify, err_tls_eof] {
			return 0
		}
		if n !in [err_tls_want_read, err_tls_want_write, err_tls_new_session_ticket] {
			return t.error(n)
		}
	}
	return 0
}

fn (mut t Tls) write(data []u8) ! {
	mut sent := 0
	for sent < data.len {
		n := int(C.mbedtls_ssl_write(&t.ssl, unsafe { &u8(data.data) + sent }, uint(data.len - sent)))
		if n >= 0 {
			sent += n
		} else if n !in [err_tls_want_read, err_tls_want_write] {
			return t.error(n)
		}
	}
}

fn (mut t Tls) close() {
	if !t.closed {
		t.closed = true
		C.mbedtls_ssl_free(&t.ssl)
		t.lower.close()
	}
}
