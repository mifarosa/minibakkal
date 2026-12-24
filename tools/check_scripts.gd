extends SceneTree
## Loads every script of the game, the tests and the tools to surface parse errors.
func _initialize() -> void:
	var paths := []
	for dir in ["res://scripts", "res://tests", "res://tools"]:
		_scan(dir, paths)
	var bad := 0
	for p in paths:
		var s: GDScript = load(p)
		# A script with an error is still loaded, but nothing can be made from it.
		if s == null or not s.can_instantiate():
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
