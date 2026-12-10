extends RefCounted
## The open set file: its JSON data (only the keys the user set, like the file on disk), the checked set derived from
## it, the path, undo/redo and dirty state. Every change goes through edit(), which refuses changes that do not pass
## FxSet.parse, so the data is always a valid set file.

const FxSet := preload("res://fx/lib/fx_set.gd")

signal changed(what: String)  # "all" | "effect" | "style" | "list" | "selection" | "saved"

const MAX_UNDO := 200
const STARTER := "res://app/starter_set.json"

var data: Dictionary = {}
var parsed: Dictionary = {}
var path := ""
var selected := 0
var _saved_json := ""
var _undo: Array = []
var _redo: Array = []
var _merge_key := ""

## A new document from set data. Returns null (and sets `error`) when the data is not a valid set.
static func from_data(d: Dictionary, file_path := "") -> RefCounted:
	var p := FxSet.parse(d, true)
	if not p.ok:
		return null
	var doc = load("res://app/doc.gd").new()
	doc.data = d.duplicate(true)
	doc.parsed = p
	doc.path = file_path
	# new sets start clean too (closing one loses nothing); "not saved yet" is shown from the empty path
	doc._saved_json = doc.to_json()
	return doc

static func new_set(name: String, preset: String, starter: bool, target := "2d") -> RefCounted:
	var d := {"style": {"preset": preset, "name": name}, "effects": []}
	if target == "3d":
		d.style.target = "3d"
	if starter:
		var j := JSON.new()
		if j.parse(FileAccess.get_file_as_string(STARTER)) == OK and typeof(j.data) == TYPE_DICTIONARY:
			d.effects = j.data.effects.duplicate(true)
			for e in d.effects:
				e.erase("pick")
	return from_data(d)

## {"ok": true, "doc": doc} or {"ok": false, "error": "..."}
static func open_file(file_path: String) -> Dictionary:
	if not FileAccess.file_exists(file_path):
		return {"ok": false, "error": "File not found: " + file_path}
	var f := FileAccess.open(file_path, FileAccess.READ)
	if f == null or f.get_length() > 4 * 1024 * 1024:
		return {"ok": false, "error": "Cannot read " + file_path}
	var text := f.get_as_text()
	f.close()
	var j := JSON.new()
	if j.parse(text) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return {"ok": false, "error": "Not a set file (JSON): " + file_path}
	var p := FxSet.parse(j.data, true)
	if not p.ok:
		return {"ok": false, "error": p.error}
	var doc = from_data(j.data, file_path)
	return {"ok": true, "doc": doc}

func to_json() -> String:
	return JSON.stringify(data, "  ", false)

func is_dirty() -> bool:
	return to_json() != _saved_json

func title() -> String:
	if path != "":
		return path.get_file()
	return str(parsed.style.name) if parsed.has("style") else "Untitled"

## Save to a hidden temp file in the target folder, read it back, then rename over the target.
func save_to(file_path: String) -> Dictionary:
	var text := to_json() + "\n"
	var tmp := file_path.get_base_dir().path_join("." + file_path.get_file() + ".tmp")
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "Cannot write " + file_path.get_base_dir()}
	f.store_string(text)
	f.close()
	if FileAccess.get_file_as_string(tmp) != text:
		DirAccess.remove_absolute(tmp)
		return {"ok": false, "error": "Could not verify the saved file."}
	var err := DirAccess.rename_absolute(tmp, file_path)
	if err != OK:
		DirAccess.remove_absolute(tmp)
		return {"ok": false, "error": "Could not replace %s (error %d)." % [file_path, err]}
	path = file_path
	_saved_json = to_json()
	changed.emit("saved")
	return {"ok": true}

# ---------------------------------------------------------------- reading

func effect_count() -> int:
	return data.effects.size()

func raw_effect(i: int) -> Dictionary:
	return data.effects[i]

func effect(i: int) -> Dictionary:
	return parsed.effects[i]

## The user has chosen a look for this effect (its "pick" was set, by the user or a saved file).
func is_picked(i: int) -> bool:
	return data.effects[i].has("pick")

func picked_count() -> int:
	var n := 0
	for i in effect_count():
		if is_picked(i):
			n += 1
	return n

func names() -> Array:
	return data.effects.map(func(e): return str(e.get("name", "")))

func unique_name(base: String) -> String:
	base = base.to_lower()
	var taken := names()
	if base not in taken:
		return base
	var n := 2
	while "%s_%d" % [base, n] in taken:
		n += 1
	return "%s_%d" % [base, n]

# ---------------------------------------------------------------- changing

## Applies `fn` (called with a deep copy of the data) as one undoable step. Consecutive edits with the same non-empty
## merge_key (a slider being dragged) become one step. Returns "" or the reason the change was refused.
func edit(fn: Callable, what := "effect", merge_key := "") -> String:
	var next: Dictionary = data.duplicate(true)
	fn.call(next)
	var p := FxSet.parse(next, true)
	if not p.ok:
		return p.error
	if JSON.stringify(next) == JSON.stringify(data):
		return ""
	if merge_key == "" or merge_key != _merge_key or _undo.is_empty():
		_undo.append({"data": data, "selected": selected})
		if _undo.size() > MAX_UNDO:
			_undo.pop_front()
	_merge_key = merge_key
	_redo.clear()
	data = next
	parsed = p
	selected = clampi(selected, 0, maxi(0, effect_count() - 1))
	changed.emit(what)
	return ""

## Ends a slider gesture: the next edit starts a new undo step even with the same key.
func end_merge() -> void:
	_merge_key = ""

func set_effect_value(i: int, key: String, value: Variant, merge_key := "") -> String:
	return edit(func(d): d.effects[i][key] = value, "effect", merge_key)

func erase_effect_value(i: int, key: String) -> String:
	return edit(func(d): d.effects[i].erase(key), "effect")

func set_style_value(key: String, value: Variant, merge_key := "") -> String:
	return edit(func(d): d.style[key] = value, "style", merge_key)

func set_palette_color(key: String, html: String, merge_key := "") -> String:
	return edit(func(d):
		var pal: Dictionary = d.style.get("palette", {})
		pal[key] = html
		d.style.palette = pal, "style", merge_key)

func reset_palette() -> String:
	return edit(func(d): d.style.erase("palette"), "style")

func set_preset(preset: String) -> String:
	return edit(func(d):
		d.style.preset = preset
		d.style.erase("palette"), "style")

func pick(i: int, k: int) -> String:
	return set_effect_value(i, "pick", k)

## Changes the number of candidates, keeping the pick valid.
func set_candidates(i: int, n: int) -> String:
	return edit(func(d):
		d.effects[i].candidates = n
		if int(d.effects[i].get("pick", 1)) > n:
			d.effects[i].pick = n, "effect")

## The floor distance default follows the strength; an explicit ground_px stays as set.
func set_strength(i: int, s: int) -> String:
	return set_effect_value(i, "strength", s)

func set_airborne(i: int, on: bool) -> String:
	return edit(func(d):
		d.effects[i].airborne = on
		if on:
			d.effects[i].erase("ground_px")
			d.effects[i].erase("ground_m"), "effect")

func target() -> String:
	return str(parsed.style.get("target", "2d")) if parsed.has("style") else "2d"

## Switches the set between a 2D and a 3D game. Distances the user set are carried over (pixels <-> metres,
## 1 px = 0.012 m: a 150 px 2D character is a 1.8 m 3D character).
func set_target(t: String) -> String:
	return edit(func(d):
		if t == "3d":
			d.style.target = "3d"
		else:
			d.style.erase("target")
		for e in d.effects:
			for pair in [["ground_px", "ground_m"], ["radius_px", "radius_m"]]:
				var from: String = pair[0] if t == "3d" else pair[1]
				var to: String = pair[1] if t == "3d" else pair[0]
				if e.has(from):
					var v := float(e[from])
					var lim: Array = {"ground_px": [1.0, 1000.0], "radius_px": [20.0, 600.0], "ground_m": [0.01, 12.0],
						"radius_m": [0.24, 7.2]}[to]
					var nv := snappedf(v * FxSet.M_PER_PX, 0.01) if t == "3d" else snappedf(v / FxSet.M_PER_PX, 1.0)
					e[to] = clampf(nv, lim[0], lim[1])
					e.erase(from), "style")

func add_effect(kind: String) -> String:
	var err := edit(func(d):
		var e := {"name": unique_name(kind), "kind": kind, "strength": 2}
		if kind == "slash":
			e.candidates = 4
		d.effects.insert(selected + 1 if not d.effects.is_empty() else 0, e), "list")
	if err == "" and effect_count() > 1:
		select(selected + 1)
	return err

func duplicate_effect(i: int) -> String:
	var err := edit(func(d):
		var e: Dictionary = d.effects[i].duplicate(true)
		e.name = unique_name(str(e.name))
		d.effects.insert(i + 1, e), "list")
	if err == "":
		select(i + 1)
	return err

func remove_effect(i: int) -> String:
	var err := edit(func(d): d.effects.remove_at(i), "list")
	if err == "":
		select(mini(i, effect_count() - 1))
	return err

func rename_effect(i: int, new_name: String) -> String:
	new_name = new_name.strip_edges().to_lower()
	if new_name != str(data.effects[i].name) and new_name in names():
		return "An effect named \"%s\" already exists." % new_name
	return set_effect_value(i, "name", new_name)

func select(i: int) -> void:
	if effect_count() == 0:
		selected = 0
	else:
		selected = clampi(i, 0, effect_count() - 1)
	changed.emit("selection")

# ---------------------------------------------------------------- undo

func can_undo() -> bool:
	return not _undo.is_empty()

func can_redo() -> bool:
	return not _redo.is_empty()

func undo() -> bool:
	if _undo.is_empty():
		return false
	_redo.append({"data": data, "selected": selected})
	var s: Dictionary = _undo.pop_back()
	_restore(s)
	return true

func redo() -> bool:
	if _redo.is_empty():
		return false
	_undo.append({"data": data, "selected": selected})
	var s: Dictionary = _redo.pop_back()
	_restore(s)
	return true

func _restore(s: Dictionary) -> void:
	data = s.data
	parsed = FxSet.parse(data, true)
	selected = clampi(int(s.selected), 0, maxi(0, effect_count() - 1))
	_merge_key = ""
	changed.emit("all")
