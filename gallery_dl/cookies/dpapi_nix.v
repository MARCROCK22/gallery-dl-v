module cookies

// DPAPI is part of Windows.
fn decrypt_windows_dpapi(_ []u8) ?[]u8 {
	log_warning('Failed to decrypt cookie (DPAPI)', 'Failed to decrypt cookie (DPAPI)')
	return none
}
