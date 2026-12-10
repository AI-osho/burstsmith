extends "res://tests/godot/test_case.gd"

const FxSet := preload("res://fx/lib/fx_set.gd")

func _mk(effects: Array, style := {}) -> Dictionary:
	return FxSet.parse({"style": style, "effects": effects})

func test_minimal_set_gets_defaults() -> void:
	var r := _mk([{"name": "boom", "kind": "explosion"}])
	assert_true(r.ok, str(r))
	var e: Dictionary = r.effects[0]
	assert_eq(e.strength, 2)
	assert_eq(e.candidates, 3)
	assert_eq(e.pick, 1)
	assert_eq(e.ground_px, 62.0)
	assert_eq(e.airborne, false)
	assert_eq(r.style.name, "ember")

func test_strength_words_and_numbers() -> void:
	var r := _mk([{"name": "a", "kind": "hit", "strength": "heavy"}, {"name": "b", "kind": "hit", "strength": 1}])
	assert_true(r.ok, str(r))
	assert_eq(r.effects[0].strength, 3)
	assert_eq(r.effects[1].strength, 1)
	assert_false(_mk([{"name": "a", "kind": "hit", "strength": 4}]).ok)
	assert_false(_mk([{"name": "a", "kind": "hit", "strength": "huge"}]).ok)

func test_unknown_and_wrong_kind_keys_are_refused() -> void:
	var r := _mk([{"name": "a", "kind": "hit", "colour": "red"}])
	assert_false(r.ok)
	assert_true("colour" in r.error, r.error)
	r = _mk([{"name": "a", "kind": "pickup", "direction_deg": 90}])
	assert_false(r.ok)
	assert_true("hit, guard" in r.error, r.error)
	assert_false(FxSet.parse({"style": {}, "effects": [{"name": "a", "kind": "hit"}], "extra": 1}).ok)
	assert_false(_mk([{"name": "a", "kind": "hit"}], {"glow": 2}).ok)

func test_ranges_and_names() -> void:
	assert_false(_mk([{"name": "a", "kind": "hit", "size": 9}]).ok)
	assert_false(_mk([{"name": "a", "kind": "hit", "candidates": 5}]).ok)
	assert_false(_mk([{"name": "a", "kind": "hit", "candidates": 2, "pick": 3}]).ok)
	assert_false(_mk([{"name": "Hit Big", "kind": "hit"}]).ok)
	assert_false(_mk([{"name": "../x", "kind": "hit"}]).ok)
	assert_false(_mk([{"name": "a", "kind": "hit"}, {"name": "a", "kind": "guard"}]).ok)
	assert_false(_mk([{"name": "a", "kind": "slash", "swing_from_deg": 0, "swing_to_deg": 10}]).ok)
	assert_false(_mk([{"name": "a", "kind": "explosion", "airborne": true, "ground_px": 40}]).ok)
	assert_false(_mk([]).ok)

func test_palette_override_keeps_the_rest_of_the_preset() -> void:
	var r := _mk([{"name": "a", "kind": "hit"}], {"preset": "arcane", "palette": {"core": "#ffffff"}, "brightness": 1.5})
	assert_true(r.ok, str(r))
	assert_eq(r.style.palette.core, "#FFFFFF")
	assert_eq(r.style.palette.mid, "#7A4DFF")
	assert_eq(r.style.hdr, 1.5)
	assert_false(_mk([{"name": "a", "kind": "hit"}], {"palette": {"core": "not a colour"}}).ok)
	assert_false(_mk([{"name": "a", "kind": "hit"}], {"preset": "neon"}).ok)

func test_recipe_options() -> void:
	var r := _mk([{"name": "a", "kind": "hit", "direction_deg": 90}, {"name": "b", "kind": "explosion", "airborne": true}])
	var o := FxSet.recipe_opts(r.effects[0], 2)
	assert_true(o.dir.is_equal_approx(Vector2.DOWN), str(o.dir))
	assert_eq(o.variant, 2)
	assert_eq(FxSet.recipe_opts(r.effects[1], 0).ground_y, 0.0)

func test_bad_json_text() -> void:
	var r := FxSet.parse_text("{\"style\": {}, ")
	assert_false(r.ok)
	assert_true("not valid JSON" in r.error, r.error)

func test_small_games_and_lights_switch() -> void:
	var r := _mk([{"name": "a", "kind": "hit"}], {"size": 0.1, "lights": false})
	assert_true(r.ok, str(r))
	assert_eq(r.style.size, 0.1)
	assert_eq(r.style.lights, false)
	assert_false(_mk([{"name": "a", "kind": "hit"}], {"size": 0.09}).ok, "below 0.1")
	assert_false(_mk([{"name": "a", "kind": "hit"}], {"lights": "no"}).ok, "lights must be a bool")
	assert_eq(_mk([{"name": "a", "kind": "hit"}]).style.lights, true)

func test_tuning_keys_per_kind() -> void:
	var r := _mk([{"name": "a", "kind": "explosion", "sparks": 1.5, "smoke": 0.5, "fire": 2.0, "flash": 0.25, "brightness": 1.2}])
	assert_true(r.ok, str(r))
	assert_eq(r.effects[0].fire, 2.0)
	assert_eq(r.effects[0].brightness, 1.2)
	var bad := _mk([{"name": "a", "kind": "land", "fire": 1.5}])
	assert_false(bad.ok)
	assert_true("explosion" in bad.error, bad.error)
	assert_false(_mk([{"name": "a", "kind": "hit", "sparks": 2.5}]).ok, "range")
	var o := FxSet.recipe_opts(r.effects[0], 0)
	assert_eq(o.tune.fire, 2.0)
	assert_eq(o.tune.spark, 1.5)

func test_to_dict_round_trip() -> void:
	var src := {"style": {"preset": "arcane", "size": 0.5, "lights": false, "palette": {"hot": "#112233"}},
		"effects": [{"name": "b", "kind": "explosion", "airborne": true, "smoke": 0.5},
			{"name": "s", "kind": "slash", "swing_from_deg": -37, "swing_to_deg": -177, "candidates": 4, "pick": 3},
			{"name": "h", "kind": "hit", "strength": "heavy", "direction_deg": 90}]}
	var p := FxSet.parse(src)
	assert_true(p.ok, str(p))
	var d := FxSet.to_dict(p)
	var p2 := FxSet.parse(JSON.parse_string(JSON.stringify(d)))
	assert_true(p2.ok, str(p2))
	assert_eq(JSON.stringify(FxSet.to_dict(p2)), JSON.stringify(d))
	assert_eq(d.style.preset, "arcane")
	assert_false(d.effects[0].has("ground_px"), "airborne explosion has no ground_px")
