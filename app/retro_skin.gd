extends RefCounted
## Pixel-art pieces for the retro looks, drawn in code (no image files): nine-slice window and button frames,
## gauges, check boxes, the pointing hand, page patterns and scanlines. One texel is one UI pixel; the app
## draws them with nearest filtering so they stay sharp at 2x (Retina).

## A nine-slice frame. spec keys:
##   layers   outermost first, one pixel each: Color, or [top/left colour, bottom/right colour] for a bevel
##   chamfer  corner cut in pixels (0 = square corners)
##   fill     Color, or an Array of colours: vertical bands, top to bottom (stretched with the panel)
##   hfill    Array of colours: horizontal bands, left to right (gauges)
##   brackets {"color": Color, "len": int, "width": int}: L-shaped corner marks at top-left and bottom-right
##   pad      content padding: int, or [left, top, right, bottom]
##   tile_x   true: repeat the centre horizontally instead of stretching it
static func frame(spec: Dictionary) -> StyleBoxTexture:
	var layers: Array = spec.get("layers", [])
	var chamfer: int = spec.get("chamfer", 0)
	var br: Dictionary = spec.get("brackets", {})
	var blen: int = br.get("len", 0)
	var m: int = maxi(maxi(layers.size(), chamfer + 1 if chamfer > 0 else 0), blen)
	var fill: Variant = spec.get("fill", Color(0, 0, 0, 0))
	var hfill: Array = spec.get("hfill", [])
	var cw := 4
	var ch := 4
	if fill is Array:
		ch = (fill as Array).size() * 4
	if not hfill.is_empty():
		cw = hfill.size() * 4
	if spec.has("centre"):
		cw = spec.centre.x
		ch = spec.centre.y
	var w := 2 * m + cw
	var h := 2 * m + ch
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			img.set_pixel(x, y, _frame_pixel(x, y, w, h, m, cw, ch, layers, chamfer, fill, hfill, spec))
	if blen > 0:
		var bc: Color = br.color
		var bw: int = br.get("width", 2)
		for y in h:
			for x in w:
				var tl := (x < blen and y < bw) or (x < bw and y < blen)
				var rb := (x >= w - blen and y >= h - bw) or (x >= w - bw and y >= h - blen)
				if tl or rb:
					img.set_pixel(x, y, bc)
	var s := StyleBoxTexture.new()
	s.texture = ImageTexture.create_from_image(img)
	s.texture_margin_left = m
	s.texture_margin_right = m
	s.texture_margin_top = m
	s.texture_margin_bottom = m
	if spec.get("tile_x", false):
		s.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	var pad: Variant = spec.get("pad", m + 4)
	if pad is Array:
		s.content_margin_left = pad[0]
		s.content_margin_top = pad[1]
		s.content_margin_right = pad[2]
		s.content_margin_bottom = pad[3]
	else:
		s.content_margin_left = pad
		s.content_margin_right = pad
		s.content_margin_top = pad
		s.content_margin_bottom = pad
	return s

static func _frame_pixel(x: int, y: int, w: int, h: int, m: int, cw: int, ch: int, layers: Array, chamfer: int,
		fill: Variant, hfill: Array, spec: Dictionary) -> Color:
	var dl := x
	var dt := y
	var dr := w - 1 - x
	var db := h - 1 - y
	var d := mini(mini(dl, dt), mini(dr, db))
	if chamfer > 0:
		var dc := mini(mini(dl + dt, dr + dt), mini(dl + db, dr + db)) - chamfer
		if dc < 0:
			return Color(0, 0, 0, 0)
		d = mini(d, dc)
	if d < layers.size():
		var c: Variant = layers[d]
		if c is Array:
			return c[0] if mini(dt, dl) <= mini(db, dr) else c[1]
		return c
	if not hfill.is_empty():
		var i := clampi(int(float(x - m) / cw * hfill.size()), 0, hfill.size() - 1)
		return hfill[i]
	if spec.has("centre_px"):
		return (spec.centre_px as Callable).call(x - m, y - m)
	if fill is Array:
		var bands: Array = fill
		var j := clampi(int(float(y - m) / ch * bands.size()), 0, bands.size() - 1)
		return bands[j]
	return fill

## A small square image (check boxes, radio items): a frame of `layers` around `fill`, plus an optional mark.
static func box_icon(size: int, layers: Array, fill: Color, mark: Color = Color(0, 0, 0, 0), radio := false) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var d := mini(mini(x, y), mini(size - 1 - x, size - 1 - y))
			var corner := mini(mini(x + y, size - 1 - x + y), mini(x + size - 1 - y, 2 * (size - 1) - x - y))
			if corner < 1:
				continue
			if d < layers.size():
				var c: Variant = layers[d]
				img.set_pixel(x, y, (c[0] if mini(x, y) <= mini(size - 1 - x, size - 1 - y) else c[1]) if c is Array else c)
			else:
				img.set_pixel(x, y, fill)
	if mark.a > 0.0:
		var pat: Array = RADIO if radio else CHECK
		var ox: int = (size - (pat[0] as String).length()) / 2
		var oy: int = (size - pat.size()) / 2
		for py in pat.size():
			for px in pat[py].length():
				if pat[py][px] == "#":
					img.set_pixel(ox + px, oy + py, mark)
	return ImageTexture.create_from_image(img)

const CHECK := [
	".......#",
	"......##",
	"#....##.",
	"##..##..",
	".####...",
	"..##....",
]
const RADIO := [
	".##.",
	"####",
	"####",
	".##.",
]

## A gauge knob: a small bar or diamond with an outline.
static func knob(kind: String, fill: Color, outline: Color, hi := Color(1, 1, 1, 0.6)) -> ImageTexture:
	var pat: Array
	match kind:
		"round":
			pat = [
				"....oooo....", "..oohhhhoo..", ".ohhffffffo.", ".ohfffffffo.",
				"offffffffffo", "offffffffffo", "offffffffffo", "offffffffffo",
				".offffffffo.", ".offffffffo.", "..ooffffoo..", "....oooo....",
			]
		"notch":
			pat = ["oooo", "offo", "offo", "offo", "offo", "offo", "offo", "offo", "offo", "offo", "offo", "offo", "offo", "oooo"]
		_:  # "tab": a small block with a lit top edge
			pat = ["oooooooooo", "ohhhhhhhho"]
			for i in 10:
				pat.append("offffffffo")
			pat.append("oooooooooo")
	var w := 0
	for r in pat:
		w = maxi(w, (r as String).length())
	var img := Image.create(w, pat.size(), false, Image.FORMAT_RGBA8)
	for y in pat.size():
		var row: String = pat[y]
		for x in row.length():
			match row[x]:
				"o": img.set_pixel(x, y, outline)
				"f": img.set_pixel(x, y, fill)
				"h": img.set_pixel(x, y, fill.lerp(hi, hi.a))
	return ImageTexture.create_from_image(img)

## The pointing hand (16 x 11). glove: main colour, shade: lower fingers, outline: edge.
static func hand(glove: Color, shade: Color, outline: Color) -> ImageTexture:
	const PAT := [
		"................",
		"...####.........",
		"..#wwww#........",
		"..#wwwww#######.",
		".#wwwwwwwwwwwww#",
		".#wwwwwww######.",
		".#wwwwwwww#.....",
		".#wsswwwww#.....",
		".#wsssswww#.....",
		"..#ssssss#......",
		"...######.......",
	]
	var img := Image.create(16, PAT.size(), false, Image.FORMAT_RGBA8)
	for y in PAT.size():
		for x in 16:
			match PAT[y][x]:
				"#": img.set_pixel(x, y, outline)
				"w": img.set_pixel(x, y, glove)
				"s": img.set_pixel(x, y, shade)
	return ImageTexture.create_from_image(img)

## Page patterns, tiled behind the windows.
static func checker(a: Color, b: Color, cell := 2) -> ImageTexture:
	var img := Image.create(cell * 2, cell * 2, false, Image.FORMAT_RGBA8)
	for y in cell * 2:
		for x in cell * 2:
			img.set_pixel(x, y, a if ((x / cell) + (y / cell)) % 2 == 0 else b)
	return ImageTexture.create_from_image(img)

static func ribs(a: Color, b: Color, period := 4) -> ImageTexture:
	var img := Image.create(2, period, false, Image.FORMAT_RGBA8)
	for y in period:
		for x in 2:
			img.set_pixel(x, y, b if y == period - 1 else a)
	return ImageTexture.create_from_image(img)

static func stars(bg: Color, colours: Array, size := 128, count := 14, seed_value := 7) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(bg)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in count:
		img.set_pixel(rng.randi_range(0, size - 1), rng.randi_range(0, size - 1), colours[i % colours.size()])
	return ImageTexture.create_from_image(img)

## Horizontal scanlines: every `period`-th row darkened.
static func scanlines(alpha: float, period := 3) -> ImageTexture:
	var img := Image.create(2, period, false, Image.FORMAT_RGBA8)
	for x in 2:
		img.set_pixel(x, period - 1, Color(0, 0, 0, alpha))
	return ImageTexture.create_from_image(img)
