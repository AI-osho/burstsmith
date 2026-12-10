extends Node2D
## Rock chunks thrown by a blast. Runs its own simple physics (gravity, bounce and friction on a floor line) and
## draws each chunk as a lit polygon that starts glowing hot and cools to stone. Same seed = same motion.
## The effect runtime calls burst() at the layer's start time and reset() on restart.

@export var count := 14
@export var seed := 1
@export var speed := Vector2(220, 560)     # launch speed range, px/s
@export var spread_deg := 70.0             # around straight up
@export var size_px := Vector2(4, 11)      # chunk radius range
@export var floor_y := 60.0                # floor line in local coordinates
@export var gravity := 1500.0
@export var life := 2.2
@export var stone := Color("#4A4A4A")
@export var hot := Color("#FF5A1F")
@export var hot_hdr := 3.0
@export var cool_time := 0.9

var _chunks: Array = []
var _t := -1.0

func reset() -> void:
	_chunks.clear()
	_t = -1.0
	queue_redraw()

func burst() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	_chunks.clear()
	for i in count:
		var a := deg_to_rad(-90.0 + rng.randf_range(-spread_deg, spread_deg))
		var sp := rng.randf_range(speed.x, speed.y)
		var r := rng.randf_range(size_px.x, size_px.y)
		var n := rng.randi_range(5, 7)
		var pts := PackedVector2Array()
		for k in n:
			var ang := TAU * k / n + rng.randf_range(-0.35, 0.35)
			pts.append(Vector2(cos(ang), sin(ang) * rng.randf_range(0.6, 1.0)) * r * rng.randf_range(0.7, 1.0))
		_chunks.append({"p": Vector2(rng.randf_range(-14, 14), rng.randf_range(-8, 4)),
			"v": Vector2(cos(a), sin(a)) * sp, "rot": rng.randf() * TAU, "w": rng.randf_range(-16.0, 16.0),
			"pts": pts, "r": r, "heat": rng.randf_range(0.5, 1.0), "on_floor": false})
	_t = 0.0
	queue_redraw()

func _process(delta: float) -> void:
	if _t < 0.0:
		return
	_t += delta
	for c in _chunks:
		var ground: float = floor_y - c.r * 0.55
		if c.on_floor:
			c.v.x *= pow(0.02, delta)
			c.w *= pow(0.02, delta)
		else:
			c.v.y += gravity * delta
		c.p += c.v * delta
		c.rot += c.w * delta
		if c.p.y > ground:
			c.p.y = ground
			if c.v.y > 140.0:
				c.v = Vector2(c.v.x * 0.55, -c.v.y * 0.32)
				c.w = -c.w * 0.6
			else:
				c.v.y = 0.0
				c.on_floor = true
	queue_redraw()

func _draw() -> void:
	if _t < 0.0:
		return
	var fade := clampf((life - _t) / 0.5, 0.0, 1.0)
	if fade <= 0.0:
		return
	var light_dir := Vector2(-0.6, -0.8)
	for c in _chunks:
		var xf := Transform2D(c.rot, c.p)
		var pts: PackedVector2Array = xf * (c.pts as PackedVector2Array)
		var heat: float = c.heat * clampf(1.0 - _t / cool_time, 0.0, 1.0)
		var cols := PackedColorArray()
		for k in pts.size():
			var d: Vector2 = (pts[k] - c.p).normalized()
			var lit := 0.5 + 0.5 * d.dot(light_dir)
			var col := stone.darkened(0.7).lerp(stone.lightened(0.2), lit)
			var glow := hot * (hot_hdr * heat * heat)
			col = Color(col.r + glow.r, col.g + glow.g, col.b + glow.b, fade)
			cols.append(col)
		draw_polygon(pts, cols)
