module util

import os

fn readlink(path string) !string {
	return os.readlink(path)
}
