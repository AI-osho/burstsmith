extends "res://tests/godot/test_case.gd"

const FxSet := preload("res://fx/lib/fx_set.gd")
const Exporter := preload("res://fx/lib/exporter.gd")
const Recipes := preload("res://fx/lib/recipes.gd")
const Style := preload("res://fx/lib/style.gd")

var dir := ""

func _fresh() -> String:
	dir = OS.get_cache_dir().path_join("bs_test_%d" % Time.get_ticks_usec())
	if OS.has_environment("TMPDIR"):
		dir = OS.get_environment("TMPDIR").path_join("bs_test_%d" % Time.get_ticks_usec())
	return dir

var dir2 := ""

func _fresh2() -> String:
	dir2 = dir.path_join("second")
	return dir2

func after_each() -> void:
	if dir != "":
		_rm(dir)

func _rm(path: String) -> void:
	for d in DirAccess.get_directories_at(path):
		_rm(path.path_join(d))
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)

func _parsed(effects: Array) -> Dictionary:
	return FxSet.parse({"style": {}, "effects": effects})

func test_build_writes_scenes_with_rewritten_paths() -> void:
	var out := _fresh()
	var r := Exporter.save_set(_parsed([{"name": "hit_a", "kind": "hit", "candidates": 2, "pick": 2},
		{"name": "boom", "kind": "explosion", "candidates": 1}]), out, "res://game/fx")
	assert_true(r.ok, str(r))
	for f in ["hit_a.tscn", "_candidates/hit_a_c1.tscn", "_candidates/hit_a_c2.tscn", "boom.tscn", "preview.tscn",
			"README.md", "burstsmith.json", "_burstsmith/environment.tres", "_burstsmith/runtime/fx_runtime.gd",
			"_burstsmith/shaders/fire.gdshader", "_burstsmith/textures/painted/flame_atlas.png", "_burstsmith/textures/noise_a.png"]:
		assert_true(FileAccess.file_exists(out.path_join(f)), "missing " + f)
	assert_false(FileAccess.file_exists(out.path_join("_candidates/boom_c1.tscn")), "single candidate needs no copy")
	var text := FileAccess.get_file_as_string(out.path_join("boom.tscn"))
	assert_false("res://fx/" in text, "app paths must be rewritten")
	assert_true("path=\"res://game/fx/_burstsmith/shaders/fire.gdshader\"" in text)
	for line in text.split("\n"):
		if line.begins_with("[ext_resource"):
			assert_false("uid=" in line, line)
	assert_false("PackedByteArray" in text, "no embedded image data")
	# the picked candidate is the same effect as the scene
	var c2 := FileAccess.get_file_as_string(out.path_join("_candidates/hit_a_c2.tscn"))
	var picked := FileAccess.get_file_as_string(out.path_join("hit_a.tscn"))
	assert_eq(c2.split("\n").slice(1).size(), picked.split("\n").slice(1).size())

func test_rebuild_replaces_own_files_keeps_others_and_scene_uid() -> void:
	var out := _fresh()
	assert_true(Exporter.save_set(_parsed([{"name": "a", "kind": "hit", "candidates": 2}, {"name": "b", "kind": "land", "candidates": 1}]), out, "res://fx").ok)
	# a user file, and the editor having given scene a a uid
	var uf := FileAccess.open(out.path_join("my_notes.txt"), FileAccess.WRITE)
	uf.store_string("mine")
	uf.close()
	var a_path := out.path_join("a.tscn")
	var head0 := FileAccess.get_file_as_string(a_path).split("\n")[0]
	assert_true(head0.begins_with("[gd_scene") and " uid=\"uid://" in head0, "new scenes get a uid: " + head0)
	var t := RegEx.create_from_string("uid=\"uid://[a-z0-9]+\"").sub(FileAccess.get_file_as_string(a_path), "uid=\"uid://abc123\"")
	var af := FileAccess.open(a_path, FileAccess.WRITE)
	af.store_string(t)
	af.close()
	var r := Exporter.save_set(_parsed([{"name": "a", "kind": "hit", "candidates": 1}]), out, "res://fx")
	assert_true(r.ok, str(r))
	assert_true(FileAccess.file_exists(out.path_join("my_notes.txt")), "user files are left alone")
	assert_false(FileAccess.file_exists(out.path_join("b.tscn")), "effects no longer in the set are removed")
	assert_false(FileAccess.file_exists(out.path_join("_candidates/a_c2.tscn")), "old candidates are removed")
	assert_true("uid=\"uid://abc123\"" in FileAccess.get_file_as_string(a_path).split("\n")[0], "scene uid kept")
	assert_has(r.files_removed, "b.tscn")

func test_refuses_a_folder_that_is_not_a_build() -> void:
	var out := _fresh()
	DirAccess.make_dir_recursive_absolute(out)
	var f := FileAccess.open(out.path_join("player.tscn"), FileAccess.WRITE)
	f.store_string("x")
	f.close()
	var r := Exporter.save_set(_parsed([{"name": "a", "kind": "hit"}]), out, "res://fx")
	assert_false(r.ok)
	assert_true("not a BurstSmith build" in r.error, r.error)
	assert_eq(FileAccess.get_file_as_string(out.path_join("player.tscn")), "x")

func test_refuses_unsafe_manifest_paths() -> void:
	var out := _fresh()
	DirAccess.make_dir_recursive_absolute(out)
	var f := FileAccess.open(out.path_join("burstsmith.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"generator": "BurstSmith", "files": ["../../etc/passwd"]}))
	f.close()
	var r := Exporter.save_set(_parsed([{"name": "a", "kind": "hit"}]), out, "res://fx")
	assert_false(r.ok)
	assert_true("unsafe" in r.error, r.error)

func test_every_kind_and_strength_builds() -> void:
	const Recipes := preload("res://fx/lib/recipes.gd")
	for kind in Recipes.KINDS:
		for tier in [1, 2, 3]:
			for variant in [0, 3]:
				var root: Node2D = Recipes.build(kind, tier, "ember", {"variant": variant, "size": 1.5})
				assert_true(root != null and root.get_child_count() > 0, "%s %d" % [kind, tier])
				assert_true(root.duration > 0.2, "%s duration" % kind)
				root.free()

func test_variants_differ_and_are_reproducible() -> void:
	const Recipes := preload("res://fx/lib/recipes.gd")
	var a: Node2D = Recipes.build("explosion", 2, "ember", {"variant": 0})
	var b: Node2D = Recipes.build("explosion", 2, "ember", {"variant": 1})
	var a2: Node2D = Recipes.build("explosion", 2, "ember", {"variant": 0})
	assert_true(a.get_node("Sparks").seed != b.get_node("Sparks").seed)
	assert_true(b.get_node("Sparks").amount > a.get_node("Sparks").amount, "variant 1 has more sparks")
	assert_eq(a.get_node("Sparks").seed, a2.get_node("Sparks").seed)
	for n in [a, b, a2]:
		n.free()

func test_scenes_get_distinct_uids_mipmap_imports_and_both_environments() -> void:
	var out := _fresh()
	assert_true(Exporter.save_set(_parsed([{"name": "a", "kind": "hit", "candidates": 2}]), out, "res://fx").ok)
	var u1 := FileAccess.get_file_as_string(out.path_join("a.tscn")).split("\n")[0]
	var u2 := FileAccess.get_file_as_string(out.path_join("_candidates/a_c2.tscn")).split("\n")[0]
	assert_true(u1 != u2, "distinct uids: %s / %s" % [u1, u2])
	assert_true(FileAccess.file_exists(out.path_join("_burstsmith/environment_keep_colors.tres")))
	var imp := out.path_join("_burstsmith/textures/noise_a.png.import")
	assert_true("mipmaps/generate=true" in FileAccess.get_file_as_string(imp), "mipmap import settings")
	# in an .import file Godot has rewritten only the mipmap switch changes
	var f := FileAccess.open(imp, FileAccess.WRITE)
	f.store_string("uid=\"uid://keep\"\nmipmaps/generate=false\n")
	f.close()
	assert_true(Exporter.save_set(_parsed([{"name": "a", "kind": "hit", "candidates": 2}]), out, "res://fx").ok)
	assert_eq(FileAccess.get_file_as_string(imp), "uid=\"uid://keep\"\nmipmaps/generate=true\n")

func test_size_scales_shake_and_glow_lights_can_be_off() -> void:
	var big: Node2D = Recipes.build("hit", 3, {"name": "t", "palette": Style.get_style("ember").palette, "hdr": 1.0, "distortion": 1.0, "size": 1.0})
	var small_style := Style.get_style("ember")
	small_style.size = 0.25
	small_style.lights = false
	var small: Node2D = Recipes.build("hit", 3, small_style)
	assert_almost_eq(float(small.shakes[0].amplitude), float(big.shakes[0].amplitude) * 0.25, 0.11)
	assert_eq(small.texture_filter, CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS)
	assert_true(big.get_children().any(func(c): return c is Light2D), "lights by default")
	assert_false(small.get_children().any(func(c): return c is Light2D), "lights: false")
	var land: Node2D = Recipes.build("land", 1, small_style)
	assert_eq(land.shakes.size(), 0, "no zero-amplitude shake")
	var e_small := Exporter.recommended_environment(0.25)
	assert_almost_eq(e_small.get_glow_level(0), 0.75, 0.001)
	var e_norm := Exporter.recommended_environment(1.0, true)
	assert_almost_eq(e_norm.get_glow_level(2), 0.75, 0.001)
	assert_eq(e_norm.tonemap_mode, Environment.TONE_MAPPER_LINEAR)
	big.free()
	small.free()
	land.free()

func test_export_without_candidates_writes_only_the_pick_and_the_set_file() -> void:
	var out := _fresh().path_join("first")
	var r := Exporter.save_set(_parsed([{"name": "a", "kind": "hit", "candidates": 3, "pick": 2}]), out, "res://fx",
		{"include_candidates": false})
	assert_true(r.ok, str(r))
	assert_false(DirAccess.dir_exists_absolute(out.path_join("_candidates")) and not DirAccess.get_files_at(out.path_join("_candidates")).is_empty(), "no candidates")
	assert_true(FileAccess.file_exists(out.path_join("a.tscn")))
	var set_text := FileAccess.get_file_as_string(out.path_join("burstsmith_set.json"))
	var back := FxSet.parse(JSON.parse_string(set_text))
	assert_true(back.ok, set_text)
	assert_eq(back.effects[0].pick, 2)
	# the picked scene is candidate 2: same as a full build's _candidates/a_c2.tscn apart from its uid
	var out2 := _fresh2()
	assert_true(Exporter.save_set(_parsed([{"name": "a", "kind": "hit", "candidates": 3, "pick": 2}]), out2, "res://fx").ok)
	# sub-resource ids and node unique_ids are random per save: compare with them normalised
	var ids := RegEx.create_from_string("\"[A-Za-z0-9]+_[a-z0-9]{5}\"")
	var uids := RegEx.create_from_string(" unique_id=[0-9]+")
	var strip := func(t: String) -> String: return uids.sub(ids.sub(t.substr(t.find("\n")), "\"ID\"", true), "", true)
	assert_eq(strip.call(FileAccess.get_file_as_string(out.path_join("a.tscn"))),
		strip.call(FileAccess.get_file_as_string(out2.path_join("_candidates/a_c2.tscn"))))

func test_tuning_changes_the_build() -> void:
	var base: Node2D = Recipes.build("explosion", 2, Style.get_style("ember"), {"tune": {}})
	var more: Node2D = Recipes.build("explosion", 2, Style.get_style("ember"), {"tune": {"smoke": 2.0, "brightness": 1.5}})
	var count := func(n: Node, shader_part: String) -> int:
		var t := 0
		for c in n.get_children():
			if c is GPUParticles2D and c.process_material != null and str(c.material.shader.resource_path).contains(shader_part):
				t += c.amount
		return t
	assert_true(count.call(more, "smoke") > count.call(base, "smoke"), "more smoke")
	base.free()
	more.free()
