extends "res://fx/lib/parts.gd"
## The 3D part library: the same recipes build effects for Godot 3D games.
## Recipe numbers are pixels of a 2D game whose characters are 150 px tall; in 3D a character is 1.8 m tall, so
## 1 px = K = 0.012 m (times style.size, as in 2D). The 2D picture (x right, y down) maps onto the effect's local
## XY plane (x right, y up), seen from +Z. Particles fly in 3D, so a 2D spread becomes a cone and a full spread a
## sphere; quads face the camera, except slash trails, which lie in the swing plane; layers that hug the floor
## ("ground" in the recipe) spread over it in a ring. Distortion reads the screen, like in 2D.

const K := 0.012
const RUNTIME3D := preload("res://fx/runtime/fx_runtime_3d.gd")
const DEBRIS3D := preload("res://fx/runtime/debris_3d.gd")
const SHAPE3D := preload("res://fx/runtime/shape_3d.gd")
const GLOW3D := preload("res://fx/shaders3d/glow3d.gdshader")
const FIRE3D := preload("res://fx/shaders3d/fire3d.gdshader")
const SMOKE3D := preload("res://fx/shaders3d/smoke3d.gdshader")
const MASK3D := preload("res://fx/shaders3d/mask3d.gdshader")
const FLASH3D := preload("res://fx/shaders3d/flash3d.gdshader")
const SHOCK3D := preload("res://fx/shaders3d/shock3d.gdshader")
const HAZE3D := preload("res://fx/shaders3d/haze3d.gdshader")
const CHROMA3D := preload("res://fx/shaders3d/chroma3d.gdshader")
const SCORCH3D := preload("res://fx/shaders3d/scorch3d.gdshader")
const DEBRIS_SHADER := preload("res://fx/shaders3d/debris3d.gdshader")
## A 2D light's energy reads brighter than the same energy of an OmniLight3D.
const LIGHT_GAIN := 4.0
## OmniLight3D range = 2D light size (px) * K * this.
const LIGHT_RANGE := 0.55
## 2D layer order (z) becomes a depth-sort bias in metres: higher z draws on top of the effect's other layers.
const Z_BIAS := 0.02
## Screen-reading layers (shock, haze, chroma) draw before the effect's other layers.
const DISTORT_BIAS := -1.0

var _quad_mesh: QuadMesh

func _init(style_dict: Dictionary, opts := {}) -> void:
	super(style_dict, opts)
	shake_unit = K

static func v3(v: Vector2) -> Vector3:
	return Vector3(v.x, -v.y, 0.0) * K

static func d3(v: Vector2) -> Vector3:
	var d := Vector3(v.x, -v.y, 0.0)
	return d.normalized() if d.length() > 0.0001 else Vector3.UP

func _quad() -> QuadMesh:
	if _quad_mesh == null:
		_quad_mesh = QuadMesh.new()
		_quad_mesh.size = Vector2.ONE
	return _quad_mesh

func _shader_3d(s: Shader) -> Shader:
	match s:
		GLOW: return GLOW3D
		FIRE: return FIRE3D
		SMOKE: return SMOKE3D
		FLASH: return FLASH3D
		SHOCK: return SHOCK3D
		HAZE: return HAZE3D
		CHROMA: return CHROMA3D
		SCORCH: return SCORCH3D
		MASK: return MASK3D
	push_error("BurstSmith 3D: no 3D shader for " + s.resource_path)
	return MASK3D

static func _map_values(keys: Array, f: Callable) -> Array:
	var out := []
	for k in keys:
		var c: Array = k.duplicate()
		c[1] = f.call(c[1])
		out.append(c)
	return out

# ---------------------------------------------------------------- building blocks

func new_effect(name: String, duration: float) -> Node:
	var root := Node3D.new()
	root.name = name
	root.set_script(RUNTIME3D)
	root.duration = duration
	return root

## Same track names as the 2D library; translated to the 3D nodes' properties.
func track(root: Node, node: String, prop: String, keys: Array) -> void:
	var p3 := prop
	if prop.begins_with("material:"):
		p3 = "material_override:" + prop.substr(9)
	elif prop == "energy":
		p3 = "light_energy"
		keys = _map_values(keys, func(v): return float(v) * LIGHT_GAIN)
	elif prop == "rotation":
		# 2D turns clockwise on screen (y down); seen from +Z that is a negative turn about Z
		var n := root.get_node_or_null(node)
		var facing: bool = n != null and n is GeometryInstance3D and n.material_override != null \
			and bool(n.material_override.get_shader_parameter("facing"))
		keys = _map_values(keys, func(v): return -float(v))
		p3 = "material_override:shader_parameter/spin" if facing else "rotation:z"
	root.tracks.append({"node": NodePath(node), "prop": p3, "keys": keys})

func particles(spec: Dictionary) -> Node:
	var ground: bool = spec.get("ground", false)
	var nm := str(spec.get("name", "Layer"))
	# a floor layer drawn as a left/right pair in 2D is one ring in 3D: the right one carries both halves
	if ground and spec.has("dir") and nm.ends_with("L"):
		var skip := Node3D.new()
		skip.name = nm
		skip.set_meta("bs_skip", true)
		return skip
	var pair := ground and spec.has("dir") and nm.ends_with("R")
	var p := GPUParticles3D.new()
	p.name = nm
	var role := "spark"
	if spec.shader == SMOKE:
		role = "smoke"
	elif spec.shader == FIRE:
		role = "fire"
	p.amount = maxi(1, int(round(float(spec.amount) * (2.0 if pair else 1.0) * mix[role])))
	p.fixed_fps = 0
	p.lifetime = spec.life
	p.one_shot = true
	p.explosiveness = spec.get("explosive", 1.0)
	p.emitting = false
	p.use_fixed_seed = true
	p.seed = int(spec.get("seed", 1)) + _seed_offset()
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-12, -12, -12), Vector3(24, 24, 24))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.sorting_offset = float(spec.get("z", 0)) * Z_BIAS
	var pos2: Vector2 = spec.get("pos", Vector2.ZERO)
	p.position = v3(Vector2(0.0, pos2.y) if pair else pos2)
	p.set_meta("start", spec.get("start", 0.0))
	var m := ParticleProcessMaterial.new()
	m.lifetime_randomness = spec.get("life_rand", 0.25)
	var radius: float = spec.get("radius", 4.0)
	if spec.has("box"):
		var b: Vector2 = spec.box
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		m.emission_box_extents = Vector3(b.x, b.y, b.x if ground else b.y) * K
	elif spec.has("ring"):
		# a 2D emission ring is a shell around the origin in 3D
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
		m.emission_sphere_radius = float(spec.ring[0]) * K
	elif pair:
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		m.emission_ring_axis = Vector3.UP
		m.emission_ring_height = 0.0
		m.emission_ring_radius = maxf(absf(pos2.x), radius) * K
		m.emission_ring_inner_radius = m.emission_ring_radius * 0.5
	else:
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		m.emission_sphere_radius = radius * K
	if pair:
		# sideways in 2D = outwards over the floor in every direction
		m.direction = Vector3(1, 0, 0)
		m.spread = 180.0
		m.flatness = 1.0
	else:
		m.direction = d3(spec.get("dir", Vector2(0, -1)))
		m.spread = spec.get("spread", 180.0)
	# a floor ring is seen from above and spreads in every direction: bigger, faster puffs than one 2D side
	var ring_k := 1.25 if pair else 1.0
	m.initial_velocity_min = float(spec.speed[0]) * K * ring_k
	m.initial_velocity_max = float(spec.speed[1]) * K * ring_k
	var damp: Array = spec.get("damping", [0.0, 0.0])
	m.damping_min = float(damp[0]) * K
	m.damping_max = float(damp[1]) * K
	m.gravity = v3(spec.get("gravity", Vector2.ZERO))
	if spec.has("radial"):
		m.radial_accel_min = float(spec.radial[0]) * K
		m.radial_accel_max = float(spec.radial[1]) * K
	var px: float = float(spec.px) * (1.5 if pair else 1.0)
	m.scale_min = px * K * spec.get("size_min", 0.8)
	m.scale_max = px * K * spec.get("size_max", 1.2)
	if spec.has("grow"):
		m.scale_curve = _curve(spec.grow)
	var rand_angle: bool = spec.get("angle_rand", true)
	m.angle_min = -180.0 if rand_angle else 0.0
	m.angle_max = 180.0 if rand_angle else 0.0
	var spin: float = spec.get("spin", 0.0)
	m.angular_velocity_min = -spin
	m.angular_velocity_max = spin
	var align: bool = spec.get("align", false)
	if align:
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
	p.draw_pass_1 = _quad()
	var sm := ShaderMaterial.new()
	sm.shader = _shader_3d(spec.shader)
	for k in spec.get("params", {}):
		sm.set_shader_parameter(k, spec.params[k])
	if spec.shader == FIRE:
		sm.set_shader_parameter("align_velocity", align)
	if spec.shader == GLOW and align:
		# seen in perspective, streaks look shorter and thicker than in a side-on 2D view
		sm.set_shader_parameter("stretch", 1.6)
		var th: Variant = sm.get_shader_parameter("thin")
		sm.set_shader_parameter("thin", (float(th) if th != null else 9.0) * 1.35)
	if spec.shader == FIRE or spec.shader == SMOKE:
		sm.set_shader_parameter("soft_dist", px * K * 0.35)
	p.material_override = sm
	return p

## Drops the placeholders left for 2D-only layers.
func finish(root: Node) -> void:
	for c in root.get_children():
		if c.has_meta("bs_skip"):
			root.remove_child(c)
			c.free()

func rect(name: String, size: Vector2, shader: Shader, params: Dictionary, z: int) -> Node:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = _quad()
	mi.scale = Vector3(size.x * K, size.y * K, 1.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = maxf(size.x, size.y) * K
	mi.sorting_offset = float(z) * Z_BIAS
	var sm := ShaderMaterial.new()
	sm.shader = _shader_3d(shader)
	for k in params:
		sm.set_shader_parameter(k, params[k])
	mi.material_override = sm
	return mi

## Moves a layer made by rect() to `pos` (recipe pixels, 2D axes).
func move(node: Node, pos: Vector2) -> void:
	node.position = v3(pos)

func add_shape(root: Node, name: String, mask: String, px: float, pos: Vector2, rot: float, keys: Array,
		params := {}, z := 10, flat := 1.0) -> Node:
	# slash trails lie in the swing plane; a flat (squashed) 2D shape lies on the floor; others face the camera
	var planar := mask.begins_with("crescent") and name.begins_with("Arc")
	var on_floor := flat < 1.0
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.set_script(SHAPE3D)
	mi.mesh = _quad()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = px * K
	mi.sorting_offset = float(z) * Z_BIAS
	var sm := ShaderMaterial.new()
	sm.shader = MASK3D
	var d := {"mask": tex(mask), "core": pal.core, "tint": pal.hot, "intensity": 0.0, "hdr": 3.0}
	d.merge(params, true)
	d.hdr = float(d.hdr) * hdr_scale
	for k in d:
		sm.set_shader_parameter(k, d[k])
	sm.set_shader_parameter("facing", not planar and not on_floor)
	mi.material_override = sm
	if (variant > 0 or seed_base != 0) and mask in ROUND_MASKS and not on_floor:
		rot += _rng.randf_range(-0.6, 0.6)
	if planar:
		mi.rotation.z = -rot
	elif on_floor:
		mi.rotation.x = -PI * 0.5
	else:
		sm.set_shader_parameter("spin", -rot)
	mi.position = v3(pos)
	var base := Vector3.ONE * px * K
	mi.scale = base
	root.add_child(mi)
	var ik := []
	var sk := []
	for k in keys:
		var c: float = k[3] if k.size() > 3 else 1.0
		ik.append([k[0], float(k[1]) * mix.flash, c])
		sk.append([k[0], base * float(k[2]), c])
	track(root, name, "material:shader_parameter/intensity", ik)
	root.tracks.append({"node": NodePath(name), "prop": "scale", "keys": sk})
	return mi

func add_light(root: Node, px: float, keys: Array, color_key := "hot") -> void:
	if not bool(style.get("lights", true)):
		return
	var l := OmniLight3D.new()
	l.name = "Light"
	l.light_color = pal[color_key]
	l.omni_range = px * K * LIGHT_RANGE
	l.light_energy = 0.0
	l.light_specular = 0.25
	l.shadow_enabled = false
	root.add_child(l)
	track(root, "Light", "energy", keys)

func add_shock(root: Node, px: float, strength: float, dur: float, pos := Vector2.ZERO, rim := 0.0, at := 0.0) -> void:
	if distortion <= 0.0:
		return
	var r: MeshInstance3D = rect("Shock", Vector2(px, px), SHOCK, {"progress": 0.0, "strength": strength * distortion / px,
		"width": 0.1, "rim": rim, "rim_tint": pal.hot}, 0)
	r.sorting_offset = DISTORT_BIAS
	r.position = v3(pos)
	root.add_child(r)
	track(root, "Shock", "material:shader_parameter/progress", [[at, 0.0], [at + dur, 1.0, 0.75]])

## "squash" flattens a 2D ring into a ground wave: in 3D the ring lies on the floor instead.
func set_param(root: Node, node: String, param: String, value: Variant) -> void:
	var n: GeometryInstance3D = root.get_node(node)
	if param == "squash":
		n.material_override.set_shader_parameter("facing", false)
		n.rotation.x = -PI * 0.5
		return
	n.material_override.set_shader_parameter(param, value)

func add_haze(root: Node, size: Vector2, pos: Vector2, keys: Array, duration: float) -> void:
	if distortion <= 0.0:
		return
	var r: MeshInstance3D = rect("Haze", size, HAZE, {"noise_a": noise_a(), "intensity": 0.0,
		"strength": 7.0 * distortion / size.x}, 0)
	r.sorting_offset = DISTORT_BIAS
	r.position = v3(pos)
	root.add_child(r)
	track(root, "Haze", "material:shader_parameter/intensity", keys)
	track(root, "Haze", "material:shader_parameter/t", [[0.0, 0.0], [duration, duration]])

func add_chroma(root: Node, px: float, peak: float, dur: float) -> void:
	if distortion <= 0.0:
		return
	var r: MeshInstance3D = rect("Chroma", Vector2(px, px), CHROMA, {"strength": 0.0, "radius": 1.0}, 0)
	r.sorting_offset = DISTORT_BIAS
	root.add_child(r)
	track(root, "Chroma", "material:shader_parameter/strength", [[0.0, 0.0], [0.016, peak * distortion / px],
		[dur, 0.0, 0.6]])

## Projected onto whatever lies in its box, so it follows slopes and steps; size.x is the width on the floor.
## heat: how strongly embers glow in the mark at first (0 = a cold dent).
func add_scorch(root: Node, size: Vector2, pos: Vector2, duration: float, heat := 1.0) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Scorch"
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	mi.mesh = box
	# seen from above the whole burnt patch shows (2D only shows a thin ellipse): smaller than the 2D width
	var w := size.x * K * 0.65
	mi.scale = Vector3(w, maxf(w * 0.35, 0.3), w)
	mi.position = v3(pos)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.sorting_offset = -0.5
	var sm := ShaderMaterial.new()
	sm.shader = SCORCH3D
	var params := {"noise_a": noise_a(), "burn": pal.dark.darkened(0.9), "ember": pal.mid, "heat": 1.0, "opacity": 0.0,
		"hdr": 1.5}
	for k in params:
		sm.set_shader_parameter(k, params[k])
	mi.material_override = sm
	root.add_child(mi)
	track(root, "Scorch", "material:shader_parameter/opacity", [[0.03, 0.0], [0.15, 0.95, 0.5], [duration * 0.75, 0.9], [duration, 0.0]])
	track(root, "Scorch", "material:shader_parameter/heat", [[0.0, heat], [duration * 0.75, 0.0, 0.6]])

## A faceted rock (jittered icosahedron, flat normals), radius about 1.
static func _rock_mesh() -> ArrayMesh:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var v := [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
		Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var faces := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6],
		[7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var pts := []
	for p in v:
		pts.append((p as Vector3).normalized() * rng.randf_range(0.75, 1.1))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for f in faces:
		# Godot's front faces wind clockwise: reverse the usual counter-clockwise list
		for i in [f[0], f[2], f[1]]:
			st.add_vertex(pts[i])
	st.generate_normals()
	return st.commit()

func add_debris(root: Node, count: int, speed: Vector2, size_px: Vector2, floor_y: float, seed: int,
		spread := 70.0, hot_hdr := 4.0, life := 2.2) -> void:
	var d := MultiMeshInstance3D.new()
	d.name = "Debris"
	d.set_script(DEBRIS3D)
	d.count = count
	# in 3D chunks also fly towards the camera: slower, heavier and a little smaller than the 2D numbers, so they
	# land within a few metres and never fill the screen
	d.speed = speed * K * 0.75
	d.size_m = size_px.max(Vector2(1.5, 2.5)) * K * 0.8
	d.floor_y = -floor_y * K
	d.gravity = 1500.0 * K * 1.4
	d.seed = seed + _seed_offset()
	d.spread_deg = minf(spread, 55.0)
	d.life = life
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _rock_mesh()
	mm.instance_count = count
	mm.visible_instance_count = 0
	d.multimesh = mm
	var sm := ShaderMaterial.new()
	sm.shader = DEBRIS_SHADER
	sm.set_shader_parameter("stone", pal.smoke)
	sm.set_shader_parameter("hot", pal.mid)
	sm.set_shader_parameter("hot_hdr", hot_hdr * hdr_scale)
	d.material_override = sm
	d.custom_aabb = AABB(Vector3(-12, -12, -12), Vector3(24, 24, 24))
	d.set_meta("start", 0.0)
	root.add_child(d)
