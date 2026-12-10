extends SceneTree
## Draws one effect's candidates over time into a contact sheet, for the MCP server (bs_preview).
##   godot --path <app> --resolution 64x64 --position 0,0 --fixed-fps 60 --disable-vsync -s res://tools/preview.gd --
##     --request=<request.json> --out=<reply.json> --root=<work folder> --scratch=<folder for preview.png>
## Request args: path (a set file inside the work folder) or set (a set object); effect (name; optional when the set
## has one effect); candidates ([1-4], default all of the effect's); background (dark | bright | stage | "#RRGGBB" in 2D);
## columns (3-8 moments, default 6); tile ([w, h] pixels per picture, default [240, 160]).
## The sheet: one row per candidate (top to bottom), one column per moment (seconds in the header). Each candidate is
## also measured: how long something stays visible, how much of its picture it covers at most, hit stop and shake.
## Godot cannot draw without a window, so a small window shows for the few seconds this takes.

const CliOps := preload("res://cli_ops.gd")
const FxSet := preload("res://fx/lib/fx_set.gd")
const Recipes := preload("res://fx/lib/recipes.gd")
const Exporter := preload("res://fx/lib/exporter.gd")
const KindsInfo := preload("res://fx/lib/kinds_info.gd")
const Framing := preload("res://app/framing.gd")
const FxView := preload("res://app/fx_view.gd")

const FPS := 60.0
const GAP := 2
const LABEL_W := 30
const HEADER_H := 22
const SAMPLE_STEP := 3          # every 3rd pixel in both directions when measuring
const VISIBLE_DIFF := 0.06      # colour difference (sum of r, g, b) that counts as "something drawn"

var opts := {}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			opts[a.substr(2, a.find("=") - 2)] = a.substr(a.find("=") + 1)
	call_deferred("_run")

func _run() -> void:
	var reply: Dictionary = await _preview()
	var f := FileAccess.open(str(opts.get("out", "")), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(reply))
		f.close()
	quit(0)

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _preview() -> Dictionary:
	var work := str(opts.get("root", ""))
	var scratch := str(opts.get("scratch", ""))
	var rf := FileAccess.open(str(opts.get("request", "")), FileAccess.READ)
	if rf == null:
		return CliOps.fail("BAD_REQUEST", "Cannot read the request file.")
	var req: Variant = JSON.parse_string(rf.get_as_text())
	if typeof(req) != TYPE_DICTIONARY or typeof(req.get("args", {})) != TYPE_DICTIONARY:
		return CliOps.fail("BAD_REQUEST", "The request is not {\"op\": \"preview\", \"args\": {...}}.")
	var args: Dictionary = req.get("args", {})
	# the set
	var parsed: Dictionary
	if args.has("path"):
		var path := str(args.path)
		if not CliOps.inside(path, work):
			return CliOps.fail("PATH_OUTSIDE", "path must be inside the work folder %s." % work)
		if not FileAccess.file_exists(path):
			return CliOps.fail("NOT_FOUND", "%s does not exist." % path)
		parsed = FxSet.parse_text(FileAccess.get_file_as_string(path))
	elif args.has("set"):
		parsed = FxSet.parse(args.set)
	else:
		return CliOps.fail("INVALID_VALUE", "Give path (a set file) or set (a set object).")
	if not parsed.ok:
		return CliOps.fail("INVALID_SET", str(parsed.error), "bs_info lists every option and range.")
	var e: Dictionary = {}
	if args.has("effect"):
		for x in parsed.effects:
			if x.name == str(args.effect):
				e = x
		if e.is_empty():
			return CliOps.fail("NOT_FOUND", "There is no effect named \"%s\" (effects: %s)." % [str(args.effect),
				", ".join(parsed.effects.map(func(x): return x.name))])
	elif parsed.effects.size() == 1:
		e = parsed.effects[0]
	else:
		return CliOps.fail("INVALID_VALUE", "Name the effect to preview (effect).")
	var style: Dictionary = parsed.style
	var cands: Array = []
	var asked: Variant = args.get("candidates", null)
	if asked == null:
		for k in int(e.candidates):
			cands.append(k + 1)
	elif typeof(asked) == TYPE_ARRAY and not asked.is_empty() and asked.size() <= 4:
		for c in asked:
			if typeof(c) not in [TYPE_INT, TYPE_FLOAT] or float(c) != floor(float(c)) or int(c) < 1 or int(c) > 4:
				return CliOps.fail("INVALID_VALUE", "candidates must list numbers 1-4.")
			cands.append(int(c))
	else:
		return CliOps.fail("INVALID_VALUE", "candidates must list 1 to 4 numbers between 1 and 4.")
	var bg := str(args.get("background", "dark"))
	var bg_tex: Texture2D = null
	if bg.begins_with("#") and bg.length() == 7 and bg.substr(1).is_valid_hex_number():
		if str(style.get("target", "2d")) == "3d":
			return CliOps.fail("INVALID_VALUE", "A colour background is for 2D sets; 3D sets use dark, bright or stage.")
		var img := Image.create(8, 8, false, Image.FORMAT_RGB8)
		img.fill(Color(bg))
		bg_tex = ImageTexture.create_from_image(img)
	elif bg not in ["dark", "bright", "stage"]:
		return CliOps.fail("INVALID_VALUE", "background must be dark, bright, stage or a colour like \"#20301C\" (2D).")
	var cols := int(args.get("columns", 6))
	if cols < 3 or cols > 8:
		return CliOps.fail("INVALID_VALUE", "columns must be 3-8.")
	var tile := Vector2i(240, 160)
	if args.has("tile"):
		var t: Variant = args.tile
		if typeof(t) != TYPE_ARRAY or t.size() != 2 or float(t[0]) < 120 or float(t[0]) > 480 or float(t[1]) < 80 or float(t[1]) > 320:
			return CliOps.fail("INVALID_VALUE", "tile must be [width 120-480, height 80-320].")
		tile = Vector2i(int(t[0]), int(t[1]))

	# one row of live previews, captured every frame
	var size_k := float(style.get("size", 1.0))
	var fr := Framing.frame(e, size_k)
	var env := Exporter.recommended_environment(size_k)
	var vp := SubViewport.new()
	vp.size = Vector2i(tile.x * cands.size(), tile.y)
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var views: Array = []
	for k in cands.size():
		var v := FxView.new()
		v.position = Vector2(k * tile.x, 0)
		v.size = Vector2(tile)
		v.shake_on = false
		vp.add_child(v)
		views.append(v)
	await _frames(2)
	for v in views:
		v.set_environment(env)
		v.set_target(str(style.get("target", "2d")), str(e.kind), size_k)
		v.set_frame(fr.box, fr.floor)
		if bg_tex != null:
			v.set_background("game", bg_tex)
		else:
			v.set_background(bg)
	await _frames(3)
	await RenderingServer.frame_post_draw
	var empty := vp.get_texture().get_image()
	var facts: Array = []
	var dur := 0.0
	for k in cands.size():
		var variant: int = cands[k] - 1
		views[k].play(func() -> Node: return Recipes.build(e.kind, e.strength, style, FxSet.recipe_opts(e, variant)))
		var fx: Node = views[k].fx
		dur = maxf(dur, float(fx.duration))
		var names: Array = KindsInfo.SLASH_VARIANTS if e.kind == "slash" else KindsInfo.VARIANTS
		facts.append({"candidate": cands[k], "look": names[variant], "duration_s": snappedf(float(fx.duration), 0.001),
			"hitstop_s": fx.hitstop, "shake": fx.shakes.map(func(sh): return {"t": sh.t, "amplitude": sh.amplitude,
				"duration": sh.duration}),
			"visible_until_s": 0.0, "peak_cover": 0.0})
	# keep pictures at about 24 moments (dense at the start, where hits peak); the columns are chosen from them
	# once it is known how long the effect actually stays visible
	var keep := {}
	for i in 24:
		keep[int(round(dur * FPS * pow(i / 23.0, 1.5))) + 1] = true
	var stored := {}
	var last := int(ceil(dur * FPS)) + 2
	for f in range(1, last + 1):
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		var t := f / FPS
		if keep.has(f):
			stored[f] = img
		for k in cands.size():
			var cover := _cover(img, empty, Rect2i(k * tile.x, 0, tile.x, tile.y))
			if cover > 0.002:
				facts[k].visible_until_s = snappedf(t, 0.001)
			facts[k].peak_cover = maxf(float(facts[k].peak_cover), snappedf(cover, 0.001))
	for v in views:
		v.stop()
	var vis := 0.0
	for x in facts:
		vis = maxf(vis, float(x.visible_until_s))
	if vis <= 0.0:
		vis = dur
	var frames_kept: Array = stored.keys()
	frames_kept.sort()
	var times: Array = []
	var shots := {}
	for c in cols:
		var want := vis * pow(float(c) / float(cols - 1), 1.5) * FPS + 1.0
		var best: int = frames_kept[0]
		for f in frames_kept:
			if absf(f - want) < absf(best - want):
				best = f
		times.append(snappedf(best / FPS, 0.001))
		shots[c] = stored[best]

	# the contact sheet: candidates top to bottom, moments left to right
	var sheet := SubViewport.new()
	sheet.size = Vector2i(LABEL_W + cols * (tile.x + GAP), HEADER_H + cands.size() * (tile.y + GAP))
	sheet.transparent_bg = false
	sheet.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sheet)
	var back := ColorRect.new()
	back.color = Color("#14161c")
	back.size = Vector2(sheet.size)
	sheet.add_child(back)
	for c in cols:
		var l := Label.new()
		l.text = "%.2f s" % float(times[c])
		l.position = Vector2(LABEL_W + c * (tile.x + GAP) + 6, 2)
		l.add_theme_color_override("font_color", Color("#e8ecf4"))
		sheet.add_child(l)
		var img: Image = shots.get(c, empty)
		for k in cands.size():
			var tr := TextureRect.new()
			tr.texture = ImageTexture.create_from_image(img.get_region(Rect2i(k * tile.x, 0, tile.x, tile.y)))
			tr.position = Vector2(LABEL_W + c * (tile.x + GAP), HEADER_H + k * (tile.y + GAP))
			tr.size = Vector2(tile)
			sheet.add_child(tr)
	for k in cands.size():
		var l := Label.new()
		l.text = str(cands[k])
		l.position = Vector2(9, HEADER_H + k * (tile.y + GAP) + tile.y / 2.0 - 12)
		l.add_theme_color_override("font_color", Color("#ffe066"))
		l.add_theme_font_size_override("font_size", 20)
		sheet.add_child(l)
	await _frames(2)
	await RenderingServer.frame_post_draw
	var out_img := sheet.get_texture().get_image()
	if scratch != "":
		out_img.save_png(scratch.path_join("preview.png"))
	var zoom := 1.0
	if str(style.get("target", "2d")) != "3d":
		zoom = float(views[0].cam.zoom.x)
	return CliOps.ok({"effect": e.name, "kind": e.kind, "strength": e.strength, "target": style.get("target", "2d"),
		"background": bg, "picture": "preview.png",
		"layout": "rows: candidates %s (top to bottom); columns: seconds after the start (header)" % str(cands),
		"times_s": times, "tile_px": [tile.x, tile.y],
		"scale": ("1 picture pixel = %.2f effect pixels" % (1.0 / zoom)) if str(style.get("target", "2d")) != "3d" else "3D view: the mannequin is 1.8 m tall",
		"pick_now": e.pick, "candidates": facts,
		"notes": "visible_until_s: last moment anything of the effect is drawn; peak_cover: largest share of its picture it covers (0-1)."})

## Share of the sampled pixels in `r` that differ from the empty picture.
static func _cover(img: Image, empty: Image, r: Rect2i) -> float:
	var n := 0
	var hit := 0
	var y := r.position.y + 1
	while y < r.end.y:
		var x := r.position.x + 1
		while x < r.end.x:
			var a := img.get_pixel(x, y)
			var b := empty.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > VISIBLE_DIFF:
				hit += 1
			n += 1
			x += SAMPLE_STEP
		y += SAMPLE_STEP
	return float(hit) / float(maxi(n, 1))
