extends RefCounted
## Writes a checked set into a folder of a Godot project: one scene per effect (the picked candidate), the
## candidates, the shared shaders/scripts/textures, a recommended Environment, a preview scene, README.md and
## burstsmith.json (the manifest). Scenes need no addon.
##
## Rebuilding: the folder must be empty or hold a previous BurstSmith build (burstsmith.json). Files listed in the
## old manifest are replaced or removed; anything else in the folder is left alone. A replaced scene keeps its uid,
## so references to it from the game stay valid.

const Recipes := preload("res://fx/lib/recipes.gd")
const FxSet := preload("res://fx/lib/fx_set.gd")

const GENERATOR := "BurstSmith"
const VERSION := "1.0.0"
const MANIFEST := "burstsmith.json"
const SHARED := "_burstsmith"
const CANDIDATES := "_candidates"
## Files copied from this app into <folder>/_burstsmith/ (source res:// path -> path under _burstsmith/).
const ASSET_DIRS := {"res://fx/shaders/": "shaders/", "res://fx/shaders3d/": "shaders3d/", "res://fx/runtime/": "runtime/",
	"res://fx/textures/": "textures/", "res://fx/textures/painted/": "textures/painted/"}
const ASSET_EXT := ["gdshader", "gdshaderinc", "gd", "png"]

## options: include_candidates (default true): also write _candidates/<name>_c<k>.tscn for every candidate.
static func save_set(parsed: Dictionary, out_dir: String, res_dir: String, options := {}) -> Dictionary:
	var with_candidates: bool = options.get("include_candidates", true)
	out_dir = out_dir.simplify_path()
	res_dir = res_dir.trim_suffix("/")
	var old := _old_manifest(out_dir)
	if not old.ok:
		return old
	DirAccess.make_dir_recursive_absolute(out_dir)
	var written: Array[String] = []
	# 1. shared assets
	for src_dir in ASSET_DIRS:
		var dst_dir: String = out_dir.path_join(SHARED).path_join(ASSET_DIRS[src_dir])
		DirAccess.make_dir_recursive_absolute(dst_dir)
		for f in DirAccess.get_files_at(src_dir):
			if f.get_extension() not in ASSET_EXT:
				continue
			var bytes := FileAccess.get_file_as_bytes(src_dir + f)
			if not _write_bytes(dst_dir.path_join(f), bytes):
				return _err("Could not write " + dst_dir.path_join(f))
			written.append(SHARED.path_join(ASSET_DIRS[src_dir]).path_join(f))
			# textures are drawn much smaller than their size: they need mipmaps. Write the import settings for a
			# new texture; in Godot's own .import file only switch mipmaps on (Godot re-imports on the change).
			if f.get_extension() == "png":
				var imp := dst_dir.path_join(f) + ".import"
				if not FileAccess.file_exists(imp):
					_write_text(imp, MIPMAP_IMPORT)
				else:
					var it := FileAccess.get_file_as_string(imp)
					if "mipmaps/generate=false" in it:
						_write_text(imp, it.replace("mipmaps/generate=false", "mipmaps/generate=true"))
	# 2. environments: Filmic (richer highlights) and keep_colors (Linear: the game's own colours stay exact).
	#    3D: one environment (sky, ambient light, glow, Filmic) for the preview; games copy its glow settings.
	var is_3d: bool = parsed.style.get("target", "2d") == "3d"
	for env_name in (["environment.tres"] if is_3d else ENVIRONMENTS):
		var env_rel := SHARED.path_join(env_name)
		var env := recommended_environment_3d() if is_3d else recommended_environment(float(parsed.style.get("size", 1.0)),
			env_name == "environment_keep_colors.tres")
		if ResourceSaver.save(env, out_dir.path_join(env_rel)) != OK:
			return _err("Could not write the environment.")
		written.append(env_rel)
	# 3. effects and candidates
	var effects_out := []
	for e in parsed.effects:
		var cands: Array[String] = []
		var picked_info := {}
		for c in range(1, int(e.candidates) + 1):
			if not with_candidates and c != e.pick:
				continue
			var root: Node = Recipes.build(e.kind, e.strength, parsed.style, FxSet.recipe_opts(e, c - 1))
			if root == null:
				return _err("Could not build " + e.name)
			root.name = _node_name(e.name)
			var info := {"duration": root.duration, "hitstop": root.hitstop, "impact_time": root.impact_time,
				"layers": root.get_child_count(), "particles": _particle_total(root),
				"shake": root.shakes.map(func(sh): return {("m" if is_3d else "px"): sh.amplitude, "s": sh.duration})}
			var rels: Array[String] = []
			if e.candidates > 1 and with_candidates:
				rels.append(CANDIDATES.path_join("%s_c%d.tscn" % [e.name, c]))
			if c == e.pick:
				rels.append(e.name + ".tscn")
				picked_info = info
			for rel in rels:
				var r := _save_scene(root, out_dir, rel, res_dir)
				if not r.ok:
					root.free()
					return r
				written.append(rel)
				if rel.begins_with(CANDIDATES):
					cands.append(res_dir.path_join(rel))
			root.free()
		var item: Dictionary = e.duplicate()
		item.merge(picked_info)
		item.scene = res_dir.path_join(e.name + ".tscn")
		item.candidate_scenes = cands
		effects_out.append(item)
	# 4. the set file this build came from (open it in the app or rebuild it with the command line)
	if not _write_text(out_dir.path_join(SET_FILE), JSON.stringify(FxSet.to_dict(parsed), "  ")):
		return _err("Could not write " + SET_FILE)
	written.append(SET_FILE)
	# 5. preview scene and README
	var pv := _write_text(out_dir.path_join("preview.tscn"), _preview_scene_3d(effects_out, res_dir) if is_3d
		else _preview_scene(effects_out, res_dir))
	if not pv:
		return _err("Could not write preview.tscn")
	written.append("preview.tscn")
	if not _write_text(out_dir.path_join("README.md"), _readme_3d(parsed, effects_out, res_dir) if is_3d
		else _readme(parsed, effects_out, res_dir)):
		return _err("Could not write README.md")
	written.append("README.md")
	# 6. remove files of the previous build that this build did not write
	var removed: Array[String] = []
	for rel in old.files:
		if rel in written:
			continue
		var p := out_dir.path_join(rel)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
			for side in [".import", ".uid"]:
				if FileAccess.file_exists(p + side):
					DirAccess.remove_absolute(p + side)
			removed.append(rel)
	# 7. manifest
	var manifest := {"generator": GENERATOR, "version": VERSION, "folder": res_dir, "style": _style_out(parsed.style),
		"effects": effects_out, "preview": res_dir.path_join("preview.tscn"), "files": written}
	if not _write_text(out_dir.path_join(MANIFEST), JSON.stringify(manifest, "  ")):
		return _err("Could not write the manifest.")
	return {"ok": true, "folder": res_dir, "effects": effects_out.map(func(x): return {"name": x.name,
		"scene": x.scene, "candidates": x.candidate_scenes.size(), "pick": x.pick, "duration": snappedf(x.duration, 0.001),
		"hitstop": x.hitstop, "shake": x.shake, "layers": x.layers, "particles": x.particles}),
		"preview": manifest.preview, "manifest": res_dir.path_join(MANIFEST), "files_written": written.size(),
		"files_removed": removed, "next": "Let Godot import the new files (open the editor, or run godot --headless --path <project> --import) before using or measuring the scenes."}

static func _old_manifest(out_dir: String) -> Dictionary:
	if not DirAccess.dir_exists_absolute(out_dir):
		return {"ok": true, "files": []}
	var entries := Array(DirAccess.get_files_at(out_dir)) + Array(DirAccess.get_directories_at(out_dir))
	if entries.is_empty():
		return {"ok": true, "files": []}
	var mp := out_dir.path_join(MANIFEST)
	if not FileAccess.file_exists(mp):
		return _err("The output folder is not empty and holds no %s, so it is not a BurstSmith build: %s. Use an empty or new folder." % [MANIFEST, out_dir])
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(mp)) != OK or typeof(j.data) != TYPE_DICTIONARY or j.data.get("generator") != GENERATOR:
		return _err("%s in %s is not a BurstSmith manifest." % [MANIFEST, out_dir])
	var files: Array = j.data.get("files", [])
	for f in files:
		if typeof(f) != TYPE_STRING or ".." in f or f.is_absolute_path() or f.begins_with("/"):
			return _err("%s lists an unsafe path: %s" % [MANIFEST, f])
	return {"ok": true, "files": files}

## Packs the effect, saves it, then rewrites resource paths from this app's res://fx/ to <folder>/_burstsmith/,
## drops this app's resource uids and keeps the scene uid of a previous build.
static func _save_scene(root: Node, out_dir: String, rel: String, res_dir: String) -> Dictionary:
	for n in root.find_children("*", "", true, false):
		n.owner = root
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err != OK:
		return _err("Could not pack %s (error %d)." % [rel, err])
	var path := out_dir.path_join(rel)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var old_uid := ""
	if FileAccess.file_exists(path):
		var m := RegEx.create_from_string("^\\[gd_scene[^\\]]*uid=\"(uid://[a-z0-9]+)\"").search(FileAccess.get_file_as_string(path))
		if m:
			old_uid = m.get_string(1)
	var tmp := path + ".tmp.tscn"
	err = ResourceSaver.save(packed, tmp)
	if err != OK:
		return _err("Could not save %s (error %d)." % [rel, err])
	var text := FileAccess.get_file_as_string(tmp)
	DirAccess.remove_absolute(tmp)
	var shared := res_dir.path_join(SHARED) + "/"
	var lines := text.split("\n")
	for i in lines.size():
		var l := lines[i]
		if l.begins_with("[ext_resource"):
			l = RegEx.create_from_string(" uid=\"uid://[a-z0-9]+\"").sub(l, "", true)
			var pm := RegEx.create_from_string("path=\"([^\"]+)\"").search(l)
			if pm == null:
				return _err("Unexpected resource line in %s: %s" % [rel, l])
			var src := pm.get_string(1)
			var dst := ""
			for prefix in ["res://fx/textures/painted/", "res://fx/textures/", "res://fx/shaders/", "res://fx/shaders3d/", "res://fx/runtime/"]:
				if src.begins_with(prefix):
					dst = shared + String(ASSET_DIRS[prefix]) + src.substr(prefix.length())
					break
			if dst == "":
				return _err("Unexpected resource path in %s: %s" % [rel, src])
			l = l.replace("path=\"" + src + "\"", "path=\"" + dst + "\"")
		elif l.begins_with("[gd_scene"):
			# keep the uid of the scene this replaces, so the game's references stay valid; new scenes get a new one
			var uid := old_uid if old_uid != "" else ResourceUID.id_to_text(ResourceUID.create_id())
			l = RegEx.create_from_string(" uid=\"uid://[a-z0-9]+\"").sub(l, "", true)
			l = l.trim_suffix("]") + " uid=\"%s\"]" % uid
		lines[i] = l
	if not _write_text(path, "\n".join(lines)):
		return _err("Could not write " + path)
	return {"ok": true}

const ENVIRONMENTS := ["environment.tres", "environment_keep_colors.tres"]
const SET_FILE := "burstsmith_set.json"
const MIPMAP_IMPORT := "[remap]\n\nimporter=\"texture\"\ntype=\"CompressedTexture2D\"\n\n[params]\n\nmipmaps/generate=true\n"

## Glow blur works in screen pixels, so small effects (pixel-art games) use finer glow levels and big ones coarser:
## the glow keeps its size relative to the effect.
static func recommended_environment(size := 1.0, keep_colors := false) -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_strength = 1.1
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	var levels := [0.0, 0.45, 0.75, 0.5, 0.25, 0.0, 0.0]
	var shift := clampi(roundi(-log(maxf(size, 0.01)) / log(2.0)), -2, 2)
	for i in 7:
		var j := i + shift
		env.set_glow_level(i, levels[j] if j >= 0 and j < 7 else 0.0)
	if keep_colors:
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	else:
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.tonemap_exposure = 1.05
		env.tonemap_white = 8.0
	return env

## 3D: glow and Filmic tone mapping as in 2D, plus a dusk sky and its ambient light for the preview scene.
static func recommended_environment_3d() -> Environment:
	var env := recommended_environment(1.0, false)
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("#0b1020")
	sm.sky_horizon_color = Color("#283044")
	sm.ground_horizon_color = Color("#1a1d26")
	sm.ground_bottom_color = Color("#07080b")
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	return env

## Height above the floor of each effect's origin in the 3D preview.
static func _origin_height(e: Dictionary) -> float:
	match str(Recipes.ANCHOR.get(e.kind, "centre")):
		"contact": return 1.2
		"blast": return 2.5 if e.get("airborne", false) else float(e.get("ground_m", 0.74))
		"floor": return 0.0
		"pivot": return 1.35
	return 1.0

static func _preview_scene_3d(effects: Array, res_dir: String) -> String:
	var t := "[gd_scene format=3]\n\n"
	t += "[ext_resource type=\"Script\" path=\"%s\" id=\"1_script\"]\n" % res_dir.path_join(SHARED).path_join("runtime/preview_3d.gd")
	t += "[ext_resource type=\"Environment\" path=\"%s\" id=\"2_env\"]\n" % res_dir.path_join(SHARED).path_join("environment.tres")
	var ids := []
	for i in effects.size():
		var id := "fx_%d" % i
		ids.append("ExtResource(\"%s\")" % id)
		t += "[ext_resource type=\"PackedScene\" path=\"%s\" id=\"%s\"]\n" % [effects[i].scene, id]
	t += "\n[node name=\"BurstSmithPreview\" type=\"Node3D\"]\nscript = ExtResource(\"1_script\")\n"
	t += "effects = [%s]\n" % ", ".join(ids)
	t += "names = PackedStringArray(%s)\n" % ", ".join(effects.map(func(e): return "\"%s\"" % e.name))
	t += "kinds = PackedStringArray(%s)\n" % ", ".join(effects.map(func(e): return "\"%s\"" % e.kind))
	t += "heights = PackedFloat32Array(%s)\n" % ", ".join(effects.map(func(e): return "%.3f" % _origin_height(e)))
	t += "\n[node name=\"WorldEnvironment\" type=\"WorldEnvironment\" parent=\".\"]\nenvironment = ExtResource(\"2_env\")\n"
	return t

static func _preview_scene(effects: Array, res_dir: String) -> String:
	var t := "[gd_scene format=3]\n\n"
	t += "[ext_resource type=\"Script\" path=\"%s\" id=\"1_script\"]\n" % res_dir.path_join(SHARED).path_join("runtime/preview.gd")
	t += "[ext_resource type=\"Environment\" path=\"%s\" id=\"2_env\"]\n" % res_dir.path_join(SHARED).path_join("environment.tres")
	var ids := []
	for i in effects.size():
		var id := "fx_%d" % i
		ids.append("ExtResource(\"%s\")" % id)
		t += "[ext_resource type=\"PackedScene\" path=\"%s\" id=\"%s\"]\n" % [effects[i].scene, id]
	t += "\n[node name=\"BurstSmithPreview\" type=\"Node2D\"]\nscript = ExtResource(\"1_script\")\n"
	t += "effects = [%s]\n" % ", ".join(ids)
	t += "names = PackedStringArray(%s)\n" % ", ".join(effects.map(func(e): return "\"%s\"" % e.name))
	t += "kinds = PackedStringArray(%s)\n" % ", ".join(effects.map(func(e): return "\"%s\"" % e.kind))
	t += "\n[node name=\"WorldEnvironment\" type=\"WorldEnvironment\" parent=\".\"]\nenvironment = ExtResource(\"2_env\")\n"
	return t

## The effect the README's code example uses: the first hit (or guard, explosion), else the first effect.
static func _example(effects: Array, res_dir: String) -> Dictionary:
	var e: Dictionary = {}
	for k in ["hit", "guard", "explosion"]:
		for x in effects:
			if e.is_empty() and str(x.get("kind", "")) == k:
				e = x
	if e.is_empty() and effects.size() > 0:
		e = effects[0]
	var name := str(e.get("name", "hit")).replace("-", "_")
	var origin := str(preload("res://fx/lib/kinds_info.gd").ORIGINS.get(str(e.get("kind", "")), ""))
	return {"const": ("FX_" + name).to_upper(), "fn": name, "scene": str(e.get("scene", res_dir.path_join("hit.tscn"))),
		"origin": "origin: " + origin if origin != "" else "where the effect happens"}

static func _readme(parsed: Dictionary, effects: Array, res_dir: String) -> String:
	var t := "# BurstSmith effects\n\nGenerated by BurstSmith %s. Style: %s. Rebuilding replaces the files listed in `burstsmith.json`; copy a scene before editing it by hand.\n\n" % [VERSION, parsed.style.name]
	t += "## Project settings these effects need\n\n"
	t += "- Renderer: Forward+ or Mobile (Compatibility has no HDR 2D, so effects look flat).\n"
	t += "- `rendering/viewport/hdr_2d = true` (Project Settings > Rendering > Viewport > HDR 2D).\n"
	t += "- A `WorldEnvironment` in the main scene using `%s` (glow + Filmic tone mapping: richer highlights, but it shifts the game's own colours) or `%s` (glow, colours unchanged; best for pixel art and fixed palettes), or your own with glow enabled.\n" % [res_dir.path_join(SHARED).path_join("environment.tres"), res_dir.path_join(SHARED).path_join("environment_keep_colors.tres")]
	t += "- HDR 2D blends in linear light: half-transparent overlays (fades, dimming panels) look lighter than before; raise their alpha. Screenshots from `get_texture().get_image()` are linear: call `linear_to_srgb()` before saving.\n\n"
	t += "Open `%s` and run it (F6) to see every effect; Left/Right switch, Space replays, click plays at the mouse.\n\n" % res_dir.path_join("preview.tscn")
	t += "## Effects\n\n| Scene | Kind | Strength | Lasts (s) | Hit stop (s) | Shake (px, s) |\n|---|---|---|---|---|---|\n"
	for e in effects:
		var sh: String = ", ".join(e.get("shake", []).map(func(x): return "%.1f, %.2f" % [x.px, x.s]))
		t += "| `%s` | %s | %d | %.2f | %.3f | %s |\n" % [e.scene, e.kind, e.strength, e.duration, e.hitstop, sh if sh != "" else "-"]
	var ex := _example(effects, res_dir)
	t += "\n## Using an effect\n\n```gdscript\nconst %s := preload(\"%s\")\n\nfunc play_%s(pos: Vector2) -> void:\n\tvar fx := %s.instantiate()\n\tfx.position = pos                            # %s\n\tfx.shake_requested.connect(_on_shake)        # (amplitude_px, duration_s): shake your camera\n\tfx.hitstop_requested.connect(_on_hitstop)    # (duration_s): freeze attacker and target, keep the effect playing\n\tadd_child(fx)                                # plays at once; emits impact and finished, then frees itself\n```\n\nEvery effect is used the same way: preload its scene, put its origin where the Origins list below says, add it.\n\n" % [ex.const, ex.scene, ex.fn, ex.const, ex.origin]
	t += "Origins: hit/guard = contact point (the blow travels along `direction_deg`), explosion = blast centre (the floor is `ground_px` below), pickup = item centre, land = between the feet on the floor, slash = the swing pivot (shoulder), defeat = the body's centre, muzzle = the muzzle (the shot goes along `direction_deg`), dash = between the feet on the floor (the character moves along `direction_deg`; -90 = a jump), heal/levelup/teleport = between the feet on the floor, charge = where the power gathers, slam = the impact point on the floor.\n"
	return t

static func _readme_3d(parsed: Dictionary, effects: Array, res_dir: String) -> String:
	var t := "# BurstSmith effects (3D)\n\nGenerated by BurstSmith %s. Style: %s. Rebuilding replaces the files listed in `burstsmith.json`; copy a scene before editing it by hand.\n\n" % [VERSION, parsed.style.name]
	t += "## Project settings these effects need\n\n"
	t += "- Renderer: Forward+ or Mobile (the effects read the depth and screen textures; Compatibility is not supported).\n"
	t += "- Glow in your `WorldEnvironment`: copy the Glow section of `%s` (intensity 0.5, strength 1.1, HDR threshold 1.0, additive, levels 2-5), or use that environment as it is. Without glow the effects lose their bloom.\n" % res_dir.path_join(SHARED).path_join("environment.tres")
	t += "- Scale: a character is about %.1f m tall for these effects (style size %.2f x 1.8 m).\n\n" % [1.8 * float(parsed.style.get("size", 1.0)), float(parsed.style.get("size", 1.0))]
	t += "Open `%s` and run it (F6) to see every effect; Left/Right switch, Space replays, click the floor plays there, right-drag orbits.\n\n" % res_dir.path_join("preview.tscn")
	t += "## Effects\n\n| Scene | Kind | Strength | Lasts (s) | Hit stop (s) | Shake (m, s) |\n|---|---|---|---|---|---|\n"
	for e in effects:
		var sh: String = ", ".join(e.get("shake", []).map(func(x): return "%.3f, %.2f" % [x.m, x.s]))
		t += "| `%s` | %s | %d | %.2f | %.3f | %s |\n" % [e.scene, e.kind, e.strength, e.duration, e.hitstop, sh if sh != "" else "-"]
	var ex := _example(effects, res_dir)
	t += "\n## Using an effect\n\n```gdscript\nconst %s := preload(\"%s\")\n\nfunc play_%s(pos: Vector3, facing: Vector3) -> void:\n\tvar fx := %s.instantiate()\n\tadd_child(fx)\n\tfx.global_position = pos                     # %s\n\t# local +X is the way the blow travels, +Y is up: turn the effect to face along `facing` (horizontal)\n\tfx.global_basis = Basis(facing.normalized(), Vector3.UP, facing.normalized().cross(Vector3.UP))\n\tfx.shake_requested.connect(_on_shake)        # (amplitude_m, duration_s): shake your camera\n\tfx.hitstop_requested.connect(_on_hitstop)    # (duration_s): freeze attacker and target, keep the effect playing\n```\n\nThe effect plays as soon as it enters the tree, emits `impact` and `finished`, then frees itself.\n\n" % [ex.const, ex.scene, ex.fn, ex.const, ex.origin]
	t += "Origins: hit/guard = contact point (the blow travels along `direction_deg` in the effect's XY plane: 0 = +X, 90 = down, -90 = up), explosion = blast centre (the floor is `ground_m` below), pickup = item centre, land = between the feet on the floor, slash = the swing pivot (shoulder); the swing runs in the XY plane with the same angles. defeat = the body's centre, muzzle = the muzzle (the shot goes along `direction_deg`), dash = between the feet on the floor (moving along `direction_deg`; -90 = a jump), heal/levelup/teleport = between the feet on the floor, charge = where the power gathers, slam = the impact point on the floor.\n"
	return t

static func _style_out(st: Dictionary) -> Dictionary:
	return {"name": st.name, "palette": st.palette, "brightness": st.hdr, "distortion": st.distortion, "size": st.get("size", 1.0),
		"target": st.get("target", "2d")}

static func _node_name(name: String) -> String:
	var parts := name.replace("-", "_").split("_", false)
	return "".join(Array(parts).map(func(p: String): return p.capitalize().replace(" ", "")))

static func _particle_total(root: Node) -> int:
	var n := 0
	for c in root.get_children():
		if c is GPUParticles2D or c is GPUParticles3D:
			n += c.amount
		elif c.get("count") != null:
			n += int(c.count)
	return n

static func _write_text(path: String, text: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return true

static func _write_bytes(path: String, bytes: PackedByteArray) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(bytes)
	f.close()
	return true

static func _err(msg: String) -> Dictionary:
	return {"ok": false, "error": msg}
