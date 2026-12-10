extends MultiMeshInstance3D
## Rock chunks thrown by a blast, in 3D: simple physics (gravity, bounce and friction on a floor plane at
## y = floor_y) and a stone material that starts glowing hot and cools. Same seed = same motion.
## The effect runtime calls burst() at the layer's start time and reset() on restart.

@export var count := 14
@export var seed := 1
@export var speed := Vector2(2.6, 6.7)      # launch speed range, m/s
@export var spread_deg := 70.0             # cone around straight up
@export var size_m := Vector2(0.05, 0.13)  # chunk radius range
@export var floor_y := -0.7                # floor plane in local coordinates
@export var gravity := 18.0
@export var life := 2.2
@export var cool_time := 0.9

var _chunks: Array = []
var _t := -1.0

func _ready() -> void:
	if multimesh == null:
		multimesh = MultiMesh.new()
	if multimesh.transform_format != MultiMesh.TRANSFORM_3D or not multimesh.use_custom_data:
		multimesh.instance_count = 0
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_custom_data = true
	if multimesh.mesh == null:
		multimesh.mesh = BoxMesh.new()
	multimesh.instance_count = count
	multimesh.visible_instance_count = 0
	top_level = false

func reset() -> void:
	_chunks.clear()
	_t = -1.0
	if multimesh:
		multimesh.visible_instance_count = 0

func burst() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	_chunks.clear()
	for i in count:
		var tilt := deg_to_rad(rng.randf_range(0.0, spread_deg))
		var az := rng.randf() * TAU
		var dir := Vector3(sin(tilt) * cos(az), cos(tilt), sin(tilt) * sin(az))
		var r := rng.randf_range(size_m.x, size_m.y)
		_chunks.append({"p": Vector3(rng.randf_range(-0.17, 0.17), rng.randf_range(-0.05, 0.1), rng.randf_range(-0.17, 0.17)),
			"v": dir * rng.randf_range(speed.x, speed.y), "basis": Basis(Vector3(rng.randf(), rng.randf(), rng.randf()).normalized(), rng.randf() * TAU),
			"axis": Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized(),
			"w": rng.randf_range(-16.0, 16.0), "r": r,
			"shape": Vector3(rng.randf_range(0.8, 1.2), rng.randf_range(0.55, 0.9), rng.randf_range(0.75, 1.1)),
			"heat": rng.randf_range(0.5, 1.0), "on_floor": false})
	_t = 0.0
	multimesh.instance_count = count
	multimesh.visible_instance_count = count
	_update(0.0)

func _process(delta: float) -> void:
	if _t < 0.0:
		return
	_t += delta
	_update(delta)

func _update(delta: float) -> void:
	var fade := clampf((life - _t) / 0.5, 0.0, 1.0)
	if fade <= 0.0:
		multimesh.visible_instance_count = 0
		return
	for i in _chunks.size():
		var c: Dictionary = _chunks[i]
		var ground: float = floor_y + c.r * 0.5
		if c.on_floor:
			c.v.x *= pow(0.02, delta)
			c.v.z *= pow(0.02, delta)
			c.w *= pow(0.02, delta)
		else:
			c.v.y -= gravity * delta
		c.p += c.v * delta
		c.basis = Basis(c.axis, c.w * delta) * c.basis
		if c.p.y < ground:
			c.p.y = ground
			if c.v.y < -1.7:
				c.v = Vector3(c.v.x * 0.55, -c.v.y * 0.32, c.v.z * 0.55)
				c.w = -c.w * 0.6
			else:
				c.v.y = 0.0
				c.on_floor = true
		var heat: float = c.heat * clampf(1.0 - _t / cool_time, 0.0, 1.0)
		var b: Basis = c.basis.orthonormalized() * Basis.from_scale(c.shape * c.r * fade)
		multimesh.set_instance_transform(i, Transform3D(b, c.p))
		multimesh.set_instance_custom_data(i, Color(heat, 0, 0, 0))
