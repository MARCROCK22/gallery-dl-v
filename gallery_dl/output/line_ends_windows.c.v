module output

#include <fcntl.h>
#include <io.h>

fn C._setmode(fd int, mode int) int

// translate_line_ends tells whether a '\n' that goes to a file descriptor becomes '\r\n', as Python
// does with text. V turns it off when the program starts.
fn translate_line_ends(fd int, on bool) {
	C._setmode(fd, if on { C._O_TEXT } else { C._O_BINARY })
}
