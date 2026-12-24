module value

// PyError is an exception of Python's own, such as KeyError. `name` is its class.
pub struct PyError {
	Error
pub:
	name    string
	message string
	// of an exception that comes out of Python code
	package   string // the module of its class, '' for Python's own
	traceback string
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

// error_name is the class name of an error, as Python's exc.__class__.__name__.
pub fn error_name(err IError) string {
	if err is PyError {
		return err.name
	}
	name := err.type_name().all_after_last('.').trim_left('&')
	return if name in ['MessageError', 'Error', 'None__'] { 'OSError' } else { name }
}
