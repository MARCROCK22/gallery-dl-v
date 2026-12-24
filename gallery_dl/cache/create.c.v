module cache

import gallery_dl.value

#include <errno.h>
#include <fcntl.h>

// create makes the file of the database if there is none, readable by its owner only.
fn create(path string) ! {
	fd := $if windows {
		C._wopen(path.to_wide(), C._O_CREAT | C._O_RDONLY, 0o600)
	} $else {
		C.open(&char(path.str), C.O_CREAT | C.O_RDONLY, 0o600)
	}
	if fd < 0 {
		return value.os_error(C.errno, path)
	}
	C.close(fd)
}
