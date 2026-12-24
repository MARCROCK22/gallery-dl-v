module value

// PyError is an exception of Python's own, such as KeyError. `name` is its class.
pub struct PyError {
	Error
pub:
	name    string
	message string
}

pub fn (e &PyError) msg() string {
	return e.message
}

// new_error makes a Python exception: `return value.new_error('ValueError', 'message')`.
pub fn new_error(name string, message string) IError {
	return &PyError{
		name:    name
		message: message
	}
}
