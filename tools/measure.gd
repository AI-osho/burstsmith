extends SceneTree
## BurstSmith measuring (runs inside the target project; needs a window, Godot cannot draw headless).
##   godot --path <project> --resolution 64x64 --fixed-fps 60 --disable-vsync -s <app>/tools/measure.gd -- \
##       --manifest=res://<folder>/burstsmith.json --out=<abs dir> --app=<abs app dir> [--candidates] [--video] [--only=a,b]
##       [--background=<#RRGGBB | image path (absolute or res://)>]
## Plays each effect once in six views at the same time and saves frames for tools/analyze.py:
##   raw   HDR without glow, tone mapping or lights on grey, encoded (R = brightest channel / 32, G = brighter than
##         1.0, B = luminance); analyze.py compares B with the frame before the effect to find the effect's pixels
##   dark / bright / busy   the finished look (glow + Filmic) on three backgrounds
##   game                   the finished look on the game's own background (--background; an image is tiled at 1:1)
##   dist  only the distortion layers over a checkerboard
##   over  every drawn quad adds 1/64 red (overdraw = fragments shaded)
## and the GPU time of the dark view per frame. Writes <out>/measure.json.

const W := 960
const H := 600
const FLOOR := 500.0
const FPS := 60
const WARM := 12
const BASE := 24
const TAIL := 0.35
const SAMPLES := 8
const RAW_BG := 0.18
const DIST_LAYERS := ["Shock", "Haze", "Chroma"]

var manifest_path := ""
var out := ""
var app_dir := ""
var with_candidates := false
var with_video := false
var only: Array = []
var busy_tex: Texture2D
var game_bg: Variant = null
var background_arg := ""
var checker_tex: Texture2D

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--manifest="): manifest_path = a.substr(11)
		elif a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--app="): app_dir = a.substr(6)
		elif a == "--candidates": with_candidates = true
		elif a == "--video": with_video = true
		elif a.begins_with("--only="): only = Array(a.substr(7).split(",", false))
		elif a.begins_with("--background="): background_arg = a.substr(13)
	_run.call_deferred()

func _fail(msg: String) -> void:
	print("BURSTSMITH ", JSON.stringify({"ok": false, "error": msg}))
	quit(1)

func _run() -> void:
	var j := JSON.new()
	if not FileAccess.file_exists(manifest_path) or j.parse(FileAccess.get_file_as_string(manifest_path)) != OK \
			or typeof(j.data) != TYPE_DICTIONARY or j.data.get("generator") != "BurstSmith":
		_fail("Not a BurstSmith manifest: " + manifest_path)
		return
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		print("BURSTSMITH-WARN The project uses the Compatibility renderer: no HDR 2D, measurements show the flat look.")
	var m: Dictionary = j.data
	var env_path: String = str(m.get("folder", "")).path_join("_burstsmith/environment.tres")
	if ResourceLoader.exists(env_path):
		build_env = load(env_path)
	var img := Image.load_from_file(app_dir.path_join("stage/background.png")) if app_dir != "" else null
	if img == null:
		img = Image.create(W, H, false, Image.FORMAT_RGB8)
		img.fill(Color("#5a5048"))
	img.resize(W, H, Image.INTERPOLATE_BILINEAR)
	busy_tex = ImageTexture.create_from_image(img)
	var ch := Image.create(W, H, false, Image.FORMAT_RGB8)
	for y in H:
		for x in W:
			ch.set_pixel(x, y, Color(0.62, 0.62, 0.62) if ((x >> 4) + (y >> 4)) % 2 == 0 else Color(0.32, 0.32, 0.32))
	checker_tex = ImageTexture.create_from_image(ch)
	if background_arg != "":
		if background_arg.begins_with("#"):
			if not Color.html_is_valid(background_arg):
				_fail("--background: not a colour: " + background_arg)
				return
			game_bg = Color.html(background_arg)
		else:
			var path := ProjectSettings.globalize_path(background_arg) if background_arg.begins_with("res://") else background_arg
			var bimg := Image.load_from_file(path)
			if bimg == null:
				_fail("--background: cannot load the image " + background_arg)
				return
			game_bg = ImageTexture.create_from_image(bimg)
	DirAccess.make_dir_recursive_absolute(out)
	var items := []
	for e in m.effects:
		if not only.is_empty() and e.name not in only:
			continue
		var cands: Array = e.get("candidate_scenes", [])
		if with_candidates and cands.size() > 1:
			for i in cands.size():
				items.append({"name": "%s_c%d" % [e.name, i + 1], "effect": e.name, "candidate": i + 1,
					"picked": i + 1 == int(e.pick), "scene": cands[i], "e": e})
		else:
			items.append({"name": e.name, "effect": e.name, "candidate": int(e.pick), "picked": true, "scene": e.scene, "e": e})
	var results := []
	for it in items:
		var r: Dictionary = await _measure(it)
		if r.has("error"):
			_fail(r.error)
			return
		results.append(r)
		print("BURSTSMITH-PROGRESS ", it.name)
	var report := {"ok": true, "manifest": manifest_path, "palette": m.style.palette, "width": W, "height": H,
		"fps": FPS, "renderer": RenderingServer.get_current_rendering_method(), "items": results,
		"gpu": RenderingServer.get_video_adapter_name()}
	var f := FileAccess.open(out.path_join("measure.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	print("BURSTSMITH-MEASURED ", results.size())
	quit(0)

# ---------------------------------------------------------------- views

var build_env: Environment = null  # the build's environment.tres (glow levels follow style.size)

func _env(glow: bool) -> WorldEnvironment:
	var we := WorldEnvironment.new()
	if glow and build_env != null:
		we.environment = build_env
		return we
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	if glow:
		env.glow_enabled = true
		env.glow_intensity = 0.5
		env.glow_strength = 1.1
		env.glow_bloom = 0.0
		env.glow_hdr_threshold = 1.0
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
		var levels := [0.0, 0.45, 0.75, 0.5, 0.25, 0.0, 0.0]
		for i in 7:
			env.set_glow_level(i, levels[i])
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.tonemap_exposure = 1.05
		env.tonemap_white = 8.0
	else:
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	return we

func _view(hdr: bool, glow: bool, bg: Variant, out_shader: String, centre := Vector2(-1, -1)) -> Dictionary:
	var vp := SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.use_hdr_2d = hdr
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	if hdr:
		vp.add_child(_env(glow))
	if bg is Color:
		var cr := ColorRect.new()
		cr.color = bg
		cr.size = Vector2(W, H)
		cr.z_index = -1000
		vp.add_child(cr)
	elif bg is Texture2D:
		var tr := TextureRect.new()
		tr.texture = bg
		tr.size = Vector2(W, H)
		if bg != busy_tex and bg != checker_tex:
			# the game's background: tiled at 1:1 (the game's pixel scale) with one copy centred on the effect
			var ts: Vector2 = bg.get_size()
			var start := centre - ts / 2.0
			start -= ts * Vector2(ceil(start.x / ts.x), ceil(start.y / ts.y))
			tr.position = start
			tr.size = Vector2(W, H) - start + ts
			tr.stretch_mode = TextureRect.STRETCH_TILE
			tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.z_index = -1000
		vp.add_child(tr)
	var holder := Node2D.new()
	vp.add_child(holder)
	var read: SubViewport = vp
	if out_shader != "":
		read = SubViewport.new()
		read.size = Vector2i(W, H)
		read.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(read)
		var tr := TextureRect.new()
		tr.texture = vp.get_texture()
		tr.size = Vector2(W, H)
		var sm := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = out_shader
		sm.shader = sh
		tr.material = sm
		read.add_child(tr)
	return {"vp": vp, "read": read, "holder": holder}

const SRGB := """shader_type canvas_item;
vec3 to_srgb(vec3 c) { c = clamp(c, 0.0, 1.0); return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c)); }
void fragment() { COLOR = vec4(to_srgb(texture(TEXTURE, UV).rgb), 1.0); }"""

const ENCODE := """shader_type canvas_item;
void fragment() {
	vec3 c = texture(TEXTURE, UV).rgb;
	float m = max(c.r, max(c.g, c.b));
	float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
	COLOR = vec4(clamp(m / 32.0, 0.0, 1.0), step(1.0, m), clamp(lum, 0.0, 1.0), 1.0);
}"""

const OVERDRAW := """shader_type canvas_item;
render_mode blend_add, unshaded;
void fragment() { COLOR = vec4(1.0 / 64.0, 0.0, 0.0, 1.0); }"""

func _free_views(views: Dictionary) -> void:
	for k in views:
		views[k].vp.queue_free()
		if views[k].read != views[k].vp:
			views[k].read.queue_free()

func _origin(e: Dictionary) -> Vector2:
	match e.kind:
		"explosion":
			return Vector2(W / 2, 280) if e.get("airborne", false) else Vector2(W / 2, FLOOR - float(e.ground_px))
		"land", "dash", "heal", "levelup", "teleport", "slam":
			return Vector2(W / 2, FLOOR)
		"slash":
			return Vector2(W / 2 - 40, 330)
	return Vector2(W / 2, 300)

# ---------------------------------------------------------------- one effect

func _measure(it: Dictionary) -> Dictionary:
	var ps: PackedScene = load(it.scene)
	if ps == null:
		return {"error": "Cannot load %s (has Godot imported the build? run the editor or --import first)" % it.scene}
	var probe := ps.instantiate()
	var duration := float(probe.get("duration")) if probe.get("duration") != null else 1.0
	var particles := 0
	var layers := probe.get_child_count()
	for c in probe.get_children():
		if c is GPUParticles2D:
			particles += c.amount
		elif c.get("count") != null:
			particles += int(c.count)  # debris pieces, counted like the build does
	probe.free()
	var views := {
		"raw": _view(true, false, Color(RAW_BG, RAW_BG, RAW_BG), ENCODE),
		"dark": _view(true, true, Color("#151821"), SRGB),
		"bright": _view(true, true, Color("#d9d4c7"), SRGB),
		"busy": _view(true, true, busy_tex, SRGB),
		"dist": _view(true, false, checker_tex, SRGB),
		"over": _view(false, false, Color.BLACK, ""),
	}
	if game_bg != null:
		views["game"] = _view(true, true, game_bg, SRGB, _origin(it.e))
	var looks := ["dark", "bright", "busy"] + (["game"] if game_bg != null else [])
	var dir: String = out.path_join(it.name)
	for sub in views:
		DirAccess.make_dir_recursive_absolute(dir.path_join(sub))
	var fx_frames := int(ceil((duration + TAIL) * FPS))
	var samples := []
	for i in SAMPLES:
		samples.append(clampi(int(round(duration * 0.92 * i / float(SAMPLES - 1) * FPS)), 0, fx_frames - 1))
	var spawn := WARM + BASE
	var origin := _origin(it.e)
	var over_mat := ShaderMaterial.new()
	var osh := Shader.new()
	osh.code = OVERDRAW
	over_mat.shader = osh
	for f in spawn + fx_frames:
		if f == spawn:
			for k in views:
				var inst: Node2D = ps.instantiate()
				inst.position = origin
				if k == "raw":
					for c in inst.get_children():
						if c is Light2D:
							c.enabled = false
				elif k == "dist":
					for c in inst.get_children():
						if String(c.name) not in DIST_LAYERS:
							c.free()
				elif k == "over":
					for c in inst.get_children():
						if c is Light2D:
							c.enabled = false
						elif c is CanvasItem:
							c.material = over_mat
				views[k].holder.add_child(inst)
		await RenderingServer.frame_post_draw
		var rel := f - spawn
		if rel == -1:
			for k in ["raw", "dist"] + looks:
				_save(views[k].read, dir.path_join(k).path_join("ref.png"))
		if rel < 0:
			continue
		_save(views.raw.read, dir.path_join("raw/f_%04d.png" % rel))
		if with_video or rel in samples:
			_save(views.dark.read, dir.path_join("dark/f_%04d.png" % rel))
		if rel in samples:
			for k in looks:
				if k != "dark":
					_save(views[k].read, dir.path_join(k).path_join("f_%04d.png" % rel))
		if rel % 3 == 0 or rel in samples:
			_save(views.dist.read, dir.path_join("dist/f_%04d.png" % rel))
			_save(views.over.read, dir.path_join("over/f_%04d.png" % rel))
	_free_views(views)
	await process_frame
	var perf: Dictionary = await _perf(ps, origin, fx_frames, duration)
	var e: Dictionary = it.e
	return {"name": it.name, "effect": it.effect, "candidate": it.candidate, "picked": it.picked, "scene": it.scene,
		"kind": e.kind, "strength": e.strength, "duration": duration, "hitstop": e.get("hitstop", 0.0),
		"origin": [origin.x, origin.y], "frames": fx_frames, "samples": samples, "particles": particles,
		"layers": layers, "perf": perf, "looks": looks, "dir": dir}

## Cost: the finished look (HDR + glow) with PERF_COPIES copies of the effect and no read-backs. Frame time is wall
## clock (GPU timer queries return 0 on Metal), compared with the frames just before; also draw calls and the
## viewport's CPU time.
const PERF_COPIES := 32

func _perf(ps: PackedScene, origin: Vector2, fx_frames: int, duration: float) -> Dictionary:
	var v := _view(true, true, Color("#151821"), "")
	var rid: RID = v.vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var base := []
	var fx := []
	var draws := 0
	var cpu := []
	var last := Time.get_ticks_usec()
	var life := int(duration * FPS)
	for f in 60 + life:
		if f == 60:
			for i in PERF_COPIES:
				var inst: Node2D = ps.instantiate()
				inst.position = origin
				v.holder.add_child(inst)
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		if f >= 20 and f < 60:
			base.append(ms)
		elif f > 60:
			fx.append(ms)
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
			draws = maxi(draws, RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,
				RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
	v.vp.queue_free()
	await process_frame
	base.sort()
	fx.sort()
	cpu.sort()
	var med := func(a: Array) -> float: return a[a.size() / 2] if a.size() > 0 else 0.0
	var p90 := func(a: Array) -> float: return a[int(a.size() * 0.9)] if a.size() > 0 else 0.0
	return {"copies": PERF_COPIES, "frame_ms_base": med.call(base), "frame_ms_median": med.call(fx),
		"frame_ms_p90": p90.call(fx), "draw_calls_peak": draws / PERF_COPIES,
		"cpu_ms_median": med.call(cpu)}

func _save(vp: SubViewport, path: String) -> void:
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_png(path)
