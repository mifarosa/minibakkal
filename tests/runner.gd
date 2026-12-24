extends SceneTree
## Headless test runner: runs every `test_*` method of every res://tests/test_*.gd script.
## Usage: godot --headless --fixed-fps 60 --script res://tests/runner.gd [-- name_filter]

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := ""
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		only = args[0]
	var files: Array[String] = []
	for f in DirAccess.get_files_at("res://tests"):
		if f.begins_with("test_") and f.ends_with(".gd") and f != "test_case.gd":
			files.append(f)
	files.sort()
	for f in files:
		var script: GDScript = load("res://tests/" + f)
		if script == null or not script.can_instantiate():
			print("  FAIL %s (does not compile)" % f)
			_failed += 1
			continue
		for m in script.get_script_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_"):
				continue
			if only != "" and not (f.get_basename() + "." + name).contains(only):
				continue
			var t = script.new()
			t.tree = self
			var start := Time.get_ticks_msec()
			await t.call(name)
			var ms := Time.get_ticks_msec() - start
			if t.failures.is_empty():
				_passed += 1
				print("  ok   %s.%s (%d ms)" % [f.get_basename(), name, ms])
			else:
				_failed += 1
				print("  FAIL %s.%s" % [f.get_basename(), name])
				for msg in t.failures:
					print("       - " + msg)
	print("%d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)
