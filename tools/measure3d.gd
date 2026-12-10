extends SceneTree
## BurstSmith 3D measuring (runs inside the target project; needs a window, Godot cannot draw headless).
##   godot --path <project> --resolution 64x64 --fixed-fps 60 --disable-vsync -s <app>/tools/measure3d.gd -- \
##       --manifest=res://<folder>/burstsmith.json --out=<abs dir> [--candidates] [--video] [--only=a,b]
## Plays every scene of a 3D build in a small arena (stone floor, pillars, a 1.8 m mannequin) at night and in
## daylight, from a camera in front and a little above, and saves frames at fixed moments of the effect's life
## (<scene>__<light>__<i>.png) plus, with --video, every frame (<scene>__video/f00001.jpg). It also times 8 copies
## playing at once against an empty frame. Writes <out>/measure3d.json for tools/analyze3d.py.

const FPS := 60
const W := 960
const H := 540
const TIMES := [0.03, 0.08, 0.16, 0.3, 0.5, 0.75]
const LIGHTS := ["night", "day"]
const COPIES := 8

var manifest_path := ""
var out := ""
var with_candidates := false
var with_video := false
var only: Array = []

var vp: SubViewport
var world: Node3D
var cam: Camera3D
var sun: DirectionalLight3D
var sky_mat: ProceduralSkyMaterial
var env: Environment
var floor_mat: StandardMaterial3D
var man: Node3D
var holder: Node3D

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--manifest="): manifest_path = a.substr(11)
		elif a.begins_with("--out="): out = a.substr(6)
		elif a == "--candidates": with_candidates = true
		elif a == "--video": with_video = true
		elif a.begins_with("--only="): only = Array(a.substr(7).split(","))
	_run.call_deferred()

func _fail(msg: String) -> void:
	print("BURSTSMITH ", JSON.stringify({"ok": false, "error": msg}))
	quit(1)

func _build() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	world = Node3D.new()
	vp.add_child(world)
	env = Environment.new()
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_strength = 1.1
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	for i in 7:
		env.set_glow_level(i, [0.0, 0.45, 0.75, 0.5, 0.25, 0.0, 0.0][i])
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.tonemap_white = 8.0
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	floor_mat = StandardMaterial3D.new()
	floor_mat.roughness = 0.95
	_mesh(plane, floor_mat, Vector3.ZERO)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("#6e675f")
	stone.roughness = 0.9
	var pillar := BoxMesh.new()
	pillar.size = Vector3(0.7, 4.0, 0.7)
	for x in [-4.0, -1.5, 1.5, 4.0]:
		_mesh(pillar, stone, Vector3(x, 2.0, -4.0))
	var wall := BoxMesh.new()
	wall.size = Vector3(16, 3.0, 0.4)
	_mesh(wall, stone, Vector3(0, 1.5, -5.0))
	man = Node3D.new()
	world.add_child(man)
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color("#8f8a84")
	var body := CapsuleMesh.new()
	body.radius = 0.25
	body.height = 1.45
	var head := SphereMesh.new()
	head.radius = 0.15
	head.height = 0.3
	for part in [[body, 0.73], [head, 1.62]]:
		var mi := MeshInstance3D.new()
		mi.mesh = part[0]
		mi.material_override = skin
		mi.position.y = part[1]
		man.add_child(mi)
	holder = Node3D.new()
	world.add_child(holder)
	cam = Camera3D.new()
	cam.fov = 50.0
	world.add_child(cam)
	cam.current = true

func _mesh(mesh: Mesh, mat: Material, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	world.add_child(mi)

func _light(mode: String) -> void:
	var day := mode == "day"
	sky_mat.sky_top_color = Color("#5d8fd6") if day else Color("#0b1020")
	sky_mat.sky_horizon_color = Color("#c9d6e3") if day else Color("#1d2433")
	sky_mat.ground_horizon_color = Color("#8a8f94") if day else Color("#151820")
	sky_mat.ground_bottom_color = Color("#3a3d40") if day else Color("#07080b")
	env.ambient_light_energy = 1.0 if day else 0.6
	sun.light_energy = 1.3 if day else 0.3
	sun.light_color = Color("#fff1dc") if day else Color("#8fa6ff")
	floor_mat.albedo_color = Color("#6f6a63") if day else Color("#45423f")

## Origin height above the floor and where the mannequin stands, per kind.
func _place(e: Dictionary) -> Dictionary:
	var h := 1.2
	var m := Vector3(0.5, 0, -0.4)
	match str(e.kind):
		"explosion":
			h = 2.5 if e.get("airborne", false) else float(e.get("ground_m", 0.74))
			m = Vector3(1.8, 0, -1.0)
		"pickup", "defeat", "charge":
			h = 1.0
			m = Vector3(-1.2, 0, -0.6)
		"land", "dash", "heal", "levelup":
			h = 0.0
			m = Vector3(0, 0, -0.1)
		"teleport":
			h = 0.0
			m = Vector3(-1.2, 0, -0.6)
		"slam":
			h = 0.0
			m = Vector3(-0.7, 0, -0.3)
		"muzzle":
			h = 1.2
			m = Vector3(-0.4, 0, -0.3)
		"slash":
			h = 1.35
			m = Vector3(0, 0, -0.25)
	var reach := {"hit": 1.4, "guard": 1.2, "explosion": 1.9 * [0.7, 1.0, 1.4][int(e.strength) - 1], "pickup": 0.9,
		"land": 1.1, "slash": 1.7, "defeat": 1.3, "muzzle": 1.4, "dash": 1.6, "heal": 1.4, "levelup": 2.0, "charge": 1.0,
		"teleport": 2.0, "slam": 1.9}
	return {"height": h, "man": m, "reach": float(reach.get(str(e.kind), 1.6))}

func _frame_camera(pl: Dictionary) -> void:
	var target := Vector3(0, float(pl.height) * 0.5 + 0.5, 0)
	var dist: float = float(pl.reach) / tan(deg_to_rad(cam.fov * 0.5)) * 1.1 + 1.0
	cam.look_at_from_position(target + Vector3(-0.32, 0.36, 1.0).normalized() * dist, target)

func _snap(path: String) -> void:
	var img := vp.get_texture().get_image()
	if path.ends_with(".jpg"):
		img.save_jpg(path, 0.88)
	else:
		img.save_png(path)

func _play_one(scene: PackedScene, pl: Dictionary, prefix: String, light: String, video: bool) -> Dictionary:
	_light(light)
	man.position = pl.man
	_frame_camera(pl)
	for i in 3:
		await process_frame
	var fx: Node3D = scene.instantiate()
	fx.free_when_finished = false
	fx.position = Vector3(0, pl.height, 0)
	holder.add_child(fx)
	var dur: float = fx.duration
	var shots: Array = TIMES.map(func(f): return f * dur)
	var taken := 0
	var n := 0
	var vdir := out.path_join(prefix + "__video")
	if video:
		DirAccess.make_dir_recursive_absolute(vdir)
	while fx.elapsed < dur:
		await process_frame
		if video:
			n += 1
			await RenderingServer.frame_post_draw
			_snap(vdir.path_join("f%05d.jpg" % n))
		elif taken < shots.size() and fx.elapsed >= shots[taken]:
			await RenderingServer.frame_post_draw
			_snap(out.path_join("%s__%s__%d.png" % [prefix, light, taken]))
			taken += 1
	fx.queue_free()
	await process_frame
	return {"duration": dur, "frames": n}

func _time_copies(scene: PackedScene, pl: Dictionary) -> Dictionary:
	_light("night")
	man.position = pl.man
	_frame_camera(pl)
	var base := []
	for i in 40:
		var t0 := Time.get_ticks_usec()
		await process_frame
		base.append((Time.get_ticks_usec() - t0) / 1000.0)
	var copies := []
	for k in COPIES:
		var fx: Node3D = scene.instantiate()
		fx.free_when_finished = false
		fx.position = Vector3((k % 4 - 1.5) * 0.4, pl.height, (k / 4) * -0.5)
		holder.add_child(fx)
		copies.append(fx)
	var dur: float = copies[0].duration
	var times := []
	var t := 0.0
	while t < dur:
		var t0 := Time.get_ticks_usec()
		await process_frame
		times.append((Time.get_ticks_usec() - t0) / 1000.0)
		t = copies[0].elapsed
	for c in copies:
		c.queue_free()
	await process_frame
	base.sort()
	times.sort()
	var b: float = base[base.size() / 2]
	return {"base_ms": b, "median_ms": times[times.size() / 2], "p90_ms": times[int(times.size() * 0.9)],
		"per_copy_median_ms": maxf(0.0, (times[times.size() / 2] - b) / COPIES),
		"per_copy_p90_ms": maxf(0.0, (times[int(times.size() * 0.9)] - b) / COPIES)}

func _run() -> void:
	var text := FileAccess.get_file_as_string(manifest_path)
	var man_data: Variant = JSON.parse_string(text)
	if typeof(man_data) != TYPE_DICTIONARY:
		_fail("Cannot read the manifest " + manifest_path)
		return
	if str(man_data.get("style", {}).get("target", "2d")) != "3d":
		_fail("This build is 2D; use tools/measure.gd.")
		return
	DirAccess.make_dir_recursive_absolute(out)
	_build()
	for i in 10:
		await process_frame
	var items := []
	for e in man_data.effects:
		if not only.is_empty() and str(e.name) not in only:
			continue
		var pl := _place(e)
		var scenes := [[str(e.name), str(e.scene), int(e.pick)]]
		if with_candidates:
			var cs: Array = e.get("candidate_scenes", [])
			scenes = []
			if cs.is_empty():
				scenes.append([str(e.name), str(e.scene), int(e.pick)])
			for k in cs.size():
				scenes.append(["%s_c%d" % [e.name, k + 1], str(cs[k]), k + 1])
		for sc in scenes:
			var ps: PackedScene = load(sc[1])
			if ps == null:
				_fail("Cannot load %s (let Godot import the build first)." % sc[1])
				return
			var info := {}
			for light in LIGHTS:
				info = await _play_one(ps, pl, sc[0], light, false)
			if with_video:
				await _play_one(ps, pl, sc[0], "night", true)
			var perf := await _time_copies(ps, pl)
			items.append({"name": sc[0], "effect": e.name, "candidate": sc[2], "picked": sc[2] == int(e.pick),
				"kind": e.kind, "strength": e.strength, "duration": info.duration, "hitstop": e.get("hitstop", 0.0),
				"shake": e.get("shake", []), "layers": e.get("layers", 0), "particles": e.get("particles", 0), "perf": perf})
			print("MEASURE3D ", sc[0])
	var f := FileAccess.open(out.path_join("measure3d.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"ok": true, "times": TIMES, "lights": LIGHTS, "copies": COPIES, "size": [W, H],
		"items": items, "video": with_video}, "  "))
	f.close()
	quit(0)
