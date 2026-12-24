// The Secret Service, which is what GNOME Keyring, KeePassXC and others implement: what cookies.py
// uses of the Python module secretstorage.
// https://github.com/mitya57/secretstorage
// https://specifications.freedesktop.org/secret-service/latest/
module cookies

import crypto.hmac
import crypto.rand
import crypto.sha256
import math.big
import gallery_dl.aes
import gallery_dl.value { Value, v }

const ss_bus_name = 'org.freedesktop.secrets'
const ss_prefix = 'org.freedesktop.Secret.'
const ss_path = '/org/freedesktop/secrets'
const default_collection = '/org/freedesktop/secrets/aliases/default'

const algorithm_plain = 'plain'
const algorithm_dh = 'dh-ietf1024-sha256-aes128-cbc-pkcs7'

// A standard 1024 bits (128 bytes) prime number for use in Diffie-Hellman exchange
const dh_prime_1024 = 'FFFFFFFFFFFFFFFFC90FDAA22168C234C4C6628B80DC1CD129024E088A67CC74' +
	'020BBEA63B139B22514A08798E3404DDEF9519B3CD3A431B302B0A6DF25F1437' +
	'4FE1356D6D51C245E485B576625E7EC6F44C42E9A637ED6B0BFF5CB6F406B7ED' +
	'EE386BFB5A899FA5AE9F24117C4B1FE649286651ECE65381FFFFFFFFFFFFFFFF'

struct SecretService {
mut:
	con     DBusConnection
	session ?Session
}

struct Session {
	object_path string
	aes_key     []u8 // empty when the session is not encrypted
}

fn dbus_init() !SecretService {
	mut service := SecretService{
		con: open_dbus_connection() or {
			return match value.error_name(err) {
				'KeyError' {
					not_available('Environment variable DBUS_SESSION_BUS_ADDRESS is unset')
				}
				'ConnectionRefusedError', 'ConnectionResetError', 'BrokenPipeError', 'ValueError',
				'AuthenticationError' {
					not_available(err.msg())
				}
				else {
					err
				}
			}
		}
	}
	// the signals of prompts
	service.con.call('org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus', 'AddMatch',
		's', v("sender='${ss_bus_name}',interface='${ss_prefix}Prompt'")) or {
		service.close()
		return err
	}
	return service
}

fn not_available(reason string) IError {
	return value.new_error('SecretServiceNotAvailableException', reason)
}

fn (mut s SecretService) close() {
	s.con.close()
}

fn (mut s SecretService) call(path string, iface string, method string, signature string, body ...Value) ![]Value {
	return s.con.call(ss_bus_name, path, iface, method, signature, ...body) or {
		if err is DBusErrorResponse {
			match err.name {
				'org.freedesktop.DBus.Error.UnknownMethod',
				'org.freedesktop.DBus.Error.UnknownObject',
				'org.freedesktop.Secret.Error.NoSuchObject' {
					return value.new_error('ItemNotFoundException', 'Item does not exist!')
				}
				'org.freedesktop.DBus.Error.ServiceUnknown',
				'org.freedesktop.DBus.Error.Spawn.ExecFailed', 'org.freedesktop.DBus.Error.NoReply' {
					return not_available(if err.data.len > 0 { err.data[0].str() } else { '' })
				}
				else {}
			}
		}
		return err
	}
}

fn (mut s SecretService) get_property(path string, iface string, name string) !Value {
	reply := s.call(path, 'org.freedesktop.DBus.Properties', 'Get', 'ss', v(ss_prefix + iface), v(name))!
	return reply[0].arr()[1]
}

// get_default_collection returns the path of the default collection. If it doesn't exist, creates it.
fn (mut s SecretService) get_default_collection() !string {
	s.get_property(default_collection, 'Collection', 'Label') or {
		if value.error_name(err) != 'ItemNotFoundException' {
			return err
		}
		return s.create_collection('Default', 'default')
	}
	return default_collection
}

// create_collection creates a new collection with the given label and alias and returns its path.
// This action requires prompting.
fn (mut s SecretService) create_collection(label string, alias string) !string {
	s.open_session()!
	properties := value.list([
		value.list([v(ss_prefix + 'Collection.Label'), variant('s', v(label))]),
	])
	reply := s.call(ss_path, ss_prefix + 'Service', 'CreateCollection', 'a{sv}s', properties, v(alias))!
	collection_path := reply[0].str()
	if collection_path.len > 1 {
		return collection_path
	}
	dismissed, result := s.exec_prompt(reply[1].str())!
	if dismissed {
		return value.new_error('PromptDismissedException', 'Prompt dismissed.')
	}
	return result.str()
}

// exec_prompt executes the prompt in a blocking mode. It returns whether the operation was
// dismissed, and its result.
fn (mut s SecretService) exec_prompt(prompt_path string) !(bool, Value) {
	s.call(prompt_path, ss_prefix + 'Prompt', 'Prompt', 's', v(''))!
	body := s.con.wait_for_signal(prompt_path, ss_prefix + 'Prompt', 'Completed')!
	return body[0].truthy(), body[1].arr()[1]
}

fn (mut s SecretService) get_all_items(collection_path string) ![]string {
	return s.get_property(collection_path, 'Collection', 'Items')!.strings()
}

fn (mut s SecretService) get_label(item_path string) !string {
	return s.get_property(item_path, 'Item', 'Label')!.str()
}

fn (mut s SecretService) get_secret(item_path string) ![]u8 {
	if s.get_property(item_path, 'Item', 'Locked')!.truthy() {
		return value.new_error('LockedException', 'Item is locked!')
	}
	session := s.open_session()!
	reply := s.call(item_path, ss_prefix + 'Item', 'GetSecret', 'o', v(session.object_path))!
	secret := reply[0].arr()
	if session.aes_key.len == 0 {
		return secret[2].to_bytes()
	}
	return aes.unpad_pkcs7(aes.aes_cbc_decrypt_bytes(secret[2].to_bytes(), session.aes_key,
		secret[1].to_bytes())!)
}

// open_session returns the Secret Service session.
fn (mut s SecretService) open_session() !Session {
	if session := s.session {
		return session
	}
	// 128-bytes-long strong random number
	my_private_key := big.integer_from_bytes(rand.bytes(0x80)!)
	my_public_key := mod_pow(big.integer_from_int(2), my_private_key)
	iface := ss_prefix + 'Service'
	mut aes_key := []u8{}
	reply := s.call(ss_path, iface, 'OpenSession', 'sv', v(algorithm_dh), variant('ay', value.bytes(my_public_key))) or {
		if err is DBusErrorResponse && err.name == 'org.freedesktop.DBus.Error.NotSupported' {
			s.call(ss_path, iface, 'OpenSession', 'sv', v(algorithm_plain), variant('s', v('')))!
		} else {
			return err
		}
	}
	output := reply[0].arr()
	if output[0].str() == 'ay' {
		server_public_key := big.integer_from_bytes(output[1].to_bytes())
		aes_key = session_key(mod_pow(server_public_key, my_private_key))
	}
	session := Session{
		object_path: reply[1].str()
		aes_key:     aes_key
	}
	s.session = session
	return session
}

// mod_pow is base ** exponent % dh_prime_1024, as 128 bytes.
fn mod_pow(base big.Integer, exponent big.Integer) []u8 {
	prime := big.integer_from_radix(dh_prime_1024, 16) or { panic(err) }
	result, _ := (base.big_mod_pow(exponent, prime) or { panic(err) }).bytes()
	mut padded := []u8{len: 0x80 - result.len}
	padded << result
	return padded
}

// session_key is HKDF with null salt, empty info and SHA-256 hash.
fn session_key(common_secret []u8) []u8 {
	pseudo_random_key := hmac.new([]u8{len: 0x20}, common_secret, sha256.sum256, sha256.block_size)
	output_block := hmac.new(pseudo_random_key, [u8(1)], sha256.sum256, sha256.block_size)
	// Resulting AES key should be 128-bit
	return output_block[..0x10].clone()
}
