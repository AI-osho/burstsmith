extends RefCounted
## BurstSmith command mode for AI tools (the MCP server): one request in, one reply out.
##   request: {"op": "...", "args": {...}}
##   reply:   {"ok": true, "result": {...}} or {"ok": false, "error": {"code": "...", "message": "...", "hint": "..."}}
## Every path must be absolute and inside the work folder (`root`). Operations: info, new_set, edit, check, build.
## (preview draws, so it runs in tools/preview.gd with a window; it shares the helpers here.)

const FxSet := preload("res://fx/lib/fx_set.gd")
const Style := preload("res://fx/lib/style.gd")
const Recipes := preload("res://fx/lib/recipes.gd")
const Exporter := preload("res://fx/lib/exporter.gd")
const KindsInfo := preload("res://fx/lib/kinds_info.gd")
const Doc := preload("res://app/doc.gd")

const MAX_OPS := 200
const INT_KEYS := ["strength", "candidates", "pick", "seed"]

static func handle(op: String, args: Dictionary, root: String) -> Dictionary:
	match op:
		"info":
			return ok(info())
		"new_set":
			return new_set(args, root)
		"edit":
			return edit(args, root)
		"check":
			return check(args, root)
		"build":
			return build(args, root)
	return fail("UNKNOWN_OP", "Unknown operation \"%s\"." % op, "Use info, new_set, edit, check or build.")

static func ok(result: Dictionary) -> Dictionary:
	return {"ok": true, "result": result}

static func fail(code: String, message: String, hint := "") -> Dictionary:
	return {"ok": false, "error": {"code": code, "message": message, "hint": hint}}

## True when `path` is absolute, has no ".." part and lies inside `root` (compared lower-case: macOS paths ignore case).
static func inside(path: String, root: String) -> bool:
	if root == "" or not path.is_absolute_path() or ".." in path.split("/"):
		return false
	var p := path.simplify_path().to_lower()
	var r := root.simplify_path().to_lower().trim_suffix("/")
	return p == r or p.begins_with(r + "/")

static func _path_error(name: String, root: String) -> Dictionary:
	return fail("PATH_OUTSIDE", "%s must be an absolute path inside the work folder %s." % [name, root],
		"Use a path inside the work folder (see bs_status).")

# ---------------------------------------------------------------- info

## Everything an AI needs to write a set: kinds, their options with defaults and ranges, styles and limits.
static func info() -> Dictionary:
	var kinds := []
	for k in FxSet.KINDS:
		var entry := {"kind": k, "name": KindsInfo.NAMES[k], "for": KindsInfo.INFO[k], "group": _group(k),
			"origin": KindsInfo.ORIGINS[k], "tune": FxSet.TUNE_KEYS[k],
			"options_2d": _specs(k, "2d"), "options_3d": _specs(k, "3d"),
			"candidates": KindsInfo.SLASH_VARIANTS if k == "slash" else KindsInfo.VARIANTS}
		match k:
			"explosion":
				entry.flags = [{"key": "airborne", "default": false,
					"meaning": "true: no floor (no scorch, ground flames or dust; debris falls away)"}]
				entry.notes = "The ground distance defaults by strength: 2D 36 / 62 / 96 px, 3D 0.43 / 0.74 / 1.15 m."
			"hit", "guard":
				entry.notes = "direction_deg: the way the blow travels (0 = right, 90 = down, 180 = left, -90 = up)."
			"muzzle":
				entry.notes = "direction_deg: the way the shot goes (0 = right, 180 = left)."
			"dash":
				entry.notes = "direction_deg: the way the character moves (0 = right, 180 = left); -90 makes it a jump."
			"slash":
				entry.notes = "Angles around the pivot (0 = right, -90 = up); the trail ends at swing_to_deg. Mirror by using 180 - angle."
			"charge":
				entry.notes = "The release (flash, ring, sparks) comes at about 70 % of the effect: fire the attack then."
		kinds.append(entry)
	var presets := {}
	for p in Style.STYLES:
		presets[p] = Style.STYLES[p].palette
	return {
		"kinds": kinds,
		"effect_keys": {
			"name": "required: 1-48 lower-case letters, digits, _ or - (it becomes the scene's file name)",
			"kind": "required: one of the kinds above",
			"strength": "1-3 or \"light\" / \"medium\" / \"heavy\" (default 2): size, brightness, shake and hit stop grow",
			"pick": "which candidate becomes <name>.tscn (1..candidates, default 1)",
			"options": "per kind: options_2d / options_3d (by style.target); tune keys are 0.25-2 multipliers"},
		"style": {"keys": FxSet.STYLE_KEYS, "presets": presets, "palette_roles": FxSet.PALETTE_KEYS,
			"ranges": FxSet.STYLE_RANGES, "targets": FxSet.TARGETS,
			"notes": "size 1 fits a character about 150 px tall (2D) or 1.8 m tall (3D): set size to character height / 150 px (or / 1.8 m); an effect's own size option multiplies it. Palette colours like \"#FFB000\"; lights false leaves out the short-lived lights; target \"3d\" builds Node3D scenes with distances in metres"},
		"limits": {"effects_per_set": FxSet.MAX_EFFECTS, "candidates": [1, 4]},
		"metres_per_pixel": FxSet.M_PER_PX,
	}

static func _group(k: String) -> String:
	for g in KindsInfo.GROUPS:
		if k in g[1]:
			return g[0]
	return ""

static func _specs(kind: String, target: String) -> Array:
	var out := []
	for sp in FxSet.value_specs(kind, target, 2):
		out.append({"key": sp[0], "default": sp[1], "min": sp[2], "max": sp[3]})
	return out

# ---------------------------------------------------------------- new set

static func new_set(args: Dictionary, root: String) -> Dictionary:
	var path := str(args.get("path", ""))
	if not inside(path, root) or not path.to_lower().ends_with(".json"):
		return fail("PATH_INVALID", "path must be a new .json file inside the work folder %s." % root,
			"Example: <work folder>/my_game_fx.json")
	if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		return fail("ALREADY_EXISTS", "%s already exists; nothing was overwritten." % path,
			"Choose a new file name, or change that set with bs_edit.")
	if not DirAccess.dir_exists_absolute(path.get_base_dir()):
		return fail("NOT_FOUND", "The folder %s does not exist." % path.get_base_dir())
	var preset := str(args.get("preset", "ember"))
	if not Style.STYLES.has(preset):
		return fail("INVALID_VALUE", "preset must be one of %s." % ", ".join(Style.STYLES.keys()))
	var target := str(args.get("target", "2d"))
	if target not in FxSet.TARGETS:
		return fail("INVALID_VALUE", "target must be \"2d\" or \"3d\".")
	var name := str(args.get("name", path.get_file().get_basename()))
	var doc = Doc.new_set(name, preset, bool(args.get("starter", false)), target)
	if doc == null:
		return fail("INTERNAL", "Could not make the new set.")
	var w: Dictionary = doc.save_to(path)
	if not w.ok:
		return fail("WRITE_FAILED", str(w.error))
	return ok({"path": path, "set": summary(doc)})

static func summary(doc) -> Dictionary:
	var st: Dictionary = doc.parsed.style
	var effects := []
	for i in doc.effect_count():
		var e: Dictionary = doc.effect(i)
		effects.append({"name": e.name, "kind": e.kind, "strength": e.strength, "candidates": e.candidates,
			"pick": e.pick, "picked": doc.is_picked(i)})
	return {"name": st.name, "preset": st.get("preset", "ember"), "target": st.get("target", "2d"), "effects": effects}

# ---------------------------------------------------------------- edit

static func edit(args: Dictionary, root: String) -> Dictionary:
	var path := str(args.get("path", ""))
	if not inside(path, root):
		return _path_error("path", root)
	var r := Doc.open_file(path)
	if not r.ok:
		return fail("INVALID_SET", str(r.error), "Check the file with bs_check.")
	var doc = r.doc
	var ops: Variant = args.get("ops")
	if typeof(ops) != TYPE_ARRAY or ops.is_empty() or ops.size() > MAX_OPS:
		return fail("INVALID_VALUE", "ops must be a list of 1 to %d operations." % MAX_OPS)
	for i in ops.size():
		var o: Variant = ops[i]
		var err := "each operation must be an object with \"op\"" if typeof(o) != TYPE_DICTIONARY else _apply(doc, o)
		if err != "":
			var name := str(o.get("op", "?")) if typeof(o) == TYPE_DICTIONARY else "?"
			return fail("INVALID_OP", "ops[%d] (%s): %s. Nothing was saved." % [i + 1, name, err],
				"Fix that operation and send the whole list again (bs_info lists every option and range).")
	var dry := bool(args.get("dry_run", false))
	if not dry:
		var w: Dictionary = doc.save_to(path)
		if not w.ok:
			return fail("WRITE_FAILED", str(w.error))
	return ok({"saved": not dry, "path": path, "set": summary(doc)})

static func _find(doc, ref: Variant) -> int:
	var want := str(ref)
	for i in doc.effect_count():
		if str(doc.raw_effect(i).get("name", "")) == want:
			return i
	return -1

static func _no_effect(doc, ref: Variant) -> String:
	return "there is no effect named \"%s\" (effects: %s)" % [str(ref), ", ".join(doc.names())]

static func _clean(values: Dictionary) -> Dictionary:
	var out := {}
	for k in values:
		var v: Variant = values[k]
		if k in INT_KEYS and typeof(v) == TYPE_FLOAT and v == floor(v):
			v = int(v)
		out[k] = v
	return out

static func _apply(doc, o: Dictionary) -> String:
	var op := str(o.get("op", ""))
	var allowed := {"add_effect": ["kind", "name", "values"], "set": ["effect", "values"], "remove": ["effect"],
		"rename": ["effect", "to"], "duplicate": ["effect", "name"], "pick": ["effect", "candidate"],
		"set_style": ["values"], "set_target": ["target"]}
	if not allowed.has(op):
		return "unknown op \"%s\" (use %s)" % [op, ", ".join(allowed.keys())]
	for k in o:
		if k != "op" and k not in allowed[op]:
			return "unknown key \"%s\" (allowed: %s)" % [k, ", ".join(allowed[op])]
	match op:
		"add_effect":
			var kind := str(o.get("kind", ""))
			if kind not in FxSet.KINDS:
				return "kind must be one of %s" % ", ".join(FxSet.KINDS)
			doc.selected = maxi(0, doc.effect_count() - 1)
			var err: String = doc.add_effect(kind)
			if err != "":
				return err
			var i: int = doc.effect_count() - 1
			if o.has("name"):
				err = _rename(doc, i, o.name)
				if err != "":
					return err
			if o.has("values"):
				return _set_values(doc, i, o.values)
			return ""
		"set":
			var i := _find(doc, o.get("effect"))
			if i < 0:
				return _no_effect(doc, o.get("effect"))
			return _set_values(doc, i, o.get("values"))
		"remove":
			var i := _find(doc, o.get("effect"))
			if i < 0:
				return _no_effect(doc, o.get("effect"))
			return doc.remove_effect(i)
		"rename":
			var i := _find(doc, o.get("effect"))
			if i < 0:
				return _no_effect(doc, o.get("effect"))
			return _rename(doc, i, o.get("to", ""))
		"duplicate":
			var i := _find(doc, o.get("effect"))
			if i < 0:
				return _no_effect(doc, o.get("effect"))
			var err: String = doc.duplicate_effect(i)
			if err == "" and o.has("name"):
				err = _rename(doc, i + 1, o.name)
			return err
		"pick":
			var i := _find(doc, o.get("effect"))
			if i < 0:
				return _no_effect(doc, o.get("effect"))
			var c: Variant = o.get("candidate")
			if typeof(c) not in [TYPE_INT, TYPE_FLOAT] or float(c) != floor(float(c)):
				return "candidate must be a whole number"
			return doc.pick(i, int(c))
		"set_style":
			return _set_style(doc, o.get("values"))
		"set_target":
			var t := str(o.get("target", ""))
			if t not in FxSet.TARGETS:
				return "target must be \"2d\" or \"3d\""
			return doc.set_target(t)
	return "unknown op"

static func _rename(doc, i: int, to: Variant) -> String:
	if typeof(to) != TYPE_STRING:
		return "the new name must be a string"
	return doc.rename_effect(i, to)

static func _set_values(doc, i: int, values: Variant) -> String:
	if typeof(values) != TYPE_DICTIONARY or values.is_empty():
		return "values must be an object of option names and values (null resets an option to its default)"
	for k in values:
		if k == "name":
			return "use the rename op to change a name"
		if k == "kind":
			return "the kind of an effect cannot change; add a new effect instead"
	var vals := _clean(values)
	return doc.edit(func(d):
		var e: Dictionary = d.effects[i]
		for k in vals:
			if vals[k] == null:
				e.erase(k)
			else:
				e[k] = vals[k]
		if not vals.has("pick") and e.has("pick") and e.has("candidates") and int(e.pick) > int(e.candidates):
			e.pick = int(e.candidates), "effect")

static func _set_style(doc, values: Variant) -> String:
	if typeof(values) != TYPE_DICTIONARY or values.is_empty():
		return "values must be an object of style keys and values"
	for k in values:
		if k == "target":
			return "use the set_target op (it also converts pixel and metre distances)"
		if k not in FxSet.STYLE_KEYS:
			return "unknown style key \"%s\" (allowed: preset, name, palette, size, brightness, distortion, lights)" % k
	if values.has("palette") and values.palette != null and typeof(values.palette) != TYPE_DICTIONARY:
		return "palette must be an object like {\"hot\": \"#FFB000\"} (null resets it to the preset)"
	return doc.edit(func(d):
		var st: Dictionary = d.style
		if values.has("preset"):
			st.preset = values.preset
			if not values.has("palette"):
				st.erase("palette")
		for k in values:
			if k == "preset":
				continue
			if k == "palette":
				if values.palette == null:
					st.erase("palette")
				else:
					var pal: Dictionary = st.get("palette", {}).duplicate()
					pal.merge(values.palette, true)
					st.palette = pal
			elif values[k] == null:
				st.erase(k)
			else:
				st[k] = values[k], "style")

# ---------------------------------------------------------------- check and build

static func _load(path: String, root: String) -> Dictionary:
	if not inside(path, root):
		return _path_error("path", root)
	if not FileAccess.file_exists(path):
		return fail("NOT_FOUND", "%s does not exist." % path)
	var parsed := FxSet.parse_text(FileAccess.get_file_as_string(path))
	if not parsed.ok:
		return fail("INVALID_SET", str(parsed.error), "Fix it with bs_edit (bs_info lists every option and range).")
	return {"ok": true, "parsed": parsed}

static func check(args: Dictionary, root: String) -> Dictionary:
	var l := _load(str(args.get("path", "")), root)
	if not l.ok:
		return l
	return ok(check_rows(l.parsed))

## What `check` reports for a parsed set (also the old command line's check).
static func check_rows(parsed: Dictionary) -> Dictionary:
	var rows := []
	for e in parsed.effects:
		var root: Node = Recipes.build(e.kind, e.strength, parsed.style, FxSet.recipe_opts(e, e.pick - 1))
		rows.append({"name": e.name, "kind": e.kind, "strength": e.strength, "candidates": e.candidates, "pick": e.pick,
			"duration": snappedf(root.duration, 0.001), "hitstop": root.hitstop,
			"shake": root.shakes.map(func(sh): return {("m" if root is Node3D else "px"): sh.amplitude, "s": sh.duration}),
			"layers": root.get_children().map(func(c): return String(c.name)), "origin": KindsInfo.ORIGINS[e.kind]})
		root.free()
	return {"style": parsed.style.name, "target": parsed.style.target, "palette": parsed.style.palette, "effects": rows}

static func build(args: Dictionary, root: String) -> Dictionary:
	var l := _load(str(args.get("path", "")), root)
	if not l.ok:
		return l
	if l.parsed.effects.is_empty():
		return fail("INVALID_SET", "The set has no effects yet.", "Add effects with bs_edit (op add_effect).")
	var project := str(args.get("project", "")).trim_suffix("/")
	if not inside(project, root):
		return _path_error("project", root)
	if not FileAccess.file_exists(project.path_join("project.godot")):
		return fail("NOT_A_PROJECT", "%s has no project.godot." % project, "Give the folder of a Godot 4 project.")
	var folder := str(args.get("folder", "res://fx")).trim_suffix("/")
	var rel := folder.trim_prefix("res://")
	var re := RegEx.create_from_string("^[A-Za-z0-9_-]+(/[A-Za-z0-9_-]+)*$")
	if not folder.begins_with("res://") or re.search(rel) == null:
		return fail("INVALID_VALUE", "folder must be a res:// folder such as res://fx (letters, digits, _ and -; no \"..\").")
	if rel.split("/")[0].to_lower() in ["addons", ".godot"]:
		return fail("INVALID_VALUE", "folder cannot be inside res://addons.", "Use a folder of its own, such as res://fx.")
	var r: Dictionary = Exporter.save_set(l.parsed, project.path_join(rel), folder)
	if not r.get("ok", false):
		return fail("BUILD_REFUSED", str(r.get("error", "The build was refused.")),
			"Build into an empty folder or into a folder an earlier BurstSmith build made.")
	r.erase("ok")
	r.readme = project.path_join(rel).path_join("README.md")
	# the README's settings and spawn code, for agents that cannot read files
	r.readme_text = FileAccess.get_file_as_string(r.readme).left(16000)
	return ok(r)
