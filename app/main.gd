extends Control
## BurstSmith app shell: top bar, home screen, editor screen, modals, toasts, files, export and shortcuts.

const Th := preload("res://app/theme.gd")
const UI := preload("res://app/ui_kit.gd")
const T := preload("res://app/i18n.gd")
const Settings := preload("res://app/settings.gd")
const Picker := preload("res://app/file_picker.gd")
const Doc := preload("res://app/doc.gd")
const Editor := preload("res://app/editor.gd")
const FxSet := preload("res://fx/lib/fx_set.gd")
const Exporter := preload("res://fx/lib/exporter.gd")
const FxView := preload("res://app/fx_view.gd")
const Recipes := preload("res://fx/lib/recipes.gd")

const RECOVERY := "user://recovery.json"
const DEMO := "res://app/starter_set.json"
const SET_FILTER := "*.json ; BurstSmith set files"

var doc = null
var editor: Editor = null
## Where the current set was last exported in this session ("" = not yet).
var exported_to := ""
var _top: HBoxContainer
var _title: Label
var _state: Label
var _body: Control
var _modal: Control = null
var _toast: PanelContainer
var _toast_label: Label
var _toast_left := 0.0
var _autosave_left := 20.0
var _undo_btn: Button
var _redo_btn: Button
var _bg: ColorRect
var _page: TextureRect
var _scan_layer: CanvasLayer
var _sfx: AudioStreamPlayer
## How many menu sounds have started (the UI test reads it: a 70 ms blip may be over before it looks).
var sfx_count := 0
var _sounds := {}

## Tests set this to 1.0 so input events and screenshots use UI units.
static var ui_scale_override := 0.0

func _ready() -> void:
	_setup_window()
	T.lang = str(Settings.get_value("lang", "en"))
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_tree().auto_accept_quit = false
	# the page: a colour, the look's tiled pattern and (Night) scanlines over everything; kept across rebuilds
	_bg = ColorRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	_page = TextureRect.new()
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_page.stretch_mode = TextureRect.STRETCH_TILE
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.add_child(_page)
	_scan_layer = CanvasLayer.new()
	_scan_layer.layer = 50
	var scan := TextureRect.new()
	scan.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scan.stretch_mode = TextureRect.STRETCH_TILE
	scan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scan.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_scan_layer.add_child(scan)
	_bg.add_child(_scan_layer)
	_sfx = AudioStreamPlayer.new()
	_bg.add_child(_sfx)
	get_tree().node_added.connect(_on_node_added)
	Th.scanlines_on = bool(Settings.get_value("scanlines", true))
	Th.set_look(str(Settings.get_value("look", Th.DEFAULT_LOOK)))
	_apply_look()
	_rebuild()
	# `-- --open=<set file>` (the MCP server's bs_open_in_app) opens that set at start
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--open="):
			open_path.call_deferred(a.substr(7))

## Applies Th's current look to the theme, the page and the overlay (the screens are rebuilt separately).
func _apply_look() -> void:
	theme = Th.build()
	# retro looks are pixel art: draw every texture (frames, font) with nearest filtering so 2x stays sharp
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if Th.is_retro() else CanvasItem.TEXTURE_FILTER_PARENT_NODE
	_bg.color = Th.BG0
	_page.texture = Th.page_texture()
	var scan := _scan_layer.get_child(0) as TextureRect
	scan.texture = Th.scanline_texture()
	_scan_layer.visible = Th.scanlines_on_screen()

## Switches the look (one of Th.LOOKS), saves it and rebuilds the screen. The document and its undo stay.
func set_look(name: String) -> void:
	if name == Th.look:
		return
	Settings.set_value("look", name)
	Th.set_look(name)
	_apply_look()
	_rebuild()

func _set_option(key: String, on: bool) -> void:
	Settings.set_value(key, on)
	if key == "scanlines":
		Th.scanlines_on = on
		_apply_look()
		_rebuild()

## HiDPI (Retina): scale the UI by the screen's scale and size the window in real pixels, like the sibling tools.
func _setup_window() -> void:
	var win := get_window()
	var s := 1.0
	if ui_scale_override > 0.0:
		s = ui_scale_override
	elif DisplayServer.get_name() != "headless":
		s = maxf(1.0, DisplayServer.screen_get_scale(win.current_screen))
	win.content_scale_factor = s
	win.min_size = Vector2i(Vector2(1180, 720) * s)
	if DisplayServer.get_name() == "headless" or ui_scale_override > 0.0:
		return
	var usable := DisplayServer.screen_get_usable_rect(win.current_screen)
	var want := Vector2i(Vector2(1440, 900) * s)
	var target := Vector2i(mini(want.x, int(usable.size.x * 0.94)), mini(want.y, int(usable.size.y * 0.92)))
	win.size = target
	win.position = usable.position + (usable.size - target) / 2

func _rebuild() -> void:
	for c in get_children():
		if c == _bg:
			continue
		c.queue_free()
	editor = null
	var v := UI.vbox([], 0)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(v)
	v.add_child(_build_top())
	_body = Control.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_body)
	_toast = PanelContainer.new()
	_toast.add_theme_stylebox_override("panel", Th.panel("toast"))
	_toast.visible = false
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label = UI.label("")
	_toast.add_child(_toast_label)
	add_child(_toast)
	if doc == null:
		_show_home()
	else:
		_show_editor()
	update_title()

# ---------------------------------------------------------------- top bar

func _build_top() -> Control:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", Th.panel("bar"))
	_top = UI.hbox([], 8)
	bar.add_child(_top)
	if Th.look == "console":
		# the console look's four coloured buttons
		var dots := UI.hbox([], 3)
		for c in ["d8343c", "f0c030", "3a5fcf", "2f9e57"]:
			var d := ColorRect.new()
			d.color = Color(c)
			d.custom_minimum_size = Vector2(8, 8)
			d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			dots.add_child(d)
		_top.add_child(dots)
	var logo := UI.label("BurstSmith", "Heading")
	logo.add_theme_color_override("font_color", Th.ACCENT if not Th.is_retro() else Th.TITLE)
	_top.add_child(logo)
	if doc != null:
		_top.add_child(UI.button(T.t("Home"), go_home, "FlatButton", T.t("Back to the home screen (⌘W)")))
		_title = UI.label("")
		_top.add_child(_title)
		_state = UI.label("", "Muted")
		_top.add_child(_state)
	_top.add_child(UI.spacer())
	if doc != null:
		_undo_btn = UI.button(T.t("Undo"), func(): doc.undo(), "FlatButton", T.t("Undo (⌘Z)"))
		_redo_btn = UI.button(T.t("Redo"), func(): doc.redo(), "FlatButton", T.t("Redo (⇧⌘Z)"))
		_top.add_child(_undo_btn)
		_top.add_child(_redo_btn)
		_top.add_child(UI.button(T.t("Save"), save, "", T.t("Save the set file (⌘S)")))
		_top.add_child(UI.button(T.t("Export…"), export_dialog, "AccentButton", T.t("Write the effects into a Godot project (⌘E)")))
	_top.add_child(UI.segmented(["EN", "日本語"], 0 if T.lang == "en" else 1, func(i: int): set_language("en" if i == 0 else "ja")))
	_top.add_child(_look_menu())
	_top.add_child(UI.button("?", show_help, "FlatButton", T.t("Keyboard shortcuts (⌘/)")))
	return bar

## "Theme" menu: the four looks and the retro extras.
func _look_menu() -> MenuButton:
	var m := MenuButton.new()
	m.text = T.t("Theme") + " ▾"
	m.flat = false
	m.focus_mode = Control.FOCUS_NONE
	m.theme_type_variation = "Button"
	m.tooltip_text = T.t("Change how the app looks. The effects and their previews are the same in every theme.")
	var pm := m.get_popup()
	for i in Th.LOOKS.size():
		var l: String = Th.LOOKS[i]
		pm.add_radio_check_item(T.t(Th.LOOK_NAMES[l]), i)
		pm.set_item_checked(i, l == Th.look)
	pm.add_separator()
	var opts := [["scanlines", T.t("Scanlines (Console, Night)"), true], ["motion", T.t("Window animation"), false],
		["sounds", T.t("Menu sounds"), false]]
	for j in opts.size():
		pm.add_check_item(opts[j][1], 10 + j)
		pm.set_item_checked(pm.get_item_index(10 + j), bool(Settings.get_value(opts[j][0], opts[j][2])))
	pm.id_pressed.connect(func(id: int):
		if id < 10:
			set_look.call_deferred(Th.LOOKS[id])
		else:
			var key: String = opts[id - 10][0]
			var on := not bool(Settings.get_value(key, opts[id - 10][2]))
			pm.set_item_checked(pm.get_item_index(id), on)
			_set_option.call_deferred(key, on))
	return m

func update_title() -> void:
	var name := "BurstSmith"
	if doc != null:
		var dirty: bool = doc.is_dirty()
		name = "%s%s — BurstSmith" % [doc.title(), " •" if dirty else ""]
		if _title != null:
			_title.text = doc.title()
			if dirty:
				_state.text = T.t("Unsaved changes")
			elif doc.path == "":
				_state.text = T.t("Not saved yet")
			else:
				_state.text = T.t("Saved")
		if _undo_btn != null:
			_undo_btn.disabled = not doc.can_undo()
			_redo_btn.disabled = not doc.can_redo()
	get_window().title = name

func set_language(lang: String) -> void:
	if lang == T.lang:
		return
	T.lang = lang
	Settings.set_value("lang", lang)
	_rebuild()

# ---------------------------------------------------------------- home

func _show_home() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var v := UI.vbox([], 16)
	v.custom_minimum_size.x = 820
	center.add_child(v)
	v.add_child(UI.label(" "))
	var t := UI.label("BurstSmith", "Title")
	t.add_theme_color_override("font_color", Th.ACCENT if not Th.is_retro() else Th.TITLE)
	v.add_child(t)
	v.add_child(UI.label(T.t("High-quality 2D and 3D effects for Godot: pick a look, fine-tune it, export plain scenes."), "Muted", true))
	v.add_child(_hero())
	var cards := UI.hbox([], 14)
	cards.add_child(_home_card(T.t("New set"), T.t("Start from the action starter (8 effects) or from scratch."), new_dialog, true))
	cards.add_child(_home_card(T.t("Open…"), T.t("Open a set file (.json) saved by BurstSmith or written by an AI."), open_dialog))
	cards.add_child(_home_card(T.t("Demo"), T.t("Look around with the example set. Nothing is saved unless you choose to."), open_demo))
	v.add_child(cards)
	if FileAccess.file_exists(RECOVERY):
		var rec := PanelContainer.new()
		rec.theme_type_variation = "Card"
		var h := UI.hbox([], 10)
		var l := UI.label(T.t("BurstSmith closed with unsaved changes. Recover them?"), "", true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		h.add_child(UI.button(T.t("Recover"), recover, "AccentButton"))
		h.add_child(UI.button(T.t("Discard"), func():
			DirAccess.remove_absolute(ProjectSettings.globalize_path(RECOVERY))
			_rebuild()))
		rec.add_child(h)
		v.add_child(rec)
	var recent := Settings.recent()
	v.add_child(UI.section_title(T.t("Recent")))
	if recent.is_empty():
		v.add_child(UI.label(T.t("Sets you save or open appear here."), "Muted"))
	for p in recent:
		var row := PanelContainer.new()
		row.theme_type_variation = "Section"
		var h := UI.hbox([], 10)
		var info := UI.vbox([], 0)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(UI.label(str(p).get_file()))
		var pl := UI.label(str(p).get_base_dir(), "Muted")
		pl.clip_text = true
		info.add_child(pl)
		h.add_child(info)
		h.add_child(UI.button(T.t("Open"), func(): open_path(p)))
		row.add_child(h)
		v.add_child(row)

## A live sample on the home screen: the starter set's explosions and hits, one after another.
func _hero() -> Control:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", Th.panel("frame"))
	frame.custom_minimum_size = Vector2(0, 230)
	var view := FxView.new()
	view.custom_minimum_size = Vector2(0, 230)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(view)
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(DEMO)) != OK:
		return frame
	var p := FxSet.parse(j.data)
	if not p.ok:
		return frame
	var shows: Array = p.effects.filter(func(e): return e.kind in ["hit", "slash", "guard", "pickup"])
	var at := [0]
	var play_next := func():
		var e: Dictionary = shows[at[0] % shows.size()]
		at[0] += 1
		view.set_environment(Exporter.recommended_environment(1.0))
		view.set_background("stage")
		# the stage picture spans x -560..400 and y -300..240 around an effect without a floor
		view.set_camera(Vector2(-80, 10), 0.9)
		view.play(func() -> Node2D: return Recipes.build(e.kind, e.strength, p.style, FxSet.recipe_opts(e, int(e.pick) - 1)))
	view.finished.connect(func(): get_tree().create_timer(0.35).timeout.connect(func():
		if is_instance_valid(view) and view.is_inside_tree():
			play_next.call()))
	play_next.call_deferred()
	return frame

func _home_card(title: String, text: String, cb: Callable, accent := false) -> Control:
	var c := PanelContainer.new()
	c.theme_type_variation = "Card"
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := UI.vbox([], 10)
	v.add_child(UI.label(title, "Heading"))
	var l := UI.label(text, "Muted", true)
	l.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(l)
	v.add_child(UI.button(title, cb, "AccentButton" if accent else ""))
	c.add_child(v)
	return c

# ---------------------------------------------------------------- editor

func _show_editor() -> void:
	editor = Editor.new(self, doc)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10 if Th.is_retro() else 0)
	_body.add_child(editor)

func _set_doc(d) -> void:
	doc = d
	exported_to = ""
	if doc != null:
		doc.changed.connect(func(w):
			update_title()
			if w == "selection":
				sfx("cursor"))
		_autosave_left = 20.0
	_rebuild()

# ---------------------------------------------------------------- files

## Runs `then` after the user saved, discarded or had nothing to lose; does nothing on Cancel.
func confirm_discard(then: Callable) -> void:
	if doc == null or not doc.is_dirty():
		then.call()
		return
	var body := UI.label(T.t("Save the changes to \"%s\" first?") % doc.title(), "", true)
	modal(T.t("Unsaved changes"), body, [
		[T.t("Cancel"), close_modal, ""],
		[T.t("Don't save"), func():
			close_modal()
			_clear_recovery()
			then.call(), ""],
		[T.t("Save"), func():
			close_modal()
			save(then), "AccentButton"],
	])

func go_home() -> void:
	confirm_discard(func():
		_clear_recovery()
		_set_doc(null))

func new_dialog() -> void:
	confirm_discard(_new_dialog)

func _new_dialog() -> void:
	var v := UI.vbox([], 10)
	var name_edit := LineEdit.new()
	name_edit.text = T.t("My effects")
	name_edit.select_all_on_focus = true
	v.add_child(UI.label(T.t("Name")))
	v.add_child(name_edit)
	var preset := ["ember"]
	v.add_child(UI.label(T.t("Style")))
	v.add_child(UI.segmented([T.t("Ember"), T.t("Arcane"), T.t("Life"), T.t("Holy"), T.t("Volt")], 0,
		func(i: int): preset[0] = ["ember", "arcane", "life", "holy", "volt"][i],
		[T.t("Fire: white-hot core, orange and red, dark smoke"), T.t("Magic: violet light, cool smoke"),
			T.t("Healing and nature: green light, soft smoke"), T.t("Holy: white and gold light"),
			T.t("Lightning: yellow and electric blue")]))
	var target := ["2d"]
	v.add_child(UI.label(T.t("Game")))
	v.add_child(UI.segmented([T.t("2D game"), T.t("3D game")], 0, func(i: int): target[0] = ["2d", "3d"][i],
		[T.t("Scenes for a 2D game (Node2D, sizes in pixels)"), T.t("Scenes for a 3D game (Node3D, sizes in metres)")]))
	var starter := [true]
	v.add_child(UI.label(T.t("Start with")))
	v.add_child(UI.segmented([T.t("Action starter (8 effects)"), T.t("Empty")], 0, func(i: int): starter[0] = i == 0))
	var create := func():
		var n := name_edit.text.strip_edges()
		if n == "":
			n = T.t("My effects")
		close_modal()
		_set_doc(Doc.new_set(n, preset[0], starter[0], target[0]))
	name_edit.text_submitted.connect(func(_t): create.call())
	modal(T.t("New set"), v, [[T.t("Cancel"), close_modal, ""], [T.t("Create"), create, "AccentButton"]])
	name_edit.grab_focus.call_deferred()

func open_dialog() -> void:
	confirm_discard(func():
		Picker.pick("open", T.t("Open a set file"), PackedStringArray([SET_FILTER]), _last_dir(), "", func(p: String):
			if p != "":
				open_path(p)))

func open_path(p: String) -> void:
	var r := Doc.open_file(p)
	if not r.ok:
		toast(T.t("Could not open the set: ") + str(r.error), true)
		Settings.remove_recent(p)
		if doc == null:
			_rebuild()
		return
	Settings.add_recent(p)
	_set_doc(r.doc)

func open_demo() -> void:
	confirm_discard(func():
		var r := Doc.open_file(DEMO)
		if r.ok:
			r.doc.path = ""   # a copy: the first save asks for a new name
			_set_doc(r.doc))

func recover() -> void:
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(RECOVERY)) != OK or typeof(j.data) != TYPE_DICTIONARY:
		toast(T.t("The recovery copy could not be read."), true)
		return
	var d = Doc.from_data(j.data.get("data", {}), "")
	if d == null:
		toast(T.t("The recovery copy could not be read."), true)
		return
	d.path = str(j.data.get("path", ""))
	d._saved_json = ""  # recovered work is unsaved
	_set_doc(d)

## Saves to the document's path, or asks for one. `then` runs after a successful save.
func save(then := Callable()) -> void:
	if doc == null:
		return
	_release_text_focus()
	if doc.path == "":
		save_as(then)
		return
	_write(doc.path, then)

func save_as(then := Callable()) -> void:
	if doc == null:
		return
	_release_text_focus()
	var file_name: String = (doc.path.get_file() if doc.path != "" else str(doc.parsed.style.name).to_snake_case() + ".json")
	Picker.pick("save", T.t("Save the set file"), PackedStringArray([SET_FILTER]), _last_dir(), file_name, func(p: String):
		if p == "":
			return
		if p.get_extension().to_lower() != "json":
			p += ".json"
		_write(p, then))

func _write(p: String, then: Callable) -> void:
	var r: Dictionary = doc.save_to(p)
	if not r.ok:
		toast(T.t("Not saved: ") + str(r.error), true)
		return
	Settings.add_recent(p)
	Settings.set_value("last_dir", p.get_base_dir())
	_clear_recovery()
	update_title()
	toast(T.t("Saved %s") % p.get_file())
	if then.is_valid():
		then.call()

func _last_dir() -> String:
	return str(Settings.get_value("last_dir", OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)))

func _release_text_focus() -> void:
	var f := get_viewport().gui_get_focus_owner()
	if f is LineEdit:
		f.release_focus()

# ---------------------------------------------------------------- export

func export_dialog() -> void:
	if doc == null:
		return
	_release_text_focus()
	if doc.effect_count() == 0:
		toast(T.t("Add an effect first."), true)
		return
	var v := UI.vbox([], 10)
	v.custom_minimum_size.x = 560
	var project := [str(Settings.get_value("export_project", ""))]
	v.add_child(UI.label(T.t("Godot project folder")))
	var proj_label := UI.label(project[0] if project[0] != "" else T.t("(none chosen)"), "Muted")
	proj_label.clip_text = true
	proj_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var check := UI.vbox([], 4)
	var refresh_check := func():
		for c in check.get_children():
			c.queue_free()
		for line in project_check(project[0], doc.target()):
			var l := UI.label(line[1], "", true)
			l.add_theme_color_override("font_color", Th.SUCCESS if line[0] == "ok" else (Th.DANGER if line[0] == "error" else Th.ACCENT))
			check.add_child(l)
	v.add_child(UI.hbox([proj_label, UI.button(T.t("Choose…"), func():
		Picker.pick("folder", T.t("Choose the Godot project folder"), PackedStringArray(["* ; All files"]),
			project[0], "", func(p: String):
				if p != "":
					project[0] = p
					proj_label.text = p
					refresh_check.call()))]))
	v.add_child(UI.label(T.t("Folder inside the project")))
	var folder := LineEdit.new()
	folder.text = str(Settings.get_value("export_folder", "res://fx"))
	v.add_child(folder)
	var cands := CheckBox.new()
	cands.text = T.t("Also export the candidates you did not pick (into _candidates/)")
	cands.focus_mode = Control.FOCUS_NONE
	v.add_child(cands)
	v.add_child(check)
	refresh_check.call()
	var unpicked: int = doc.effect_count() - doc.picked_count()
	if unpicked > 0:
		var w := UI.label(T.t("%d effect(s) have no picked look yet; candidate 1 is used for them.") % unpicked, "Muted", true)
		v.add_child(w)
	var go := func():
		var res := folder.text.strip_edges().trim_suffix("/")
		var err := export_to(project[0], res, cands.button_pressed)
		if err == "":
			close_modal()
	modal(T.t("Export to a Godot project"), v, [[T.t("Cancel"), close_modal, ""], [T.t("Export"), go, "AccentButton"]])

## Lines [level, text] about the target project: "ok" | "warn" | "error". target: the set's "2d" or "3d".
func project_check(dir: String, target := "2d") -> Array:
	if dir == "":
		return [["warn", T.t("Choose the folder that holds your game's project.godot.")]]
	var pg := dir.path_join("project.godot")
	if not FileAccess.file_exists(pg):
		return [["error", T.t("No project.godot in this folder.")]]
	var cfg := ConfigFile.new()
	if cfg.load(pg) != OK:
		return [["warn", T.t("project.godot could not be read; check the settings below yourself.")]]
	var out := []
	var method := str(cfg.get_value("rendering", "renderer/rendering_method", "forward_plus"))
	if target == "3d":
		if method == "gl_compatibility":
			out.append(["error", T.t("Renderer is Compatibility: 3D effects need Forward+ or Mobile (they read the depth and screen textures). In project.godot, [rendering] renderer/rendering_method=\"forward_plus\".")])
		else:
			out.append(["ok", T.t("Renderer: %s") % method])
		out.append(["warn", T.t("Turn on Glow in your WorldEnvironment (or copy its settings from _burstsmith/environment.tres), or the effects lose their bloom.")])
		return out
	if method == "gl_compatibility":
		out.append(["warn", T.t("Renderer is Compatibility: effects lose their glow. In project.godot, [rendering] renderer/rendering_method=\"forward_plus\" (or \"mobile\").")])
	else:
		out.append(["ok", T.t("Renderer: %s") % method])
	if not bool(cfg.get_value("rendering", "viewport/hdr_2d", false)):
		out.append(["warn", T.t("HDR 2D is off. In project.godot, [rendering] viewport/hdr_2d=true. Then add a WorldEnvironment using _burstsmith/environment_keep_colors.tres (or environment.tres).")])
	else:
		out.append(["ok", T.t("HDR 2D is on.")])
	return out

## Returns "" or the error shown to the user.
func export_to(project_dir: String, res_folder: String, with_candidates: bool) -> String:
	if not FileAccess.file_exists(project_dir.path_join("project.godot")):
		toast(T.t("Choose a Godot project folder (one with project.godot)."), true)
		return "no project"
	var re := RegEx.create_from_string("^res://[A-Za-z0-9_\\-/]+$")
	if re.search(res_folder) == null or ".." in res_folder or res_folder == "res://":
		toast(T.t("The folder must look like res://fx (letters, digits, _, - and /)."), true)
		return "bad folder"
	var parsed := FxSet.parse(doc.data)
	if not parsed.ok:
		toast(parsed.error, true)
		return parsed.error
	var out := project_dir.path_join(res_folder.substr(6))
	var r := Exporter.save_set(parsed, out, res_folder, {"include_candidates": with_candidates})
	if not r.ok:
		toast(T.t("Not exported: ") + str(r.error), true)
		return str(r.error)
	Settings.set_value("export_project", project_dir)
	Settings.set_value("export_folder", res_folder)
	exported_to = res_folder
	if editor != null:
		editor._refresh_inspector()
	_export_done.call_deferred(project_dir, res_folder, r.effects.size())
	return ""

func _export_done(project_dir: String, res_folder: String, count: int) -> void:
	var v := UI.vbox([], 10)
	v.custom_minimum_size.x = 560
	v.add_child(UI.label(T.t("Exported %d effects to %s. Open the project in Godot to import them.") % [count, res_folder], "", true))
	var todo: Array = project_check(project_dir, doc.target()).filter(func(l): return l[0] != "ok")
	if not todo.is_empty():
		v.add_child(UI.label(T.t("Before the effects look right in your game:"), "Muted"))
		for line in todo:
			var l := UI.label("• " + str(line[1]), "", true)
			l.add_theme_color_override("font_color", Th.ACCENT)
			v.add_child(l)
	v.add_child(UI.label(T.t("Use an effect from code:"), "Muted"))
	var code := TextEdit.new()
	code.editable = false
	code.custom_minimum_size = Vector2(0, 176)
	if doc.target() == "3d":
		code.text = "const HIT := preload(\"%s/%s.tscn\")\n\nvar fx := HIT.instantiate()\nget_tree().current_scene.add_child(fx)        # plays once, then frees itself\nfx.global_position = contact_point\nfx.look_at(contact_point + blow_dir, Vector3.UP)  # then turn so local +X follows the blow:\nfx.rotate_object_local(Vector3.UP, PI / 2)\nfx.shake_requested.connect(camera_shake)      # (metres, seconds)\nfx.hitstop_requested.connect(freeze_fighters) # (seconds)" % [res_folder, doc.effect(0).name]
	else:
		code.text = "const HIT := preload(\"%s/%s.tscn\")\n\nvar fx := HIT.instantiate()\nfx.position = contact_point\nfx.shake_requested.connect(camera_shake)      # (pixels, seconds)\nfx.hitstop_requested.connect(freeze_fighters) # (seconds)\nget_tree().current_scene.add_child(fx)        # plays once, then frees itself" % [res_folder, doc.effect(0).name]
	code.add_theme_color_override("font_readonly_color", Th.TEXT)
	code.add_theme_stylebox_override("read_only", Th.panel("code"))
	v.add_child(code)
	var folder := project_dir.path_join(res_folder.substr(6))
	modal(T.t("Exported"), v, [
		[T.t("Show in Finder"), func(): OS.shell_show_in_file_manager(folder), ""],
		[T.t("Close"), close_modal, "AccentButton"]])

# ---------------------------------------------------------------- modal, toast, help

## buttons: [[text, callable, variation], ...]
func modal(title: String, body: Control, buttons: Array) -> Control:
	close_modal()
	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Th.SHADE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Th.panel("modal"))
	var v := UI.vbox([], 14)
	v.custom_minimum_size.x = 420
	v.add_child(UI.label(title, "Heading"))
	v.add_child(body)
	var row := UI.hbox([UI.spacer()], 8)
	for b in buttons:
		row.add_child(UI.button(b[0], b[1], b[2]))
	v.add_child(row)
	card.add_child(v)
	center.add_child(card)
	add_child(layer)
	_modal = layer
	if bool(Settings.get_value("motion", false)):
		_unfold.call_deferred(card)
	return layer

## Window animation (Theme menu): the card opens from a line, like a 16-bit menu window. The scale goes on the
## full-window centring box (containers reset their children's scale when they lay them out).
func _unfold(card: Control) -> void:
	if not is_instance_valid(card):
		return
	var box := card.get_parent() as Control
	box.pivot_offset = box.size / 2.0
	box.scale = Vector2(1.0, 0.04)
	var tw := box.create_tween()
	tw.tween_property(box, "scale", Vector2.ONE, 0.12)

# ---------------------------------------------------------------- menu sounds (Theme menu, off by default)

func _on_node_added(n: Node) -> void:
	if n is BaseButton and not (n is MenuButton):
		(n as BaseButton).pressed.connect(func(): sfx("ok"))

## Plays a short synthesised blip when menu sounds are on: "ok" (a button) or "cursor" (a pick or selection).
func sfx(kind: String) -> void:
	if not bool(Settings.get_value("sounds", false)) or _sfx == null:
		return
	if not _sounds.has(kind):
		_sounds[kind] = _blip([1320.0, 1760.0] if kind == "ok" else [990.0], 0.035)
	_sfx.stream = _sounds[kind]
	_sfx.play()
	sfx_count += 1

## A square-wave blip: one short note per frequency, 8-bit, 22 kHz.
static func _blip(freqs: Array, note_len: float) -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	for f in freqs:
		var n := int(rate * note_len)
		for i in n:
			var env := 1.0 - float(i) / n
			var v := 0.22 * env * (1.0 if fmod(i * float(f) / rate, 1.0) < 0.5 else -1.0)
			data.append(int(clampf(v, -1.0, 1.0) * 127.0) & 0xff)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_8_BITS
	w.mix_rate = rate
	w.data = data
	return w

func close_modal() -> void:
	if _modal != null and is_instance_valid(_modal):
		_modal.queue_free()
	_modal = null

func has_modal() -> bool:
	return _modal != null and is_instance_valid(_modal)

func toast(text: String, error := false) -> void:
	_toast_label.text = text
	_toast_label.add_theme_color_override("font_color", Th.DANGER if error else Th.TEXT)
	_toast.visible = true
	_toast.reset_size()
	_toast_left = 5.0 if error else 3.0
	_place_toast.call_deferred()
	if error:
		printerr("BurstSmith: ", text)

func _place_toast() -> void:
	_toast.reset_size()
	_toast.position = Vector2((size.x - _toast.size.x) / 2.0, size.y - _toast.size.y - 24)
	move_child(_toast, get_child_count() - 1)

func show_help() -> void:
	var rows := [
		["⌘N", T.t("New set")], ["⌘O", T.t("Open a set file")], ["⌘S / ⇧⌘S", T.t("Save / Save as")],
		["⌘E", T.t("Export to a Godot project")], ["⌘Z / ⇧⌘Z", T.t("Undo / Redo")], ["⌘W", T.t("Back to home")],
		["1 – 4", T.t("Pick a candidate")], ["Space", T.t("Replay")], ["↑ / ↓", T.t("Previous / next effect")],
		["⌘D", T.t("Duplicate the effect")], ["⌫", T.t("Delete the effect")], ["⌘/", T.t("This list")],
	]
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 24)
	for r in rows:
		var k := UI.label(r[0])
		k.add_theme_color_override("font_color", Th.ACCENT)
		g.add_child(k)
		g.add_child(UI.label(r[1]))
	modal(T.t("Keyboard shortcuts"), g, [[T.t("Close"), close_modal, "AccentButton"]])

# ---------------------------------------------------------------- recovery and quit

func _process(delta: float) -> void:
	if _toast_left > 0.0:
		_toast_left -= delta / maxf(Engine.time_scale, 0.01)
		if _toast_left <= 0.0:
			_toast.visible = false
	if doc != null:
		_autosave_left -= delta / maxf(Engine.time_scale, 0.01)
		if _autosave_left <= 0.0:
			_autosave_left = 20.0
			if doc.is_dirty():
				var f := FileAccess.open(RECOVERY, FileAccess.WRITE)
				if f != null:
					f.store_string(JSON.stringify({"path": doc.path, "data": doc.data}))
					f.close()

func _clear_recovery() -> void:
	if FileAccess.file_exists(RECOVERY):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RECOVERY))

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		confirm_discard(func():
			_clear_recovery()
			get_tree().quit())

# ---------------------------------------------------------------- shortcuts

func _shortcut_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed):
		return
	var k := event as InputEventKey
	var cmd := k.is_command_or_control_pressed()
	if has_modal():
		if k.keycode == KEY_ESCAPE:
			close_modal()
			get_viewport().set_input_as_handled()
		return
	var typing := get_viewport().gui_get_focus_owner() is LineEdit
	var handled := true
	if cmd:
		match k.keycode:
			KEY_N: new_dialog()
			KEY_O: open_dialog()
			KEY_S:
				if k.shift_pressed: save_as()
				else: save()
			KEY_E: export_dialog()
			KEY_Z:
				if doc != null and not typing:
					if k.shift_pressed: doc.redo()
					else: doc.undo()
				else: handled = false
			KEY_W:
				if doc != null: go_home()
			KEY_D:
				if editor != null and doc.effect_count() > 0: editor._act(doc.duplicate_effect(doc.selected))
			KEY_SLASH: show_help()
			_: handled = false
	elif typing:
		handled = false
	elif editor != null:
		match k.keycode:
			KEY_1, KEY_2, KEY_3, KEY_4: editor.pick(k.keycode - KEY_0)
			KEY_SPACE: editor.replay()
			KEY_UP: editor.select_next(-1)
			KEY_DOWN: editor.select_next(1)
			KEY_BACKSPACE, KEY_DELETE:
				if doc.effect_count() > 0: editor._act(doc.remove_effect(doc.selected))
			_: handled = false
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()
