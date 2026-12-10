extends "res://tests/godot/test_case.gd"
## The command mode used by the MCP server (cli_ops.gd): info, new_set, edit (all-or-nothing, dry run), check,
## build, and the work-folder path rule.

const CliOps := preload("res://cli_ops.gd")
const FxSet := preload("res://fx/lib/fx_set.gd")

var root := ""

func before_each() -> void:
	var base := OS.get_environment("TMPDIR") if OS.has_environment("TMPDIR") else OS.get_cache_dir()
	root = base.path_join("bs_cliops_%d" % Time.get_ticks_usec()).simplify_path()
	DirAccess.make_dir_recursive_absolute(root)

func after_each() -> void:
	if root != "":
		_rm(root)
		root = ""

func _rm(path: String) -> void:
	for d in DirAccess.get_directories_at(path):
		_rm(path.path_join(d))
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)

func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func _new(name := "fx.json", extra := {}) -> String:
	var p := root.path_join(name)
	var args := {"path": p}
	args.merge(extra, true)
	var r := CliOps.handle("new_set", args, root)
	assert_true(r.ok, str(r))
	return p

func test_paths_must_stay_in_the_work_folder() -> void:
	assert_true(CliOps.inside(root.path_join("a/b.json"), root))
	assert_true(CliOps.inside(root.to_upper().path_join("x.json"), root), "case does not matter (macOS)")
	assert_false(CliOps.inside(root.path_join("../x.json"), root), "no ..")
	assert_false(CliOps.inside(root + "-other/x.json", root), "a sibling folder with the same prefix")
	assert_false(CliOps.inside("relative/x.json", root))
	assert_false(CliOps.inside("/tmp/x.json", root))
	var r := CliOps.handle("new_set", {"path": "/tmp/bs_outside.json"}, root)
	assert_false(r.ok)
	assert_eq(r.error.code, "PATH_INVALID")

func test_generated_spellings_outside_are_refused() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var parent := root.get_base_dir()
	for i in 40:
		var flipped := ""
		for c in "secret":
			flipped += c.to_upper() if rng.randf() < 0.5 else c
		for p in [parent.path_join(flipped + "/fx.json"), root + "/..//" + flipped + "/fx.json",
				root + "/./../secret/./fx.json", root + "-x/fx.json", root.to_upper() + "/../secret/fx.json"]:
			assert_false(CliOps.inside(p, root), p)
	for p in [root + "//fx.json", root + "/./fx.json", root.path_join("a//b/./c.json")]:
		assert_true(CliOps.inside(p, root), "positive control " + p)

func test_info_lists_every_kind_with_ranges() -> void:
	var r := CliOps.handle("info", {}, root)
	assert_true("150 px" in str(r.result.style.notes), "says which character height size 1 fits")
	assert_true(r.ok)
	var kinds: Array = r.result.kinds
	assert_eq(kinds.size(), FxSet.KINDS.size())
	var ex: Dictionary = kinds.filter(func(k): return k.kind == "explosion")[0]
	var ground: Array = ex.options_2d.filter(func(o): return o.key == "ground_px")
	assert_eq(ground.size(), 1)
	assert_almost_eq(float(ground[0].default), 62.0, 0.001)
	assert_true(ex.options_3d.any(func(o): return o.key == "ground_m"), "3D options use metres")
	assert_eq(r.result.style.presets.size(), 5)
	for k in kinds:
		assert_true(str(k.for) != "" and str(k.origin) != "" and str(k.group) != "", k.kind)

func test_new_set_never_overwrites() -> void:
	var p := _new("game.json", {"preset": "volt", "target": "3d", "starter": true, "name": "My game"})
	var d := _json(p)
	assert_eq(d.style.preset, "volt")
	assert_eq(d.style.target, "3d")
	assert_eq(d.effects.size(), 8, "the action starter")
	var again := CliOps.handle("new_set", {"path": p}, root)
	assert_false(again.ok)
	assert_eq(again.error.code, "ALREADY_EXISTS")
	var bad := CliOps.handle("new_set", {"path": root.path_join("b.json"), "preset": "neon"}, root)
	assert_false(bad.ok)

func test_edit_applies_every_op() -> void:
	var p := _new()
	var r := CliOps.handle("edit", {"path": p, "ops": [
		{"op": "add_effect", "kind": "muzzle", "name": "shot", "values": {"direction_deg": 180, "candidates": 4, "strength": "heavy"}},
		{"op": "add_effect", "kind": "explosion"},
		{"op": "set", "effect": "explosion", "values": {"ground_px": 80, "fire": 1.5}},
		{"op": "duplicate", "effect": "shot", "name": "shot_small"},
		{"op": "set", "effect": "shot_small", "values": {"strength": 1, "candidates": 2}},
		{"op": "rename", "effect": "explosion", "to": "barrel"},
		{"op": "pick", "effect": "shot", "candidate": 3},
		{"op": "set_style", "values": {"preset": "holy", "size": 1.5}},
		{"op": "set_style", "values": {"palette": {"hot": "#FF0000"}}},
	]}, root)
	assert_true(r.ok, str(r))
	var d := _json(p)
	assert_eq(d.effects.map(func(e): return e.name), ["shot", "shot_small", "barrel"])
	assert_eq(int(d.effects[0].candidates), 4, "whole numbers stay whole")
	assert_eq(typeof(d.effects[0].candidates), TYPE_FLOAT, "JSON numbers")
	assert_eq(int(d.effects[0].pick), 3)
	assert_eq(int(d.effects[1].candidates), 2)
	assert_almost_eq(float(d.effects[2].ground_px), 80.0, 0.001)
	assert_eq(d.style.preset, "holy")
	assert_eq(d.style.palette.hot, "#FF0000")
	var shot: Dictionary = r.result.set.effects[0]
	assert_eq(shot.strength, 3)
	assert_true(shot.picked)

func test_edit_is_all_or_nothing_and_dry_run_saves_nothing() -> void:
	var p := _new()
	assert_true(CliOps.handle("edit", {"path": p, "ops": [{"op": "add_effect", "kind": "hit"}]}, root).ok)
	var before := FileAccess.get_file_as_string(p)
	var r := CliOps.handle("edit", {"path": p, "ops": [
		{"op": "add_effect", "kind": "heal"},
		{"op": "set", "effect": "hit", "values": {"direction_deg": 999}},
	]}, root)
	assert_false(r.ok)
	assert_eq(r.error.code, "INVALID_OP")
	assert_true("ops[2]" in r.error.message and "Nothing was saved" in r.error.message, r.error.message)
	assert_eq(FileAccess.get_file_as_string(p), before, "the file is unchanged")
	var dry := CliOps.handle("edit", {"path": p, "dry_run": true, "ops": [{"op": "add_effect", "kind": "heal"}]}, root)
	assert_true(dry.ok, str(dry))
	assert_false(dry.result.saved)
	assert_eq(dry.result.set.effects.size(), 2, "the dry run shows the result")
	assert_eq(FileAccess.get_file_as_string(p), before, "but saves nothing")

func test_edit_refuses_unknown_things_with_reasons() -> void:
	var p := _new()
	CliOps.handle("edit", {"path": p, "ops": [{"op": "add_effect", "kind": "heal"}]}, root)
	for case in [
		[{"op": "explode"}, "unknown op"],
		[{"op": "add_effect", "kind": "laser"}, "kind must be one of"],
		[{"op": "set", "effect": "nope", "values": {"size": 2}}, "no effect named"],
		[{"op": "set", "effect": "heal", "values": {"direction_deg": 90}}, "unknown key"],
		[{"op": "set", "effect": "heal", "values": {"kind": "hit"}}, "cannot change"],
		[{"op": "set", "effect": "heal", "valuez": {"size": 2}}, "unknown key \"valuez\""],
		[{"op": "set_style", "values": {"target": "3d"}}, "set_target"],
		[{"op": "pick", "effect": "heal", "candidate": 9}, "pick"],
	]:
		var r := CliOps.handle("edit", {"path": p, "ops": [case[0]]}, root)
		assert_false(r.ok, str(case[0]))
		if not r.ok:
			assert_true(case[1] in r.error.message, "%s -> %s" % [case[0], r.error.message])

func test_null_resets_and_target_switch_converts() -> void:
	var p := _new()
	var r := CliOps.handle("edit", {"path": p, "ops": [
		{"op": "add_effect", "kind": "explosion", "values": {"ground_px": 100, "sparks": 1.8}},
		{"op": "set", "effect": "explosion", "values": {"sparks": null}},
		{"op": "set_target", "target": "3d"},
	]}, root)
	assert_true(r.ok, str(r))
	var d := _json(p)
	assert_false(d.effects[0].has("sparks"), "null resets to the default")
	assert_almost_eq(float(d.effects[0].ground_m), 1.2, 0.001, "100 px = 1.2 m")
	assert_eq(d.style.target, "3d")

func test_check_and_build_into_a_project() -> void:
	var p := _new()
	CliOps.handle("edit", {"path": p, "ops": [{"op": "add_effect", "kind": "slam"}, {"op": "add_effect", "kind": "heal"}]}, root)
	var c := CliOps.handle("check", {"path": p}, root)
	assert_true(c.ok, str(c))
	assert_eq(c.result.effects.size(), 2)
	assert_true(float(c.result.effects[0].hitstop) > 0.0, "a slam stops time")
	var game := root.path_join("game")
	DirAccess.make_dir_recursive_absolute(game)
	var no_project := CliOps.handle("build", {"path": p, "project": game}, root)
	assert_eq(no_project.error.code, "NOT_A_PROJECT")
	var f := FileAccess.open(game.path_join("project.godot"), FileAccess.WRITE)
	f.store_string("config_version=5\n")
	f.close()
	for bad in ["res://addons/fx", "res://../fx", "res://", "fx"]:
		var r := CliOps.handle("build", {"path": p, "project": game, "folder": bad}, root)
		assert_false(r.ok, bad)
	var b := CliOps.handle("build", {"path": p, "project": game, "folder": "res://fx"}, root)
	assert_true(b.ok, str(b))
	assert_true(FileAccess.file_exists(game.path_join("fx/slam.tscn")))
	assert_true(FileAccess.file_exists(str(b.result.readme)))
	assert_true("Project settings" in str(b.result.readme_text) and "instantiate()" in str(b.result.readme_text),
		"the result carries the settings and the spawn code")
	assert_true("const FX_SLAM := preload(\"res://fx/slam.tscn\")" in str(b.result.readme_text),
		"the code example names the effect it loads (no hit in this set: the first effect)")
	var outside := CliOps.handle("build", {"path": p, "project": "/tmp"}, root)
	assert_eq(outside.error.code, "PATH_OUTSIDE")
