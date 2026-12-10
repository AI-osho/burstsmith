extends "res://tests/godot/test_case.gd"
## The fourteen effect kinds: every table knows every kind, the new kinds' options, building them in 2D and 3D,
## the new style presets, and the preview framing.

const FxSet := preload("res://fx/lib/fx_set.gd")
const Recipes := preload("res://fx/lib/recipes.gd")
const Style := preload("res://fx/lib/style.gd")
const Editor := preload("res://app/editor.gd")
const Framing := preload("res://app/framing.gd")
const T := preload("res://app/i18n.gd")

const NEW_KINDS := ["defeat", "muzzle", "dash", "heal", "levelup", "charge", "teleport", "slam"]

func test_every_table_knows_every_kind() -> void:
	assert_eq(Recipes.KINDS.size(), 14)
	assert_eq(FxSet.KINDS, Recipes.KINDS, "set file kinds and recipes agree")
	for k in NEW_KINDS:
		assert_true(k in Recipes.KINDS, k)
	for k in Recipes.KINDS:
		assert_has(FxSet.KIND_KEYS, k, "2D keys")
		assert_has(FxSet.KIND_KEYS_3D, k, "3D keys")
		assert_has(FxSet.TUNE_KEYS, k, "tuning keys")
		assert_has(Recipes.ANCHOR, k, "anchor")
		assert_has(Editor.KIND_NAMES, k, "app name")
		assert_true(T.JA.has(Editor.KIND_NAMES[k]), "Japanese name for %s" % k)

func test_add_menu_groups_list_every_kind_once() -> void:
	var listed := []
	for g in Editor.KIND_GROUPS:
		listed.append_array(g[1])
	assert_eq(listed.size(), Recipes.KINDS.size())
	for kd in Recipes.KINDS:
		assert_eq(listed.count(kd), 1, kd)
		assert_has(Editor.KIND_INFO, kd)

func test_direction_belongs_to_muzzle_and_dash_only() -> void:
	var p := FxSet.parse({"effects": [{"name": "shot", "kind": "muzzle", "direction_deg": 180},
		{"name": "jump", "kind": "dash", "direction_deg": -90}]})
	assert_true(p.ok, str(p))
	assert_almost_eq(Vector2(FxSet.recipe_opts(p.effects[0], 0).dir).x, -1.0, 0.001)
	assert_almost_eq(Vector2(FxSet.recipe_opts(p.effects[1], 0).dir).y, -1.0, 0.001)
	for k in ["heal", "levelup", "charge", "teleport", "slam", "defeat"]:
		var bad := FxSet.parse({"effects": [{"name": "x", "kind": k, "direction_deg": 90}]})
		assert_false(bad.ok, "%s refuses direction_deg" % k)
	var fire_heal := FxSet.parse({"effects": [{"name": "x", "kind": "heal", "fire": 1.5}]})
	assert_false(fire_heal.ok, "heal has no fire to tune")
	var fire_muzzle := FxSet.parse({"effects": [{"name": "x", "kind": "muzzle", "fire": 1.5}]})
	assert_true(fire_muzzle.ok, str(fire_muzzle))

func _count(n: Node, cls: String) -> int:
	var c := 1 if n.is_class(cls) else 0
	for ch in n.get_children():
		c += _count(ch, cls)
	return c

func test_new_kinds_build_in_2d_and_3d_for_every_strength() -> void:
	for target in ["2d", "3d"]:
		var style := Style.get_style("ember")
		style.target = target
		for k in NEW_KINDS:
			for tier in [1, 2, 3]:
				var fx: Node = Recipes.build(k, tier, style, {})
				assert_true(fx != null, "%s %s %d" % [target, k, tier])
				if fx == null:
					continue
				assert_true(float(fx.duration) > 0.2 and float(fx.duration) < 2.5, "%s %s duration" % [k, target])
				var parts := _count(fx, "GPUParticles2D" if target == "2d" else "GPUParticles3D")
				assert_true(parts >= 1, "%s %s %d has particles" % [target, k, tier])
				fx.free()

func test_dash_jump_spreads_dust_to_both_sides() -> void:
	var style := Style.get_style("ember")
	var jump: Node = Recipes.build("dash", 2, style, {"dir": Vector2.UP})
	assert_true(jump.has_node("DustL") and jump.has_node("DustR"), "a jump kicks dust both ways")
	jump.free()
	var run: Node = Recipes.build("dash", 2, style, {"dir": Vector2.RIGHT})
	assert_true(run.has_node("Kick") and not run.has_node("DustL"), "a dash kicks dust behind")
	run.free()

func test_floor_rings_lie_on_the_floor_in_3d() -> void:
	var style := Style.get_style("life")
	style.target = "3d"
	var fx: Node = Recipes.build("heal", 2, style, {})
	var ring := fx.get_node("FloorRing") as Node3D
	assert_almost_eq(ring.rotation.x, -PI * 0.5, 0.001, "lies flat")
	assert_true(ring.position.y > 0.0 and ring.position.y < 0.1, "just above the floor")
	fx.free()

func test_charge_releases_late() -> void:
	var fx: Node = Recipes.build("charge", 2, Style.get_style("ember"), {})
	# the release sparks start at about 70 % of the effect, after the gathering
	var rel := float(fx.get_node("Release").get_meta("start"))
	assert_true(rel > float(fx.duration) * 0.55 and rel < float(fx.duration) * 0.85, "release at %.2f of %.2f" % [rel, fx.duration])
	assert_true(float(fx.get_node("Gather2").get_meta("start")) < rel, "gathering comes first")
	fx.free()

func test_new_style_presets() -> void:
	for name in ["life", "holy", "volt"]:
		assert_has(Style.STYLES, name)
		var st := Style.get_style(name)
		assert_eq(st.name, name)
		for role in ["core", "hot", "mid", "dark", "smoke"]:
			assert_has(st.palette, role, "%s %s" % [name, role])
		assert_true(T.JA.has(name.capitalize()), "Japanese name for %s" % name)
	var p := FxSet.parse({"style": {"preset": "volt"}, "effects": [{"name": "zap", "kind": "hit"}]})
	assert_true(p.ok, str(p))

func test_framing_holds_every_kind() -> void:
	for k in Recipes.KINDS:
		var e := {"kind": k, "strength": 2, "size": 1.0}
		var f: Dictionary = Framing.frame(e, 1.0)
		var box: Rect2 = f.box
		assert_true(box.size.x > 50 and box.size.y > 50, "%s has a box" % k)
		if Recipes.ANCHOR[k] == "floor":
			assert_almost_eq(float(f.floor), 0.0, 0.001, "%s stands on the floor" % k)
			assert_true(box.end.y > 0.0 and box.end.y < box.size.y * 0.2, "%s: little below the floor" % k)
	var right: Rect2 = Framing.frame({"kind": "muzzle", "strength": 2, "size": 1.0, "direction_deg": 0.0}, 1.0).box
	var left: Rect2 = Framing.frame({"kind": "muzzle", "strength": 2, "size": 1.0, "direction_deg": 180.0}, 1.0).box
	assert_true(right.end.x > -right.position.x, "a shot to the right reaches right")
	assert_true(-left.position.x > left.end.x, "a shot to the left reaches left")
