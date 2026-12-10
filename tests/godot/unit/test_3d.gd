extends "res://tests/godot/test_case.gd"
## 3D target: set file rules, building every kind as Node3D scenes, exporting, and switching a document's target.

const FxSet := preload("res://fx/lib/fx_set.gd")
const Exporter := preload("res://fx/lib/exporter.gd")
const Recipes := preload("res://fx/lib/recipes.gd")
const Style := preload("res://fx/lib/style.gd")
const Doc := preload("res://app/doc.gd")

var dir := ""

func _fresh() -> String:
	var base := OS.get_environment("TMPDIR") if OS.has_environment("TMPDIR") else OS.get_cache_dir()
	dir = base.path_join("bs_test3d_%d" % Time.get_ticks_usec())
	return dir

func after_each() -> void:
	if dir != "":
		_rm(dir)
		dir = ""

func _rm(path: String) -> void:
	for d in DirAccess.get_directories_at(path):
		_rm(path.path_join(d))
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)

func _set3d(effects: Array) -> Dictionary:
	return FxSet.parse({"style": {"target": "3d"}, "effects": effects})

func test_3d_sets_use_metres_and_refuse_pixel_keys() -> void:
	var p := _set3d([{"name": "boom", "kind": "explosion"}, {"name": "cut", "kind": "slash"}])
	assert_true(p.ok, str(p))
	assert_eq(p.style.target, "3d")
	assert_almost_eq(p.effects[0].ground_m, 0.74, 0.001)
	assert_false(p.effects[0].has("ground_px"), "3D effects carry metres only")
	assert_almost_eq(p.effects[1].radius_m, 1.44, 0.001)
	var bad := _set3d([{"name": "boom", "kind": "explosion", "ground_px": 60}])
	assert_false(bad.ok)
	assert_true("ground_m" in bad.error, bad.error)
	var bad2 := FxSet.parse({"style": {}, "effects": [{"name": "cut", "kind": "slash", "radius_m": 1.0}]})
	assert_false(bad2.ok)
	assert_true("radius_px" in bad2.error, bad2.error)
	assert_false(FxSet.parse({"style": {"target": "4d"}, "effects": [{"name": "a", "kind": "hit"}]}).ok)
	assert_false(_set3d([{"name": "a", "kind": "explosion", "ground_m": 50}]).ok, "range")
	# metres become recipe pixels: 0.012 m per px
	var o := FxSet.recipe_opts(_set3d([{"name": "b", "kind": "explosion", "ground_m": 1.2}]).effects[0], 0)
	assert_almost_eq(o.ground_y, 100.0, 0.01)
	var d := FxSet.to_dict(p)
	assert_eq(d.style.target, "3d")
	assert_true(d.effects[0].has("ground_m"))
	assert_eq(JSON.stringify(FxSet.to_dict(FxSet.parse(d))), JSON.stringify(d), "round trip")

func test_every_kind_strength_and_variant_builds_in_3d() -> void:
	var st: Dictionary = Style.get_style("ember")
	st.target = "3d"
	for kind in Recipes.KINDS:
		for tier in [1, 2, 3]:
			for v in [0, 1, 2, 3]:
				var fx = Recipes.build(kind, tier, st, {"variant": v})
				assert_true(fx is Node3D, "%s %d is a Node3D" % [kind, tier])
				assert_true(fx.get_script() != null and fx.has_signal("shake_requested"))
				for c in fx.get_children():
					assert_false(c.has_meta("bs_skip"), "placeholder left in %s" % kind)
					assert_true(c is Node3D, "%s/%s is 3D" % [kind, c.name])
				for tr in fx.tracks:
					assert_true(fx.get_node_or_null(tr.node) != null, "%s: track node %s" % [kind, tr.node])
					assert_false(str(tr.prop).begins_with("material:"), "3D tracks use material_override")
				fx.free()

func test_3d_layers_translate_the_2d_recipe() -> void:
	var st: Dictionary = Style.get_style("ember")
	st.target = "3d"
	var fx = Recipes.build("explosion", 2, st, {"ground_y": 60.0})
	# the left/right dust pair of 2D is one ring over the floor
	assert_true(fx.get_node_or_null("DustL") == null)
	var dust: GPUParticles3D = fx.get_node("DustR")
	assert_eq((dust.process_material as ParticleProcessMaterial).emission_shape, ParticleProcessMaterial.EMISSION_SHAPE_RING)
	assert_almost_eq((dust.process_material as ParticleProcessMaterial).flatness, 1.0, 0.001)
	# scorch is projected onto the floor 60 px = 0.72 m below the centre
	var sc: MeshInstance3D = fx.get_node("Scorch")
	assert_almost_eq(sc.position.y, -0.72, 0.001)
	assert_true(sc.mesh is BoxMesh)
	# sparks fly up in a cone, streaks stretched along their velocity
	var sp: GPUParticles3D = fx.get_node("Sparks")
	var m := sp.process_material as ParticleProcessMaterial
	assert_true(m.direction.y > 0.9, "up is +Y")
	assert_true(m.particle_flag_align_y)
	assert_almost_eq(float(sp.material_override.get_shader_parameter("stretch")), 1.6, 0.001)
	assert_true(fx.get_node("Light") is OmniLight3D)
	assert_true(fx.get_node("Debris") is MultiMeshInstance3D)
	fx.free()
	# a slash trail lies in the swing plane; other shapes face the camera
	var sl = Recipes.build("slash", 2, st, {})
	assert_false(bool(sl.get_node("Arc").material_override.get_shader_parameter("facing")))
	var rot_tracks: Array = sl.tracks.filter(func(t): return t.node == NodePath("Arc") and t.prop == "rotation:z")
	assert_eq(rot_tracks.size(), 1, "2D rotation becomes rotation about Z")
	sl.free()
	var pk = Recipes.build("pickup", 2, st, {})
	assert_true(bool(pk.get_node("Star").material_override.get_shader_parameter("facing")))
	assert_eq(pk.tracks.filter(func(t): return t.prop == "material_override:shader_parameter/spin").size(), 1)
	pk.free()
	# land: the 2D ground wave lies flat on the floor
	var ld = Recipes.build("land", 3, st, {})
	var sh: MeshInstance3D = ld.get_node("Shock")
	assert_almost_eq(sh.rotation.x, -PI * 0.5, 0.001)
	ld.free()

func test_3d_shake_is_in_metres() -> void:
	var st: Dictionary = Style.get_style("ember")
	var fx2 = Recipes.build("hit", 3, st, {})
	st.target = "3d"
	var fx3 = Recipes.build("hit", 3, st, {})
	assert_almost_eq(float(fx3.shakes[0].amplitude), float(fx2.shakes[0].amplitude) * 0.012, 0.0011)
	fx2.free()
	fx3.free()

func test_3d_export_writes_node3d_scenes_preview_and_readme() -> void:
	var out := _fresh()
	var r := Exporter.save_set(_set3d([{"name": "hit", "kind": "hit", "candidates": 2}, {"name": "boom", "kind": "explosion",
		"candidates": 1, "ground_m": 0.9}]), out, "res://fx3")
	assert_true(r.ok, str(r))
	for f in ["hit.tscn", "_candidates/hit_c2.tscn", "boom.tscn", "preview.tscn", "README.md", "_burstsmith/environment.tres",
			"_burstsmith/shaders3d/fire3d.gdshader", "_burstsmith/shaders3d/bs3d.gdshaderinc", "_burstsmith/runtime/fx_runtime_3d.gd",
			"_burstsmith/runtime/preview_3d.gd"]:
		assert_true(FileAccess.file_exists(out.path_join(f)), "missing " + f)
	assert_false(FileAccess.file_exists(out.path_join("_burstsmith/environment_keep_colors.tres")), "2D only")
	var text := FileAccess.get_file_as_string(out.path_join("boom.tscn"))
	assert_true("type=\"Node3D\"" in text)
	assert_true("path=\"res://fx3/_burstsmith/shaders3d/fire3d.gdshader\"" in text)
	assert_false("res://fx/" in text, "app paths must be rewritten")
	var pv := FileAccess.get_file_as_string(out.path_join("preview.tscn"))
	assert_true("preview_3d.gd" in pv and "heights = PackedFloat32Array(1.200, 0.900)" in pv, pv)
	var readme := FileAccess.get_file_as_string(out.path_join("README.md"))
	assert_true("(3D)" in readme and "ground_m" in readme)
	var man: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(out.path_join("burstsmith.json")))
	assert_eq(man.style.target, "3d")
	assert_true(man.effects[0].shake[0].has("m"))
	var set_back := FxSet.parse_text(FileAccess.get_file_as_string(out.path_join("burstsmith_set.json")))
	assert_true(set_back.ok and set_back.style.target == "3d")

func test_doc_switches_target_and_converts_distances() -> void:
	var doc = Doc.from_data({"style": {"name": "x"}, "effects": [{"name": "boom", "kind": "explosion", "ground_px": 100},
		{"name": "cut", "kind": "slash", "radius_px": 150}]})
	assert_true(doc != null)
	assert_eq(doc.set_target("3d"), "")
	assert_eq(doc.target(), "3d")
	assert_almost_eq(float(doc.raw_effect(0).ground_m), 1.2, 0.001)
	assert_almost_eq(float(doc.raw_effect(1).radius_m), 1.8, 0.001)
	assert_false(doc.raw_effect(0).has("ground_px"))
	assert_eq(doc.set_target("2d"), "")
	assert_eq(doc.target(), "2d")
	assert_false(doc.data.style.has("target"), "2D is the default and is not written")
	assert_almost_eq(float(doc.raw_effect(0).ground_px), 100.0, 0.001)
	assert_true(doc.undo())
	assert_eq(doc.target(), "3d")
	assert_eq(doc.set_airborne(0, true), "")
	assert_false(doc.raw_effect(0).has("ground_m"), "airborne drops the floor distance")
	var d3 = Doc.new_set("n", "ember", true, "3d")
	assert_eq(d3.target(), "3d")
	assert_eq(d3.effect_count(), 8)
