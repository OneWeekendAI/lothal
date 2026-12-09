extends Logger
## Hears every SCRIPT ERROR the engine reports while a test runner is alive.
##
## A script error ABORTS the function it is raised in and lets the caller carry on, so the checks after it
## never run and the suite still reads green. The runners (tests/run_tests.gd, tests/sim_reality/run_suites.gd,
## tools/run_one_suite.gd) call `drain()` after each suite and turn every error into a [FAIL]. It lives in the
## runners, not in a shell script, so Linux, Windows and macOS CI all get it from the exit code.
##
## THERE IS NO ALLOW-LIST: a test that wants an abort simulates it (see test_real_files.gd).

var _mutex := Mutex.new()   # the engine may log from any thread
var _seen: Array[String] = []


func _log_error(function: String, file: String, line: int, code: String, rationale: String,
		_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
	if error_type != ERROR_TYPE_SCRIPT:
		return
	_mutex.lock()
	_seen.append("SCRIPT ERROR: %s at %s (%s:%d)" % [rationale if rationale != "" else code, function, file, line])
	_mutex.unlock()


## The errors heard since the last call.
func drain() -> Array[String]:
	_mutex.lock()
	var out := _seen
	_seen = []
	_mutex.unlock()
	return out
