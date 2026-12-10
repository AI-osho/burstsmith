extends SceneTree
## 3D showcase renderer: plays effects in a small 3D arena (stone floor, pillars, a mannequin, sun or night light,
## glow) and writes frames (sRGB PNG/JPG).
##   godot --path v2 --resolution 64x64 --fixed-fps 60 --disable-vsync -s res://tools/showcase3d.gd -- \
##       --out=<abs dir> [--kinds=hit,guard,...] [--tiers=1,2,3] [--style=ember] [--light=night|day] \
##       [--cam=three_quarter|side|high] [--times=0.03,0.08,...] [--video] [--size=960x540] [--variant=0]
## Sheet mode (default): for every kind and tier, frames at --times (fractions of the effect's duration) are written
## as <kind>_t<tier>_<i>.png. --video: every frame of every effect, played one after another, as JPGs
## video/f00001.jpg ... (stitch them with ffmpeg). The game side of the contract is implemented: camera shake.

const Recipes := preload("res://fx/lib/recipes.gd")
const Style := preload("res://fx/lib/style.gd")
const FPS := 60

var out := ""
var kinds: Array = Recipes.KINDS.duplicate()
var tiers: Array = [1, 2, 3]
var style_name := "ember"
var light_mode := "night"
var cam_mode := "three_quarter"
var times: Array = [0.02, 0.06, 0.12, 0.25, 0.45, 0.75]
var video := false
var size := Vector2i(960, 540)
var variant := 0

var vp: SubViewport
var world: Node3D
var cam: Camera3D
var cam_base: Transform3D
var shake_amp := 0.0
var shake_left := 0.0
var shake_len := 1.0
var rng := RandomNumberGenerator.new()
var frame_no := 0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--kinds="): kinds = Array(a.substr(8).split(","))
		elif a.begins_with("--tiers="): tiers = Array(a.substr(8).split(",")).map(func(x): return int(x))
		elif a.begins_with("--style="): style_name = a.substr(8)
		elif a.begins_with("--light="): light_mode = a.substr(8)
		elif a.begins_with("--cam="): cam_mode = a.substr(6)
		elif a.begins_with("--times="): times = Array(a.substr(8).split(",")).map(func(x): return float(x))
		elif a == "--video": video = true
		elif a.begins_with("--size="):
			var wh := a.substr(7).split("x")
			size = Vector2i(int(wh[0]), int(wh[1]))
		elif a.begins_with("--variant="): variant = int(a.substr(10))
	rng.seed = 99
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()

# ---------------------------------------------------------------- arena

func _mat(color: Color, rough := 0.9, tex: Texture2D = null, uv_scale := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	if tex:
		m.albedo_texture = tex
		m.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	return m

func _mesh(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _build() -> void:
	vp = SubViewport.new()
	vp.size = size
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	world = Node3D.new()
	vp.add_child(world)
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	if light_mode == "day":
		sm.sky_top_color = Color("#5d8fd6")
		sm.sky_horizon_color = Color("#c9d6e3")
		sm.ground_horizon_color = Color("#8a8f94")
		sm.ground_bottom_color = Color("#3a3d40")
	else:
		sm.sky_top_color = Color("#0b1020")
		sm.sky_horizon_color = Color("#1d2433")
		sm.ground_horizon_color = Color("#151820")
		sm.ground_bottom_color = Color("#07080b")
		sm.sun_angle_max = 1.0
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.0 if light_mode == "day" else 0.6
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
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 1.3 if light_mode == "day" else 0.25
	sun.light_color = Color("#fff1dc") if light_mode == "day" else Color("#8fa6ff")
	sun.shadow_enabled = true
	world.add_child(sun)
	# floor: stone with a little variation
	var noise := FastNoiseLite.new()
	noise.frequency = 0.02
	var nt := NoiseTexture2D.new()
	nt.noise = noise
	nt.seamless = true
	nt.width = 256
	nt.height = 256
	var floor_col := Color("#6b6660") if light_mode == "day" else Color("#4a4744")
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	_mesh(plane, _mat(floor_col, 0.95, nt, 6.0), Vector3.ZERO, world)
	# pillars and a back wall for depth
	var pillar := BoxMesh.new()
	pillar.size = Vector3(0.7, 4.0, 0.7)
	for x in [-4.0, -1.5, 1.5, 4.0]:
		_mesh(pillar, _mat(Color("#7a736a"), 0.9, nt, 1.0), Vector3(x, 2.0, -4.0), world)
	var wall := BoxMesh.new()
	wall.size = Vector3(14, 3.0, 0.4)
	_mesh(wall, _mat(Color("#5e5850"), 0.95, nt, 2.0), Vector3(0, 1.5, -5.0), world)
	# a mannequin (1.8 m) beside the effect, for scale
	var body := CapsuleMesh.new()
	body.radius = 0.25
	body.height = 1.45
	var head := SphereMesh.new()
	head.radius = 0.15
	head.height = 0.3
	var skin := _mat(Color("#8f8a84"), 0.7)
	var man := Node3D.new()
	man.position = Vector3(0.75, 0, -0.35)
	world.add_child(man)
	_mesh(body, skin, Vector3(0, 0.73, 0), man)
	_mesh(head, skin, Vector3(0, 1.62, 0), man)
	cam = Camera3D.new()
	cam.fov = 50.0
	world.add_child(cam)
	match cam_mode:
		"side":
			cam.look_at_from_position(Vector3(0, 1.1, 5.2), Vector3(0, 0.9, 0))
		"high":
			cam.look_at_from_position(Vector3(2.5, 4.6, 4.2), Vector3(0, 0.5, 0))
		_:
			cam.look_at_from_position(Vector3(2.6, 2.0, 4.6), Vector3(0, 0.9, 0))
	cam_base = cam.transform
	cam.current = true

# ---------------------------------------------------------------- effects

func _origin(kind: String, tier: int) -> Vector3:
	match kind:
		"hit", "guard": return Vector3(0.35, 1.25, -0.35)
		"explosion": return Vector3(0, [0.43, 0.74, 1.15][tier - 1], 0)
		"pickup": return Vector3(-0.6, 1.0, 0.3)
		"land", "dash", "heal", "levelup", "teleport", "slam": return Vector3(0.75, 0.0, -0.35)
		"slash": return Vector3(0.75, 1.35, -0.35)
		"muzzle": return Vector3(0.35, 1.2, -0.35)
		"defeat", "charge": return Vector3(0.35, 1.0, -0.35)
	return Vector3.ZERO

func _effect(kind: String, tier: int) -> Node3D:
	var st: Dictionary = Style.get_style(style_name)
	st.target = "3d"
	var fx: Node3D = Recipes.build(kind, tier, st, {"variant": variant})
	fx.free_when_finished = false
	fx.position = _origin(kind, tier)
	fx.shake_requested.connect(func(a, d):
		shake_amp = a
		shake_left = d
		shake_len = d)
	return fx

func _step_shake(dt: float) -> void:
	var off := Vector3.ZERO
	if shake_left > 0.0:
		shake_left -= dt
		var k := clampf(shake_left / shake_len, 0.0, 1.0)
		off = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), 0) * shake_amp * k
	cam.transform = cam_base.translated_local(off)

func _snap(path: String) -> void:
	var img := vp.get_texture().get_image()
	if path.ends_with(".jpg"):
		img.save_jpg(path, 0.9)
	else:
		img.save_png(path)

func _run() -> void:
	_build()
	for i in 10:
		await process_frame
	for kind in kinds:
		for tier in tiers:
			var fx := _effect(kind, tier)
			world.add_child(fx)
			var dur: float = fx.duration
			var shots: Array = times.map(func(f): return f * dur)
			var taken := 0
			var t := 0.0
			var n := 0
			# the effect stops its clock when it finishes: count frames, not effect time
			while n < int((dur + 0.05) * FPS):
				await process_frame
				n += 1
				t = fx.elapsed
				_step_shake(1.0 / FPS)
				if video:
					frame_no += 1
					_snap(out.path_join("f%05d.jpg" % frame_no))
				elif taken < shots.size() and t >= shots[taken]:
					await RenderingServer.frame_post_draw
					_snap(out.path_join("%s_t%d_%d.png" % [kind, tier, taken]))
					taken += 1
				if not video and taken >= shots.size():
					break
			fx.queue_free()
			shake_left = 0.0
			for i in 4:
				await process_frame
			if video:
				for i in 12:
					await process_frame
					_step_shake(1.0 / FPS)
					frame_no += 1
					_snap(out.path_join("f%05d.jpg" % frame_no))
	print("SHOWCASE3D done frames=%d" % frame_no)
	quit()
