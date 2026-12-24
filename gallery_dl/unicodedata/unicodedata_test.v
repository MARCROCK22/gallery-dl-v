module unicodedata

import hash.crc32
import os
import strings

// the characters that checksums.txt has: the blocks of 0x1000 that start with these digits
const blocks = [0x2f, 0x30, 0xe0, 0x100]

fn text(r rune) string {
	return from_code_points([r])
}

fn boolean(b bool) string {
	return if b { 'True' } else { 'False' }
}

// result is what the function of this name gives for a character, as Python's str() of it.
fn result(name string, r rune) string {
	s := text(r)
	return match name {
		'category' { category(r) }
		'combining' { combining(r).str() }
		'east_asian_width' { east_asian_width(r) }
		'is_alpha' { boolean(is_alpha(r)) }
		'is_decimal' { boolean(is_decimal(r)) }
		'decimal_value' { decimal_value(r).str() }
		'is_digit' { boolean(is_digit(r)) }
		'is_numeric' { boolean(is_numeric(r)) }
		'is_alnum' { boolean(is_alnum(r)) }
		'is_space' { boolean(is_space(r)) }
		'is_printable' { boolean(is_printable(r)) }
		'is_lower' { boolean(is_lower(r)) }
		'is_upper' { boolean(is_upper(r)) }
		'is_title' { boolean(is_title(r)) }
		'is_start' { boolean(is_identifier_start(r)) }
		'is_part' { boolean(is_identifier_part(r)) }
		'to_upper' { to_upper(s) }
		'to_lower' { to_lower(s) }
		'to_title' { to_title(s) }
		'capitalize' { capitalize(s) }
		'swapcase' { swapcase(s) }
		'casefold' { casefold(s) }
		'lower_after' { to_lower('A' + s + 'Σ' + s + 'a') }
		'NFC_after' { normalize('NFC', 'e\u0323' + s + '\u0301') or { '' } }
		else { normalize(name, s) or { '' } }
	}
}

// checksums.txt has what tools/gen-unicodedata.py makes of Python's functions.
fn test_all_characters() {
	mut wrong := []string{}
	for line in os.read_lines(os.join_path(os.dir(@FILE), 'testdata', 'checksums.txt'))! {
		sums := line.split(' ')
		assert sums.len == 1 + 0x21 + blocks.len
		for n in 0 .. sums.len - 1 {
			block := if n < 0x21 { n } else { blocks[n - 0x21] }
			mut sb := strings.new_builder(0x5000)
			for i in 0 .. 0x1000 {
				if i > 0 {
					sb.write_u8(` `)
				}
				sb.write_string(result(sums[0], rune(block * 0x1000 + i)))
			}
			if '${crc32.sum(sb):08x}' != sums[1 + n] {
				wrong << '${sums[0]} ${block:03x}'
			}
		}
	}
	assert wrong == []
}

fn test_strings() {
	assert to_lower('ὈΔΥΣΣΕΎΣ ΣΑΣ') == 'ὀδυσσεύς σας'
	assert to_title("they're bill's") == "They'Re Bill'S"
	assert capitalize('ǆAB') == 'ǅab'
	assert swapcase('ßA') == 'SSa'
	assert normalize('NFC', 'e\u0301') or { '' } == 'é'
	assert normalize('NFX', 'a') == none
}

fn test_code_points() {
	assert code_points('a\xed\xa0\x80é') == [rune(0x61), 0xd800, 0xe9]
	assert from_code_points([rune(0x61), 0xdc80, 0x1f600]) == 'a\xed\xb2\x80😀'
	assert code_points('\xff') == [rune(0xfffd)]
	assert is_ascii('a\t\x7f')
	assert !is_ascii('é')
}
