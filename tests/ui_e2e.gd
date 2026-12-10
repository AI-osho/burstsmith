extends SceneTree
## Real-window UI test of the BurstSmith app. Drives the app only with input events (mouse batches, keys, typed
## text), replaces native file panels with an answers queue, counts engine errors, and saves a screenshot per step.
##   godot --path <copy with override.cfg> --position 0,0 -s res://tests/ui_e2e.gd -- --out=<abs dir> [--work=<abs dir>]
## Prints "E2E PASS n" or "E2E FAIL ..." and exits 0 / 1.

const Picker := preload("res://app/file_picker.gd")
const Th := preload("res://app/theme.gd")
const Settings := preload("res://app/settings.gd")
const T := preload("res://app/i18n.gd")
const FxSet := preload("res://fx/lib/fx_set.gd")

var out := ""
var work := ""
var app: Control
var failures: Array[String] = []
var checks := 0
var step := 0
var errors := 0

class ErrLog extends Logger:
	var count := 0
	var lines: Array[String] = []
	var mutex := Mutex.new()
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, editor_notify: bool,
			error_type: int, script_backtrace: Array[ScriptBacktrace]) -> void:
		mutex.lock()
		count += 1
		lines.append("%s:%d %s %s" % [file, line, code, rationale])
		mutex.unlock()
	func _log_message(message: String, error: bool) -> void:
		if error and not message.begins_with("BurstSmith: "):
			mutex.lock()
			count += 1
			lines.append(message.strip_edges())
			mutex.unlock()

var log := ErrLog.new()

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--work="): work = a.substr(7)
	if out == "":
		out = OS.get_environment("TMPDIR").path_join("bs_e2e")
	if work == "":
		work = out.path_join("work")
	DirAccess.make_dir_recursive_absolute(out)
	DirAccess.make_dir_recursive_absolute(work)
	OS.add_logger(log)
	Picker.test_mode = true
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1440, 900)
	load("res://app/main.gd").ui_scale_override = 1.0
	var ps: PackedScene = load("res://app/main.tscn")
	app = ps.instantiate()
	root.add_child(app)
	current_scene = app
	await frames(10)
	var mode := OS.get_environment("BS_E2E_MODE")
	if mode == "shots":
		await shots_only()
	elif mode == "tour":
		await tour()
	else:
		await scenario()
	finish()

# ---------------------------------------------------------------- helpers

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot(name: String) -> void:
	step += 1
	app.queue_redraw()
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	# the root viewport is HDR 2D: its image is linear
	img.convert(Image.FORMAT_RGBA8)
	img.linear_to_srgb()
	img.save_png(out.path_join("%02d_%s.png" % [step, name]))

func check(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures.append(what)
		print("  FAIL ", what)

func find(pred: Callable, from: Node = null) -> Node:
	if from == null:
		from = app
	for c in from.get_children():
		if pred.call(c):
			return c
		var r := find(pred, c)
		if r != null:
			return r
	return null

func find_all(pred: Callable, from: Node = null, acc: Array = []) -> Array:
	if from == null:
		from = app
	for c in from.get_children():
		if pred.call(c):
			acc.append(c)
		find_all(pred, c, acc)
	return acc

func button(text: String) -> Button:
	return find(func(c): return c is Button and c.is_visible_in_tree() and c.text == text) as Button

## Scrolls the panel that holds `c` (if any) so `c` is on screen.
func reveal(c: Control) -> void:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			(p as ScrollContainer).ensure_control_visible(c)
			break
		p = p.get_parent()
	await frames(3)

## A button inside the open dialog (the screen behind it may have one with the same text).
func modal_button(text: String) -> Button:
	if app._modal == null:
		return null
	return find(func(c): return c is Button and c.is_visible_in_tree() and c.text == text, app._modal) as Button

func label_with(text: String) -> Label:
	return find(func(c): return c is Label and c.is_visible_in_tree() and text in c.text) as Label

func click_at(p: Vector2, double := false) -> void:
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	Input.parse_input_event(m)
	var d := InputEventMouseButton.new()
	d.button_index = MOUSE_BUTTON_LEFT
	d.pressed = true
	d.position = p
	d.global_position = p
	d.double_click = double
	Input.parse_input_event(d)
	var u := InputEventMouseButton.new()
	u.button_index = MOUSE_BUTTON_LEFT
	u.pressed = false
	u.position = p
	u.global_position = p
	Input.parse_input_event(u)
	await frames(3)

func click(c: Control) -> void:
	if c == null:
		check(false, "control to click exists")
		return
	await click_at(c.get_global_rect().get_center())

func key(code: Key, cmd := false, shift := false, unicode := 0) -> void:
	for pressed in [true, false]:
		var k := InputEventKey.new()
		k.keycode = code
		k.physical_keycode = code
		k.pressed = pressed
		k.meta_pressed = cmd
		k.shift_pressed = shift
		k.unicode = unicode if pressed else 0
		Input.parse_input_event(k)
		await frames(1)
	await frames(2)

func type_text(s: String) -> void:
	for ch in s:
		await key(OS.find_keycode_from_string(ch.to_upper()) if ch != "_" else KEY_UNDERSCORE, false, false, ch.unicode_at(0))

func finish() -> void:
	await frames(5)
	OS.remove_logger(log)
	var ok := failures.is_empty() and log.count == 0
	if log.count > 0:
		for l in log.lines.slice(0, 10):
			print("  ENGINE ERROR ", l)
	print("E2E %s checks=%d failures=%d engine_errors=%d shots=%d" % ["PASS" if ok else "FAIL", checks, failures.size(), log.count, step])
	quit(0 if ok else 1)

# ---------------------------------------------------------------- scenarios

## A short paced walk through the app for a screen recording (run with --write-movie).
func tour() -> void:
	await frames(150)
	var new_btns := find_all(func(c): return c is Button and c.is_visible_in_tree() and c.text == "New set")
	await click(new_btns[-1])
	await frames(70)
	await click(button("Create"))
	await frames(150)
	await key(KEY_2, false, false, 50)
	await frames(90)
	await click(button("Next effect to pick →"))
	await frames(160)
	await key(KEY_3, false, false, 51)
	await frames(80)
	await click(list_row("explosion_medium"))
	await frames(200)
	await click(button("Heavy"))
	await frames(200)
	var s := slider_in("Smoke")
	if s != null:
		await drag(s, 50.0)
	await frames(160)
	await click(button("Stage"))
	await frames(200)
	await key(KEY_1, false, false, 49)
	await frames(60)
	await click(list_row("slash"))
	await frames(170)
	await key(KEY_4, false, false, 52)
	await frames(90)
	await click(button("日本語"))
	await frames(160)
	await click(button("EN"))
	await frames(40)
	await key(KEY_E, true)
	await frames(150)
	await key(KEY_ESCAPE)
	await frames(30)

func shots_only() -> void:
	await shot("home")
	await click(button("Demo"))
	await frames(40)
	await key(KEY_SPACE)
	await frames(14)
	await shot("editor")

func doc():
	return app.doc

func editor():
	return app.editor

func slider_in(title: String) -> HSlider:
	var row := find(func(c): return (c is VBoxContainer and c.has_meta("slider") and c.is_visible_in_tree()
		and (c.get_child(0).get_child(0) as Label).text == title))
	return row.get_meta("slider") if row != null else null

func drag(s: HSlider, dx: float) -> void:
	var r := s.get_global_rect()
	var ratio := (s.value - s.min_value) / (s.max_value - s.min_value)
	var p := Vector2(r.position.x + ratio * r.size.x, r.get_center().y)
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	Input.parse_input_event(m)
	var d := InputEventMouseButton.new()
	d.button_index = MOUSE_BUTTON_LEFT
	d.pressed = true
	d.position = p
	d.global_position = p
	Input.parse_input_event(d)
	await frames(2)
	for i in 6:
		var mm := InputEventMouseMotion.new()
		mm.position = p + Vector2(dx * (i + 1) / 6.0, 0)
		mm.global_position = mm.position
		mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		mm.relative = Vector2(dx / 6.0, 0)
		Input.parse_input_event(mm)
		await frames(1)
	var u := InputEventMouseButton.new()
	u.button_index = MOUSE_BUTTON_LEFT
	u.pressed = false
	u.position = p + Vector2(dx, 0)
	u.global_position = u.position
	Input.parse_input_event(u)
	await frames(4)

func list_row(name: String) -> Control:
	var l := find(func(c): return (c is Label and c.is_visible_in_tree() and c.text == name
		and c.get_parent() is VBoxContainer and c.get_parent().get_parent() is HBoxContainer))
	return l.get_parent().get_parent().get_parent() if l != null else null

func audit(tag: String) -> void:
	var win := Rect2(Vector2.ZERO, Vector2(root.size))
	var bad := []
	for c in find_all(func(c): return c is Control and c.is_visible_in_tree()):
		var ctl := c as Control
		if _inside_scroll(ctl):
			continue
		var r := ctl.get_global_rect()
		if r.size.x > 0 and r.size.y > 0 and not win.grow(1).encloses(r):
			bad.append("%s outside %s" % [ctl.get_path(), r])
		if (ctl is Button or (ctl is Label and not ctl.autowrap_mode and not ctl.clip_text)) and r.size.x + 1 < ctl.get_combined_minimum_size().x:
			bad.append("%s narrower than its text" % ctl.get_path())
	check(bad.is_empty(), "%s layout: %s" % [tag, ", ".join(bad.slice(0, 5))])

## Inside a scrolled panel, or an effect's own nodes inside a preview's SubViewport (not part of the window layout).
func _inside_scroll(c: Node) -> bool:
	var p := c.get_parent()
	while p != null and p != app:
		if p is ScrollContainer or p is SubViewport:
			return true
		p = p.get_parent()
	return false

func make_game_project(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir.path_join("project.godot"), FileAccess.WRITE)
	f.store_string("config_version=5\n\n[application]\nconfig/name=\"Game\"\n\n[rendering]\nrenderer/rendering_method=\"gl_compatibility\"\n")
	f.close()

func scenario() -> void:
	# --- home
	await shot("home")
	check(button("Demo") != null and button("Open…") != null, "home has Demo and Open")
	audit("home en")
	# --- new set (Arcane, action starter)
	var new_btns := find_all(func(c): return c is Button and c.is_visible_in_tree() and c.text == "New set")
	await click(new_btns[-1])
	await frames(3)
	await shot("new_set_modal")
	check(app.has_modal(), "new-set dialog opens")
	await click(button("Arcane"))
	await click(button("Create"))
	await frames(20)
	check(doc() != null and doc().effect_count() == 8, "a new set with the 8 starter effects")
	check(doc() != null and doc().parsed.style.preset == "arcane", "arcane style chosen")
	check(not doc().is_dirty(), "a new set starts clean")
	await key(KEY_SPACE)
	await frames(10)
	await shot("editor_new_arcane")
	audit("editor en")
	# --- pick with a key and with a click
	await key(KEY_2, false, false, 50)
	check(doc().is_picked(0) and doc().effect(0).pick == 2, "key 2 picks candidate 2")
	var tiles := find_all(func(c): return c.has_signal("chosen"))
	check(tiles.size() == 3, "three candidate tiles (got %d)" % tiles.size())
	await click(tiles[2])
	check(doc().effect(0).pick == 3, "clicking tile 3 picks it")
	check(tiles[2].picked and not tiles[1].picked, "the picked tile is marked")
	var nb := button("Next effect to pick →")
	check(nb != null, "after a pick, a button leads to the next effect")
	await click(nb)
	check(doc().selected == 1, "Next effect goes to the next unpicked one")
	await key(KEY_UP)
	await shot("picked_3")
	# --- choose effects in the list
	await key(KEY_DOWN)
	check(doc().selected == 1, "Down selects the next effect")
	await click(list_row("explosion_medium"))
	await frames(5)
	check(doc().selected == 3, "clicking a row selects it")
	await key(KEY_SPACE)
	await frames(18)
	await shot("explosion")
	# --- frame time with four heavy explosions playing (1440x900 window)
	await click(button("4"))
	await click(button("Heavy"))
	await key(KEY_SPACE)
	await frames(12)
	var t0 := Time.get_ticks_usec()
	await frames(60)
	var ms := (Time.get_ticks_usec() - t0) / 60000.0
	print("PERF four heavy explosions: %.2f ms per frame" % ms)
	check(ms < 33.4, "four heavy explosions keep 30+ fps (%.1f ms)" % ms)
	await key(KEY_Z, true)
	await key(KEY_Z, true)
	# --- strength, undo, redo
	await click(button("Heavy"))
	await frames(3)
	check(doc().effect(3).strength == 3, "Heavy sets strength 3")
	await key(KEY_Z, true)
	check(doc().effect(3).strength == 2, "⌘Z undoes")
	await key(KEY_Z, true, true)
	check(doc().effect(3).strength == 3, "⇧⌘Z redoes")
	# --- slider drag is one undo step
	var s := slider_in("Smoke")
	check(s != null, "Smoke slider shown for an explosion")
	if s != null:
		var before: float = doc().effect(3).smoke
		await drag(s, 60.0)
		await frames(10)
		check(doc().effect(3).smoke > before, "dragging Smoke raises it (%s -> %s)" % [before, doc().effect(3).smoke])
		await key(KEY_Z, true)
		check(is_equal_approx(doc().effect(3).smoke, before), "one ⌘Z undoes the whole drag")
	check(slider_in("Fire") != null, "Fire slider for an explosion")
	await click(list_row("pickup_gem"))
	await frames(5)
	check(slider_in("Fire") == null and slider_in("Smoke") == null, "no Fire/Smoke sliders for a pickup")
	# --- add an effect from the menu (keyboard in the popup)
	var add := find(func(c): return c is MenuButton and c.text == "+ Add effect") as MenuButton
	var n0: int = doc().effect_count()
	await click(add)
	await frames(3)
	check(add.get_popup().visible, "Add menu opens")
	var pm_add := add.get_popup()
	var kinds_listed := 0
	for it in pm_add.item_count:
		if not pm_add.is_item_separator(it):
			kinds_listed += 1
	check(kinds_listed == 14, "the Add menu lists all 14 kinds (%d)" % kinds_listed)
	var slash_id := FxSet.KINDS.find("slash")
	for i in 20:
		var f := pm_add.get_focused_item()
		if f >= 0 and pm_add.get_item_id(f) == slash_id:
			break
		await key(KEY_DOWN)
	await key(KEY_ENTER)
	await frames(5)
	check(doc().effect_count() == n0 + 1 and doc().effect(doc().selected).kind == "slash", "a slash was added")
	# --- rename it
	var name_edit := find(func(c): return c is LineEdit and c.is_visible_in_tree()) as LineEdit
	await click(name_edit)
	await key(KEY_A, true)
	await type_text("big_swing")
	await key(KEY_ENTER)
	await frames(5)
	check(doc().effect(doc().selected).name == "big_swing", "renamed by typing (%s)" % doc().effect(doc().selected).name)
	await click(button("Mirror (face the other way)"))
	await frames(3)
	check(is_equal_approx(doc().effect(doc().selected).swing_to_deg, -177.0), "mirror flips the swing")
	await key(KEY_SPACE)
	await frames(10)
	await shot("slash_added")
	# --- delete and bring back
	var n1: int = doc().effect_count()
	await click(find(func(c): return c.has_signal("chosen")))  # focus off the name field
	await key(KEY_BACKSPACE)
	check(doc().effect_count() == n1 - 1, "⌫ deletes the effect")
	await key(KEY_Z, true)
	check(doc().effect_count() == n1, "⌘Z brings it back")
	# --- backgrounds, speed, actual size
	await click(button("Bright"))
	check(editor().bg_mode == "bright", "Bright background")
	Picker.answers.append(ProjectSettings.globalize_path("res://stage/background.png"))
	await click(button("Game…"))
	await frames(5)
	check(editor().bg_mode == "game", "Game picture background")
	await click(button("½×"))
	check(is_equal_approx(Engine.time_scale, 0.5), "half speed")
	await click(button("1×"))
	await click(button("Actual size"))
	check(not editor().fit, "actual size")
	await key(KEY_SPACE)
	await frames(12)
	await shot("game_bg_actual")
	await click(button("Fit"))
	await click(button("Dark"))
	# --- save
	var set_path := work.path_join("test_set.json")
	Picker.answers.append(set_path)
	await key(KEY_S, true)
	await frames(5)
	check(FileAccess.file_exists(set_path), "⌘S saves the set")
	check(not doc().is_dirty() and doc().path == set_path, "saved state")
	check(label_with("Saved") != null, "title bar says Saved")
	# --- export (Compatibility project: warnings, still exports)
	var game := work.path_join("game")
	make_game_project(game)
	await key(KEY_E, true)
	await frames(3)
	check(app.has_modal(), "⌘E opens the export dialog")
	Picker.answers.append(game)
	await click(button("Choose…"))
	await frames(5)
	check(label_with("Compatibility") != null, "warns about the Compatibility renderer")
	await shot("export_dialog")
	await click(button("Export"))
	await frames(10)
	check(app.has_modal() and label_with("Exported") != null, "export shows the result")
	check(label_with("hdr_2d") != null, "the result repeats what the project still needs")
	await shot("export_result")
	await click(button("Close"))
	check(not app.has_modal(), "Close closes the result")
	check(label_with("Exported to res://fx") != null, "next steps shows the export as done")
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(game.path_join("fx/burstsmith.json")))
	check(m != null and m.effects.size() == doc().effect_count(), "manifest lists every effect")
	check(FileAccess.file_exists(game.path_join("fx/hit_light.tscn")), "scenes written")
	check(not DirAccess.dir_exists_absolute(game.path_join("fx/_candidates")) or DirAccess.get_files_at(game.path_join("fx/_candidates")).is_empty(), "no candidates by default")
	check(m != null and int(m.effects[0].pick) == 3, "the pick reaches the export")
	await shot("exported")
	# --- Japanese
	await click(button("日本語"))
	await frames(10)
	check(label_with("エフェクト") != null, "Japanese UI")
	await key(KEY_SPACE)
	await frames(10)
	await shot("editor_ja")
	audit("editor ja")
	await key(KEY_SLASH, true)
	await frames(3)
	check(app.has_modal(), "⌘/ shows the shortcuts")
	await shot("help_ja")
	await key(KEY_ESCAPE)
	check(not app.has_modal(), "Escape closes it")
	# --- minimum window size, both languages
	get_window_size(Vector2i(1180, 720))
	await frames(10)
	await shot("min_ja")
	audit("min ja")
	await click(button("EN"))
	await frames(10)
	await shot("min_en")
	audit("min en")
	get_window_size(Vector2i(1440, 900))
	await frames(5)
	# --- unsaved changes on the way home
	await click(button("Heavy"))
	await frames(3)
	check(doc().is_dirty(), "an edit makes the set dirty")
	await key(KEY_W, true)
	await frames(3)
	check(app.has_modal(), "leaving with unsaved changes asks first")
	await shot("unsaved_prompt")
	await click(button("Cancel"))
	check(doc() != null, "Cancel stays")
	await key(KEY_W, true)
	await click(button("Don't save"))
	await frames(5)
	check(doc() == null, "Don't save goes home")
	check(label_with("test_set.json") != null, "the saved set is in Recent")
	await shot("home_recent")
	# --- reopen from Recent
	await click(button("Open"))
	await frames(10)
	check(doc() != null and doc().effect(0).pick == 3, "reopened from Recent with its picks")
	await scenario_3d()

## A set for a 3D game: new-set dialog, 3D previews, metres, switching back and forth, export.
func scenario_3d() -> void:
	await key(KEY_N, true)
	await frames(3)
	check(app.has_modal(), "⌘N opens the new-set dialog")
	await click(modal_button("3D game"))
	await click(button("Create"))
	await frames(20)
	check(doc() != null and doc().target() == "3d", "a set for a 3D game")
	await key(KEY_SPACE)
	await frames(24)
	var t3 := find_all(func(c): return c.has_signal("chosen"))
	check(t3.size() == 3 and t3[0].view.fx is Node3D and t3[0].view.target == "3d", "3D candidates play as 3D scenes")
	var gb := button("Game…")
	var ab := button("Actual size")
	check(gb != null and gb.disabled and ab != null and ab.disabled, "game picture and actual size are off for 3D sets")
	await shot("editor_3d")
	audit("editor 3d")
	await click(list_row("explosion_medium"))
	await frames(5)
	await key(KEY_SPACE)
	await frames(30)
	check(slider_in("Floor below the centre") != null and doc().effect(doc().selected).has("ground_m"),
		"the explosion's floor distance is in metres")
	await shot("explosion_3d")
	# four heavy 3D explosions at once
	await click(button("4"))
	await click(button("Heavy"))
	await key(KEY_SPACE)
	await frames(12)
	var t0 := Time.get_ticks_usec()
	await frames(60)
	var ms := (Time.get_ticks_usec() - t0) / 60000.0
	print("PERF four heavy 3D explosions: %.2f ms per frame" % ms)
	check(ms < 33.4, "four heavy 3D explosions keep 30+ fps (%.1f ms)" % ms)
	await click(button("Bright"))
	await frames(20)
	await shot("explosion_3d_day")
	await click(button("Stage"))
	await key(KEY_SPACE)
	await frames(30)
	await shot("explosion_3d_stage")
	await click(button("Dark"))
	# switch the set to 2D and back: distances are carried over
	var g3: float = doc().effect(doc().selected).ground_m
	var b2 := button("2D game")
	if b2:
		await reveal(b2)
	await click(b2)
	await frames(20)
	check(doc().target() == "2d" and doc().effect(doc().selected).has("ground_px"), "switching to 2D gives pixels")
	check(find_all(func(c): return c.has_signal("chosen"))[0].view.fx is Node2D, "2D candidates again")
	await key(KEY_Z, true)
	await frames(5)
	check(doc().target() == "3d" and is_equal_approx(doc().effect(doc().selected).ground_m, g3), "⌘Z goes back to 3D")
	# export to a Forward+ project
	var game3 := work.path_join("game3d")
	DirAccess.make_dir_recursive_absolute(game3)
	var f := FileAccess.open(game3.path_join("project.godot"), FileAccess.WRITE)
	f.store_string("config_version=5\n\n[application]\nconfig/name=\"Game3D\"\n")
	f.close()
	await key(KEY_E, true)
	await frames(3)
	Picker.answers.append(game3)
	await click(button("Choose…"))
	await frames(5)
	check(label_with("Glow") != null, "the export dialog asks for glow in 3D")
	check(label_with("hdr_2d") == null, "no HDR 2D advice for a 3D set")
	var folder: LineEdit = find(func(c): return c is LineEdit and c.is_visible_in_tree() and c.text.begins_with("res://"))
	if folder:
		folder.text = "res://fx3d"
	await shot("export_dialog_3d")
	await click(button("Export"))
	await frames(10)
	check(app.has_modal() and label_with("Exported") != null, "3D export shows the result")
	await shot("export_result_3d")
	await click(button("Close"))
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(game3.path_join("fx3d/burstsmith.json")))
	check(m != null and m.style.target == "3d" and m.effects.size() == doc().effect_count(), "3D manifest lists every effect")
	var sc := FileAccess.get_file_as_string(game3.path_join("fx3d/explosion_medium.tscn"))
	check("type=\"Node3D\"" in sc and "shaders3d/" in sc, "3D scenes written")
	check(FileAccess.file_exists(game3.path_join("fx3d/_burstsmith/runtime/preview_3d.gd")), "3D preview written")
	await scenario_kinds()
	await scenario_themes()

## Adds an effect of `kind` from the "+ Add effect" menu with a real click and the keyboard.
func add_kind(kind: String) -> void:
	var add := find(func(c): return c is MenuButton and c.is_visible_in_tree() and c.text == "+ Add effect") as MenuButton
	check(add != null, "the Add menu is there")
	if add == null:
		return
	await click(add)
	await frames(3)
	var pm := add.get_popup()
	check(pm.visible, "Add menu opens for %s" % kind)
	if not pm.visible:
		return
	var id := FxSet.KINDS.find(kind)
	for i in 24:
		var f := pm.get_focused_item()
		if f >= 0 and pm.get_item_id(f) == id:
			break
		await key(KEY_DOWN)
	await key(KEY_ENTER)
	await frames(8)

## The new kinds in the app: adding them, their own controls, and playing them (3D set at this point).
func scenario_kinds() -> void:
	var n0: int = doc().effect_count()
	await add_kind("muzzle")
	check(doc().effect_count() == n0 + 1 and doc().effect(doc().selected).kind == "muzzle", "a muzzle flash was added")
	check(label_with("Direction of the shot") != null, "the muzzle flash has direction buttons")
	await key(KEY_SPACE)
	await frames(12)
	await shot("kind_muzzle_3d")
	await add_kind("heal")
	check(doc().effect(doc().selected).kind == "heal", "a heal was added")
	check(label_with("Direction of the") == null, "a heal has no direction")
	await key(KEY_SPACE)
	await frames(30)
	await shot("kind_heal_3d")
	await add_kind("slam")
	await key(KEY_SPACE)
	await frames(10)
	await shot("kind_slam_3d")
	await add_kind("dash")
	check(label_with("Direction of the move") != null, "a dash has direction buttons")
	var up := button("↑")
	var has_up := up != null
	if has_up:
		await reveal(up)
		await click(up)
		await frames(5)
	# (the inspector is rebuilt after the click, so `up` is freed by now)
	check(has_up and is_equal_approx(fposmod(float(doc().effect(doc().selected).direction_deg), 360.0), 270.0),
		"↑ makes it a jump (%s)" % doc().effect(doc().selected).direction_deg)
	await key(KEY_SPACE)
	await frames(10)
	await shot("kind_jump_3d")
	check(doc().effect_count() == n0 + 4, "four new effects in the set")

## Opens the Theme menu with a real click and picks item `index` with the keyboard (refuses to send keys when the
## menu did not open).
func theme_menu_pick(index: int) -> void:
	var mb := find(func(c): return c is MenuButton and c.is_visible_in_tree() and (c.text.begins_with("Theme") or c.text.begins_with("テーマ"))) as MenuButton
	check(mb != null, "the Theme menu is in the top bar")
	if mb == null:
		return
	await click(mb)
	await frames(3)
	var pm := mb.get_popup()
	check(pm.visible, "the Theme menu opens")
	if not pm.visible:
		return
	for i in 12:
		if pm.get_focused_item() == index:
			break
		await key(KEY_DOWN)
	check(pm.get_focused_item() == index, "theme menu item %d focused" % index)
	await key(KEY_ENTER)
	await frames(6)

## Pixel text: the area of the effect's name holds only a few colours (panel, ink, shadow); smoothed text has many.
func text_colours() -> int:
	var l: Label = app.editor._head_name
	app.queue_redraw()
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	var r := Rect2i(l.get_global_rect())
	var seen := {}
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			seen[img.get_pixel(x, y).to_html()] = true
	return seen.size()

## The app's themes: Crystal by default, chosen in the Theme menu and saved; pixel-sharp text; the layout holds at
## the minimum size in both languages; the set and its undo history survive a switch; the extras work.
func scenario_themes() -> void:
	# a 2D set to look at
	await key(KEY_W, true)
	await frames(3)
	if app.has_modal():
		await click(modal_button("Don't save"))
		await frames(5)
	await click(button("Demo"))
	await frames(10)
	await click(list_row("explosion_medium"))
	await frames(5)
	await key(KEY_2, false, false, 50)
	await frames(3)
	check(Th.look == "crystal" and str(Settings.get_value("look", "crystal")) == "crystal", "Crystal is the default theme")
	var data := JSON.stringify(doc().data)
	var could_undo: bool = doc().can_undo()
	var order := ["console", "night", "clean", "crystal"]
	for l in order:
		await theme_menu_pick(Th.LOOKS.find(l))
		check(Th.look == l and str(Settings.get_value("look", "")) == l, l + ": chosen in the Theme menu and saved")
		check(doc() != null and JSON.stringify(doc().data) == data and doc().can_undo() == could_undo,
			l + ": the set and its undo history stay")
		check(app.editor != null and app.editor._tiles.size() == int(doc().effect(doc().selected).candidates),
			l + ": the editor is back with its candidates")
		await key(KEY_SPACE)
		await frames(26)
		await shot("theme_" + l)
		audit("theme %s en" % l)
		var n := await text_colours()
		if l == "clean":
			check(n > 8, "clean: smooth text has many colours (%d), so the measure tells them apart" % n)
		else:
			check(n <= 6, "%s: pixel text without smoothing (%d colours)" % [l, n])
		get_window_size(Vector2i(1180, 720))
		await frames(6)
		await click(button("日本語"))
		await frames(10)
		check(T.lang == "ja", l + ": Japanese at the minimum size")
		await shot("theme_%s_min_ja" % l)
		audit("theme %s min ja" % l)
		await click(button("EN"))
		await frames(4)
		get_window_size(Vector2i(1440, 900))
		await frames(6)
	# Night's scanlines can be switched off
	await theme_menu_pick(Th.LOOKS.find("night"))
	check(app._scan_layer.visible, "night: scanlines over the screen")
	await theme_menu_pick(5)
	check(not app._scan_layer.visible and Settings.get_value("scanlines", true) == false, "scanlines off from the menu")
	await theme_menu_pick(5)
	check(app._scan_layer.visible, "scanlines back on")
	await theme_menu_pick(Th.LOOKS.find("crystal"))
	# window animation: the dialog opens from a line
	await theme_menu_pick(6)
	check(Settings.get_value("motion", false) == true, "window animation on")
	# press ⌘/ and sample the card's height every frame from the press on
	var kp := InputEventKey.new()
	kp.keycode = KEY_SLASH
	kp.physical_keycode = KEY_SLASH
	kp.pressed = true
	kp.meta_pressed = true
	Input.parse_input_event(kp)
	var low := 9.0
	var card: Control = null
	for i in 30:
		await process_frame
		if card == null and app.has_modal():
			card = app._modal.get_child(1)
		if card != null:
			low = minf(low, card.scale.y)
	var kr := kp.duplicate() as InputEventKey
	kr.pressed = false
	Input.parse_input_event(kr)
	await frames(2)
	check(card != null and low < 0.5, "the dialog opens from a line (lowest height %.2f)" % low)
	check(card != null and is_equal_approx(card.scale.y, 1.0), "and opens fully")
	await key(KEY_ESCAPE)
	await theme_menu_pick(6)
	check(Settings.get_value("motion", true) == false, "window animation off again")
	# menu sounds
	await theme_menu_pick(7)
	check(Settings.get_value("sounds", false) == true, "menu sounds on")
	var played: int = app.sfx_count
	await click(button("Replay"))
	check(app.sfx_count > played, "a button press plays a sound")
	await theme_menu_pick(7)
	check(Settings.get_value("sounds", true) == false, "menu sounds off again")
	# the home screen in each retro theme
	await key(KEY_W, true)
	await frames(3)
	if app.has_modal():
		await click(modal_button("Don't save"))
	await frames(5)
	for l in ["console", "night", "crystal"]:
		await theme_menu_pick(Th.LOOKS.find(l))
		await frames(20)
		await shot("home_" + l)
		audit("home " + l)

func get_window_size(sz: Vector2i) -> void:
	root.size = sz
