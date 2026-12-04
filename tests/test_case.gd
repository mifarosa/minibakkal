extends RefCounted
## Base for tests: small assertion helpers that record failures instead of stopping the run.

var tree: SceneTree
var failures: Array[String] = []


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


func check_eq(actual, expected, msg: String = "") -> void:
	if actual != expected:
		failures.append("%s: expected %s, got %s" % [msg, str(expected), str(actual)])


func frames(n: int) -> void:
	for i in n:
		await tree.process_frame


## Waits until `cond` returns true or `max_frames` pass. Returns whether it became true.
func wait_until(cond: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await tree.process_frame
	return cond.call()
