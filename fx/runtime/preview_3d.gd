extends Node3D
## BurstSmith 3D preview: plays every effect of a build in turn on a stone floor with a 1.8 m mannequin for scale.
## Left/Right: previous/next effect. Space/Enter: replay. Click the floor: play the current effect there.
## Right mouse drag: orbit the camera; wheel: zoom. Camera shake and hit stop requests are shown the way a game
## would answer them.

@export var effects: Array = []
@export var names := PackedStringArray()
@export var kinds := PackedStringArray()
## Height of each effect's origin above the floor (metres): contact point, blast centre, item, ...
@export var heights := PackedFloat32Array()
@export var auto_advance := true

var _index := 0
var _wait := 0.0
var _cam: Camera3D
var _label: Label
var _shake := 0.0
var _shake_left := 0.0
var _shake_len := 1.0
var _freeze := 0.0
var _yaw := 0.55
var _pitch := 0.32
var _dist := 5.6
var _orbiting := false

func _ready() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 0.35
	sun.light_color = Color("#9fb3ff")
	sun.shadow_enabled = true
	add_child(sun)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color("#4a4744")
	floor_mat.roughness = 0.95
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	var fl := MeshInstance3D.new()
	fl.mesh = plane
	fl.material_override = floor_mat
	add_child(fl)
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color("#8f8a84")
	var body := CapsuleMesh.new()
	body.radius = 0.25
	body.height = 1.45
	var b := MeshInstance3D.new()
	b.mesh = body
	b.material_override = skin
	b.position = Vector3(1.2, 0.73, -0.4)
	add_child(b)
	var head := SphereMesh.new()
	head.radius = 0.15
	head.height = 0.3
	var h := MeshInstance3D.new()
	h.mesh = head
	h.material_override = skin
	h.position = Vector3(1.2, 1.62, -0.4)
	add_child(h)
	_cam = Camera3D.new()
	_cam.fov = 50.0
	add_child(_cam)
	_cam.make_current()
	_place_camera()
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(16, 12)
	_label.add_theme_font_size_override("font_size", 18)
	layer.add_child(_label)
	_play(_origin())

func _origin() -> Vector3:
	var hgt := 1.0
	if heights.size() > _index:
		hgt = heights[_index]
	return Vector3(0, hgt, 0)

func _place_camera() -> void:
	var target := Vector3(0, 0.9, 0)
	var dir := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	_cam.look_at_from_position(target + dir * _dist, target)

func _play(at: Vector3) -> void:
	if effects.is_empty():
		_label.text = "No effects in this build."
		return
	var fx: Node3D = effects[_index].instantiate()
	fx.position = at
	if fx.has_signal("shake_requested"):
		fx.shake_requested.connect(func(a: float, d: float): _shake = a; _shake_left = d; _shake_len = maxf(d, 0.001))
	if fx.has_signal("hitstop_requested"):
		fx.hitstop_requested.connect(func(d: float): _freeze = d)
	add_child(fx)
	_wait = float(fx.get("duration")) + 0.6 if fx.get("duration") != null else 1.5
	_label.text = "%d/%d  %s   (Left/Right: switch, Space: replay, click the floor: play there, right-drag: orbit)" % [
		_index + 1, effects.size(), names[_index] if names.size() > _index else "effect"]

func _process(delta: float) -> void:
	_place_camera()
	if _shake_left > 0.0:
		var k := _shake_left / _shake_len
		_cam.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0).rotated(Vector3.UP, _yaw) * _shake * k * k
		_shake_left -= delta
	if _freeze > 0.0:
		_freeze -= delta
		_label.modulate = Color(1, 0.8, 0.5)
	else:
		_label.modulate = Color.WHITE
	if auto_advance and not effects.is_empty():
		_wait -= delta
		if _wait <= 0.0:
			_index = (_index + 1) % effects.size()
			_play(_origin())

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_orbiting = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = maxf(1.5, _dist * 0.9)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = minf(40.0, _dist * 1.1)
	if event is InputEventMouseMotion and _orbiting:
		_yaw -= event.relative.x * 0.006
		_pitch = clampf(_pitch + event.relative.y * 0.006, 0.05, 1.45)
	if effects.is_empty():
		return
	if event.is_action_pressed("ui_right"):
		_index = (_index + 1) % effects.size()
		_play(_origin())
	elif event.is_action_pressed("ui_left"):
		_index = (_index - 1 + effects.size()) % effects.size()
		_play(_origin())
	elif event.is_action_pressed("ui_accept"):
		_play(_origin())
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var from := _cam.project_ray_origin(event.position)
		var dir := _cam.project_ray_normal(event.position)
		if dir.y < -0.001:
			var hit := from + dir * (-from.y / dir.y)
			_play(hit + Vector3(0, _origin().y, 0))
