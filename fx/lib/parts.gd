extends RefCounted
## BurstSmith part library: builds effect layers (particles, painted light shapes, distortion rects, lights,
## debris) in one style. Recipes combine parts; each add_* call adds nodes to an effect root and appends the
## keyframe tracks that animate them (times in seconds from the effect's start).

const RUNTIME := preload("res://fx/runtime/fx_runtime.gd")
const DEBRIS := preload("res://fx/runtime/debris.gd")
const FIRE := preload("res://fx/shaders/fire.gdshader")
const SMOKE := preload("res://fx/shaders/smoke.gdshader")
const GLOW := preload("res://fx/shaders/glow.gdshader")
const FLASH := preload("res://fx/shaders/flash.gdshader")
const SHOCK := preload("res://fx/shaders/shockwave.gdshader")
const HAZE := preload("res://fx/shaders/heat_haze.gdshader")
const SCORCH := preload("res://fx/shaders/scorch.gdshader")
const CHROMA := preload("res://fx/shaders/chroma.gdshader")
const MASK := preload("res://fx/shaders/mask_fx.gdshader")
const TEXTURES := "res://fx/textures/"
const PAINTED := "res://fx/textures/painted/"

## Flame atlas cells (3x3, bit = row * 3 + col): 0 tall tongue, 1 swirl, 2 teardrop, 3 forked, 4 round burst,
## 5 sideways curl, 6 ground fire, 7 S-flame, 8 diagonal streak.
const FLAME_BODY := (1 << 4) | (1 << 0) | (1 << 7) | (1 << 3)
const FLAME_TONGUE := (1 << 0) | (1 << 2) | (1 << 8)
const FLAME_GROUND := (1 << 6) | (1 << 0) | (1 << 7)
const SMOKE_ROUND := (1 << 0) | (1 << 1) | (1 << 4) | (1 << 7) | (1 << 6)
const SMOKE_ALL := 511

var style: Dictionary
var pal: Dictionary
var painted := true
var hdr_scale := 1.0
var distortion := 1.0
## Size multiplier for every part (style size x effect size).
var size_k := 1.0
## Candidate variation: 0 = base look; 1-3 shift the balance between parts and change every random seed.
var variant := 0
var seed_base := 0
## Shake amplitude unit: 1 = screen pixels (2D); the 3D library uses metres.
var shake_unit := 1.0
var mix := {"spark": 1.0, "smoke": 1.0, "fire": 1.0, "flash": 1.0}
var _rng := RandomNumberGenerator.new()

const VARIANTS := [
	{},
	{"spark": 1.8, "smoke": 0.55},
	{"flash": 1.35, "spark": 0.8, "fire": 1.25},
	{"smoke": 1.6, "fire": 1.2, "spark": 0.6},
]
## Masks that look the same from every angle get a random turn in variants.
const ROUND_MASKS := ["star4", "burst", "ring", "orb", "lens", "electric"]

static var _cache := {}

## opts: size (multiplies style size), variant (0-3), seed (any int).
func _init(style_dict: Dictionary, opts := {}) -> void:
	size_k = float(style_dict.get("size", 1.0)) * float(opts.get("size", 1.0))
	variant = clampi(int(opts.get("variant", 0)), 0, VARIANTS.size() - 1)
	seed_base = int(opts.get("seed", 0))
	mix.merge(VARIANTS[variant], true)
	var tune: Dictionary = opts.get("tune", {})
	for k in ["spark", "smoke", "fire", "flash"]:
		mix[k] = float(mix[k]) * float(tune.get(k, 1.0))
	_rng.seed = hash([seed_base, variant])
	style = style_dict
	pal = {}
	for k in style.palette:
		pal[k] = Color(style.palette[k])
	painted = style.get("shapes", "painted") == "painted"
	hdr_scale = float(style.get("hdr", 1.0)) * float(tune.get("brightness", 1.0))
	distortion = style.get("distortion", 1.0)

# ---------------------------------------------------------------- shared textures

static func _file_tex(name: String) -> Texture2D:
	if not _cache.has(name):
		_cache[name] = load(TEXTURES + name + ".png")
	return _cache[name]

## Shared textures are files (not generated at run time), so exported scenes reference them instead of embedding
## image data. noise_a = seamless Perlin FBM (freq 0.018, 4 octaves, seed 7); noise_b = cellular distance
## (freq 0.035, seed 11); both 256 px.
static func white() -> Texture2D:
	return _file_tex("white")

static func noise_a() -> Texture2D:
	return _file_tex("noise_a")

static func noise_b() -> Texture2D:
	return _file_tex("noise_b")

static func tex(name: String) -> Texture2D:
	if not _cache.has(name):
		_cache[name] = load(PAINTED + name + ".png")
	return _cache[name]

func ramp() -> Texture2D:
	var key := "ramp_" + str(style.palette)
	if not _cache.has(key):
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.3, 0.62, 0.86, 1.0])
		g.colors = PackedColorArray([pal.dark.darkened(0.55), pal.dark, pal.mid, pal.hot, pal.core])
		var t := GradientTexture1D.new()
		t.gradient = g
		t.width = 256
		_cache[key] = t
	return _cache[key]

# ---------------------------------------------------------------- building blocks

func new_effect(name: String, duration: float) -> Node:
	var root := Node2D.new()
	root.name = name
	root.set_script(RUNTIME)
	root.duration = duration
	return root

func track(root: Node, node: String, prop: String, keys: Array) -> void:
	root.tracks.append({"node": NodePath(node), "prop": prop, "keys": keys})

static func _curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	for p in points:
		c.add_point(Vector2(p[0], p[1]))
	var t := CurveTexture.new()
	t.curve = c
	return t

static func _alpha_ramp(points: Array) -> GradientTexture1D:
	var g := Gradient.new()
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for p in points:
		offs.append(p[0])
		cols.append(Color(1, 1, 1, p[1]))
	g.offsets = offs
	g.colors = cols
	var t := GradientTexture1D.new()
	t.gradient = g
	return t

## One particle layer. spec keys: name, amount, life, start, px, size_min/max, grow [[t,s]..], speed [min,max],
## damping [min,max], gravity, dir, spread, radius | box | ring [outer, inner], spin, fade [[t,a]..], shader, params,
## seed, align, explosive, life_rand, turbulence, radial [min,max] (acceleration away from the origin; negative pulls
## in), z, pos.
func particles(spec: Dictionary) -> Node:
	var p := GPUParticles2D.new()
	p.name = spec.get("name", "Layer")
	var role := "spark"
	if spec.shader == SMOKE:
		role = "smoke"
	elif spec.shader == FIRE:
		role = "fire"
	p.amount = maxi(1, int(round(float(spec.amount) * mix[role])))
	p.fixed_fps = 0
	p.lifetime = spec.life
	p.one_shot = true
	p.explosiveness = spec.get("explosive", 1.0)
	p.emitting = false
	p.use_fixed_seed = true
	p.seed = int(spec.get("seed", 1)) + _seed_offset()
	p.local_coords = false
	p.visibility_rect = Rect2(-800, -800, 1600, 1600)
	p.texture = white()
	p.z_index = spec.get("z", 0)
	p.position = spec.get("pos", Vector2.ZERO)
	p.set_meta("start", spec.get("start", 0.0))
	var m := ParticleProcessMaterial.new()
	m.lifetime_randomness = spec.get("life_rand", 0.25)
	if spec.has("box"):
		var b: Vector2 = spec.box
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		m.emission_box_extents = Vector3(b.x, b.y, 0)
	elif spec.has("ring"):
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		m.emission_ring_axis = Vector3(0, 0, 1)
		m.emission_ring_height = 0.0
		m.emission_ring_radius = spec.ring[0]
		m.emission_ring_inner_radius = spec.ring[1]
	else:
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		m.emission_sphere_radius = spec.get("radius", 4.0)
	if spec.has("radial"):
		m.radial_accel_min = spec.radial[0]
		m.radial_accel_max = spec.radial[1]
	var d: Vector2 = spec.get("dir", Vector2(0, -1))
	m.direction = Vector3(d.x, d.y, 0)
	m.spread = spec.get("spread", 180.0)
	m.initial_velocity_min = spec.speed[0]
	m.initial_velocity_max = spec.speed[1]
	var damp: Array = spec.get("damping", [0.0, 0.0])
	m.damping_min = damp[0]
	m.damping_max = damp[1]
	var g: Vector2 = spec.get("gravity", Vector2.ZERO)
	m.gravity = Vector3(g.x, g.y, 0)
	var px: float = spec.px
	m.scale_min = px / 64.0 * spec.get("size_min", 0.8)
	m.scale_max = px / 64.0 * spec.get("size_max", 1.2)
	if spec.has("grow"):
		m.scale_curve = _curve(spec.grow)
	var rand_angle: bool = spec.get("angle_rand", true)
	m.angle_min = -180.0 if rand_angle else 0.0
	m.angle_max = 180.0 if rand_angle else 0.0
	var spin: float = spec.get("spin", 0.0)
	m.angular_velocity_min = -spin
	m.angular_velocity_max = spin
	if spec.get("align", false):
		m.particle_flag_align_y = true
		m.angle_min = 0.0
		m.angle_max = 0.0
	if spec.has("fade"):
		m.color_ramp = _alpha_ramp(spec.fade)
	if spec.get("turbulence", 0.0) > 0.0:
		m.turbulence_enabled = true
		m.turbulence_noise_strength = spec.turbulence
		m.turbulence_noise_scale = 2.0
		m.turbulence_influence_min = 0.05
		m.turbulence_influence_max = 0.15
	p.process_material = m
	var sm := ShaderMaterial.new()
	sm.shader = spec.shader
	for k in spec.get("params", {}):
		sm.set_shader_parameter(k, spec.params[k])
	p.material = sm
	return p

func fire_params(cells: int, extra := {}) -> Dictionary:
	var d := {"noise_a": noise_a(), "noise_b": noise_b(), "ramp": ramp(), "soot": pal.smoke.darkened(0.7)}
	if painted:
		d.merge({"use_shape": true, "shape_atlas": tex("flame_atlas"), "cell_mask": cells})
	d.merge(extra, true)
	if d.has("hdr"):
		d.hdr = float(d.hdr) * hdr_scale
	return d

func smoke_params(cells: int, extra := {}) -> Dictionary:
	var d := {"noise_a": noise_a(), "smoke_light": pal.smoke.lightened(0.05), "smoke_dark": pal.smoke.darkened(0.85),
		"fire_tint": pal.mid}
	if painted:
		d.merge({"use_shape": true, "shape_atlas": tex("smoke_atlas"), "cell_mask": cells})
	d.merge(extra, true)
	return d

func glow_params(extra := {}) -> Dictionary:
	var d := {"tint": pal.mid, "core": pal.core, "hdr": 5.0}
	d.merge(extra, true)
	d.hdr = float(d.hdr) * hdr_scale
	return d

func rect(name: String, size: Vector2, shader: Shader, params: Dictionary, z: int) -> Node:
	var r := ColorRect.new()
	r.name = name
	r.size = size
	r.position = -size / 2.0
	r.z_index = z
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = shader
	for k in params:
		sm.set_shader_parameter(k, params[k])
	r.material = sm
	return r

func _seed_offset() -> int:
	return absi(seed_base) * 7919 + variant * 101

## A painted light shape (mask_fx). px = displayed size of the whole mask.
func mask_sprite(name: String, mask: String, px: float, params: Dictionary, z: int) -> Sprite2D:
	var s := Sprite2D.new()
	s.name = name
	s.texture = tex(mask)
	s.scale = Vector2.ONE * px / float(s.texture.get_width())
	s.z_index = z
	var sm := ShaderMaterial.new()
	sm.shader = MASK
	var d := {"core": pal.core, "tint": pal.hot, "intensity": 0.0, "hdr": 3.0}
	d.merge(params, true)
	d.hdr = float(d.hdr) * hdr_scale
	for k in d:
		sm.set_shader_parameter(k, d[k])
	s.material = sm
	return s

func light(name: String, px: float, color: Color) -> PointLight2D:
	var l := PointLight2D.new()
	l.name = name
	var g := Gradient.new()
	# smooth (roughly squared) falloff: a linear ramp leaves a visible ring at the light's edge
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.45, 0.7, 0.88, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.72), Color(1, 1, 1, 0.36), Color(1, 1, 1, 0.11),
		Color(1, 1, 1, 0.02), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 256
	t.height = 256
	l.texture = t
	l.texture_scale = px / 256.0
	l.color = color
	l.energy = 0.0
	l.height = px * 0.06
	return l

# ---------------------------------------------------------------- parts (add to root + tracks)

## Painted light shape that pops in and fades: keys = [[t, intensity, scale_mul, curve], ...].
## flat < 1 squashes it vertically: a ring lying on the floor seen from the side (in 3D it lies on the floor).
func add_shape(root: Node, name: String, mask: String, px: float, pos: Vector2, rot: float, keys: Array,
		params := {}, z := 10, flat := 1.0) -> Node:
	var s: Sprite2D = mask_sprite(name, mask, px, params, z)
	s.position = pos
	if (variant > 0 or seed_base != 0) and mask in ROUND_MASKS and flat >= 1.0:
		rot += _rng.randf_range(-0.6, 0.6)
	s.rotation = rot
	if flat < 1.0:
		s.scale.y *= flat
	root.add_child(s)
	var base := s.scale
	var ik := []
	var sk := []
	for k in keys:
		var c: float = k[3] if k.size() > 3 else 1.0
		ik.append([k[0], float(k[1]) * mix.flash, c])
		sk.append([k[0], base * float(k[2]), c])
	track(root, name, "material:shader_parameter/intensity", ik)
	track(root, name, "scale", sk)
	return s

func add_light(root: Node, px: float, keys: Array, color_key := "hot") -> void:
	if not bool(style.get("lights", true)):
		return
	root.add_child(light("Light", px, pal[color_key]))
	track(root, "Light", "energy", keys)

## A distortion ring that runs outwards for `dur` seconds, starting at `at`.
func add_shock(root: Node, px: float, strength: float, dur: float, pos := Vector2.ZERO, rim := 0.0, at := 0.0) -> void:
	if distortion <= 0.0:
		return
	var r: ColorRect = rect("Shock", Vector2(px, px), SHOCK, {"progress": 0.0, "strength": strength * distortion, "width": 0.1,
		"rim": rim, "rim_tint": pal.hot}, 9)
	r.position += pos
	root.add_child(r)
	track(root, "Shock", "material:shader_parameter/progress", [[at, 0.0], [at + dur, 1.0, 0.75]])

func add_haze(root: Node, size: Vector2, pos: Vector2, keys: Array, duration: float) -> void:
	if distortion <= 0.0:
		return
	var r: ColorRect = rect("Haze", size, HAZE, {"noise_a": noise_a(), "intensity": 0.0, "strength": 7.0 * distortion}, 9)
	r.position += pos
	root.add_child(r)
	track(root, "Haze", "material:shader_parameter/intensity", keys)
	track(root, "Haze", "material:shader_parameter/t", [[0.0, 0.0], [duration, duration]])

func add_chroma(root: Node, px: float, peak: float, dur: float) -> void:
	if distortion <= 0.0:
		return
	root.add_child(rect("Chroma", Vector2(px, px), CHROMA, {"strength": 0.0, "radius": 1.0}, 9))
	track(root, "Chroma", "material:shader_parameter/strength", [[0.0, 0.0], [0.016, peak * distortion], [dur, 0.0, 0.6]])

## heat: how strongly embers glow in the mark at first (0 = a cold dent).
func add_scorch(root: Node, size: Vector2, pos: Vector2, duration: float, heat := 1.0) -> void:
	var sc: ColorRect = rect("Scorch", size, SCORCH, {"noise_a": noise_a(), "burn": pal.dark.darkened(0.9), "ember": pal.mid,
		"heat": 1.0, "opacity": 0.0}, 1)
	sc.position += pos
	root.add_child(sc)
	track(root, "Scorch", "material:shader_parameter/opacity", [[0.03, 0.0], [0.15, 0.95, 0.5], [duration * 0.75, 0.9], [duration, 0.0]])
	track(root, "Scorch", "material:shader_parameter/heat", [[0.0, heat], [duration * 0.75, 0.0, 0.6]])

func add_debris(root: Node, count: int, speed: Vector2, size_px: Vector2, floor_y: float, seed: int,
		spread := 70.0, hot_hdr := 4.0, life := 2.2) -> void:
	var d := Node2D.new()
	d.name = "Debris"
	d.set_script(DEBRIS)
	d.count = count
	d.speed = speed
	d.size_px = size_px.max(Vector2(1.5, 2.5))  # stays readable in small games
	d.floor_y = floor_y
	d.seed = seed + _seed_offset()
	d.spread_deg = spread
	d.stone = pal.smoke
	d.hot = pal.mid
	d.hot_hdr = hot_hdr * hdr_scale
	d.life = life
	d.z_index = 5
	d.set_meta("start", 0.0)
	root.add_child(d)

## Moves a layer made by rect() (already centred on the origin) by `pos`.
func move(node: Node, pos: Vector2) -> void:
	node.position += pos

func add(root: Node, node: Node) -> Node:
	root.add_child(node)
	return node

## Called by the recipes after building an effect (the 3D library tidies up here).
func finish(_root: Node) -> void:
	pass

## Sets one shader parameter of a layer (the 3D library may also change how the layer sits, e.g. a ground wave).
func set_param(root: Node, node: String, param: String, value: Variant) -> void:
	var n := root.get_node(node)
	n.material.set_shader_parameter(param, value)
