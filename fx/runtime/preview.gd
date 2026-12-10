extends Node2D
## BurstSmith preview: plays every effect of a build in turn on a dark stage with a floor line.
## Left/Right: previous/next effect. Space/Enter: replay. Click: play the current effect at the mouse.
## Camera shake and hit stop requests are shown the way a game would answer them.

@export var effects: Array = []
@export var names := PackedStringArray()
@export var kinds := PackedStringArray()
@export var auto_advance := true

var _index := 0
var _wait := 0.0
var _cam: Camera2D
var _label: Label
var _shake := 0.0
var _shake_left := 0.0
var _shake_len := 1.0
var _freeze := 0.0

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color("#141720")
	bg.size = Vector2(8192, 8192)
	bg.position = Vector2(-4096, -4096)
	bg.z_index = -100
	add_child(bg)
	_cam = Camera2D.new()
	add_child(_cam)
	_cam.make_current()
	var floor_line := Line2D.new()
	floor_line.points = PackedVector2Array([Vector2(-2000, _floor_y()), Vector2(2000, _floor_y())])
	floor_line.width = 2.0
	floor_line.default_color = Color(1, 1, 1, 0.18)
	floor_line.z_index = -50
	add_child(floor_line)
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(16, 12)
	_label.add_theme_font_size_override("font_size", 18)
	layer.add_child(_label)
	_play(_origin())

func _floor_y() -> float:
	return get_viewport_rect().size.y * 0.28

func _origin() -> Vector2:
	if kinds.size() > _index and kinds[_index] in ["land", "dash", "heal", "levelup", "teleport", "slam"]:
		return Vector2(0, _floor_y())
	if kinds.size() > _index and kinds[_index] == "explosion":
		return Vector2(0, _floor_y() - 70.0)
	return Vector2(0, -20)

func _play(at: Vector2) -> void:
	if effects.is_empty():
		_label.text = "No effects in this build."
		return
	var fx: Node2D = effects[_index].instantiate()
	fx.position = at
	if fx.has_signal("shake_requested"):
		fx.shake_requested.connect(func(a: float, d: float): _shake = a; _shake_left = d; _shake_len = maxf(d, 0.001))
	if fx.has_signal("hitstop_requested"):
		fx.hitstop_requested.connect(func(d: float): _freeze = d)
	add_child(fx)
	_wait = float(fx.get("duration")) + 0.6 if fx.get("duration") != null else 1.5
	_label.text = "%d/%d  %s   (Left/Right: switch, Space: replay, click: play here)" % [_index + 1, effects.size(),
		names[_index] if names.size() > _index else "effect"]

func _process(delta: float) -> void:
	if _shake_left > 0.0:
		var k := _shake_left / _shake_len
		_cam.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake * k * k
		_shake_left -= delta
	else:
		_cam.offset = Vector2.ZERO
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
		_play(get_global_mouse_position())
