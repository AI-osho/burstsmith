extends "res://tests/godot/test_case.gd"

## Every script of the app, library and tools compiles (parse errors otherwise only show when a screen opens).
func test_every_script_compiles() -> void:
	var bad := []
	for dir in ["res://app", "res://fx/lib", "res://fx/runtime"]:
		for f in DirAccess.get_files_at(dir):
			if f.get_extension() != "gd":
				continue
			var s: Script = load(dir.path_join(f))
			if s == null or not s.can_instantiate():
				bad.append(dir.path_join(f))
	assert_eq(bad, [])
