extends Node3D
## Plays one 3D effect: starts particle layers at their times and animates properties along keyframe tracks.
## Everything is driven by the effect's own clock (sum of frame deltas), so fixed-fps runs are reproducible.
## Local axes: +X = the way the blow travels, +Y = up, the XY plane = the swing plane. Turn the node to match.

signal impact
## Asks the game to shake its camera: amplitude in metres, duration in seconds.
signal shake_requested(amplitude: float, duration: float)
## Asks the game to freeze the attacker and target for `duration` seconds (hit stop). The effect keeps playing.
signal hitstop_requested(duration: float)
signal finished

@export var duration := 1.0
@export var impact_time := 0.0
@export var free_when_finished := true
## [{"node": NodePath, "prop": "material_override:shader_parameter/intensity", "keys": [[t, value, curve], ...]}]
## curve is Godot's ease() curve for the segment that ENDS at this key (1 linear, <1 ease-out, >1 ease-in).
@export var tracks: Array = []
## [{"t": time, "amplitude": metres, "duration": s}]
@export var shakes: Array = []
## Hit stop the effect suggests at impact_time, in seconds (0 = none).
@export var hitstop := 0.0
## Hide a layer while its brightness/strength track is at zero (or a ring has finished), so idle layers cost no
## drawing and no screen copies.
@export var auto_hide := true

const _FADE_PROPS := ["material_override:shader_parameter/intensity", "material_override:shader_parameter/strength",
	"material_override:shader_parameter/opacity", "light_energy"]

var elapsed := 0.0
var _impact_sent := false
var _shakes_sent := 0

func _ready() -> void:
	restart()

func restart() -> void:
	elapsed = 0.0
	_impact_sent = false
	_shakes_sent = 0
	for c in _layers():
		if c is GPUParticles3D:
			c.emitting = false
		else:
			c.reset()
	_apply(0.0, 0.0)

func _layers() -> Array:
	## Particle layers plus scripted layers that offer burst()/reset() (e.g. debris).
	return get_children().filter(func(c): return c is GPUParticles3D or c.has_method("burst"))

func _process(delta: float) -> void:
	var before := elapsed
	elapsed += delta
	_apply(before, elapsed)
	if elapsed >= duration:
		finished.emit()
		if free_when_finished:
			queue_free()
		else:
			set_process(false)

func _apply(before: float, now: float) -> void:
	for c in _layers():
		var s: float = c.get_meta("start", 0.0)
		if s >= before and s < now:
			if c is GPUParticles3D:
				c.restart()
			else:
				c.burst()
	if not _impact_sent and now >= impact_time and now > 0.0:
		_impact_sent = true
		impact.emit()
		if hitstop > 0.0:
			hitstop_requested.emit(hitstop)
	while _shakes_sent < shakes.size() and now >= float(shakes[_shakes_sent].t) and now > 0.0:
		shake_requested.emit(float(shakes[_shakes_sent].amplitude), float(shakes[_shakes_sent].duration))
		_shakes_sent += 1
	for tr in tracks:
		var n := get_node_or_null(tr.node)
		if n:
			var v: Variant = sample(tr.keys, now)
			n.set_indexed(tr.prop, v)
			if auto_hide and n is Node3D:
				if tr.prop in _FADE_PROPS:
					n.visible = float(v) > 0.0005
				elif tr.prop == "material_override:shader_parameter/progress":
					n.visible = float(v) < 0.999

static func sample(keys: Array, t: float) -> Variant:
	if t <= float(keys[0][0]):
		return keys[0][1]
	for i in range(1, keys.size()):
		var k1: Array = keys[i]
		if t <= float(k1[0]):
			var k0: Array = keys[i - 1]
			var span := float(k1[0]) - float(k0[0])
			var f := 1.0 if span <= 0.0 else (t - float(k0[0])) / span
			var curve: float = float(k1[2]) if k1.size() > 2 else 1.0
			return lerp(k0[1], k1[1], ease(f, curve))
	return keys[-1][1]
