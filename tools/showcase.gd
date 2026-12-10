extends SceneTree
## Showcase renderer: plays one effect kind at strengths 1-3 in a game-like scene (temple stage, knight, golem)
## and writes the frames (960x540 sRGB PNG).
##   godot --path v2 --resolution 64x64 --fixed-fps 60 --disable-vsync -s res://tools/showcase.gd -- \
##       --kind=hit --out=<abs dir> [--style=ember] [--tiers=1,2,3]
## The game side of the effect contract is implemented here: camera shake, hit stop (attacker and target freeze
## while the effect keeps playing) and the target's hit flash.

const Recipes := preload("res://fx/lib/recipes.gd")
const W := 960
const H := 540
const FLOOR := 405.0
const FPS := 60

var kind := "hit"
var out := ""
var style := "ember"
var tiers: Array = [1, 2, 3]

var hdr_vp: SubViewport
var out_vp: SubViewport
var stage: Node2D
var cam: Camera2D
var knight: Sprite2D
var golem: Sprite2D
var gem: Sprite2D
var poses := {}
var pose_meta := {}
var rng := RandomNumberGenerator.new()

var shake_amp := 0.0
var shake_left := 0.0
var shake_len := 1.0
var freeze := 0.0          # hit stop remaining
var golem_flash := 0.0
var golem_x := 650.0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kind="): kind = a.substr(7)
		elif a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--style="): style = a.substr(8)
		elif a.begins_with("--tiers="): tiers = Array(a.substr(8).split(",")).map(func(x): return int(x))
	rng.seed = 4242
	_run.call_deferred()

# ---------------------------------------------------------------- stage

func _lit(diffuse: String, normal: String) -> CanvasTexture:
	var t := CanvasTexture.new()
	t.diffuse_texture = load(diffuse)
	if ResourceLoader.exists(normal):
		t.normal_texture = load(normal)
	return t

func _build_stage() -> void:
	hdr_vp = SubViewport.new()
	hdr_vp.size = Vector2i(W, H)
	hdr_vp.use_hdr_2d = true
	hdr_vp.own_world_3d = true
	hdr_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(hdr_vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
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
	we.environment = env
	hdr_vp.add_child(we)
	stage = Node2D.new()
	hdr_vp.add_child(stage)
	cam = Camera2D.new()
	cam.position = Vector2(W / 2, H / 2)
	stage.add_child(cam)
	cam.make_current()
	var bg := Sprite2D.new()
	bg.texture = _lit("res://stage/background.png", "res://stage/background_n.png")
	bg.centered = false
	bg.z_index = -100
	stage.add_child(bg)
	golem = Sprite2D.new()
	golem.texture = _lit("res://stage/golem.png", "res://stage/golem_n.png")
	golem.centered = false
	golem.offset = Vector2(-74, -300)
	golem.position = Vector2(golem_x, FLOOR + 6)
	stage.add_child(golem)
	pose_meta = JSON.parse_string(FileAccess.get_file_as_string("res://stage/knight.json")).poses
	for p in pose_meta:
		poses[p] = _lit("res://stage/knight_%s.png" % p, "res://stage/knight_%s_n.png" % p)
	knight = Sprite2D.new()
	knight.centered = false
	stage.add_child(knight)
	_pose("ready")
	knight.position = Vector2(470, FLOOR + 4)
	gem = Sprite2D.new()
	gem.texture = _lit("res://stage/gem.png", "res://stage/gem_n.png")
	gem.visible = false
	stage.add_child(gem)
	out_vp = SubViewport.new()
	out_vp.size = Vector2i(W, H)
	out_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(out_vp)
	var tr := TextureRect.new()
	tr.texture = hdr_vp.get_texture()
	tr.size = Vector2(W, H)
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
vec3 to_srgb(vec3 c) { c = clamp(c, 0.0, 1.0); return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c)); }
void fragment() { COLOR = vec4(to_srgb(texture(TEXTURE, UV).rgb), 1.0); }"""
	sm.shader = sh
	tr.material = sm
	out_vp.add_child(tr)

## Show a knight pose; the sprite's foot point stays on the node position.
func _pose(name: String) -> void:
	knight.texture = poses[name]
	var f: Array = pose_meta[name].foot
	knight.offset = Vector2(-f[0], -f[1])

## Point on the current/next pose in stage coordinates (pose pixel -> stage).
func _pose_point(name: String, key: String) -> Vector2:
	var f: Array = pose_meta[name].foot
	var p: Array = pose_meta[name][key]
	return knight.position + Vector2(p[0] - f[0], p[1] - f[1])

func _spawn(fx: Node2D, pos: Vector2) -> Node2D:
	fx.position = pos
	fx.shake_requested.connect(func(a, d): shake_amp = maxf(shake_amp * (shake_left / shake_len), a); shake_left = d; shake_len = d)
	fx.hitstop_requested.connect(func(d): freeze = maxf(freeze, d))
	stage.add_child(fx)
	return fx

# ---------------------------------------------------------------- scenarios
# Each returns [total_seconds, events] where events = [[t, callable], ...] in scene time; actor animation
# runs on "actor time", which stops during hit stop.

var actor_t := 0.0
var swing_starts: Array = []   # actor-time starts of knight swings
var swing_kind := "hit"
var drop_starts: Array = []
var landed := {}

const SWING := [["ready", 0.0], ["windup", 0.16], ["strike", 0.36], ["follow", 0.58], ["ready", 0.86]]
const CONTACT := 0.36

func _knight_anim() -> void:
	if swing_starts.is_empty():
		return
	var pose := "ready"
	for st in swing_starts:
		var lt: float = actor_t - st
		if lt < 0.0 or lt > 1.0:
			continue
		for ph in SWING:
			if lt >= ph[1]:
				pose = ph[0]
	_pose(pose)

func _scenario() -> Array:
	var ev := []
	var total := 0.0
	match kind:
		"hit", "guard":
			var t0 := 0.25
			for i in tiers.size():
				var tier: int = tiers[i]
				var st := t0 + i * 1.35
				swing_starts.append(st)
				ev.append([st + CONTACT, "actor", func():
					var pivot := knight.position + Vector2(-8, -112)
					_spawn(Recipes.build("slash", tier, style, {"a0": -2.5, "a1": -0.05, "radius": 120.0}), pivot)])
				ev.append([st + CONTACT, "actor", func():
					var tip := _pose_point("strike", "right") + Vector2(-34, 0)
					if kind == "hit":
						_spawn(Recipes.build("hit", tier, style, {"dir": Vector2.RIGHT}), tip)
						golem_flash = 0.05
					else:
						_spawn(Recipes.build("guard", tier, style, {"dir": Vector2.RIGHT}), tip)])
			total = t0 + tiers.size() * 1.35 + 0.4
		"slash":
			golem.visible = false
			knight.position.x = 380
			var t0 := 0.25
			for i in tiers.size():
				var tier: int = tiers[i]
				var st := t0 + i * 1.1
				swing_starts.append(st)
				ev.append([st + CONTACT, "actor", func():
					_spawn(Recipes.build("slash", tier, style, {"a0": -2.5, "a1": -0.05, "radius": 120.0}), knight.position + Vector2(-8, -112))])
			total = t0 + tiers.size() * 1.1 + 0.5
		"explosion":
			knight.position.x = 130
			var times := [0.3, 2.0, 4.4]
			var xs := [360.0, 380.0, 400.0]
			for i in tiers.size():
				var tier: int = tiers[i]
				var g: float = [36.0, 62.0, 96.0][tier - 1]
				ev.append([times[i], "scene", func(): _spawn(Recipes.build("explosion", tier, style, {"ground_y": g}), Vector2(xs[i], FLOOR - g))])
			total = times[tiers.size() - 1] + [1.8, 2.6, 3.4][tiers[-1] - 1] + 0.2
		"pickup":
			knight.position.x = 300
			gem.visible = true
			gem.position = Vector2(470, 330)
			for i in tiers.size():
				var tier: int = tiers[i]
				var t := 0.6 + i * 1.3
				ev.append([t, "scene", func():
					gem.visible = false
					_spawn(Recipes.build("pickup", tier, style), gem.position)])
				if i < tiers.size() - 1:
					ev.append([t + 0.9, "scene", func(): gem.visible = true])
			total = 0.6 + tiers.size() * 1.3 + 0.2
		"land":
			golem.visible = true
			knight.position.x = 420
			for i in tiers.size():
				drop_starts.append(0.2 + i * 1.3)
			total = 0.2 + tiers.size() * 1.3 + 0.5
	return [total, ev]

func _land_anim(t: float) -> void:
	# knight falls from above (height grows with tier) and lands; landing spawns the land effect
	var y := FLOOR + 4
	for i in drop_starts.size():
		var st: float = drop_starts[i]
		var fall := 0.42
		var h: float = [110.0, 200.0, 320.0][tiers[i] - 1]
		var lt := t - st
		if lt >= 0.0 and lt < fall:
			var k := lt / fall
			y = FLOOR + 4 - h * (1.0 - k * k)
		elif lt >= fall and not landed.has(i):
			landed[i] = true
			_spawn(Recipes.build("land", tiers[i], style), Vector2(knight.position.x, FLOOR + 2))
		if lt >= fall and lt < fall + 0.08:
			knight.scale = Vector2(1.04, 0.94)
		elif lt >= fall + 0.08 and lt < fall + 0.2:
			knight.scale = Vector2.ONE
	knight.position.y = y

func _run() -> void:
	_build_stage()
	var sc := _scenario()
	var total: float = sc[0]
	var events: Array = sc[1]
	var frames := int(total * FPS)
	DirAccess.make_dir_recursive_absolute(out)
	var t := 0.0
	var done := {}
	for fi in frames:
		var dt := 1.0 / FPS
		for i in events.size():
			if done.has(i):
				continue
			var e: Array = events[i]
			var clock := actor_t if e[1] == "actor" else t
			if clock >= e[0]:
				done[i] = true
				e[2].call()
		_knight_anim()
		if kind == "land":
			_land_anim(t)
		# game-side responses
		if shake_left > 0.0:
			var k := shake_left / shake_len
			cam.offset = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * shake_amp * k * k
			shake_left -= dt
		else:
			cam.offset = Vector2.ZERO
		if golem_flash > 0.0:
			golem.modulate = Color(1.35, 1.3, 1.25)
			golem_flash -= dt
		else:
			golem.modulate = Color.WHITE
		golem.position.x = golem_x + (3.0 * sin(t * 90.0) if freeze > 0.0 and kind == "hit" else 0.0)
		if kind == "pickup" and gem.visible:
			gem.position.y = 330 + 5.0 * sin(t * 4.0)
		await RenderingServer.frame_post_draw
		var img := out_vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.save_png(out.path_join("f_%04d.png" % fi))
		t += dt
		if freeze > 0.0:
			freeze -= dt
		else:
			actor_t += dt
	print("SHOWCASE ", kind, " ", style, " frames ", frames, " -> ", out)
	quit(0)
