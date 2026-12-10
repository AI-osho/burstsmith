extends RefCounted
## Reads and checks a BurstSmith set file: one style plus the effects to build from it.
## Data only. Unknown keys are refused (a typo must not silently fall back to a default), numbers outside their
## range are refused with the allowed range, and options that do not apply to an effect's kind are refused.

const Style := preload("res://fx/lib/style.gd")

const KINDS := ["hit", "guard", "explosion", "pickup", "land", "slash", "defeat", "muzzle", "dash", "heal", "levelup",
	"charge", "teleport", "slam"]
const PALETTE_KEYS := ["core", "hot", "mid", "dark", "smoke"]
const STYLE_KEYS := ["preset", "name", "palette", "brightness", "distortion", "size", "lights", "target"]
## "2d" (default) builds 2D scenes; "3d" builds 3D scenes (see parts3d.gd), where distances are metres.
const TARGETS := ["2d", "3d"]
## 3D: one recipe pixel in metres (a 150 px 2D character = a 1.8 m 3D character).
const M_PER_PX := 0.012
const COMMON_KEYS := ["name", "kind", "strength", "size", "candidates", "pick", "seed"]
const KIND_KEYS := {
	"hit": ["direction_deg"],
	"guard": ["direction_deg"],
	"explosion": ["ground_px", "airborne"],
	"pickup": [],
	"land": [],
	"slash": ["swing_from_deg", "swing_to_deg", "radius_px"],
	"defeat": [],
	"muzzle": ["direction_deg"],
	"dash": ["direction_deg"],
	"heal": [],
	"levelup": [],
	"charge": [],
	"teleport": [],
	"slam": [],
}
## 3D sets give distances in metres.
const KIND_KEYS_3D := {
	"hit": ["direction_deg"],
	"guard": ["direction_deg"],
	"explosion": ["ground_m", "airborne"],
	"pickup": [],
	"land": [],
	"slash": ["swing_from_deg", "swing_to_deg", "radius_m"],
	"defeat": [],
	"muzzle": ["direction_deg"],
	"dash": ["direction_deg"],
	"heal": [],
	"levelup": [],
	"charge": [],
	"teleport": [],
	"slam": [],
}
## Fine-tuning multipliers (0.25-2, default 1): brightness for every kind; the amounts only where the kind has
## those parts (sparks = glowing particles, smoke, fire, flash = painted light shapes and trails).
const TUNE_KEYS := {
	"hit": ["sparks", "smoke", "flash"],
	"guard": ["sparks", "flash"],
	"explosion": ["sparks", "smoke", "fire", "flash"],
	"pickup": ["sparks", "flash"],
	"land": ["smoke"],
	"slash": ["sparks", "flash"],
	"defeat": ["sparks", "smoke", "flash"],
	"muzzle": ["sparks", "smoke", "fire", "flash"],
	"dash": ["smoke", "flash"],
	"heal": ["sparks", "flash"],
	"levelup": ["sparks", "flash"],
	"charge": ["sparks", "flash"],
	"teleport": ["sparks", "flash"],
	"slam": ["sparks", "smoke", "flash"],
}
const TUNE_RANGE := [0.25, 2.0]
const STRENGTHS := {"light": 1, "medium": 2, "heavy": 3}
## Allowed ranges of the style's numbers.
const STYLE_RANGES := {"brightness": [0.25, 2.0], "distortion": [0.0, 2.0], "size": [0.1, 4.0]}
const MAX_EFFECTS := 64

## Returns {"ok": true, "style": {...}, "effects": [...]} or {"ok": false, "error": "..."}.
## allow_empty: an editor may hold a set with no effects yet (building one still needs at least one).
static func parse(data: Variant, allow_empty := false) -> Dictionary:
	if typeof(data) != TYPE_DICTIONARY:
		return _err("The set file must be a JSON object with \"style\" and \"effects\".")
	for k in data.keys():
		if k not in ["style", "effects"]:
			return _err("Unknown top-level key \"%s\" (allowed: style, effects)." % k)
	var s := _style(data.get("style", {}))
	if not s.ok:
		return s
	var raw: Variant = data.get("effects")
	if typeof(raw) != TYPE_ARRAY or (raw.is_empty() and not allow_empty) or raw.size() > MAX_EFFECTS:
		return _err("\"effects\" must be a list of 1 to %d effects." % MAX_EFFECTS)
	var effects: Array = []
	var names := {}
	for i in raw.size():
		var e := _effect(raw[i], i, s.style.target)
		if not e.ok:
			return e
		if names.has(e.effect.name):
			return _err("effects[%d]: the name \"%s\" is used twice." % [i, e.effect.name])
		names[e.effect.name] = true
		effects.append(e.effect)
	return {"ok": true, "style": s.style, "effects": effects}

static func parse_text(text: String) -> Dictionary:
	if text.length() > 200_000:
		return _err("The set file is larger than 200 KB.")
	var j := JSON.new()
	if j.parse(text) != OK:
		return _err("The set file is not valid JSON (line %d: %s)." % [j.get_error_line(), j.get_error_message()])
	return parse(j.data)

static func _style(d: Variant) -> Dictionary:
	if typeof(d) != TYPE_DICTIONARY:
		return _err("\"style\" must be an object.")
	for k in d.keys():
		if k not in STYLE_KEYS:
			return _err("style: unknown key \"%s\" (allowed: %s)." % [k, ", ".join(STYLE_KEYS)])
	var preset := str(d.get("preset", "ember"))
	if not Style.STYLES.has(preset):
		return _err("style.preset must be one of %s." % ", ".join(Style.STYLES.keys()))
	var st: Dictionary = Style.get_style(preset)
	st.preset = preset
	st.name = str(d.get("name", preset))
	if d.has("palette"):
		var pal: Variant = d.palette
		if typeof(pal) != TYPE_DICTIONARY:
			return _err("style.palette must be an object with any of %s." % ", ".join(PALETTE_KEYS))
		for k in pal.keys():
			if k not in PALETTE_KEYS:
				return _err("style.palette: unknown key \"%s\" (allowed: %s)." % [k, ", ".join(PALETTE_KEYS)])
			var v: Variant = pal[k]
			if typeof(v) != TYPE_STRING or not Color.html_is_valid(v):
				return _err("style.palette.%s must be a colour like \"#FFB000\"." % k)
			st.palette[k] = "#" + Color.html(v).to_html(false).to_upper()
	for spec in [["brightness", "hdr"] + STYLE_RANGES.brightness, ["distortion", "distortion"] + STYLE_RANGES.distortion,
			["size", "size"] + STYLE_RANGES.size]:
		var v: Variant = _num(d, spec[0], float(st.get(spec[1], 1.0)), spec[2], spec[3], "style")
		if v is String:
			return _err(v)
		st[spec[1]] = v
	st.lights = true
	if d.has("lights"):
		if typeof(d.lights) != TYPE_BOOL:
			return _err("style.lights must be true or false.")
		st.lights = d.lights
	st.target = str(d.get("target", "2d"))
	if st.target not in TARGETS:
		return _err("style.target must be \"2d\" or \"3d\".")
	return {"ok": true, "style": st}

## The kind options for a target ("2d" or "3d").
static func kind_keys(kind: String, target := "2d") -> Array:
	return (KIND_KEYS_3D if target == "3d" else KIND_KEYS)[kind]

static func _effect(d: Variant, i: int, target := "2d") -> Dictionary:
	var at := "effects[%d]" % i
	if typeof(d) != TYPE_DICTIONARY:
		return _err("%s must be an object." % at)
	var kind := str(d.get("kind", ""))
	if kind not in KINDS:
		return _err("%s: kind must be one of %s." % [at, ", ".join(KINDS)])
	var allowed: Array = COMMON_KEYS + ["brightness"] + TUNE_KEYS[kind] + kind_keys(kind, target)
	for k in d.keys():
		if k not in allowed:
			var other := ""
			var swap := {"ground_px": "ground_m", "radius_px": "radius_m", "ground_m": "ground_px", "radius_m": "radius_px"}
			if swap.has(k) and swap[k] in allowed:
				return _err("%s: \"%s\" is for %s sets; this set's style.target is \"%s\", so use \"%s\"." % [at, k,
					"2D" if k.ends_with("_px") else "3D", target, swap[k]])
			var owners: Array = KINDS.filter(func(x): return k in KIND_KEYS[x] or k in TUNE_KEYS[x])
			if not owners.is_empty():
				other = " (\"%s\" is an option of %s effects)" % [k, ", ".join(owners)]
			return _err("%s: unknown key \"%s\" for a %s effect%s. Allowed: %s." % [at, k, kind, other, ", ".join(allowed)])
	var name := str(d.get("name", ""))
	var re := RegEx.create_from_string("^[a-z0-9][a-z0-9_-]{0,47}$")
	if re.search(name) == null:
		return _err("%s: name must be 1-48 lower-case letters, digits, _ or - (it becomes the file name)." % at)
	var e := {"name": name, "kind": kind}
	var st: Variant = d.get("strength", 2)
	if typeof(st) == TYPE_STRING and STRENGTHS.has(st):
		e.strength = STRENGTHS[st]
	elif (typeof(st) == TYPE_INT or typeof(st) == TYPE_FLOAT) and float(st) in [1.0, 2.0, 3.0]:
		e.strength = int(st)
	else:
		return _err("%s: strength must be 1, 2, 3 or \"light\", \"medium\", \"heavy\"." % at)
	var specs := value_specs(kind, target, e.strength)
	for sp in specs:
		var v: Variant = _num(d, sp[0], sp[1], sp[2], sp[3], at)
		if v is String:
			return _err(v)
		e[sp[0]] = v
	for k in ["candidates", "seed"]:
		if e[k] != floor(e[k]):
			return _err("%s.%s must be a whole number." % [at, k])
		e[k] = int(e[k])
	var pick: Variant = _num(d, "pick", 1.0, 1.0, float(e.candidates), at)
	if pick is String:
		return _err(pick + " (pick chooses one of the candidates)")
	if pick != floor(pick):
		return _err("%s.pick must be a whole number." % at)
	e.pick = int(pick)
	if kind == "explosion":
		var air: Variant = d.get("airborne", false)
		if typeof(air) != TYPE_BOOL:
			return _err("%s.airborne must be true or false." % at)
		e.airborne = air
		for gk in ["ground_px", "ground_m"]:
			if air and d.has(gk):
				return _err("%s: an airborne explosion has no %s." % [at, gk])
	if kind == "slash" and absf(e.swing_to_deg - e.swing_from_deg) < 30.0:
		return _err("%s: the swing must cover at least 30 degrees (swing_from_deg to swing_to_deg)." % at)
	return {"ok": true, "effect": e}

## The number options of an effect: [key, default, min, max] for its kind, target ("2d"/"3d") and strength (1-3).
## The one place these ranges live (the set-file check, the app and the MCP info all read them from here).
static func value_specs(kind: String, target := "2d", strength := 2) -> Array:
	var specs := [["size", 1.0, 0.25, 4.0], ["candidates", 3.0, 1.0, 4.0], ["seed", 0.0, 0.0, 999999.0],
		["brightness", 1.0, TUNE_RANGE[0], TUNE_RANGE[1]]]
	for tk in TUNE_KEYS[kind]:
		specs.append([tk, 1.0, TUNE_RANGE[0], TUNE_RANGE[1]])
	match kind:
		"hit", "guard", "muzzle", "dash":
			specs.append(["direction_deg", 0.0, -360.0, 360.0])
		"explosion":
			if target == "3d":
				specs.append(["ground_m", [0.43, 0.74, 1.15][strength - 1], 0.01, 12.0])
			else:
				specs.append(["ground_px", [36.0, 62.0, 96.0][strength - 1], 1.0, 1000.0])
		"slash":
			specs.append_array([["swing_from_deg", -143.0, -360.0, 360.0], ["swing_to_deg", -3.0, -360.0, 360.0]])
			if target == "3d":
				specs.append(["radius_m", 1.44, 0.24, 7.2])
			else:
				specs.append(["radius_px", 120.0, 20.0, 600.0])
	return specs

## Recipe options for one effect (what recipes.gd expects).
static func recipe_opts(e: Dictionary, variant: int) -> Dictionary:
	var o := {"size": e.size, "variant": variant, "seed": e.seed,
		"tune": {"brightness": e.get("brightness", 1.0), "spark": e.get("sparks", 1.0), "smoke": e.get("smoke", 1.0),
			"fire": e.get("fire", 1.0), "flash": e.get("flash", 1.0)}}
	match e.kind:
		"hit", "guard", "muzzle", "dash":
			o.dir = Vector2.from_angle(deg_to_rad(e.direction_deg))
		"explosion":
			o.ground_y = 0.0 if e.airborne else (e.ground_m / M_PER_PX if e.has("ground_m") else e.ground_px)
		"slash":
			o.a0 = deg_to_rad(e.swing_from_deg)
			o.a1 = deg_to_rad(e.swing_to_deg)
			o.radius = e.radius_m / M_PER_PX if e.has("radius_m") else e.radius_px
	return o

## The set file for a parsed set, every value written out (parse(to_dict(p)) gives p back).
static func to_dict(parsed: Dictionary) -> Dictionary:
	var st: Dictionary = parsed.style
	var style := {"preset": st.get("preset", "ember"), "name": st.name, "palette": st.palette.duplicate(),
		"brightness": st.hdr, "distortion": st.distortion, "size": st.get("size", 1.0), "lights": st.get("lights", true),
		"target": st.get("target", "2d")}
	var effects := []
	for e in parsed.effects:
		var d := {}
		for k in ["name", "kind", "strength", "size", "candidates", "pick", "seed", "brightness"]:
			d[k] = e[k]
		for k in TUNE_KEYS[e.kind] + kind_keys(e.kind, style.target):
			d[k] = e[k]
		if e.kind == "explosion" and e.airborne:
			d.erase("ground_px")
			d.erase("ground_m")
		effects.append(d)
	return {"style": style, "effects": effects}

static func _num(d: Dictionary, key: String, def: float, lo: float, hi: float, at: String) -> Variant:
	if not d.has(key):
		return def
	var v: Variant = d[key]
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return "%s.%s must be a number." % [at, key]
	if float(v) < lo or float(v) > hi:
		return "%s.%s must be between %s and %s (got %s)." % [at, key, lo, hi, v]
	return float(v)

static func _err(msg: String) -> Dictionary:
	return {"ok": false, "error": msg}
