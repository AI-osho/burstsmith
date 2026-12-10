extends "res://tests/godot/test_case.gd"

const Doc := preload("res://app/doc.gd")

var tmp := ""

func after_each() -> void:
	if tmp != "" and FileAccess.file_exists(tmp):
		DirAccess.remove_absolute(tmp)

func _doc() -> RefCounted:
	return Doc.from_data({"style": {"preset": "ember"}, "effects": [
		{"name": "hit", "kind": "hit"}, {"name": "boom", "kind": "explosion", "candidates": 4}]})

func test_new_set_with_starter_is_clean_and_unpicked() -> void:
	var d = Doc.new_set("My set", "arcane", true)
	assert_true(d != null)
	assert_true(d.effect_count() >= 8, str(d.effect_count()))
	assert_eq(d.picked_count(), 0)
	assert_false(d.is_dirty(), "new sets start clean")
	assert_eq(d.parsed.style.preset, "arcane")
	assert_eq(Doc.new_set("x", "ember", false).effect_count(), 0)

func test_edit_undo_redo_and_dirty() -> void:
	var d = _doc()
	assert_eq(d.set_effect_value(0, "size", 1.5), "")
	assert_true(d.is_dirty())
	assert_eq(d.effect(0).size, 1.5)
	assert_true(d.undo())
	assert_eq(d.effect(0).size, 1.0)
	assert_false(d.is_dirty(), "undo back to the saved state is clean")
	assert_true(d.redo())
	assert_eq(d.effect(0).size, 1.5)

func test_invalid_edits_are_refused_and_change_nothing() -> void:
	var d = _doc()
	var err: String = d.set_effect_value(0, "size", 9.0)
	assert_true(err != "", "out of range")
	assert_false(d.can_undo())
	assert_true(d.rename_effect(0, "boom") != "", "duplicate name")
	assert_true(d.rename_effect(0, "Bad Name!") != "", "bad characters")
	assert_eq(d.effect(0).name, "hit")

func test_slider_edits_merge_into_one_undo_step() -> void:
	var d = _doc()
	for v in [1.1, 1.2, 1.3, 1.4]:
		d.set_effect_value(0, "size", v, "size")
	d.end_merge()
	d.set_effect_value(0, "size", 2.0, "size")
	assert_true(d.undo())
	assert_eq(d.effect(0).size, 1.4)
	assert_true(d.undo())
	assert_eq(d.effect(0).size, 1.0)
	assert_false(d.can_undo())

func test_pick_candidates_and_airborne() -> void:
	var d = _doc()
	assert_false(d.is_picked(1))
	assert_eq(d.pick(1, 4), "")
	assert_true(d.is_picked(1))
	assert_eq(d.set_candidates(1, 2), "")
	assert_eq(d.effect(1).pick, 2, "pick stays inside the candidates")
	d.set_effect_value(1, "ground_px", 40.0)
	assert_eq(d.set_airborne(1, true), "")
	assert_false(d.raw_effect(1).has("ground_px"), "airborne drops the floor distance")

func test_add_duplicate_remove_select() -> void:
	var d = _doc()
	d.select(0)
	assert_eq(d.add_effect("slash"), "")
	assert_eq(d.selected, 1)
	assert_eq(d.effect(1).kind, "slash")
	assert_eq(d.effect(1).candidates, 4)
	assert_eq(d.duplicate_effect(1), "")
	assert_eq(d.effect(2).name, "slash_2")
	assert_eq(d.remove_effect(2), "")
	assert_eq(d.effect_count(), 3)
	assert_eq(d.add_effect("hit"), "")
	assert_eq(d.effect(d.selected).name, "hit_2")

func test_save_and_open_round_trip() -> void:
	var d = _doc()
	d.pick(0, 2)
	tmp = OS.get_environment("TMPDIR").path_join("bs_doc_test_%d.json" % Time.get_ticks_usec())
	var r: Dictionary = d.save_to(tmp)
	assert_true(r.ok, str(r))
	assert_false(d.is_dirty())
	assert_eq(d.title(), tmp.get_file())
	var o := Doc.open_file(tmp)
	assert_true(o.ok, str(o))
	assert_eq(o.doc.effect(0).pick, 2)
	assert_false(o.doc.is_dirty())
	assert_false(FileAccess.file_exists(tmp.get_base_dir().path_join("." + tmp.get_file() + ".tmp")), "no temp file left")

func test_open_refuses_bad_files() -> void:
	tmp = OS.get_environment("TMPDIR").path_join("bs_doc_bad_%d.json" % Time.get_ticks_usec())
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	f.store_string("{\"style\": {}, \"effects\": [{\"name\": \"a\", \"kind\": \"nope\"}]}")
	f.close()
	var o := Doc.open_file(tmp)
	assert_false(o.ok)
	assert_true("kind" in o.error, o.error)
	assert_false(Doc.open_file(tmp + ".missing").ok)
