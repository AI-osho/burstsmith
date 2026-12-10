extends Control
## One live preview: an HDR + glow viewport with a background, a camera framing the effect, and the effect itself.
## The viewport renders at the window's real pixel density (Retina: 2x) and is shown through a TextureRect, so the
## preview stays sharp when the UI is scaled.
## The owner calls play(factory) to (re)start it; `finished` fires when the effect's time is over. Camera shake and
## hit stop requests are shown (shake moves the camera, hit stop lights a badge via `hitstop` signal).
## 3D sets (set_target("3d")) play in a small 3D scene instead: floor, a 1.8 m mannequin for scale, sky, sun and a
## camera looking from the front right and a little above.

signal finished
signal hitstop(duration: float)

const Exporter := preload("res://fx/lib/exporter.gd")
const Recipes := preload("res://fx/lib/recipes.gd")
const STAGE := preload("res://stage/background.png")
const STAGE_FLOOR := 405.0   # floor line in stage/background.png
const STAGE_SPOT := Vector2(560, 300)  # where an effect without a floor sits in that picture

var vp: SubViewport
var view_rect: TextureRect
var cam: Camera2D
var backdrop: Node2D
var holder: Node2D
var env_node: WorldEnvironment
var fx: Node = null

var box := Rect2(-200, -150, 400, 300)
var floor_y := NAN
var fit := true
var shake_on := true
var bg_mode := "dark"     # dark | bright | stage | game
var game_tex: Texture2D = null
var _shake_amp := 0.0
var _shake_left := 0.0
var _shake_len := 0.0
var _rng := RandomNumberGenerator.new()

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	clip_contents = true
	vp = SubViewport.new()
	vp.use_hdr_2d = true
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.handle_input_locally = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	view_rect = TextureRect.new()
	view_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view_rect.stretch_mode = TextureRect.STRETCH_SCALE
	view_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view_rect)
	env_node = WorldEnvironment.new()
	vp.add_child(env_node)
	backdrop = Node2D.new()
	backdrop.z_index = -1000
	backdrop.draw.connect(_draw_backdrop)
	vp.add_child(backdrop)
	holder = Node2D.new()
	vp.add_child(holder)
	cam = Camera2D.new()
	vp.add_child(cam)  # the only camera in its viewport: it becomes current on entering the tree
	resized.connect(_reframe)

func _ready() -> void:
	view_rect.texture = vp.get_texture()
	view_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_reframe()

# ---------------------------------------------------------------- 3D scene

const K3 := 0.012           # metres per recipe pixel (parts3d.gd)
const CAM_DIR := Vector3(-0.32, 0.32, 1.0)   # front left, a little above: the blow (+X) runs across the view
var target := "2d"
var kind3d := ""
var char_scale := 1.0
var world3d: Node3D
var holder3d: Node3D
var cam3d: Camera3D
var sun3d: DirectionalLight3D
var floor3d: MeshInstance3D
var man3d: Node3D
var props3d: Node3D
var _env2d: Environment
var _env3d := {}

## "2d" or "3d". kind and character scale (style size) place the floor and the mannequin in 3D.
func set_target(t: String, kind := "", scale := 1.0) -> void:
	target = t
	kind3d = kind
	char_scale = scale
	var is3d := t == "3d"
	if is3d:
		_ensure_3d()
	if world3d:
		world3d.visible = is3d
	backdrop.visible = not is3d
	holder.visible = not is3d
	env_node.environment = _env_for_mode() if is3d else _env2d
	_reframe()

func _ensure_3d() -> void:
	if world3d != null:
		return
	world3d = Node3D.new()
	vp.add_child(world3d)
	sun3d = DirectionalLight3D.new()
	sun3d.rotation_degrees = Vector3(-50, -35, 0)
	sun3d.shadow_enabled = true
	world3d.add_child(sun3d)
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	floor3d = MeshInstance3D.new()
	floor3d.mesh = plane
	var fm := StandardMaterial3D.new()
	fm.roughness = 0.95
	floor3d.material_override = fm
	world3d.add_child(floor3d)
	man3d = Node3D.new()
	world3d.add_child(man3d)
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color("#8f8a84")
	skin.roughness = 0.7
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
		man3d.add_child(mi)
	props3d = Node3D.new()
	world3d.add_child(props3d)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("#6e675f")
	stone.roughness = 0.9
	var pillar := BoxMesh.new()
	pillar.size = Vector3(0.7, 4.0, 0.7)
	for x in [-4.0, -1.5, 1.5, 4.0]:
		var mi := MeshInstance3D.new()
		mi.mesh = pillar
		mi.material_override = stone
		mi.position = Vector3(x, 2.0, -4.0)
		props3d.add_child(mi)
	var wall := BoxMesh.new()
	wall.size = Vector3(16, 3.0, 0.4)
	var w := MeshInstance3D.new()
	w.mesh = wall
	w.material_override = stone
	w.position = Vector3(0, 1.5, -5.0)
	props3d.add_child(w)
	holder3d = Node3D.new()
	world3d.add_child(holder3d)
	cam3d = Camera3D.new()
	cam3d.fov = 45.0
	world3d.add_child(cam3d)
	cam3d.current = true
	_apply_bg_3d()

## One environment per background: dark (night), bright (day), stage (night, with pillars).
func _env_for_mode() -> Environment:
	var mode := "bright" if bg_mode == "bright" else "dark"
	if not _env3d.has(mode):
		var env: Environment = Exporter.recommended_environment(1.0, false)
		var sky := Sky.new()
		var sm := ProceduralSkyMaterial.new()
		if mode == "bright":
			sm.sky_top_color = Color("#5d8fd6")
			sm.sky_horizon_color = Color("#c9d6e3")
			sm.ground_horizon_color = Color("#8a8f94")
			sm.ground_bottom_color = Color("#3a3d40")
		else:
			sm.sky_top_color = Color("#0b1020")
			sm.sky_horizon_color = Color("#1d2433")
			sm.ground_horizon_color = Color("#151820")
			sm.ground_bottom_color = Color("#07080b")
		sky.sky_material = sm
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_energy = 1.0 if mode == "bright" else 0.6
		_env3d[mode] = env
	return _env3d[mode]

func _apply_bg_3d() -> void:
	if world3d == null:
		return
	var day := bg_mode == "bright"
	sun3d.light_energy = 1.3 if day else 0.3
	sun3d.light_color = Color("#fff1dc") if day else Color("#8fa6ff")
	(floor3d.material_override as StandardMaterial3D).albedo_color = Color("#6f6a63") if day else Color("#45423f")
	props3d.visible = bg_mode == "stage"
	if target == "3d":
		env_node.environment = _env_for_mode()

## Height of the effect's origin above the floor when the effect itself has no floor.
func _default_height() -> float:
	match str(Recipes.ANCHOR.get(kind3d, "contact")):
		"contact": return 1.2
		"centre": return 1.0
		"pivot": return 1.35
		"blast": return 2.5
		"floor": return 0.0
	return 1.2

func _frame_3d() -> void:
	if cam3d == null:
		return
	var c := box.get_center()
	var centre := Vector3(c.x, -c.y, 0.0) * K3
	var floor_h := (floor_y * K3) if not is_nan(floor_y) else _default_height() * char_scale
	floor3d.position.y = -floor_h
	props3d.position.y = -floor_h
	man3d.scale = Vector3.ONE * char_scale
	man3d.visible = kind3d not in ["pickup", "teleport", "charge", "defeat"]
	var at := Vector3.ZERO
	match kind3d:
		"hit", "guard": at = Vector3(0.45, 0, -0.4) * char_scale
		"muzzle": at = Vector3(-0.35, 0, -0.3) * char_scale
		"slash": at = Vector3(0, 0, -0.25) * char_scale
		"land", "dash", "heal", "levelup": at = Vector3(0, 0, -0.1) * char_scale
		"slam": at = Vector3(-0.6, 0, -0.3) * char_scale
		"explosion": at = Vector3(1.7, 0, -1.0) * char_scale
	man3d.position = at + Vector3(0, -floor_h, 0)
	# the 2D box also holds far sparks and debris; in perspective the body of the effect reads better closer
	var r := maxf(box.size.x, box.size.y) * K3 * 0.5 * 0.8
	var aspect := maxf(size.x, 1.0) / maxf(size.y, 1.0)
	var half_fov := deg_to_rad(cam3d.fov * 0.5)
	var dist := r / tan(half_fov) * (1.0 if aspect >= 1.0 else 1.0 / aspect) * 1.25
	cam3d.look_at_from_position(centre + CAM_DIR.normalized() * maxf(dist, 1.0), centre)

func _density() -> float:
	return get_window().content_scale_factor if is_inside_tree() else 1.0

func set_environment(env: Environment) -> void:
	_env2d = env
	if target != "3d":
		env_node.environment = env

func set_frame(b: Rect2, floor_at: float) -> void:
	box = b
	floor_y = floor_at
	_reframe()

func set_background(mode: String, tex: Texture2D = null) -> void:
	bg_mode = mode
	game_tex = tex
	# game pictures are usually pixel art: keep their pixels square
	backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if mode == "game" else CanvasItem.TEXTURE_FILTER_LINEAR
	backdrop.queue_redraw()
	_apply_bg_3d()

func set_fit(on: bool) -> void:
	fit = on
	_reframe()

## Starts a fresh copy of the effect made by `factory` (a Callable returning the effect root).
## Fixed camera instead of fitting the effect's box (used by the home screen's sample).
func set_camera(centre: Vector2, zoom: float) -> void:
	fit = false
	box = Rect2(centre, Vector2.ZERO)
	_fixed_zoom = zoom
	cam.position = centre
	_fixed = true
	_reframe()

var _fixed := false
var _fixed_zoom := 1.0

func play(factory: Callable) -> void:
	stop()
	var node: Node = factory.call()
	if node == null:
		return
	node.free_when_finished = false
	node.finished.connect(func(): finished.emit())
	node.shake_requested.connect(_on_shake)
	node.hitstop_requested.connect(func(d: float): hitstop.emit(d))
	fx = node
	if node is Node3D:
		_ensure_3d()
		holder3d.add_child(node)
	else:
		holder.add_child(node)

func stop() -> void:
	if fx != null and is_instance_valid(fx):
		fx.queue_free()
	fx = null
	_shake_left = 0.0
	cam.offset = Vector2.ZERO
	if cam3d:
		cam3d.h_offset = 0.0
		cam3d.v_offset = 0.0

func is_playing() -> bool:
	return fx != null and is_instance_valid(fx) and fx.is_processing()

## Preview zoom in UI units (1 = actual size; 3D previews have no pixel size).
func zoom_factor() -> float:
	if target == "3d":
		return 1.0
	return cam.zoom.x / _density()

func _reframe() -> void:
	if size.x < 2 or size.y < 2:
		return
	var d := _density()
	vp.size = Vector2i((size * d).round())
	var z := 1.0
	if _fixed:
		z = _fixed_zoom
	elif fit:
		z = minf(size.x / (box.size.x * 1.12), size.y / (box.size.y * 1.12))
		z = clampf(z, 0.1, 3.0)
	cam.zoom = Vector2(z, z) * d
	if not _fixed:
		cam.position = box.get_center()
	backdrop.queue_redraw()
	if target == "3d":
		_frame_3d()

func _on_shake(amplitude: float, duration: float) -> void:
	if not shake_on:
		return
	_shake_amp = amplitude
	_shake_left = duration
	_shake_len = maxf(duration, 0.001)

func _process(delta: float) -> void:
	if _shake_left > 0.0:
		_shake_left -= delta
		var a := _shake_amp * clampf(_shake_left / _shake_len, 0.0, 1.0)
		if target == "3d" and cam3d:
			cam3d.h_offset = _rng.randf_range(-a, a)
			cam3d.v_offset = _rng.randf_range(-a, a)
		else:
			cam.offset = Vector2(_rng.randf_range(-a, a), _rng.randf_range(-a, a))
	elif cam.offset != Vector2.ZERO or (cam3d and cam3d.h_offset != 0.0):
		cam.offset = Vector2.ZERO
		if cam3d:
			cam3d.h_offset = 0.0
			cam3d.v_offset = 0.0

func _draw_backdrop() -> void:
	var half := Vector2(vp.size) / maxf(cam.zoom.x, 0.05) / 2.0 + Vector2(64, 64)
	var view := Rect2(box.get_center() - half, half * 2.0)
	match bg_mode:
		"bright":
			backdrop.draw_rect(view, Color("d9d4c7"))
			_draw_floor(view, Color("bdb6a6"), Color("8f887a"))
		"stage":
			backdrop.draw_rect(view, Color("10131a"))
			var spot := Vector2(STAGE_SPOT.x, STAGE_FLOOR) if not is_nan(floor_y) else STAGE_SPOT
			var at := Vector2(0, floor_y if not is_nan(floor_y) else 0.0) - spot
			backdrop.draw_texture(STAGE, at)
		"game":
			backdrop.draw_rect(view, Color("151821"))
			if game_tex != null:
				var ts := game_tex.get_size()
				var start := -ts / 2.0
				start -= ts * Vector2(ceil((start.x - view.position.x) / ts.x), ceil((start.y - view.position.y) / ts.y))
				var y := start.y
				while y < view.end.y:
					var x := start.x
					while x < view.end.x:
						backdrop.draw_texture(game_tex, Vector2(x, y))
						x += ts.x
					y += ts.y
		_:
			backdrop.draw_rect(view, Color("151821"))
			_draw_floor(view, Color("1f2430"), Color("3a4250"))

func _draw_floor(view: Rect2, fill: Color, line: Color) -> void:
	if is_nan(floor_y):
		return
	backdrop.draw_rect(Rect2(view.position.x, floor_y, view.size.x, view.end.y - floor_y), fill)
	backdrop.draw_line(Vector2(view.position.x, floor_y), Vector2(view.end.x, floor_y), line, 2.0 / maxf(cam.zoom.x, 0.05))
