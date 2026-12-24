module cookies

#flag -lcrypt32
#include <windows.h>
#include <wincrypt.h>

@[typedef]
struct C.DATA_BLOB {
mut:
	cbData u32
	pbData &u8
}

fn C.CryptUnprotectData(&C.DATA_BLOB, voidptr, voidptr, voidptr, voidptr, u32, &C.DATA_BLOB) i32
fn C.LocalFree(voidptr) voidptr

// References:
//     - https://docs.microsoft.com/en-us/windows
//       /win32/api/dpapi/nf-dpapi-cryptunprotectdata
fn decrypt_windows_dpapi(ciphertext []u8) ?[]u8 {
	mut buffer := ciphertext.clone()
	buffer << 0
	blob_in := C.DATA_BLOB{
		cbData: u32(buffer.len)
		pbData: buffer.data
	}
	mut blob_out := C.DATA_BLOB{
		cbData: 0
		pbData: unsafe { nil }
	}
	ret := C.CryptUnprotectData(&blob_in, // pDataIn
		unsafe { nil }, // ppszDataDescr: human readable description of pDataIn
		unsafe { nil }, // pOptionalEntropy: salt?
		unsafe { nil }, // pvReserved: must be NULL
		unsafe { nil }, // pPromptStruct: information about prompts to display
		0, // dwFlags
		&blob_out // pDataOut
	)
	if ret == 0 {
		log_warning('Failed to decrypt cookie (DPAPI)', 'Failed to decrypt cookie (DPAPI)')
		return none
	}

	result := copy_bytes(blob_out.pbData, int(blob_out.cbData))
	C.LocalFree(blob_out.pbData)
	return result
}
