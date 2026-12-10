extends HBoxContainer
## The editing screen: effect list (left), candidates playing side by side (centre), settings (right).

const Th := preload("res://app/theme.gd")
const KindsInfo := preload("res://fx/lib/kinds_info.gd")
const UI := preload("res://app/ui_kit.gd")
const T := preload("res://app/i18n.gd")
const Settings := preload("res://app/settings.gd")
const Framing := preload("res://app/framing.gd")
const FxTile := preload("res://app/fx_tile.gd")
const Recipes := preload("res://fx/lib/recipes.gd")
const FxSet := preload("res://fx/lib/fx_set.gd")
const Style := preload("res://fx/lib/style.gd")
const Exporter := preload("res://fx/lib/exporter.gd")
const Picker := preload("res://app/file_picker.gd")
const Hand := preload("res://app/hand.gd")

const KIND_NAMES := KindsInfo.NAMES
## The "+ Add effect" menu, grouped, and what each kind is for.
const KIND_GROUPS := KindsInfo.GROUPS
const KIND_INFO := KindsInfo.INFO
## What the direction buttons mean, per kind.
const DIRECTION_INFO := {
	"hit": ["Direction of the blow", "The way the blow travels\n(sparks fly that way)"],
	"guard": ["Direction of the blow", "The way the blow travels\n(sparks fly that way)"],
	"muzzle": ["Direction of the shot", "The way the shot goes"],
	"dash": ["Direction of the move", "The way the character moves\n(↑ = a jump)"],
}
const STRENGTH_NAMES := ["Light", "Medium", "Heavy"]
const VARIANT_NAMES := KindsInfo.VARIANTS
const SLASH_VARIANT_NAMES := KindsInfo.SLASH_VARIANTS
const TUNE_INFO := {
	"sparks": ["Sparks", "How many glowing sparks and embers."],
	"smoke": ["Smoke", "How much smoke or dust."],
	"fire": ["Fire", "How much fire in the blast."],
	"flash": ["Flash", "How bright the flash, rings and trails are."],
}
const SPEEDS := [1.0, 0.5, 0.25]
const BACKGROUNDS := ["dark", "bright", "stage", "game"]

var main: Control
var doc

var _list_box: VBoxContainer
var _grid: GridContainer
var _tiles: Array = []
var _head_name: Label
var _head_kind: Label
var _head_info: Label
var _empty_hint: Control
var _pick_hint: Label
var _next_btn: Button
var _hint_row: HBoxContainer
var _inspector: VBoxContainer
var _inspector_scroll: ScrollContainer
var _bg_seg: HBoxContainer
var _bg_file_label: Label

var bg_mode := "dark"
var game_tex: Texture2D = null
var game_tex_path := ""
var speed_i := 0
var fit := true
var _fit_seg: Control
var shake_on := true
var loop_on := true

var _preview_due := -1.0
var _loop_wait := -1.0
var _finished := 0

func _init(main_screen: Control, document) -> void:
	main = main_screen
	doc = document
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 10 if Th.is_retro() else 0)
	bg_mode = str(Settings.get_value("bg_mode", "dark"))
	game_tex_path = str(Settings.get_value("game_bg", ""))
	if game_tex_path != "":
		var img := Image.load_from_file(game_tex_path)
		if img != null:
			game_tex = ImageTexture.create_from_image(img)
	if bg_mode == "game" and game_tex == null:
		bg_mode = "dark"
	fit = bool(Settings.get_value("fit", true))
	shake_on = bool(Settings.get_value("shake", true))
	_build()
	doc.changed.connect(_on_doc_changed)
	_refresh_all()

func _exit_tree() -> void:
	Engine.time_scale = 1.0

# ---------------------------------------------------------------- layout

func _build() -> void:
	# left: effect list
	var left := PanelContainer.new()
	left.add_theme_stylebox_override("panel", Th.panel("side"))
	left.custom_minimum_size.x = 240
	var lv := UI.vbox([], 8)
	left.add_child(lv)
	lv.add_child(UI.section_title(T.t("Effects")))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list_box = UI.vbox([], 4)
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list_box)
	lv.add_child(scroll)
	var add := MenuButton.new()
	add.text = T.t("+ Add effect")
	add.flat = false
	add.focus_mode = Control.FOCUS_NONE
	add.theme_type_variation = "Button"
	var pm := add.get_popup()
	for g in KIND_GROUPS:
		pm.add_separator(T.t(g[0]))
		for k in g[1]:
			pm.add_item(T.t(KIND_NAMES[k]), FxSet.KINDS.find(k))
			pm.set_item_tooltip(pm.item_count - 1, T.t(KIND_INFO[k]))
	pm.id_pressed.connect(func(id: int): _act(doc.add_effect(FxSet.KINDS[id])))
	lv.add_child(add)
	lv.add_child(UI.hbox([
		UI.button(T.t("Duplicate"), func():
			if doc.effect_count() > 0: _act(doc.duplicate_effect(doc.selected)),
			"", T.t("Duplicate the selected effect (⌘D)")),
		UI.button(T.t("Delete"), func():
			if doc.effect_count() > 0: _act(doc.remove_effect(doc.selected)),
			"", T.t("Delete the selected effect (⌫). ⌘Z brings it back.")),
	], 6))
	add_child(left)

	# centre: candidates
	var centre := PanelContainer.new()
	centre.add_theme_stylebox_override("panel", Th.panel("centre"))
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cv := UI.vbox([], 10)
	centre.add_child(cv)
	var head := UI.hbox([], 10)
	_head_name = UI.label("", "Heading")
	_head_kind = UI.label("", "Muted")
	_head_info = UI.label("", "Muted")
	_head_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_head_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_head_info.clip_text = true
	head.add_child(_head_name)
	head.add_child(_head_kind)
	head.add_child(_head_info)
	# the effect's name and the pick hint share one window in the retro looks (an empty box in Clean)
	var head_group := PanelContainer.new()
	head_group.add_theme_stylebox_override("panel", Th.panel("group"))
	var hv := UI.vbox([], 10)
	head_group.add_child(hv)
	hv.add_child(head)
	cv.add_child(head_group)
	_pick_hint = UI.label(T.t("Click the candidate you like best, or press 1–4. The picked one is what gets exported."), "Muted")
	_pick_hint.add_theme_color_override("font_color", Th.ACCENT)
	_pick_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pick_hint.clip_text = true
	_next_btn = UI.button(T.t("Next effect to pick →"), next_unpicked, "AccentButton", T.t("Go to the next effect without a picked look"))
	_hint_row = UI.hbox([_pick_hint, _next_btn], 8)
	hv.add_child(_hint_row)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	cv.add_child(_grid)
	_empty_hint = UI.label(T.t("This set has no effects yet. Add one with \"+ Add effect\" on the left."), "Muted", true)
	_empty_hint.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_empty_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cv.add_child(_empty_hint)
	var transport := PanelContainer.new()
	transport.add_theme_stylebox_override("panel", Th.panel("group"))
	transport.add_child(_build_transport())
	cv.add_child(transport)
	add_child(centre)

	# right: inspector
	var right := PanelContainer.new()
	right.add_theme_stylebox_override("panel", Th.panel("inspector"))
	right.custom_minimum_size.x = 330
	_inspector_scroll = ScrollContainer.new()
	_inspector_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 12 if not Th.is_retro() else (0 if side != "right" else 6))
	_inspector = UI.vbox([], 12)
	_inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_child(_inspector)
	_inspector_scroll.add_child(pad)
	right.add_child(_inspector_scroll)
	add_child(right)

func _build_transport() -> Control:
	var bar := HFlowContainer.new()
	bar.add_theme_constant_override("h_separation", 8)
	bar.add_theme_constant_override("v_separation", 6)
	var g1 := UI.hbox([], 8)
	bar.add_child(g1)
	g1.add_child(UI.button(T.t("Replay"), replay, "PlayButton", T.t("Play the candidates again (Space)")))
	var loop := CheckBox.new()
	loop.text = T.t("Loop")
	loop.button_pressed = loop_on
	loop.focus_mode = Control.FOCUS_NONE
	loop.toggled.connect(func(on: bool):
		loop_on = on
		if on and _loop_wait < 0.0 and not _any_playing():
			replay())
	g1.add_child(loop)
	g1.add_child(_vsep())
	var g2 := UI.hbox([], 8)
	bar.add_child(g2)
	g2.add_child(UI.label(T.t("Speed"), "Muted"))
	var sp := UI.segmented(["1×", "½×", "¼×"], speed_i, func(i: int):
		speed_i = i
		Engine.time_scale = SPEEDS[i])
	sp.custom_minimum_size.x = 120
	g2.add_child(sp)
	g2.add_child(_vsep())
	var g3 := UI.hbox([], 8)
	bar.add_child(g3)
	g3.add_child(UI.label(T.t("Background"), "Muted"))
	_bg_seg = UI.segmented([T.t("Dark"), T.t("Bright"), T.t("Stage"), T.t("Game…")], BACKGROUNDS.find(bg_mode),
		_on_background, ["", "", "", T.t("Your game's own picture (a screenshot of the play area), tiled at its real size")])
	_bg_seg.custom_minimum_size.x = 250
	g3.add_child(_bg_seg)
	g3.add_child(_vsep())
	var g4 := UI.hbox([], 8)
	bar.add_child(g4)
	_fit_seg = UI.segmented([T.t("Fit"), T.t("Actual size")], 0 if fit else 1, func(i: int):
		fit = i == 0
		Settings.set_value("fit", fit)
		for t in _tiles:
			t.view.set_fit(fit), [T.t("Zoom so the whole effect fits"), T.t("Show the effect at its real pixel size")])
	g4.add_child(_fit_seg)
	var shake := CheckBox.new()
	shake.text = T.t("Shake")
	shake.tooltip_text = T.t("Show the camera shake the effect asks for")
	shake.button_pressed = shake_on
	shake.focus_mode = Control.FOCUS_NONE
	shake.toggled.connect(func(on: bool):
		shake_on = on
		Settings.set_value("shake", on)
		for t in _tiles:
			t.view.shake_on = on)
	g4.add_child(shake)
	return bar

func _vsep() -> Control:
	var s := VSeparator.new()
	s.add_theme_constant_override("separation", 6)
	return s

# ---------------------------------------------------------------- refresh

func _on_doc_changed(what: String) -> void:
	match what:
		"effect", "style":
			_refresh_list()
			_refresh_head()
			_schedule_preview()
			# while a slider is dragged, keep the inspector (rebuilding it would drop the drag)
			if doc._merge_key == "":
				_refresh_inspector.call_deferred()
		"saved":
			pass
		_:
			_refresh_all()
	main.update_title()

func _refresh_all() -> void:
	_refresh_list()
	_rebuild_tiles()
	_refresh_head()
	_refresh_inspector()
	_schedule_preview(0.0)

func _refresh_list() -> void:
	for c in _list_box.get_children():
		c.queue_free()
	for i in doc.effect_count():
		_list_box.add_child(_list_row(i))

func _list_row(i: int) -> Control:
	var e: Dictionary = doc.effect(i)
	var sel: bool = i == doc.selected
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", Th.panel("row_sel" if sel else "row"))
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.tooltip_text = T.t("Look picked") if doc.is_picked(i) else T.t("No look picked yet")
	var h := UI.hbox([], 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dot := UI.label("✓" if doc.is_picked(i) else "•")
	dot.add_theme_color_override("font_color", Th.SUCCESS if doc.is_picked(i) else Th.FAINT)
	dot.custom_minimum_size.x = 14
	var v := UI.vbox([], 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var n := UI.label(str(e.name))
	n.clip_text = true
	var k := UI.label("%s · %s" % [T.t(KIND_NAMES[e.kind]), T.t(STRENGTH_NAMES[e.strength - 1])], "Muted")
	v.add_child(n)
	v.add_child(k)
	for c in [dot, v, n, k]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hand_tex := Th.hand_texture()
	if hand_tex != null:
		# the pointing hand marks the selected effect; other rows keep the same indent
		var slot: Control = Hand.new(hand_tex)
		slot.visible = true
		slot.modulate.a = 1.0 if sel else 0.0
		h.add_child(slot)
	if sel and Th.is_retro():
		n.add_theme_color_override("font_color", Th.ACCENT)
	h.add_child(dot)
	h.add_child(v)
	row.add_child(h)
	row.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			doc.select(i))
	return row

func _rebuild_tiles() -> void:
	for t in _tiles:
		t.queue_free()
	_tiles.clear()
	var has: bool = doc.effect_count() > 0
	_grid.visible = has
	_hint_row.visible = has
	_empty_hint.visible = not has
	if not has:
		return
	var e: Dictionary = doc.effect(doc.selected)
	var n := int(e.candidates)
	_grid.columns = 1 if n == 1 else 2
	var names: Array = SLASH_VARIANT_NAMES if e.kind == "slash" else VARIANT_NAMES
	for k in range(1, n + 1):
		var tile := FxTile.new(k, T.t(names[k - 1]))
		tile.chosen.connect(func(idx: int): pick(idx))
		tile.view.shake_on = shake_on
		tile.view.fit = fit
		tile.view.set_background(bg_mode, game_tex)
		tile.view.finished.connect(_on_tile_finished)
		_grid.add_child(tile)
		_tiles.append(tile)
	_update_picked()

func _update_picked() -> void:
	if doc.effect_count() == 0:
		return
	var e: Dictionary = doc.effect(doc.selected)
	var picked: bool = doc.is_picked(doc.selected)
	for t in _tiles:
		t.set_picked(picked and t.index == int(e.pick))
	_pick_hint.text = T.t("Click the candidate you like best, or press 1–4. The picked one is what gets exported.") if not picked \
		else T.t("Candidate %d is picked. Click another one to change it.") % int(e.pick)
	_pick_hint.add_theme_color_override("font_color", Th.ACCENT if not picked else Th.MUTED)
	_next_btn.visible = picked and doc.picked_count() < doc.effect_count()

func _refresh_head() -> void:
	if doc.effect_count() == 0:
		_head_name.text = T.t("No effects")
		_head_kind.text = ""
		_head_info.text = ""
		return
	var e: Dictionary = doc.effect(doc.selected)
	_head_name.text = str(e.name)
	_head_kind.text = "%s · %s" % [T.t(KIND_NAMES[e.kind]), T.t(STRENGTH_NAMES[e.strength - 1])]
	if _tiles.size() != int(e.candidates):
		_rebuild_tiles()
	_update_picked()

func _update_info(node: Node) -> void:
	var parts := [T.t("%.2f s") % node.duration]
	if node.hitstop > 0.0:
		parts.append(T.t("hit stop %.3f s") % node.hitstop)
	if not node.shakes.is_empty():
		if node is Node3D:
			parts.append(T.t("shake %.2f m") % float(node.shakes[0].amplitude))
		else:
			parts.append(T.t("shake %.1f px") % float(node.shakes[0].amplitude))
	_head_info.text = "  ·  ".join(parts)

# ---------------------------------------------------------------- preview

func _schedule_preview(delay := 0.15) -> void:
	_preview_due = delay

func _start_previews() -> void:
	_loop_wait = -1.0
	_finished = 0
	if doc.effect_count() == 0:
		return
	var e: Dictionary = doc.effect(doc.selected)
	if _tiles.size() != int(e.candidates):
		_rebuild_tiles()
	var style: Dictionary = doc.parsed.style
	var fr := Framing.frame(e, float(style.get("size", 1.0)))
	var env := Exporter.recommended_environment(float(style.get("size", 1.0)))
	_update_toolbar_for_target()
	for t in _tiles:
		var variant: int = t.index - 1
		t.view.set_environment(env)
		t.view.set_target(doc.target(), str(e.kind), float(style.get("size", 1.0)))
		t.view.set_frame(fr.box, fr.floor)
		t.view.play(func() -> Node: return Recipes.build(e.kind, e.strength, style, FxSet.recipe_opts(e, variant)))
		if t.index == int(e.pick) and t.view.fx != null:
			_update_info(t.view.fx)

func replay() -> void:
	_schedule_preview(0.0)

func _on_tile_finished() -> void:
	_finished += 1
	if _finished >= _tiles.size() and loop_on:
		_loop_wait = 0.5

func _any_playing() -> bool:
	for t in _tiles:
		if t.view.is_playing():
			return true
	return false

func _process(delta: float) -> void:
	if _preview_due >= 0.0:
		_preview_due -= delta / maxf(Engine.time_scale, 0.01)
		if _preview_due < 0.0:
			_start_previews()
	if _loop_wait >= 0.0:
		_loop_wait -= delta
		if _loop_wait < 0.0:
			_start_previews()

func _on_background(i: int) -> void:
	var mode: String = BACKGROUNDS[i]
	if mode == "game":
		Picker.pick("open", T.t("Choose a picture of your game"), PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Images"]),
			game_tex_path.get_base_dir(), "", func(p: String):
				if p == "":
					_set_bg_buttons()
					return
				var img := Image.load_from_file(p)
				if img == null:
					main.toast(T.t("Could not read that picture."), true)
					_set_bg_buttons()
					return
				game_tex = ImageTexture.create_from_image(img)
				game_tex_path = p
				Settings.set_value("game_bg", p)
				_apply_bg("game"))
	else:
		_apply_bg(mode)

func _apply_bg(mode: String) -> void:
	bg_mode = mode
	Settings.set_value("bg_mode", mode)
	for t in _tiles:
		t.view.set_background(bg_mode, game_tex)
	_set_bg_buttons()

## 3D previews have no pixel size and no game picture behind them: those choices are off for 3D sets.
func _update_toolbar_for_target() -> void:
	var is3d: bool = doc.target() == "3d"
	if _bg_seg and _bg_seg.get_child_count() > 3:
		var g := _bg_seg.get_child(3) as Button
		g.disabled = is3d
		g.tooltip_text = T.t("2D sets only") if is3d else T.t("Your game's own picture (a screenshot of the play area), tiled at its real size")
	if _fit_seg and _fit_seg.get_child_count() > 1:
		var a := _fit_seg.get_child(1) as Button
		a.disabled = is3d
		a.tooltip_text = T.t("2D sets only") if is3d else T.t("Show the effect at its real pixel size")
		if is3d and not fit:
			(_fit_seg.get_child(0) as Button).set_pressed_no_signal(true)
			a.set_pressed_no_signal(false)
			fit = true
			for t in _tiles:
				t.view.set_fit(true)

func _set_bg_buttons() -> void:
	var i := BACKGROUNDS.find(bg_mode)
	for j in _bg_seg.get_child_count():
		(_bg_seg.get_child(j) as Button).set_pressed_no_signal(j == i)

# ---------------------------------------------------------------- actions

func _act(err: String) -> void:
	if err != "":
		main.toast(err, true)

func pick(k: int) -> void:
	if doc.effect_count() == 0:
		return
	var e: Dictionary = doc.effect(doc.selected)
	if k < 1 or k > int(e.candidates):
		return
	_act(doc.pick(doc.selected, k))
	_update_picked()
	_refresh_list()
	for t in _tiles:
		if t.index == k and t.view.fx != null:
			_update_info(t.view.fx)

func select_next(step: int) -> void:
	if doc.effect_count() > 0:
		doc.select(clampi(doc.selected + step, 0, doc.effect_count() - 1))

func next_unpicked() -> void:
	for j in doc.effect_count():
		var i: int = (doc.selected + 1 + j) % doc.effect_count()
		if not doc.is_picked(i):
			doc.select(i)
			return

# ---------------------------------------------------------------- inspector

func _refresh_inspector() -> void:
	var keep := _inspector_scroll.scroll_vertical
	for c in _inspector.get_children():
		c.queue_free()
	_inspector.add_child(_next_steps())
	if doc.effect_count() > 0:
		_inspector.add_child(_effect_section())
		_inspector.add_child(_look_section())
	_inspector.add_child(_style_section())
	_restore_scroll.call_deferred(keep)

func _restore_scroll(v: int) -> void:
	_inspector_scroll.scroll_vertical = v

func _next_steps() -> Control:
	var s := UI.section(T.t("Next steps"))
	var b: VBoxContainer = s.get_meta("box")
	var n: int = doc.effect_count()
	var picked: int = doc.picked_count()
	var done1 := n > 0 and picked == n
	b.add_child(_step_row(done1, T.t("Pick a look for each effect (%d of %d)") % [picked, n],
		T.t("Next"), next_unpicked, not done1 and n > 0))
	var exported: bool = main.exported_to != ""
	b.add_child(_step_row(exported, T.t("Exported to %s") % main.exported_to if exported else T.t("Export to your Godot project"),
		T.t("Export…"), main.export_dialog, n > 0))
	return s

func _step_row(done: bool, text: String, action: String, cb: Callable, enabled: bool) -> Control:
	var h := UI.hbox([], 8)
	var mark := UI.label("✓" if done else "○")
	mark.add_theme_color_override("font_color", Th.SUCCESS if done else Th.MUTED)
	var l := UI.label(text, "", true)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(mark)
	h.add_child(l)
	var btn := UI.button(action, cb)
	btn.disabled = not enabled
	h.add_child(btn)
	return h

func _effect_section() -> Control:
	var i: int = doc.selected
	var e: Dictionary = doc.effect(i)
	var s := UI.section(T.t("Effect"))
	var b: VBoxContainer = s.get_meta("box")
	# name
	var name_edit := LineEdit.new()
	name_edit.text = str(e.name)
	name_edit.tooltip_text = T.t("Becomes the scene's file name: lower-case letters, digits, _ and -")
	var commit := func(_t := ""):
		if name_edit.text != str(doc.effect(i).name):
			var err: String = doc.rename_effect(i, name_edit.text)
			if err != "":
				main.toast(T.t("Name not changed: ") + err, true)
				name_edit.text = str(doc.effect(i).name)
	name_edit.text_submitted.connect(commit)
	name_edit.focus_exited.connect(commit)
	b.add_child(_field(T.t("Name"), name_edit))
	b.add_child(_field(T.t("Kind"), UI.label(T.t(KIND_NAMES[e.kind]))))
	# strength
	b.add_child(UI.label(T.t("Strength")))
	b.add_child(UI.segmented([T.t("Light"), T.t("Medium"), T.t("Heavy")], e.strength - 1,
		func(j: int): _act(doc.set_strength(i, j + 1))))
	b.add_child(_slider(T.t("Size"), 0.25, 4.0, e.size, i, "size", true, "×%.2f", 1.0,
		T.t("Multiplies this effect's size (on top of the style's size)")))
	match str(e.kind):
		"hit", "guard", "muzzle", "dash":
			b.add_child(UI.label(T.t(DIRECTION_INFO[e.kind][0])))
			b.add_child(_direction_buttons(i, float(e.direction_deg), T.t(DIRECTION_INFO[e.kind][1])))
		"explosion":
			var air := CheckBox.new()
			air.text = T.t("In the air (no floor)")
			air.button_pressed = e.airborne
			air.focus_mode = Control.FOCUS_NONE
			air.toggled.connect(func(on: bool): _act(doc.set_airborne(i, on)))
			b.add_child(air)
			if not e.airborne and e.has("ground_m"):
				b.add_child(_slider(T.t("Floor below the centre"), 0.05, 6.0, e.ground_m, i, "ground_m", false,
					"%.2f m", NAN, T.t("Distance from the blast centre down to the floor (scorch, ground fire, dust)"), 0.01))
			elif not e.airborne:
				b.add_child(_slider(T.t("Floor below the centre"), 1.0, 300.0, e.ground_px, i, "ground_px", false,
					"%d px", NAN, T.t("Distance from the blast centre down to the floor (scorch, ground fire, dust)"), 1.0))
		"slash":
			b.add_child(_slider(T.t("Swing from"), -360.0, 360.0, e.swing_from_deg, i, "swing_from_deg", false, "%d°",
				-143.0, T.t("Where the swing starts (0 = right, -90 = up)"), 1.0))
			b.add_child(_slider(T.t("Swing to"), -360.0, 360.0, e.swing_to_deg, i, "swing_to_deg", false, "%d°",
				-3.0, T.t("Where the swing ends; the trail ends here"), 1.0))
			if e.has("radius_m"):
				b.add_child(_slider(T.t("Blade reach"), 0.24, 7.2, e.radius_m, i, "radius_m", false, "%.2f m",
					1.44, T.t("Distance from the shoulder (the pivot) to the blade tip"), 0.01))
			else:
				b.add_child(_slider(T.t("Blade reach"), 20.0, 600.0, e.radius_px, i, "radius_px", false, "%d px",
					120.0, T.t("Distance from the shoulder (the pivot) to the blade tip"), 1.0))
			b.add_child(UI.button(T.t("Mirror (face the other way)"), func(): _mirror_slash(i)))
	return s

func _look_section() -> Control:
	var i: int = doc.selected
	var e: Dictionary = doc.effect(i)
	var s := UI.section(T.t("Fine-tune"))
	var b: VBoxContainer = s.get_meta("box")
	b.add_child(_slider(T.t("Brightness"), 0.25, 2.0, e.brightness, i, "brightness", true, "×%.2f", 1.0,
		T.t("How strongly the bright parts glow")))
	for key in FxSet.TUNE_KEYS[e.kind]:
		b.add_child(_slider(T.t(TUNE_INFO[key][0]), 0.25, 2.0, e[key], i, key, true, "×%.2f", 1.0, T.t(TUNE_INFO[key][1])))
	b.add_child(UI.label(T.t("Candidates")))
	b.add_child(UI.segmented(["1", "2", "3", "4"], int(e.candidates) - 1, func(j: int): _act(doc.set_candidates(i, j + 1)),
		[T.t("How many variations to compare")]))
	var seed_row := UI.hbox([], 8)
	var sl := UI.label(T.t("Layout #%d") % int(e.seed), "Muted")
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seed_row.add_child(sl)
	seed_row.add_child(UI.button(T.t("New layouts"), func(): _act(doc.set_effect_value(i, "seed", int(e.seed) + 1)),
		"", T.t("Shuffle the random layout of every candidate (sparks, smoke puffs)")))
	b.add_child(seed_row)
	return s

func _style_section() -> Control:
	var st: Dictionary = doc.parsed.style
	var raw: Dictionary = doc.data.style
	var s := UI.section(T.t("Style (whole set)"))
	var b: VBoxContainer = s.get_meta("box")
	var is3d: bool = doc.target() == "3d"
	b.add_child(UI.label(T.t("Game")))
	b.add_child(UI.segmented([T.t("2D game"), T.t("3D game")], 1 if is3d else 0,
		func(j: int): _act(doc.set_target("3d" if j == 1 else "2d")),
		[T.t("Scenes for a 2D game (Node2D, sizes in pixels)"), T.t("Scenes for a 3D game (Node3D, sizes in metres)")]))
	var presets: Array = Style.STYLES.keys()
	b.add_child(UI.label(T.t("Preset")))
	b.add_child(UI.segmented(presets.map(func(p): return T.t(str(p).capitalize())), presets.find(st.get("preset", "ember")),
		func(j: int): _act(doc.set_preset(presets[j]))))
	b.add_child(UI.label(T.t("Colours")))
	var pal_row := UI.hbox([], 6)
	for key in FxSet.PALETTE_KEYS:
		var cp := ColorPickerButton.new()
		cp.color = Color(st.palette[key])
		cp.edit_alpha = false
		cp.custom_minimum_size = Vector2(40, 28)
		cp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cp.focus_mode = Control.FOCUS_NONE
		cp.tooltip_text = T.t({"core": "Core (white-hot centre)", "hot": "Hot", "mid": "Mid", "dark": "Dark (embers, soot)",
			"smoke": "Smoke"}[key])
		cp.color_changed.connect(func(c: Color): _act(doc.set_palette_color(key, "#" + c.to_html(false).to_upper(), "pal_" + key)))
		cp.popup_closed.connect(func(): doc.end_merge())
		var picker := cp.get_picker()
		picker.sampler_visible = false
		picker.presets_visible = false
		pal_row.add_child(cp)
	b.add_child(pal_row)
	if raw.has("palette"):
		b.add_child(UI.button(T.t("Reset colours to the preset"), func(): _act(doc.reset_palette())))
	b.add_child(_style_slider(T.t("Size of every effect"), 0.1, 4.0, st.get("size", 1.0), "size", true, "×%.2f", 1.0,
		T.t("Character height in metres ÷ 1.8 is a good start") if is3d else T.t("Character height in your game ÷ 150 is a good start")))
	b.add_child(_style_slider(T.t("Brightness of every effect"), 0.25, 2.0, st.hdr, "brightness", true, "×%.2f", 1.0, ""))
	b.add_child(_style_slider(T.t("Distortion"), 0.0, 2.0, st.distortion, "distortion", false, "%.2f", 1.0,
		T.t("Shock rings, heat haze and colour split (0 = none)")))
	var lights := CheckBox.new()
	lights.text = T.t("Light up the surroundings")
	lights.tooltip_text = T.t("Effects briefly light the surroundings (OmniLight3D)") if is3d else T.t("Effects briefly light nearby sprites and ground (PointLight2D)")
	lights.button_pressed = st.get("lights", true)
	lights.focus_mode = Control.FOCUS_NONE
	lights.toggled.connect(func(on: bool): _act(doc.set_style_value("lights", on)))
	b.add_child(lights)
	return s

func _field(title: String, control: Control) -> Control:
	var h := UI.hbox([], 8)
	var l := UI.label(title, "Muted")
	l.custom_minimum_size.x = 70
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	h.add_child(control)
	return h

func _slider(title: String, lo: float, hi: float, value: float, i: int, key: String, log_scale: bool, fmt: String,
		default: float, tip: String, step := 0.01) -> Control:
	return UI.slider_row(title, lo, hi, value,
		func(v: float): _act(doc.set_effect_value(i, key, v, "e%d_%s" % [i, key])),
		func():
			doc.end_merge()
			_refresh_inspector.call_deferred(),
		log_scale, fmt, default, tip, step)

func _style_slider(title: String, lo: float, hi: float, value: float, key: String, log_scale: bool, fmt: String,
		default: float, tip: String) -> Control:
	return UI.slider_row(title, lo, hi, value,
		func(v: float): _act(doc.set_style_value(key, v, "style_" + key)),
		func():
			doc.end_merge()
			_refresh_inspector.call_deferred(),
		log_scale, fmt, default, tip)

func _direction_buttons(i: int, deg: float, hint: String) -> Control:
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 4)
	g.add_theme_constant_override("v_separation", 4)
	var dirs := [[-135, "↖"], [-90, "↑"], [-45, "↗"], [180, "←"], [null, ""], [0, "→"], [135, "↙"], [90, "↓"], [45, "↘"]]
	var cur := fposmod(deg, 360.0)
	for d in dirs:
		if d[0] == null:
			var c := UI.label("•", "Muted")
			c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			g.add_child(c)
			continue
		var btn := Button.new()
		btn.text = d[1]
		btn.toggle_mode = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(40, 30)
		btn.button_pressed = is_equal_approx(fposmod(float(d[0]), 360.0), cur)
		var val: float = float(d[0])
		btn.pressed.connect(func(): _act(doc.set_effect_value(i, "direction_deg", val)))
		g.add_child(btn)
	var h := UI.hbox([g], 10)
	h.add_child(UI.label(hint, "Muted", true))
	h.get_child(1).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return h

func _mirror_slash(i: int) -> void:
	var e: Dictionary = doc.effect(i)
	var f := func(a: float) -> float: return wrapf(180.0 - a, -180.0, 180.0)
	_act(doc.edit(func(d):
		d.effects[i].swing_from_deg = f.call(float(e.swing_from_deg))
		d.effects[i].swing_to_deg = f.call(float(e.swing_to_deg)), "effect"))
	_refresh_inspector.call_deferred()
