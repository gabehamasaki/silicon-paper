class_name ScriptErrorLogger
extends Logger
## Collects script errors. GDScript only aborts the current function on such an error, so an error
## inside a signal handler would otherwise pass unnoticed through a green test.

const MAX_KEPT: int = 5

var _errors: Array[String] = []
var _count: int = 0
var _mutex: Mutex = Mutex.new()


func _log_error(
	function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool,
	error_type: int, _script_backtraces: Array[ScriptBacktrace]
) -> void:
	if error_type != ERROR_TYPE_SCRIPT:
		return
	_mutex.lock()
	_count += 1
	if _errors.size() < MAX_KEPT:
		_errors.append("Script error: %s (%s:%d in %s)" % [rationale if not rationale.is_empty() else code, file, line, function])
	_mutex.unlock()


## Returns the errors since the last call and forgets them.
func take_errors() -> Array[String]:
	_mutex.lock()
	var errors: Array[String] = _errors.duplicate()
	if _count > errors.size():
		errors.append("And %d more script errors" % (_count - errors.size()))
	_errors.clear()
	_count = 0
	_mutex.unlock()
	return errors
