extends SceneTree
## Loads every script under res://scripts to surface parse errors.
func _initialize() -> void:
	var paths := []
	_scan("res://scripts", paths)
	var bad := 0
	for p in paths:
		var s = load(p)
		if s == null:
			bad += 1
			print("FAILED: ", p)
	print("checked %d scripts, %d failed" % [paths.size(), bad])
	quit(1 if bad > 0 else 0)

func _scan(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		_scan(dir + "/" + d, out)
