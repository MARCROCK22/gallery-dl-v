import gallery_dl.cache
import gallery_dl.config
import gallery_dl.logging
import gallery_dl.value

// inside the module, error() is V's own
fn test_error() {
	lines := value.new_list()
	mut root := logging.root()
	root.add_handler(&logging.Handler{
		write: fn [lines] (line string) ! {
			lines.push(line)
		}
	})
	config.set(['cache'], 'file', value.none_)
	assert cache.get('ALL') == none
	assert cache.error() == 1
	assert cache.error(3) == 3
	message := 'No database connection (TypeError: open: path should be string, bytes or os.PathLike, not NoneType)'
	assert lines.strings() == [message, message]
}
