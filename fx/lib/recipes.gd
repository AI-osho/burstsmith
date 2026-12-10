extends RefCounted
## BurstSmith recipes: fourteen effect kinds x three strengths (tier 1 light, 2 medium, 3 heavy), built from parts in
## a style. Every recipe returns an effect root (fx_runtime.gd) whose origin is the natural anchor point:
##   hit / guard: the contact point; dir = direction the blow travels.
##   explosion: centre of the blast; ground_y = distance down to the floor.
##   pickup: the item's centre.   land: the point between the feet on the floor.
##   slash: the swing pivot (shoulder); a0 -> a1 = swing angles in radians (screen space, y down).
##   defeat: the defeated body's centre.   charge: where the power gathers (a hand, a weapon).
##   muzzle: the muzzle (or the casting hand); dir = direction of the shot.
##   dash: between the feet on the floor; dir = direction of the move (up = a jump).
##   heal / levelup / teleport: between the feet on the floor.   slam: the impact point on the floor.

const Parts := preload("res://fx/lib/parts.gd")
const Parts3D := preload("res://fx/lib/parts3d.gd")
const Style := preload("res://fx/lib/style.gd")

const KINDS := ["hit", "guard", "explosion", "pickup", "land", "slash", "defeat", "muzzle", "dash", "heal", "levelup",
	"charge", "teleport", "slam"]
## Where each kind's origin sits: "contact" (a point on a body, about chest height), "centre" (a body's or item's
## centre, off the floor), "blast" (explosion centre, ground_y above the floor), "pivot" (a shoulder), "floor" (on the
## floor). Previews and tools place effects from this.
const ANCHOR := {"hit": "contact", "guard": "contact", "explosion": "blast", "pickup": "centre", "land": "floor",
	"slash": "pivot", "defeat": "centre", "muzzle": "contact", "dash": "floor", "heal": "floor", "levelup": "floor",
	"charge": "centre", "teleport": "floor", "slam": "floor"}

## style: a preset name ("ember", "arcane") or a full style dictionary (see style.gd).
## opts: kind options (dir, ground_y, a0, a1, radius) plus size, variant (0-3) and seed for the part library.
static func build(kind: String, tier: int, style: Variant = "ember", opts := {}) -> Node:
	var sd: Dictionary = Style.get_style(style) if style is String else style
	var P = (Parts3D if str(sd.get("target", "2d")) == "3d" else Parts).new(sd, opts)
	tier = clampi(tier, 1, 3)
	var fx: Node
	match kind:
		"hit": fx = hit(P, tier, opts.get("dir", Vector2.RIGHT))
		"guard": fx = guard(P, tier, opts.get("dir", Vector2.RIGHT))
		"explosion": fx = explosion(P, tier, opts.get("ground_y", 60.0))
		"pickup": fx = pickup(P, tier)
		"land": fx = land(P, tier)
		"slash": fx = slash(P, tier, opts.get("a0", -2.2), opts.get("a1", 0.1), opts.get("radius", 110.0))
		"defeat": fx = defeat(P, tier)
		"muzzle": fx = muzzle(P, tier, opts.get("dir", Vector2.RIGHT))
		"dash": fx = dash(P, tier, opts.get("dir", Vector2.RIGHT))
		"heal": fx = heal(P, tier)
		"levelup": fx = levelup(P, tier)
		"charge": fx = charge(P, tier)
		"teleport": fx = teleport(P, tier)
		"slam": fx = slam(P, tier)
		_:
			push_error("unknown effect kind: " + kind)
			return null
	P.finish(fx)
	# shake: recipes give screen pixels of a 2D game; scale it with the effect, drop shakes too small to see. The
	# 3D library turns it into metres (P.shake_unit).
	var shakes := []
	for sh in fx.shakes:
		var a: float = snappedf(float(sh.amplitude) * P.size_k, 0.1)
		if a >= 0.5:
			shakes.append({"t": sh.t, "amplitude": snappedf(a * P.shake_unit, 0.001), "duration": sh.duration})
	fx.shakes = shakes
	# smooth, mipmapped sampling even in pixel-art projects whose default filter is Nearest
	if fx is CanvasItem:
		fx.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	fx.set_meta("kind", kind)
	fx.set_meta("tier", tier)
	fx.set_meta("style", sd.get("name", "custom"))
	return fx

static func _pick(tier: int, values: Array) -> Variant:
	return values[tier - 1]

# ---------------------------------------------------------------- hit

static func hit(P, tier: int, dir: Vector2) -> Node:
	var s: float = P.size_k * _pick(tier, [0.65, 1.0, 1.35])
	var fx = P.new_effect("Hit%d" % tier, 0.75)
	var ang := dir.angle()
	fx.add_child(P.particles({"name": "Sparks", "amount": _pick(tier, [10, 18, 24]), "life": 0.5, "px": 40 * s,
		"align": true, "speed": [420 * s, 1000 * s], "damping": [1100 * s, 1600 * s], "dir": dir, "spread": 42.0,
		"gravity": Vector2(0, 600 * s), "radius": 3 * s, "fade": [[0, 1], [0.6, 0.9], [1, 0]], "shader": Parts.GLOW,
		"z": 8, "seed": 31, "life_rand": 0.5,
		"params": P.glow_params({"tint": P.pal.mid, "hdr": _pick(tier, [2.0, 2.5, 3.0]), "shape": 1, "thin": 20.0, "cool": 1.5})}))
	fx.add_child(P.particles({"name": "Glints", "amount": _pick(tier, [6, 10, 14]), "life": 0.3, "px": 14 * s,
		"speed": [60 * s, 260 * s], "damping": [500 * s, 700 * s], "dir": dir, "spread": 70.0, "radius": 10 * s,
		"fade": [[0, 1], [1, 0]], "shader": Parts.GLOW, "z": 8, "seed": 7,
		"params": P.glow_params({"tint": P.pal.hot, "hdr": 2.5, "shape": 0})}))
	if tier >= 2:
		fx.add_child(P.particles({"name": "Smoke", "amount": _pick(tier, [0, 4, 7]), "life": 0.7, "start": 0.03,
			"px": 56 * s, "grow": [[0, 0.5], [1, 1.3]], "speed": [60 * s, 160 * s], "damping": [300 * s, 400 * s],
			"dir": dir, "spread": 50.0, "gravity": Vector2(0, -40 * s), "radius": 6 * s, "spin": 40.0,
			"fade": [[0, 0.8], [1, 0]], "shader": Parts.SMOKE, "z": 4, "seed": 41,
			"params": P.smoke_params(Parts.SMOKE_ROUND, {"fire_glow": 2.0, "fire_fade": 10.0, "opacity": 0.7})}))
		P.add_shock(fx, 260 * s, _pick(tier, [0.0, 12.0, 18.0]), 0.24)
		P.add_shape(fx, "Speed", "speedlines", 170 * s, dir * 170 * s * 0.4, ang,
			[[0.0, 0.0, 0.85], [0.016, 1.0, 1.0], [0.13, 0.0, 1.2, 0.6]], {"hdr": 2.0, "tint": P.pal.hot}, 9)
	if tier >= 3:
		P.add_chroma(fx, 320 * s, 7.0, 0.12)
	if tier >= 3 or P.variant == 3:
		P.add_shape(fx, "Ring", "ring", 170 * s, Vector2.ZERO, 0.0,
			[[0.0, 0.0, 0.3], [0.03, 0.55, 0.6], [0.24, 0.0, 1.3, 0.5]], {"hdr": 1.2, "tint": P.pal.mid}, 9)
	P.add_shape(fx, "Burst", "burst", 130 * s, Vector2.ZERO, ang,
		[[0.0, 0.0, 0.5], [0.016, _pick(tier, [0.7, 0.9, 1.0]), 0.9], [0.1, 0.0, 1.3, 0.6]], {"hdr": 2.0, "tint": P.pal.mid}, 10)
	P.add_shape(fx, "Star", "star4", 150 * s, Vector2.ZERO, ang + 0.2,
		[[0.0, 0.0, 0.4], [0.016, 1.0, 1.0], [0.05, 0.6, 1.1], [0.12, 0.0, 1.25, 0.6]], {"hdr": 2.5}, 10)
	P.add_light(fx, 420 * s, [[0.0, 0.0], [0.016, _pick(tier, [0.15, 0.25, 0.35])], [0.2, 0.0, 0.5]])
	fx.hitstop = _pick(tier, [0.045, 0.075, 0.11])
	fx.shakes = [{"t": 0.0, "amplitude": _pick(tier, [2.0, 4.0, 7.0]), "duration": _pick(tier, [0.08, 0.12, 0.18])}]
	return fx

# ---------------------------------------------------------------- guard

static func guard(P, tier: int, dir: Vector2) -> Node:
	var s: float = P.size_k * _pick(tier, [0.7, 1.0, 1.3])
	var fx = P.new_effect("Guard%d" % tier, 0.65)
	var ang := dir.angle()
	var back := Vector2(-dir.x, -0.35).normalized()
	fx.add_child(P.particles({"name": "Sparks", "amount": _pick(tier, [12, 20, 28]), "life": 0.55, "px": 34 * s,
		"align": true, "speed": [300 * s, 760 * s], "damping": [500 * s, 700 * s], "dir": back, "spread": 55.0,
		"gravity": Vector2(0, 1100 * s), "radius": 4 * s, "fade": [[0, 1], [0.7, 0.9], [1, 0]], "shader": Parts.GLOW,
		"z": 8, "seed": 19, "life_rand": 0.45,
		"params": P.glow_params({"tint": P.pal.hot, "hdr": 3.0, "shape": 1, "thin": 22.0, "cool": 1.2})}))
	var shield_px: float = _pick(tier, [110.0, 150.0, 190.0]) * P.size_k * (1.2 if P.variant == 2 else 1.0)
	P.add_shape(fx, "Shield", "crescent_thick", shield_px, Vector2(-14 * s, 0).rotated(ang), ang,
		[[0.0, 0.0, 0.85], [0.016, 1.0, 1.0], [0.08, 0.7, 1.04], [0.26, 0.0, 1.12, 0.6]], {"hdr": 2.0, "core_power": 3.0}, 9)
	P.track(fx, "Shield", "material:shader_parameter/erode", [[0.05, 0.0], [0.26, 0.7]])
	P.add_shape(fx, "Star", "star4", _pick(tier, [70.0, 90.0, 115.0]) * P.size_k, Vector2.ZERO, 0.35,
		[[0.0, 0.0, 0.5], [0.016, 1.0, 1.0], [0.09, 0.0, 1.2, 0.6]], {"hdr": 3.0}, 10)
	if tier >= 2 or P.variant == 3:
		P.add_shape(fx, "Ring", "ring", 120 * s, Vector2.ZERO, 0.0,
			[[0.0, 0.0, 0.3], [0.03, 0.45, 0.6], [0.2, 0.0, 1.2, 0.5]], {"hdr": 1.0}, 9)
	P.add_light(fx, 300 * s, [[0.0, 0.0], [0.016, _pick(tier, [0.12, 0.2, 0.28])], [0.18, 0.0, 0.5]])
	fx.hitstop = _pick(tier, [0.04, 0.06, 0.085])
	fx.shakes = [{"t": 0.0, "amplitude": _pick(tier, [1.5, 3.0, 4.5]), "duration": 0.1}]
	return fx

# ---------------------------------------------------------------- explosion

static func explosion(P, tier: int, ground_y: float) -> Node:
	var s: float = P.size_k * _pick(tier, [0.55, 1.0, 1.6])
	var dur: float = _pick(tier, [1.8, 2.6, 3.4])
	var fx = P.new_effect("Explosion%d" % tier, dur)
	# ground_y <= 0: the blast happens in the air (no scorch, ground flames or floor dust; debris falls away)
	var grounded := ground_y > 0.0
	if not grounded:
		ground_y = 2000.0
	if grounded:
		P.add_scorch(fx, Vector2(260, 46) * s, Vector2(0, ground_y), dur)
	fx.add_child(P.particles({"name": "Smoke", "amount": _pick(tier, [12, 20, 30]), "life": dur * 0.92, "start": 0.08,
		"px": 150 * s, "size_min": 0.7, "size_max": 1.2, "grow": [[0, 0.4], [0.3, 1.0], [1, 1.6]],
		"speed": [50 * s, 200 * s], "damping": [110 * s, 170 * s], "dir": Vector2(0, -1), "spread": 80.0,
		"gravity": Vector2(0, -55 * s), "radius": 24 * s, "spin": 20.0, "fade": [[0, 0.0], [0.06, 1.0], [0.7, 0.9], [1, 0.0]],
		"shader": Parts.SMOKE, "z": 4, "seed": 21, "life_rand": 0.35,
		"params": P.smoke_params(Parts.SMOKE_ALL, {"fire_glow": 2.6, "fire_fade": 14.0})}))
	fx.add_child(P.particles({"name": "Fireball", "amount": _pick(tier, [10, 16, 24]), "life": 0.95, "px": 105 * s,
		"size_min": 0.75, "size_max": 1.25, "grow": [[0, 0.35], [0.15, 0.95], [1, 1.35]], "speed": [70 * s, 260 * s],
		"damping": [380 * s, 520 * s], "gravity": Vector2(0, -60 * s), "radius": 12 * s, "spin": 40.0,
		"shader": Parts.FIRE, "z": 6, "seed": 5, "life_rand": 0.3,
		"params": P.fire_params(Parts.FLAME_BODY, {"hdr": 5.0, "erode_start": 0.02, "erode_end": 1.05, "erode_power": 1.3, "cool": 1.0, "warp": 0.38})}))
	if tier >= 3:
		fx.add_child(P.particles({"name": "Fireball2", "amount": 14, "life": 0.9, "start": 0.14, "px": 120 * s,
			"size_min": 0.7, "size_max": 1.2, "grow": [[0, 0.4], [0.2, 1.0], [1, 1.3]], "speed": [60 * s, 200 * s],
			"damping": [300 * s, 420 * s], "dir": Vector2(0, -1), "spread": 60.0, "gravity": Vector2(0, -90 * s),
			"radius": 30 * s, "spin": 30.0, "shader": Parts.FIRE, "z": 6, "seed": 15, "life_rand": 0.3,
			"params": P.fire_params(Parts.FLAME_BODY, {"hdr": 4.0, "erode_start": 0.04, "erode_end": 1.05, "erode_power": 1.2, "cool": 1.1, "warp": 0.4})}))
	fx.add_child(P.particles({"name": "Tongues", "amount": _pick(tier, [6, 9, 13]), "life": 0.3, "px": 110 * s,
		"size_min": 0.7, "size_max": 1.2, "grow": [[0, 0.4], [0.25, 1.0], [1, 1.1]], "speed": [520 * s, 900 * s],
		"damping": [1500 * s, 1900 * s], "dir": Vector2(0, -1), "spread": 105.0, "radius": 10 * s, "align": true,
		"shader": Parts.FIRE, "z": 6, "seed": 45, "life_rand": 0.3,
		"params": P.fire_params(Parts.FLAME_TONGUE, {"hdr": 4.0, "heat_bias": 0.35, "squeeze": 1.5, "stretch": 1.0,
			"erode_start": 0.0, "erode_end": 1.1, "erode_power": 0.8, "cool": 1.0, "warp": 0.4})}))
	fx.add_child(P.particles({"name": "Core", "amount": 7, "life": 0.42, "px": 95 * s, "grow": [[0, 0.5], [0.2, 1.0], [1, 1.15]],
		"speed": [20 * s, 90 * s], "damping": [200 * s, 260 * s], "radius": 8 * s, "shader": Parts.FIRE, "z": 7, "seed": 9,
		"params": P.fire_params(1 << 4 | 1 << 2, {"hdr": 4.0, "heat_bias": 0.5, "erode_start": 0.0, "erode_end": 1.1, "cool": 0.8})}))
	if grounded: fx.add_child(P.particles({"name": "GroundFire", "amount": _pick(tier, [12, 26, 40]), "life": dur * 0.58, "start": 0.12,
		"px": 38 * s, "size_min": 0.6, "size_max": 1.3, "grow": [[0, 0.5], [0.3, 1.0], [1, 0.7]], "speed": [15 * s, 55 * s],
		"dir": Vector2(0, -1), "spread": 20.0, "gravity": Vector2(0, -90 * s), "box": Vector2(85, 4) * s,
		"explosive": 0.0, "life_rand": 0.65, "shader": Parts.FIRE, "z": 6, "seed": 61, "ground": true, "pos": Vector2(0, ground_y - 10 * s),
		"params": P.fire_params(Parts.FLAME_GROUND, {"hdr": 3.0, "heat_bias": 0.45, "stretch": 1.5, "erode_start": 0.05,
			"erode_end": 1.05, "cool": 0.9, "warp": 0.4})}))
	P.add_debris(fx, _pick(tier, [8, 16, 26]), Vector2(260, 620) * s, Vector2(5.0, 12.0) * s, ground_y, 77)
	for side in ([-1, 1] if grounded else []):
		fx.add_child(P.particles({"name": "Dust%s" % ("L" if side < 0 else "R"), "amount": _pick(tier, [5, 9, 13]),
			"life": 1.0, "start": 0.03, "px": 64 * s, "grow": [[0, 0.35], [1, 1.5]], "speed": [260 * s, 520 * s],
			"damping": [520 * s, 640 * s], "dir": Vector2(side, -0.08), "spread": 10.0, "gravity": Vector2(0, -30 * s),
			"radius": 8 * s, "spin": 30.0, "fade": [[0, 0.0], [0.08, 0.85], [1, 0.0]], "shader": Parts.SMOKE, "z": 5,
			"seed": 51 + side, "life_rand": 0.3, "pos": Vector2(0, ground_y - 14 * s), "ground": true,
			"params": P.smoke_params(Parts.SMOKE_ROUND, {"smoke_light": P.pal.smoke.lightened(0.35), "fire_glow": 0.0, "opacity": 0.75})}))
	fx.add_child(P.particles({"name": "Sparks", "amount": _pick(tier, [18, 34, 50]), "life": 0.85, "px": 40 * s,
		"align": true, "speed": [380 * s, 820 * s], "damping": [500 * s, 700 * s], "dir": Vector2(0, -1), "spread": 100.0,
		"gravity": Vector2(0, 520 * s), "radius": 10 * s, "fade": [[0, 1], [0.7, 0.8], [1, 0]], "shader": Parts.GLOW,
		"z": 8, "seed": 13, "life_rand": 0.45,
		"params": P.glow_params({"tint": P.pal.mid, "hdr": 6.0, "shape": 1, "thin": 18.0, "cool": 1.4})}))
	fx.add_child(P.particles({"name": "Embers", "amount": _pick(tier, [14, 26, 40]), "life": dur * 0.77, "start": 0.12,
		"px": 9 * s, "speed": [40 * s, 160 * s], "damping": [30 * s, 60 * s], "gravity": Vector2(0, -45 * s),
		"radius": 40 * s, "turbulence": 1.2, "fade": [[0, 0], [0.08, 1], [0.7, 0.8], [1, 0]], "shader": Parts.GLOW,
		"z": 8, "seed": 17, "explosive": 0.6, "life_rand": 0.5,
		"params": P.glow_params({"tint": P.pal.mid, "core": P.pal.hot, "hdr": 5.0, "shape": 0, "flicker": 1.0, "cool": 1.2})}))
	P.add_haze(fx, Vector2(300, 340) * s, Vector2(0, -110 * s),
		[[0.05, 0.0], [0.2, 1.0, 0.5], [dur * 0.62, 0.45], [dur * 0.92, 0.0]], dur)
	P.add_shock(fx, 560 * s, 26.0, 0.42)
	fx.add_child(P.rect("Flash", Vector2(300, 300) * s, Parts.FLASH, {"core": P.pal.core, "tint": P.pal.hot,
		"intensity": 0.0, "spread": 0.3, "rays": 0.5, "hdr": 3.0 * P.hdr_scale}, 10))
	P.track(fx, "Flash", "material:shader_parameter/intensity", [[0.0, 0.0], [0.016, 1.0], [0.05, 0.6], [0.16, 0.0, 0.5]])
	P.track(fx, "Flash", "material:shader_parameter/spread", [[0.0, 0.35], [0.1, 0.9, 0.4]])
	if tier >= 2:
		P.add_shape(fx, "Star", "star4", 190 * s, Vector2.ZERO, 0.0,
			[[0.0, 0.0, 0.5], [0.016, 0.7, 1.0], [0.09, 0.0, 1.25, 0.6]], {"hdr": 1.6}, 10)
	P.add_light(fx, 760 * s, [[0.0, 0.0], [0.016, _pick(tier, [1.0, 1.4, 1.7])], [0.2, 0.6, 0.5], [0.8, 0.28, 0.7], [dur * 0.73, 0.0]])
	fx.shakes = [{"t": 0.0, "amplitude": _pick(tier, [5.0, 10.0, 16.0]), "duration": _pick(tier, [0.25, 0.35, 0.5])}]
	return fx

# ---------------------------------------------------------------- pickup

static func pickup(P, tier: int) -> Node:
	var s: float = P.size_k * _pick(tier, [0.8, 1.0, 1.3])
	var fx = P.new_effect("Pickup%d" % tier, 1.1)
	fx.add_child(P.particles({"name": "Sparkles", "amount": _pick(tier, [10, 16, 24]), "life": 0.9, "px": 10 * s,
		"speed": [60 * s, 170 * s], "damping": [60 * s, 120 * s], "dir": Vector2(0, -1), "spread": 70.0,
		"gravity": Vector2(0, -50 * s), "radius": 14 * s, "fade": [[0, 0], [0.1, 1], [0.7, 0.8], [1, 0]],
		"shader": Parts.GLOW, "z": 8, "seed": 23, "life_rand": 0.4,
		"params": P.glow_params({"tint": P.pal.hot, "hdr": 4.0, "shape": 0, "flicker": 1.0, "cool": 0.8})}))
	fx.add_child(P.particles({"name": "Rays", "amount": _pick(tier, [6, 8, 12]), "life": 0.35, "px": 34 * s,
		"align": true, "speed": [200 * s, 360 * s], "damping": [500 * s, 700 * s], "spread": 180.0, "radius": 6 * s,
		"fade": [[0, 1], [1, 0]], "shader": Parts.GLOW, "z": 8, "seed": 27,
		"params": P.glow_params({"tint": P.pal.hot, "hdr": 3.0, "shape": 1, "thin": 18.0})}))
	P.add_shape(fx, "Orb", "orb", _pick(tier, [70.0, 90.0, 120.0]) * P.size_k, Vector2.ZERO, 0.0,
		[[0.0, 0.0, 0.6], [0.04, 0.9, 1.0], [0.4, 0.0, 1.6, 0.6]], {"hdr": 1.5, "core_power": 3.0}, 9)
	P.add_shape(fx, "Ring", "ring", _pick(tier, [90.0, 130.0, 180.0]) * P.size_k * (1.35 if P.variant == 2 else 1.0), Vector2.ZERO, 0.0,
		[[0.0, 0.0, 0.3], [0.05, 0.7, 0.6], [0.38, 0.0, 1.4, 0.5]], {"hdr": 1.2}, 9)
	P.add_shape(fx, "Star", "star4", _pick(tier, [80.0, 110.0, 150.0]) * P.size_k, Vector2.ZERO, 0.0,
		[[0.0, 0.0, 0.2], [0.06, 1.0, 1.0], [0.32, 0.0, 0.5, 0.5]], {"hdr": 3.0}, 10)
	P.track(fx, "Star", "rotation", [[0.0, 0.0], [0.32, 0.6]])
	if tier >= 2:
		P.add_shape(fx, "Star2", "star4", _pick(tier, [0.0, 70.0, 100.0]) * P.size_k, Vector2(14, -10) * s, 0.785,
			[[0.06, 0.0, 0.2], [0.12, 0.8, 1.0], [0.36, 0.0, 0.5, 0.5]], {"hdr": 2.5}, 10)
	P.add_light(fx, 300 * s, [[0.0, 0.0], [0.04, _pick(tier, [0.3, 0.45, 0.6])], [0.6, 0.0, 0.6]])
	return fx

# ---------------------------------------------------------------- land

static func land(P, tier: int) -> Node:
	var s: float = P.size_k * _pick(tier, [0.7, 1.0, 1.35])
	var fx = P.new_effect("Land%d" % tier, 1.1)
	var dust: Color = P.pal.smoke.lightened(0.55)
	for side in [-1, 1]:
		fx.add_child(P.particles({"name": "Dust%s" % ("L" if side < 0 else "R"), "amount": _pick(tier, [4, 7, 10]),
			"life": _pick(tier, [0.6, 0.8, 1.0]), "px": 60 * s, "grow": [[0, 0.35], [1, 1.6]],
			"speed": [130 * s, 300 * s], "damping": [300 * s, 420 * s], "dir": Vector2(side, -0.12), "spread": 14.0,
			"gravity": Vector2(0, -25 * s), "radius": 6 * s, "spin": 40.0, "fade": [[0, 0.0], [0.08, 0.8], [1, 0.0]],
			"shader": Parts.SMOKE, "z": 5, "seed": 33 + side, "life_rand": 0.3, "pos": Vector2(18 * side * s, -10 * s), "ground": true,
			"params": P.smoke_params(Parts.SMOKE_ROUND, {"smoke_light": dust, "smoke_dark": P.pal.smoke.darkened(0.3),
				"fire_glow": 0.0, "opacity": 0.6, "edge": 0.25})}))
	fx.add_child(P.particles({"name": "Puff", "amount": _pick(tier, [2, 3, 5]), "life": 0.7, "px": 54 * s,
		"grow": [[0, 0.5], [1, 1.3]], "speed": [20 * s, 60 * s], "damping": [60 * s, 90 * s], "dir": Vector2(0, -1),
		"spread": 40.0, "radius": 10 * s, "spin": 20.0, "fade": [[0, 0.0], [0.1, 0.6], [1, 0.0]], "shader": Parts.SMOKE,
		"z": 4, "seed": 37, "pos": Vector2(0, -16 * s),
		"params": P.smoke_params(Parts.SMOKE_ROUND, {"smoke_light": dust, "smoke_dark": P.pal.smoke.darkened(0.6),
			"fire_glow": 0.0, "opacity": 0.55})}))
	if tier >= 2:
		P.add_debris(fx, _pick(tier, [0, 6, 10]), Vector2(140, 300) * s, Vector2(1.6, 3.4) * s, 0.0, 91, 80.0, 0.0, 0.9)
	if tier >= 3:
		P.add_shock(fx, 260 * s, 12.0, 0.3, Vector2(0, -6))
		P.set_param(fx, "Shock", "squash", 0.35)
	fx.shakes = [{"t": 0.0, "amplitude": _pick(tier, [0.0, 2.0, 4.5]), "duration": 0.12}]
	return fx

# ---------------------------------------------------------------- slash

static func slash(P, tier: int, a0: float, a1: float, radius: float) -> Node:
	var s: float = P.size_k * _pick(tier, [0.9, 1.0, 1.1])
	var r := radius * s
	var fx = P.new_effect("Slash%d" % tier, 0.55)
	var am := (a0 + a1) * 0.5
	var mid := Vector2.from_angle(am) * r
	var sweep := 1.0 if a1 > a0 else -1.0
	# The painted crescents bulge towards -x. Measured on the masks: crescent_thin's outer edge is a circle of
	# radius 0.443 x size centred 0.113 x size from the mask centre away from the bulge, its front tip 96 degrees
	# from the bulge; crescent_thick: radius 0.377, centred 0.053 towards the bulge, front tip 118 degrees.
	# Place each so the circle centre is the swing pivot and the front tip ends where the swing ends (a1).
	var bt := a1 - 1.68 * sweep
	var size_t := r / 0.443
	var arc = P.add_shape(fx, "Arc", "crescent_thin", size_t, Vector2.from_angle(bt) * 0.113 * size_t, bt + PI,
		[[0.0, 0.0, 0.97], [0.02, _pick(tier, [0.6, 0.75, 0.9]), 1.0], [0.1, 0.5, 1.02], [0.26, 0.0, 1.04, 0.6]],
		{"hdr": _pick(tier, [1.0, 1.4, 1.8]), "core_power": 2.5, "tint": P.pal.hot}, 7)
	arc.flip_v = sweep < 0.0
	P.track(fx, "Arc", "rotation", [[0.0, bt + PI - 0.12 * sweep], [0.1, bt + PI, 0.5]])
	P.track(fx, "Arc", "material:shader_parameter/erode", [[0.06, 0.0], [0.26, 0.7]])
	if P.variant == 3:
		# double slash: a second, inner thin trail just behind the first
		var size_i := r * 0.78 / 0.443
		var arc_i = P.add_shape(fx, "ArcInner", "crescent_thin", size_i, Vector2.from_angle(bt) * 0.113 * size_i, bt + PI,
			[[0.03, 0.0, 0.97], [0.05, _pick(tier, [0.5, 0.6, 0.7]), 1.0], [0.27, 0.0, 1.04, 0.6]],
			{"hdr": _pick(tier, [0.9, 1.2, 1.5]), "core_power": 2.5, "tint": P.pal.mid}, 7)
		arc_i.flip_v = sweep < 0.0
		P.track(fx, "ArcInner", "rotation", [[0.03, bt + PI - 0.12 * sweep], [0.13, bt + PI, 0.5]])
	var thick: float = 0.0 if P.variant == 1 else (_pick(tier, [0.35, 0.35, 0.5]) * (1.7 if P.variant == 2 else 1.0))
	if (tier >= 2 or P.variant == 2) and thick > 0.0:
		var bk := a1 - 2.06 * sweep
		var size_k := r * 1.02 / 0.377
		var arc2 = P.add_shape(fx, "Arc2", "crescent_thick", size_k, -Vector2.from_angle(bk) * 0.053 * size_k, bk + PI,
			[[0.0, 0.0, 0.97], [0.03, thick, 1.0], [0.24, 0.0, 1.04, 0.6]],
			{"hdr": 0.8, "core_power": 3.0, "tint": P.pal.mid}, 6)
		arc2.flip_v = sweep < 0.0
		P.track(fx, "Arc2", "rotation", [[0.0, bk + PI - 0.16 * sweep], [0.12, bk + PI, 0.5]])
		P.track(fx, "Arc2", "material:shader_parameter/erode", [[0.05, 0.0], [0.24, 0.7]])
	var tangent := Vector2.from_angle(am + PI * 0.5 * sweep)
	fx.add_child(P.particles({"name": "Embers", "amount": _pick(tier, [6, 12, 20]), "life": 0.5, "start": 0.03,
		"px": 9 * s, "speed": [60 * s, 220 * s], "damping": [200 * s, 300 * s], "dir": tangent, "spread": 50.0,
		"gravity": Vector2(0, 120 * s), "radius": r * 0.45, "pos": mid * 0.9, "fade": [[0, 1], [1, 0]],
		"shader": Parts.GLOW, "z": 8, "seed": 43, "life_rand": 0.4,
		"params": P.glow_params({"tint": P.pal.mid, "core": P.pal.hot, "hdr": 3.0, "shape": 0, "flicker": 1.0})}))
	if tier >= 3:
		P.add_haze(fx, Vector2(2.2, 2.2) * r, mid * 0.5, [[0.02, 0.0], [0.1, 0.8, 0.5], [0.5, 0.0]], 0.55)
	P.add_light(fx, 5.0 * r, [[0.0, 0.0], [0.04, _pick(tier, [0.1, 0.16, 0.24])], [0.3, 0.0, 0.5]])
	return fx

# ---------------------------------------------------------------- defeat

## An enemy goes down: a pop of light, a smoke puff bursting out, sparkles and (stronger tiers) rising wisps.
static func defeat(P, tier: int) -> Node:
	var s: float = P.size_k * _pick(tier, [0.75, 1.0, 1.35])
	var dur: float = _pick(tier, [0.9, 1.1, 1.4])
	var fx = P.new_effect("Defeat%d" % tier, dur)
	fx.add_child(P.particles({"name": "Puff", "amount": _pick(tier, [8, 12, 18]), "life": dur * 0.75, "px": 70 * s,
		"size_min": 0.7, "size_max": 1.2, "grow": [[0, 0.3], [0.25, 1.0], [1, 1.35]], "speed": [120 * s, 320 * s],
		"damping": [380 * s, 520 * s], "spread": 180.0, "gravity": Vector2(0, -30 * s), "radius": 10 * s, "spin": 60.0,
		"fade": [[0, 0.0], [0.05, 0.95], [0.6, 0.8], [1, 0.0]], "shader": Parts.SMOKE, "z": 5, "seed": 63, "life_rand": 0.3,
		"params": P.smoke_params(Parts.SMOKE_ROUND, {"smoke_light": P.pal.smoke.lightened(0.5), "fire_glow": 1.2,
			"fire_fade": 8.0, "opacity": 0.85})}))
	fx.add_child(P.particles({"name": "Sparkles", "amount": _pick(tier, [10, 16, 24]), "life": 0.7, "px": 11 * s,
		"speed": [180 * s, 420 * s], "damping": [300 * s, 420 * s], "spread": 180.0, "gravity": Vector2(0, 260 * s),
		"radius": 8 * s, "fade": [[0, 1], [0.7, 0.8], [1, 0]], "shader": Parts.GLOW, "z": 8, "seed": 65, "life_rand": 0.4,
		"params": P.glow_params({"tint": P.pal.hot, "hdr": 4.0, "shape": 0, "flicker": 1.0, "cool": 1.0})}))
	if tier >= 2:
		fx.add_child(P.particles({"name": "Wisps", "amount": _pick(tier, [0, 5, 9]), "life": 1.0, "start": 0.12,
			"px": 18 * s, "speed": [30 * s, 80 * s], "dir": Vector2(0, -1), "spread": 30.0, "gravity": Vector2(0, -160 * s),
			"radius": 16 * s, "turbulence": 0.8, "explosive": 0.4, "fade": [[0, 0], [0.15, 0.9], [1, 0]],
			"shader": Parts.GLOW, "z": 8, "seed": 67, "life_rand": 0.3,
			"params": P.glow_params({"tint": P.pal.hot, "core": P.pal.core, "hdr": 3.0, "shape": 0, "flicker": 0.5})}))
		P.add_shape(fx, "Ring", "ring", 150 * s, Vector2.ZERO, 0.0,
			[[0.02, 0.0, 0.3], [0.06, 0.6, 0.7], [0.3, 0.0, 1.4, 0.5]], {"hdr": 1.2, "tint": P.pal.mid}, 9)
	if tier >= 3:
		P.add_shock(fx, 320 * s, 14.0, 0.3)
		P.add_debris(fx, 8, Vector2(120, 260) * s, Vector2(2.0, 4.0) * s, 2000.0, 69, 90.0, 2.0, 1.0)
	P.add_shape(fx, "Burst", "burst", 120 * s, Vector2.ZERO, 0.0,
		[[0.0, 0.0, 0.5], [0.016, 0.8, 0.9], [0.1, 0.0, 1.25, 0.6]], {"hdr": 2.0, "tint": P.pal.mid}, 10)
	P.add_shape(fx, "Star", "star4", 140 * s, Vector2.ZERO, 0.0,
		[[0.0, 0.0, 0.4], [0.016, 1.0, 1.0], [0.12, 0.0, 1.3, 0.6]], {"hdr": 2.5}, 10)
	P.add_light(fx, 320 * s, [[0.0, 0.0], [0.016, _pick(tier, [0.25, 0.35, 0.5])], [0.3, 0.0, 0.5]])
	fx.hitstop = _pick(tier, [0.0, 0.05, 0.08])
	fx.shakes = [{"t": 0.0, "amplitude": _pick(tier, [1.5, 3.0, 5.0]), "duration": 0.15}]
	return fx

# ---------------------------------------------------------------- muzzle

## A shot or a cast leaves the muzzle: a flash along the shot, flame tongues, sparks and a drifting puff.
static func muzzle(P, tier: int, dir: Vector2) -> Node:
	var s: float = P.size_k * _pick(tier, [0.6, 1.0, 1.4])
	var dur: float = _pick(tier, [0.3, 0.4, 0.5])
	var fx = P.new_effect("Muzzle%d" % tier, dur)
	var ang := dir.angle()
	fx.add_child(P.particles({"name": "Tongues", "amount": _pick(tier, [4, 6, 9]), "life": 0.14, "px": 60 * s,
		"size_min": 0.7, "size_max": 1.2, "grow": [[0, 0.5], [0.3, 1.0], [1, 0.8]], "speed": [500 * s, 900 * s],
		"damping": [3000 * s, 4000 * s], "dir": dir, "spread": 18.0, "radius": 3 * s, "align": true,
		"shader": Parts.FIRE, "z": 7, "seed": 71, "life_rand": 0.3,
		"params": P.fire_params(Parts.FLAME_TONGUE, {"hdr": 4.0, "heat_bias": 0.4, "squeeze": 1.5, "stretch": 1.0,
			"erode_start": 0.0, "erode_end": 1.1, "erode_power": 0.8, "cool": 0.9, "warp": 0.3})}))
	fx.add_child(P.particles({"name": "Sparks", "amount": _pick(tier, [4, 8, 12]), "life": 0.3, "px": 26 * s,
		"align": true, "speed": [400 * s, 900 * s], "damping": [800 * s, 1200 * s], "dir": dir, "spread": 25.0,
		"gravity": Vector2(0, 400 * s), "radius": 3 * s, "fade": [[0, 1], [1, 0]], "shader": Parts.GLOW, "z": 8,
		"seed": 73, "life_rand": 0.4, "params": P.glow_params({"tint": P.pal.hot, "hdr": 3.0, "shape": 1, "thin": 18.0})}))
	fx.add_child(P.particles({"name": "Smoke", "amount": _pick(tier, [2, 4, 6]), "start": 0.03, "life": dur,
		"px": 40 * s, "grow": [[0, 0.4], [1, 1.5]], "speed": [60 * s, 180 * s], "damping": [250 * s, 350 * s], "dir": dir,
		"spread": 25.0, "gravity": Vector2(0, -50 * s), "radius": 6 * s, "spin": 30.0, "pos": dir * 20 * s,
		"fade": [[0, 0.0], [0.1, 0.6], [1, 0.0]], "shader": Parts.SMOKE, "z": 4, "seed": 75, "life_rand": 0.3,
		"params": P.smoke_params(Parts.SMOKE_ROUND, {"fire_glow": 1.5, "fire_fade": 10.0, "opacity": 0.6})}))
	if tier >= 2:
		P.add_shape(fx, "Speed", "speedlines", 110 * s, dir * 60 * s, ang + PI,
			[[0.0, 0.0, 0.8], [0.016, 0.8, 1.0], [0.1, 0.0, 1.2, 0.6]], {"hdr": 2.0, "tint": P.pal.hot}, 9)
	if tier >= 3:
		P.add_shock(fx, 180 * s, 10.0, 0.18, dir * 20 * s)
	P.add_shape(fx, "Flash", "lens", 130 * s, dir * 34 * s, ang,
		[[0.0, 0.0, 0.6], [0.016, 1.0, 1.0], [0.05, 0.45, 1.1], [0.12, 0.0, 1.2, 0.6]], {"hdr": 3.0}, 10)
	P.add_shape(fx, "Star", "star4", 70 * s, dir * 8 * s, ang,
		[[0.0, 0.0, 0.5], [0.016, 1.0, 1.0], [0.08, 0.0, 1.2, 0.6]], {"hdr": 3.0}, 10)
	P.add_light(fx, 260 * s, [[0.0, 0.0], [0.016, _pick(tier, [0.3, 0.45, 0.6])], [0.1, 0.0, 0.5]])
	fx.shakes = [{"t": 0.0, "amplitude": _pick(tier, [1.0, 2.0, 4.0]), "duration": 0.08}]
	return fx

# ---------------------------------------------------------------- dash

## Dust kicked up when a character dashes (a trail behind it) or jumps (dir pointing up: dust to both sides and
## streaks rising).
static func dash(P, tier: int, dir: Vector2) -> Node:
	var s: float = P.size_k * _pick(tier, [0.7, 1.0, 1.35])
	var dur: float = _pick(tier, [0.7, 0.9, 1.1])
	var fx = P.new_effect("Dash%d" % tier, dur)
	var dust: Color = P.pal.smoke.lightened(0.32)
	var dust_params := {"smoke_light": dust, "smoke_dark": P.pal.smoke.darkened(0.35), "fire_glow": 0.0, "opacity": 0.9,
		"edge": 0.25}
	var jump := dir.y < -0.7
	if jump:
		for side in [-1, 1]:
			fx.add_child(P.particles({"name": "Dust%s" % ("L" if side < 0 else "R"), "amount": _pick(tier, [3, 5, 8]),
				"life": _pick(tier, [0.45, 0.6, 0.75]), "px": 60 * s, "grow": [[0, 0.35], [1, 1.6]],
				"speed": [160 * s, 320 * s], "damping": [360 * s, 480 * s], "dir": Vector2(side, -0.1), "spread": 12.0,
				"gravity": Vector2(0, -25 * s), "radius": 5 * s, "spin": 40.0, "fade": [[0, 0.0], [0.08, 0.8], [1, 0.0]],
				"shader": Parts.SMOKE, "z": 5, "seed": 81 + side, "life_rand": 0.3, "pos": Vector2(10 * side * s, -8 * s),
				"ground": true, "params": P.smoke_params(Parts.SMOKE_ROUND, dust_params)}))
		fx.add_child(P.particles({"name": "Streaks", "amount": _pick(tier, [4, 7, 10]), "life": 0.3, "px": 40 * s,
			"align": true, "speed": [300 * s, 520 * s], "damping": [600 * s, 900 * s], "dir": Vector2(0, -1), "spread": 8.0,
			"box": Vector2(22, 2) * s, "pos": Vector2(0, -10 * s), "fade": [[0, 0.9], [1, 0]], "shader": Parts.GLOW,
			"z": 6, "seed": 83, "params": P.glow_params({"tint": dust, "core": dust.lightened(0.4), "hdr": 1.2, "shape": 1,
				"thin": 16.0})}))
		P.add_shape(fx, "Ring", "ring", 120 * s, Vector2(0, -2 * s), 0.0,
			[[0.0, 0.0, 0.3], [0.03, 0.45, 0.7], [0.3, 0.0, 1.4, 0.5]], {"hdr": 0.9, "tint": dust, "core": dust.lightened(0.3)},
			4, 0.3)
	else:
		var back := Vector2(-signf(dir.x) if dir.x != 0.0 else -1.0, 0.0)
		fx.add_child(P.particles({"name": "Kick", "amount": _pick(tier, [5, 8, 12]), "life": _pick(tier, [0.5, 0.7, 0.9]),
			"px": 66 * s, "grow": [[0, 0.3], [1, 1.6]], "speed": [200 * s, 420 * s], "damping": [420 * s, 560 * s],
			"dir": Vector2(back.x, -0.15), "spread": 14.0, "gravity": Vector2(0, -20 * s), "radius": 6 * s, "spin": 40.0,
			"fade": [[0, 0.0], [0.08, 0.8], [1, 0.0]], "shader": Parts.SMOKE, "z": 5, "seed": 85, "life_rand": 0.3,
			"pos": Vector2(6 * back.x * s, -10 * s), "params": P.smoke_params(Parts.SMOKE_ROUND, dust_params)}))
		fx.add_child(P.particles({"name": "Puff", "amount": _pick(tier, [2, 3, 4]), "life": 0.6, "px": 44 * s,
			"grow": [[0, 0.5], [1, 1.3]], "speed": [20 * s, 60 * s], "damping": [60 * s, 90 * s], "dir": Vector2(0, -1),
			"spread": 40.0, "radius": 8 * s, "spin": 20.0, "fade": [[0, 0.0], [0.1, 0.55], [1, 0.0]], "shader": Parts.SMOKE,
			"z": 4, "seed": 87, "pos": Vector2(0, -14 * s), "params": P.smoke_params(Parts.SMOKE_ROUND, dust_params)}))
		P.add_shape(fx, "Speed", "speedlines", 150 * s, Vector2(back.x * 70 * s, -45 * s), dir.angle(),
			[[0.0, 0.0, 0.8], [0.03, 0.8, 1.0], [0.25, 0.0, 1.15, 0.6]], {"hdr": 1.0, "tint": dust, "core": dust.lightened(0.4)}, 6)
		if tier >= 3:
			fx.add_child(P.particles({"name": "Streaks", "amount": 8, "life": 0.3, "px": 44 * s, "align": true,
				"speed": [500 * s, 800 * s], "damping": [900 * s, 1200 * s], "dir": back, "spread": 6.0,
				"box": Vector2(4, 30) * s, "pos": Vector2(back.x * 20 * s, -40 * s), "fade": [[0, 0.9], [1, 0]],
				"shader": Parts.GLOW, "z": 6, "seed": 89,
				"params": P.glow_params({"tint": dust, "core": dust.lightened(0.4), "hdr": 1.2, "shape": 1, "thin": 16.0})}))
	if tier >= 2:
		P.add_debris(fx, _pick(tier, [0, 4, 7]), Vector2(120, 220) * s, Vector2(1.5, 3.0) * s, 0.0, 91, 50.0, 0.0, 0.8)
	fx.shakes = [{"t": 0.0, "amplitude": _pick(tier, [0.0, 1.5, 3.0]), "duration": 0.1}]
	return fx

# ---------------------------------------------------------------- heal

## Health comes back: a ring on the floor, a soft glow around the body and light rising.
static func heal(P, tier: int) -> Node:
	var s: float = P.size_k * _pick(tier, [0.75, 1.0, 1.3])
	var dur: float = _pick(tier, [1.2, 1.5, 1.8])
	var fx = P.new_effect("Heal%d" % tier, dur)
	P.add_shape(fx, "FloorRing", "ring", 170 * s, Vector2(0, -2 * s), 0.0,
		[[0.0, 0.0, 0.4], [0.08, 0.7, 0.85], [dur * 0.6, 0.35, 1.05], [dur * 0.9, 0.0, 1.15, 0.6]],
		{"hdr": 2.2, "tint": P.pal.mid}, 4, 0.32)
	P.add_shape(fx, "Aura", "orb", 190 * s, Vector2(0, -75 * s), 0.0,
		[[0.0, 0.0, 0.7], [0.15, 0.2, 1.0], [dur * 0.6, 0.1, 1.05], [dur * 0.9, 0.0, 1.1]],
		{"hdr": 0.8, "core": P.pal.hot, "tint": P.pal.mid}, 3)
	fx.add_child(P.particles({"name": "Rising", "amount": _pick(tier, [14, 22, 32]), "life": dur * 0.55, "explosive": 0.3,
		"px": 15 * s, "speed": [40 * s, 110 * s], "dir": Vector2(0, -1), "spread": 12.0, "gravity": Vector2(0, -90 * s),
		"box": Vector2(55, 4) * s, "pos": Vector2(0, -6 * s), "fade": [[0, 0], [0.15, 1], [0.75, 0.8], [1, 0]],
		"shader": Parts.GLOW, "z": 8, "seed": 101, "life_rand": 0.3,
		"params": P.glow_params({"tint": P.pal.hot, "hdr": 4.0, "shape": 0, "flicker": 1.0, "cool": 0.8})}))
	fx.add_child(P.particles({"name": "Streaks", "amount": _pick(tier, [6, 10, 14]), "life": 0.6, "explosive": 0.3,
		"px": 46 * s, "align": true, "speed": [160 * s, 260 * s], "damping": [100 * s, 160 * s], "dir": Vector2(0, -1),
		"spread": 4.0, "box": Vector2(50, 4) * s, "pos": Vector2(0, -4 * s), "fade": [[0, 0], [0.2, 0.9], [1, 0]],
		"shader": Parts.GLOW, "z": 7, "seed": 103, "life_rand": 0.3,
		"params": P.glow_params({"tint": P.pal.mid, "hdr": 3.5, "shape": 1, "thin": 14.0})}))
	if tier >= 2:
		fx.add_child(P.particles({"name": "Glints", "amount": _pick(tier, [0, 4, 7]), "life": 0.6, "start": 0.25,
			"px": 22 * s, "speed": [10 * s, 40 * s], "spread": 180.0, "radius": 50 * s, "pos": Vector2(0, -80 * s),
			"fade": [[0, 0], [0.3, 1], [1, 0]], "shader": Parts.GLOW, "z": 9, "seed": 105, "explosive": 0.5,
			"params": P.glow_params({"tint": P.pal.hot, "hdr": 4.0, "shape": 0, "flicker": 1.0})}))
	if tier >= 3:
		P.add_shape(fx, "Star", "star4", 110 * s, Vector2(0, -150 * s), 0.0,
			[[0.25, 0.0, 0.3], [0.35, 0.9, 1.0], [0.7, 0.0, 1.2, 0.6]], {"hdr": 2.5}, 10)
	P.add_light(fx, 300 * s, [[0.0, 0.0], [0.15, _pick(tier, [0.3, 0.45, 0.6])], [dur * 0.8, 0.0, 0.6]])
	return fx

# ---------------------------------------------------------------- level up

## Power rises: a pillar of light, two rings running out over the floor, a star and a burst of sparkles on top.
static func levelup(P, tier: int) -> Node:
	var s: float = P.size_k * _pick(tier, [0.8, 1.0, 1.3])
	var dur: float = _pick(tier, [1.1, 1.3, 1.45])
	var fx = P.new_effect("LevelUp%d" % tier, dur)
	fx.add_child(P.rect("Column", Vector2(90, 360) * s, Parts.FLASH, {"core": P.pal.core, "tint": P.pal.hot,
		"intensity": 0.0, "spread": 0.45, "rays": 0.0, "hdr": 2.0 * P.hdr_scale}, 6))
	P.move(fx.get_node("Column"), Vector2(0, -150 * s))
	P.track(fx, "Column", "material:shader_parameter/intensity", [[0.0, 0.0], [0.06, 0.9], [0.3, 0.6], [dur * 0.7, 0.0, 0.6]])
	P.add_shape(fx, "Pillar", "lens", 340 * s, Vector2(0, -120 * s), -PI * 0.5,
		[[0.0, 0.0, 0.3], [0.06, 0.9, 0.8], [0.3, 0.7, 1.0], [dur * 0.7, 0.0, 1.1, 0.6]], {"hdr": 2.5}, 9)
	P.add_shape(fx, "Ring", "ring", 200 * s, Vector2(0, -2 * s), 0.0,
		[[0.0, 0.0, 0.2], [0.05, 0.8, 0.6], [0.6, 0.0, 1.5, 0.5]], {"hdr": 1.4, "tint": P.pal.mid}, 4, 0.32)
	if tier >= 2:
		P.add_shape(fx, "Ring2", "ring", 200 * s, Vector2(0, -2 * s), 0.0,
			[[0.25, 0.0, 0.2], [0.3, 0.7, 0.6], [0.85, 0.0, 1.5, 0.5]], {"hdr": 1.2, "tint": P.pal.hot}, 4, 0.32)
	P.add_shape(fx, "Star", "star4", 150 * s, Vector2(0, -160 * s), 0.0,
		[[0.2, 0.0, 0.3], [0.28, 1.0, 1.0], [0.6, 0.0, 1.3, 0.6]], {"hdr": 3.0}, 10)
	fx.add_child(P.particles({"name": "Sparkles", "amount": _pick(tier, [14, 22, 32]), "start": 0.25, "life": 1.0,
		"px": 11 * s, "pos": Vector2(0, -150 * s), "speed": [120 * s, 320 * s], "damping": [200 * s, 300 * s],
		"spread": 180.0, "gravity": Vector2(0, 180 * s), "radius": 10 * s, "fade": [[0, 1], [0.7, 0.8], [1, 0]],
		"shader": Parts.GLOW, "z": 8, "seed": 111, "life_rand": 0.4,
		"params": P.glow_params({"tint": P.pal.hot, "hdr": 4.0, "shape": 0, "flicker": 1.0})}))
	fx.add_child(P.particles({"name": "Streaks", "amount": _pick(tier, [8, 14, 20]), "life": 0.7, "explosive": 0.4,
		"px": 50 * s, "align": true, "speed": [300 * s, 520 * s], "damping": [200 * s, 300 * s], "dir": Vector2(0, -1),
		"spread": 3.0, "box": Vector2(60, 4) * s, "pos": Vector2(0, -4 * s), "fade": [[0, 0], [0.15, 1], [1, 0]],
		"shader": Parts.GLOW, "z": 7, "seed": 113, "life_rand": 0.3,
		"params": P.glow_params({"tint": P.pal.mid, "hdr": 3.0, "shape": 1, "thin": 18.0})}))
	P.add_light(fx, 420 * s, [[0.0, 0.0], [0.06, _pick(tier, [0.5, 0.7, 0.9])], [dur * 0.75, 0.0, 0.6]])
	fx.shakes = [{"t": 0.25, "amplitude": _pick(tier, [0.0, 0.0, 2.0]), "duration": 0.15}]
	return fx

# ---------------------------------------------------------------- charge

## Power gathers in, then releases: streaks pulled into a growing orb, then a flash, a ring and a burst of sparks.
static func charge(P, tier: int) -> Node:
	var s: float = P.size_k * _pick(tier, [0.7, 1.0, 1.3])
	var dur: float = _pick(tier, [1.0, 1.2, 1.4])
	var rel: float = dur * 0.7
	var fx = P.new_effect("Charge%d" % tier, dur)
	var r := 70.0 * s
	for half in 2:
		# two waves so the gathering lasts as long as the charge (each streak lives about 0.45 s)
		fx.add_child(P.particles({"name": "Gather%d" % (half + 1), "amount": _pick(tier, [8, 13, 19]), "life": rel * 0.5,
			"start": half * rel * 0.5, "explosive": 0.0, "px": 22 * s, "align": true, "ring": [r, r * 0.85],
			"speed": [0.0, 10.0 * s], "radial": [-r * 2.0 / pow(rel * 0.5, 2.0) * 1.1, -r * 2.0 / pow(rel * 0.5, 2.0) * 0.9],
			"fade": [[0, 0], [0.2, 1], [0.85, 1], [1, 0]], "shader": Parts.GLOW, "z": 8, "seed": 121 + half,
			"life_rand": 0.1, "params": P.glow_params({"tint": P.pal.hot, "hdr": 3.0, "shape": 1, "thin": 14.0})}))
	P.add_shape(fx, "Orb", "orb", _pick(tier, [60.0, 80.0, 100.0]) * P.size_k, Vector2.ZERO, 0.0,
		[[0.0, 0.0, 0.3], [rel * 0.9, 0.9, 1.0], [rel, 1.0, 1.1], [rel + 0.12, 0.0, 1.6, 0.6]], {"hdr": 2.0}, 9)
	P.add_shape(fx, "Core", "star4", _pick(tier, [50.0, 66.0, 84.0]) * P.size_k, Vector2.ZERO, 0.0,
		[[0.1, 0.0, 0.3], [rel, 0.8, 0.9], [rel + 0.05, 1.0, 1.4], [rel + 0.2, 0.0, 1.6, 0.6]], {"hdr": 3.0}, 10)
	P.track(fx, "Core", "rotation", [[0.0, 0.0], [rel + 0.2, 2.4]])
	P.add_shape(fx, "Ring", "ring", 150 * s, Vector2.ZERO, 0.0,
		[[rel, 0.0, 0.3], [rel + 0.03, 0.8, 0.7], [rel + 0.3, 0.0, 1.6, 0.5]], {"hdr": 1.4, "tint": P.pal.mid}, 9)
	fx.add_child(P.particles({"name": "Release", "amount": _pick(tier, [10, 16, 24]), "start": rel, "life": 0.4,
		"px": 30 * s, "align": true, "speed": [300 * s, 700 * s], "damping": [700 * s, 1000 * s], "spread": 180.0,
		"radius": 6 * s, "fade": [[0, 1], [1, 0]], "shader": Parts.GLOW, "z": 8, "seed": 125, "life_rand": 0.3,
		"params": P.glow_params({"tint": P.pal.hot, "hdr": 3.5, "shape": 1, "thin": 18.0})}))
	if tier >= 2:
		P.add_shock(fx, 260 * s, _pick(tier, [0.0, 12.0, 18.0]), 0.28, Vector2.ZERO, 0.0, rel)
	P.add_light(fx, 300 * s, [[0.0, 0.0], [rel * 0.9, 0.3], [rel + 0.02, _pick(tier, [0.5, 0.7, 0.9])], [rel + 0.3, 0.0, 0.5]])
	fx.shakes = [{"t": rel, "amplitude": _pick(tier, [1.5, 3.0, 5.0]), "duration": 0.15}]
	return fx

# ---------------------------------------------------------------- teleport

## Appear or vanish: a beam of light flashes up, a ring runs out over the floor and flecks of light drift up.
static func teleport(P, tier: int) -> Node:
	var s: float = P.size_k * _pick(tier, [0.75, 1.0, 1.3])
	var dur: float = _pick(tier, [0.95, 1.1, 1.2])
	var fx = P.new_effect("Teleport%d" % tier, dur)
	fx.add_child(P.rect("Column", Vector2(70, 320) * s, Parts.FLASH, {"core": P.pal.core, "tint": P.pal.hot,
		"intensity": 0.0, "spread": 0.5, "rays": 0.0, "hdr": 2.5 * P.hdr_scale}, 6))
	P.move(fx.get_node("Column"), Vector2(0, -130 * s))
	P.track(fx, "Column", "material:shader_parameter/intensity", [[0.0, 0.0], [0.04, 1.0], [0.12, 0.6], [0.4, 0.0, 0.5]])
	P.add_shape(fx, "Beam", "lens", 300 * s, Vector2(0, -110 * s), -PI * 0.5,
		[[0.0, 0.0, 0.2], [0.05, 1.0, 0.6], [0.16, 0.8, 1.0], [0.45, 0.0, 1.2, 0.6]], {"hdr": 3.0}, 9)
	P.add_shape(fx, "Ring", "ring", 160 * s, Vector2(0, -2 * s), 0.0,
		[[0.0, 0.0, 0.5], [0.04, 0.9, 0.8], [0.5, 0.0, 1.3, 0.5]], {"hdr": 1.4, "tint": P.pal.mid}, 4, 0.3)
	P.add_shape(fx, "Star", "star4", 150 * s, Vector2(0, -75 * s), 0.0,
		[[0.0, 0.0, 0.3], [0.03, 1.0, 1.0], [0.14, 0.0, 1.3, 0.6]], {"hdr": 2.5}, 10)
	fx.add_child(P.particles({"name": "Flecks", "amount": _pick(tier, [12, 20, 30]), "start": 0.05, "life": 0.8,
		"px": 11 * s, "speed": [20 * s, 80 * s], "dir": Vector2(0, -1), "spread": 20.0, "gravity": Vector2(0, -120 * s),
		"box": Vector2(40, 70) * s, "pos": Vector2(0, -75 * s), "fade": [[0, 0], [0.15, 1], [1, 0]], "shader": Parts.GLOW,
		"z": 8, "seed": 131, "life_rand": 0.4, "explosive": 0.6,
		"params": P.glow_params({"tint": P.pal.hot, "hdr": 4.0, "shape": 0, "flicker": 1.0})}))
	fx.add_child(P.particles({"name": "Streaks", "amount": _pick(tier, [6, 10, 14]), "life": 0.35, "px": 48 * s,
		"align": true, "speed": [300 * s, 600 * s], "damping": [500 * s, 700 * s], "dir": Vector2(0, -1), "spread": 3.0,
		"box": Vector2(36, 60) * s, "pos": Vector2(0, -70 * s), "fade": [[0, 1], [1, 0]], "shader": Parts.GLOW, "z": 7,
		"seed": 133, "params": P.glow_params({"tint": P.pal.mid, "hdr": 3.0, "shape": 1, "thin": 18.0})}))
	if tier >= 3:
		P.add_chroma(fx, 260 * s, 5.0, 0.15)
		P.add_shock(fx, 260 * s, 12.0, 0.3, Vector2(0, -75 * s))
	P.add_light(fx, 320 * s, [[0.0, 0.0], [0.03, _pick(tier, [0.4, 0.6, 0.8])], [0.4, 0.0, 0.5]])
	return fx

# ---------------------------------------------------------------- slam

## Something hits the floor hard: an impact flash, a wave running out over the floor, a dent, dust and flying rocks.
static func slam(P, tier: int) -> Node:
	var s: float = P.size_k * _pick(tier, [0.75, 1.0, 1.35])
	var dur: float = _pick(tier, [1.0, 1.3, 1.6])
	var fx = P.new_effect("Slam%d" % tier, dur)
	var dust: Color = P.pal.smoke.lightened(0.45)
	P.add_scorch(fx, Vector2(200, 34) * s, Vector2.ZERO, dur, 0.0)
	for side in [-1, 1]:
		fx.add_child(P.particles({"name": "Dust%s" % ("L" if side < 0 else "R"), "amount": _pick(tier, [6, 9, 13]),
			"life": _pick(tier, [0.8, 1.0, 1.2]), "px": 70 * s, "grow": [[0, 0.35], [1, 1.6]], "speed": [260 * s, 520 * s],
			"damping": [520 * s, 640 * s], "dir": Vector2(side, -0.1), "spread": 12.0, "gravity": Vector2(0, -25 * s),
			"radius": 8 * s, "spin": 40.0, "fade": [[0, 0.0], [0.06, 0.85], [1, 0.0]], "shader": Parts.SMOKE, "z": 5,
			"seed": 141 + side, "life_rand": 0.3, "pos": Vector2(16 * side * s, -12 * s), "ground": true,
			"params": P.smoke_params(Parts.SMOKE_ROUND, {"smoke_light": dust, "smoke_dark": P.pal.smoke.darkened(0.2),
				"fire_glow": 0.0, "opacity": 0.85, "edge": 0.25})}))
	fx.add_child(P.particles({"name": "Puff", "amount": _pick(tier, [3, 5, 8]), "life": 0.9, "px": 64 * s,
		"grow": [[0, 0.4], [1, 1.4]], "speed": [60 * s, 160 * s], "damping": [160 * s, 220 * s], "dir": Vector2(0, -1),
		"spread": 50.0, "radius": 12 * s, "spin": 20.0, "fade": [[0, 0.0], [0.08, 0.7], [1, 0.0]], "shader": Parts.SMOKE,
		"z": 4, "seed": 143, "pos": Vector2(0, -16 * s),
		"params": P.smoke_params(Parts.SMOKE_ROUND, {"smoke_light": dust, "smoke_dark": P.pal.smoke.darkened(0.6),
			"fire_glow": 0.0, "opacity": 0.6})}))
	P.add_debris(fx, _pick(tier, [8, 14, 22]), Vector2(220, 520) * s, Vector2(3.0, 7.0) * s, 0.0, 145, 60.0, 0.0, 1.4)
	fx.add_child(P.particles({"name": "Sparks", "amount": _pick(tier, [8, 14, 20]), "life": 0.5, "px": 32 * s,
		"align": true, "speed": [300 * s, 700 * s], "damping": [500 * s, 700 * s], "dir": Vector2(0, -1), "spread": 70.0,
		"gravity": Vector2(0, 900 * s), "radius": 6 * s, "pos": Vector2(0, -6 * s), "fade": [[0, 1], [0.7, 0.9], [1, 0]],
		"shader": Parts.GLOW, "z": 8, "seed": 147, "life_rand": 0.4,
		"params": P.glow_params({"tint": P.pal.hot, "hdr": 3.0, "shape": 1, "thin": 20.0, "cool": 1.2})}))
	P.add_shape(fx, "Wave", "ring", _pick(tier, [220.0, 300.0, 380.0]) * P.size_k, Vector2(0, -3 * s), 0.0,
		[[0.0, 0.0, 0.2], [0.03, 1.0, 0.5], [0.35, 0.0, 1.5, 0.5]], {"hdr": 2.2, "tint": P.pal.hot}, 6, 0.28)
	P.add_shock(fx, _pick(tier, [320.0, 420.0, 520.0]) * P.size_k, _pick(tier, [14.0, 20.0, 26.0]), 0.32, Vector2(0, -6 * s))
	P.set_param(fx, "Shock", "squash", 0.35)
	if tier >= 2:
		P.add_shape(fx, "Speed", "speedlines", 160 * s, Vector2(0, -90 * s), PI * 0.5,
			[[0.0, 0.0, 0.9], [0.016, 0.9, 1.0], [0.12, 0.0, 1.15, 0.6]], {"hdr": 2.0, "tint": P.pal.hot}, 9)
	P.add_shape(fx, "Burst", "burst", 170 * s, Vector2(0, -14 * s), 0.0,
		[[0.0, 0.0, 0.5], [0.016, _pick(tier, [0.7, 0.9, 1.0]), 0.9], [0.1, 0.0, 1.3, 0.6]], {"hdr": 2.0, "tint": P.pal.mid}, 10)
	P.add_light(fx, 380 * s, [[0.0, 0.0], [0.016, _pick(tier, [0.3, 0.45, 0.6])], [0.25, 0.0, 0.5]])
	fx.hitstop = _pick(tier, [0.05, 0.08, 0.12])
	fx.shakes = [{"t": 0.0, "amplitude": _pick(tier, [4.0, 8.0, 13.0]), "duration": _pick(tier, [0.15, 0.22, 0.3])}]
	return fx
