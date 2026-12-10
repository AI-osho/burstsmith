extends RefCounted
## BurstSmith app look. Four looks: three retro pixel looks — Crystal (the default: blue RPG windows), Console
## (grey plastic and four coloured buttons) and Night (a dark action-game HUD) — and Clean (the dark house style
## shared with the user's other tools). Call set_look() before build(); the colour tokens below follow the look.

const RetroSkin := preload("res://app/retro_skin.gd")
const Symbols := preload("res://app/pixel_symbols.gd")

const LOOKS := ["crystal", "console", "night", "clean"]
const LOOK_NAMES := {"crystal": "Crystal", "console": "Console", "night": "Night", "clean": "Clean"}
const DEFAULT_LOOK := "crystal"
const FONT_REGULAR := "res://app/fonts/PixelMplus12-Regular.ttf"
const FONT_BOLD := "res://app/fonts/PixelMplus12-Bold.ttf"

static var look := "clean"
## Optional retro extras (Settings): scanlines (Console previews, Night screen), window motion, menu sounds.
static var scanlines_on := true

# Colour tokens of the current look (Clean values until set_look runs).
static var BG0 := Color("0e1015")
static var BG1 := Color("151922")
static var BG2 := Color("1c212b")
static var BG3 := Color("252b37")
static var LINE := Color("2c3340")
static var TEXT := Color("e6e9ef")
static var MUTED := Color("9aa3b2")
static var FAINT := Color("6b7383")
static var ACCENT := Color("ff8a3d")
static var ACCENT_DIM := Color("a8582a")
static var CYAN := Color("45d3f0")
static var TEAL := Color("2fd3b4")
static var VIOLET := Color("b285ff")
static var DANGER := Color("ff6470")
static var SUCCESS := Color("52d68a")
static var TITLE := Color("9aa3b2")
static var ON_TEXT := Color.WHITE
static var PRIMARY_TEXT := Color("1a1006")
static var PICK_TEXT := Color("1a1006")
static var SHADE := Color(0, 0, 0, 0.6)

const CLEAN := {
	"bg0": "0e1015", "bg1": "151922", "bg2": "1c212b", "bg3": "252b37", "line": "2c3340", "text": "e6e9ef",
	"muted": "9aa3b2", "faint": "6b7383", "accent": "ff8a3d", "accent_dim": "a8582a", "cyan": "45d3f0",
	"danger": "ff6470", "success": "52d68a", "title": "9aa3b2", "on_text": "ffffff", "primary_text": "1a1006",
	"pick_text": "1a1006",
}

## Retro looks. Colours are hex strings; "window" etc. are the pieces drawn by retro_skin.gd.
const RETRO := {
	"crystal": {
		"page": "05071c", "page2": "070a26", "text": "f2f4ff", "muted": "d0d5f7", "faint": "7f88c8", "title": "ffe066",
		"accent": "ffe066", "cyan": "8fe3ff", "success": "8affb4", "danger": "ffcccc", "shadow": "0a0d36", "line": "8c95dc",
		"on_text": "1b1430", "primary_text": "ffffff", "pick_text": "1b1430", "shade": "00000a99",
		"win_layers": ["02030f", "eef0ff", "eef0ff", "8c95dc", "10164f"], "win_chamfer": 3,
		"win_fill": ["3a50bf", "354bb7", "3046ae", "2a40a4", "253a99", "20348e", "1b2e83", "172877", "122172"],
		"btn_layers": ["02030f", "eef0ff", "8c95dc"], "btn_fill": ["3e56c8", "3650c0", "2f47b4", "283fa8", "22379c"],
		"btn_hover_layers": ["02030f", "ffe066", "8c95dc"], "btn_hover_fill": ["4a62d4", "4259cb", "3a51bf", "3349b3", "2c41a8"],
		"on_layers": ["02030f", "fff2b0", "c8901a"], "on_fill": ["ffe486", "fbd060", "f6c24a", "f0b42a"],
		"primary_layers": ["02030f", "eef0ff", "e08a5a"], "primary_fill": ["b8441b", "ad3d19", "a33717", "9c3216"],
		"primary_hover_fill": ["c84d20", "bd461e", "b2401b", "a8391a"],
		"off_layers": ["02030f", "5a62a0", "3a4290"], "off_fill": ["28348a", "1f2a75"],
		"input_layers": ["8a93d6"], "input_focus_layers": ["ffe066"], "input_fill": "0b0f3a",
		"track_layers": ["e9ecff"], "track_fill": "0b0f3a", "gauge": ["ffe25a", "ffc93a", "ffaa33", "ff8a2c"],
		"knob": ["tab", "f4f4ff", "10102a"], "check_layers": ["e9ecff"], "check_fill": "0b0f3a", "check_mark": "ffe066",
		"row_sel": "ffffff1a", "pick_layers": ["02030f", "ffe066", "ffe066", "fff2b0", "10164f"],
		"hover_layers": ["02030f", "eef0ff", "eef0ff", "ffe066", "10164f"], "badge": "ffe066",
		"bar": "", "popup_hover": "ffe06647", "hand": ["ffffff", "b0b6d6", "101028"], "sep": "8c95dc",
		"samples": {"window": ["3a50bf", "122172"], "page": ["05071c", "070a26"], "button": ["3e56c8", "22379c"],
			"on": ["ffe486", "f0b42a"], "primary": ["b8441b", "9c3216"], "badge": ["ffe066"]},
	},
	"console": {
		"page": "cdc8c0", "page2": "c6c1b8", "text": "26242c", "muted": "4f4c58", "faint": "8d8993", "title": "4e34a0",
		"accent": "b0262d", "cyan": "2f53c4", "success": "1f6e3a", "danger": "b0262d", "shadow": "", "line": "8d8993",
		"on_text": "ffffff", "primary_text": "ffffff", "pick_text": "26242c", "shade": "26242c88",
		"win_layers": ["3d3b45", "3d3b45", ["ffffff", "b2ada3"], ["ffffff", "b2ada3"]], "win_chamfer": 2, "win_fill": "ebe8e2",
		"btn_layers": ["3d3b45", "3d3b45", ["ffffff", "b2ada3"]], "btn_fill": "dcd8d0",
		"btn_hover_layers": ["3d3b45", "3d3b45", ["ffffff", "b2ada3"]], "btn_hover_fill": "e9e5de",
		"on_layers": ["3d3b45", "3d3b45", ["8aa0e6", "2a47a6"]], "on_fill": "3a5fcf",
		"primary_layers": ["3d3b45", "3d3b45", ["e07a80", "8e1e24"]], "primary_fill": "c42a32", "primary_hover_fill": "d0343c",
		"play_layers": ["3d3b45", "3d3b45", ["6fb88a", "175a2e"]], "play_fill": "22783f", "play_hover_fill": "2a8749",
		"off_layers": ["8d8993", "8d8993", ["f0ede8", "c9c5bd"]], "off_fill": "d6d2ca",
		"input_layers": ["3d3b45", "3d3b45", ["b2ada3", "ffffff"]], "input_focus_layers": ["3a5fcf", "3a5fcf", ["b2ada3", "ffffff"]],
		"input_fill": "fbfaf7",
		"track_layers": ["3d3b45", "3d3b45"], "track_fill": "b9b4ab", "gauge": ["8a7fd0"],
		"knob": ["round", "d8343c", "3d3b45"], "check_layers": ["3d3b45", "3d3b45"], "check_fill": "fbfaf7", "check_mark": "2f53c4",
		"row_sel": "d9d4f2", "pick_layers": ["3d3b45", "3d3b45", ["fff3b8", "c79a12"], ["fff3b8", "c79a12"]], "pick_fill": "f7e7a6",
		"hover_layers": ["3a5fcf", "3a5fcf", ["ffffff", "b2ada3"], ["ffffff", "b2ada3"]], "badge": "f0c030",
		"bar": "e9e6df", "bar_line": "3d3b45", "popup_hover": "3a5fcf", "popup_hover_text": "ffffff",
		"hand": ["ffffff", "c9c5bd", "26242c"], "sep": "8d8993", "screen": "2a2930",
		"samples": {"window": ["ebe8e2"], "page": ["cdc8c0", "c6c1b8"], "button": ["dcd8d0"], "on": ["3a5fcf"],
			"primary": ["c42a32"], "badge": ["f0c030"], "play": ["22783f"], "bar": ["e9e6df"]},
	},
	"night": {
		"page": "04050a", "stars": ["3a5f80", "24415a"], "text": "d6f2ec", "muted": "7fb3a9", "faint": "3f6159",
		"title": "ffb22e", "accent": "ffb22e", "cyan": "1ee3c8", "success": "1ee3c8", "danger": "ff6b8a", "shadow": "",
		"line": "164e47", "on_text": "120a00", "primary_text": "12000a", "pick_text": "12000a", "shade": "000000a8",
		"win_layers": ["164e47", "164e47"], "win_fill": "090d16", "brackets": "1ee3c8",
		"btn_layers": ["1b5c54", "1b5c54"], "btn_fill": "0d1420", "btn_hover_layers": ["1ee3c8", "1ee3c8"], "btn_hover_fill": "0f1a28",
		"on_layers": ["ffb22e", "ffb22e"], "on_fill": "ffb22e",
		"primary_layers": ["ff3d9a", "ff3d9a"], "primary_fill": "ff3d9a", "primary_hover_fill": "ff5aab",
		"off_layers": ["12302b", "12302b"], "off_fill": "080b12",
		"input_layers": ["1b5c54", "1b5c54"], "input_focus_layers": ["1ee3c8", "1ee3c8"], "input_fill": "03060c",
		"track_layers": ["1b5c54", "1b5c54"], "track_fill": "03060c", "gauge_blocks": "1ee3c8",
		"knob": ["notch", "ffb22e", "120a00"], "check_layers": ["1ee3c8"], "check_fill": "03060c", "check_mark": "ffb22e",
		"row_sel": "1ee3c81f", "row_sel_bar": "1ee3c8", "pick_layers": ["ff3d9a", "ff3d9a"], "pick_brackets": "ff3d9a",
		"hover_layers": ["1ee3c8", "1ee3c8"], "badge": "ff3d9a", "bar": "070a12", "bar_line": "1ee3c8",
		"popup_hover": "ffb22e", "popup_hover_text": "120a00", "hand": [], "sep": "1b5c54", "prefix": "▶ ",
		"samples": {"window": ["090d16"], "page": ["04050a"], "button": ["0d1420"], "on": ["ffb22e"],
			"primary": ["ff3d9a"], "badge": ["ff3d9a"], "bar": ["070a12"]},
	},
}

static func set_look(name: String) -> void:
	look = name if name in LOOKS else DEFAULT_LOOK
	if look == "clean":
		var c := CLEAN
		BG0 = Color(c.bg0)
		BG1 = Color(c.bg1)
		BG2 = Color(c.bg2)
		BG3 = Color(c.bg3)
		LINE = Color(c.line)
		TEXT = Color(c.text)
		MUTED = Color(c.muted)
		FAINT = Color(c.faint)
		ACCENT = Color(c.accent)
		ACCENT_DIM = Color(c.accent_dim)
		CYAN = Color(c.cyan)
		DANGER = Color(c.danger)
		SUCCESS = Color(c.success)
		TITLE = Color(c.title)
		ON_TEXT = Color(c.on_text)
		PRIMARY_TEXT = Color(c.primary_text)
		PICK_TEXT = Color(c.pick_text)
		SHADE = Color(0, 0, 0, 0.6)
		return
	var p: Dictionary = RETRO[look]
	BG0 = Color(p.page)
	BG1 = Color(p.page)
	BG2 = _first(p.win_fill)
	BG3 = _first(p.btn_fill)
	LINE = Color(p.line)
	TEXT = Color(p.text)
	MUTED = Color(p.muted)
	FAINT = Color(p.faint)
	ACCENT = Color(p.accent)
	ACCENT_DIM = _first(p.on_fill)
	CYAN = Color(p.cyan)
	DANGER = Color(p.danger)
	SUCCESS = Color(p.success)
	TITLE = Color(p.title)
	ON_TEXT = Color(p.on_text)
	PRIMARY_TEXT = Color(p.primary_text)
	PICK_TEXT = Color(p.pick_text)
	SHADE = Color(p.shade)

static func is_retro() -> bool:
	return look != "clean"

static func _first(v: Variant) -> Color:
	return Color(v[0]) if v is Array else Color(v)

static func _p() -> Dictionary:
	return RETRO.get(look, {})

## Font sizes by role. Retro looks use whole multiples of the pixel font's 12 px so it stays sharp.
static func fs(role: String) -> int:
	if not is_retro():
		return {"default": 14, "muted": 13, "heading": 18, "title": 30, "section": 12, "number": 15}.get(role, 14)
	return {"default": 12, "muted": 12, "heading": 24, "title": 36, "section": 12, "number": 12}.get(role, 12)

# ---------------------------------------------------------------- pixel font

static var _fonts := {}

## PixelMplus12 set up to draw without smoothing: rasterised at 12 px and scaled by whole numbers only.
static func pixel_font(bold := false) -> FontFile:
	var key := "b" if bold else "r"
	if _fonts.has(key):
		return _fonts[key]
	var src: FontFile = load(FONT_BOLD if bold else FONT_REGULAR)
	var f: FontFile = src.duplicate()
	f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	f.hinting = TextServer.HINTING_NONE
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	f.fixed_size = 12
	f.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_INTEGER_ONLY
	f.fallbacks = [Symbols.build(f.get_ascent(12), f.get_descent(12))]
	_fonts[key] = f
	return f

# ---------------------------------------------------------------- shared pieces

static func box(bg: Color, radius := 6, border := Color(0, 0, 0, 0), bw := 0, pad := 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	if bw > 0:
		s.border_color = border
		s.set_border_width_all(bw)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	return s

static func empty(pad := 0, pad_v := -1) -> StyleBoxEmpty:
	var s := StyleBoxEmpty.new()
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad if pad_v < 0 else pad_v
	s.content_margin_bottom = pad if pad_v < 0 else pad_v
	return s

static func _cols(v: Variant) -> Variant:
	if v is Array:
		var out := []
		for c in v:
			out.append(_cols(c) if c is Array else Color(c))
		return out
	return Color(v)

## A retro frame from the look's keys: layers_key / fill_key / pad.
static func _frame(layers_key: String, fill: Variant, pad: Variant, extra := {}) -> StyleBoxTexture:
	var p := _p()
	var spec := {"layers": _cols(p[layers_key]), "fill": _cols(fill), "pad": pad}
	if layers_key == "win_layers" or layers_key == "pick_layers" or layers_key == "hover_layers":
		spec.chamfer = p.get("win_chamfer", 0)
	elif p.has("win_chamfer"):
		spec.chamfer = mini(2, p.win_chamfer)
	spec.merge(extra, true)
	return RetroSkin.frame(spec)

static func window(pad := 12) -> StyleBox:
	if not is_retro():
		return box(BG2, 8, LINE, 1, pad)
	var p := _p()
	var extra := {}
	if p.has("brackets"):
		extra.brackets = {"color": Color(p.brackets), "len": 10, "width": 2}
	return _frame("win_layers", p.win_fill, pad, extra)

## Styleboxes by role, so screens need not know which look is active.
static func panel(role: String) -> StyleBox:
	var p := _p()
	match role:
		"bar":
			if not is_retro():
				return box(BG1, 0, Color(0, 0, 0, 0), 0, 10)
			if str(p.bar) == "":
				return empty(10, 8)
			var s := box(Color(p.bar), 0, Color(0, 0, 0, 0), 0, 10)
			s.border_color = Color(p.bar_line)
			s.border_width_bottom = 2
			return s
		"side":
			return box(BG1, 0, Color(0, 0, 0, 0), 0, 12) if not is_retro() else window(12)
		"inspector":
			return box(BG1, 0, Color(0, 0, 0, 0), 0, 0) if not is_retro() else empty(0)
		"centre":
			return box(BG0, 0, Color(0, 0, 0, 0), 0, 14) if not is_retro() else empty(0, 0)
		"group":
			return empty(0) if not is_retro() else window(10)
		"row":
			return box(Color(0, 0, 0, 0), 6, Color(0, 0, 0, 0), 0, 8) if not is_retro() else empty(8, 5)
		"row_sel":
			if not is_retro():
				return box(BG3, 6, ACCENT, 1, 8)
			var s := box(Color(p.row_sel), 0, Color(0, 0, 0, 0), 0, 8)
			s.content_margin_top = 5
			s.content_margin_bottom = 5
			if p.has("row_sel_bar"):
				s.border_color = Color(p.row_sel_bar)
				s.border_width_left = 3
			return s
		"tile":
			return box(BG2, 8, LINE, 1, 10) if not is_retro() else window(10)
		"tile_hover":
			if not is_retro():
				return box(BG2, 8, MUTED, 1, 10)
			var extra := {}
			if p.has("brackets"):
				extra.brackets = {"color": Color(p.brackets), "len": 10, "width": 2}
			return _frame("hover_layers", p.win_fill, 10, extra)
		"tile_picked":
			if not is_retro():
				return box(BG2, 8, ACCENT, 3, 10)
			var extra := {}
			if p.has("pick_brackets"):
				extra.brackets = {"color": Color(p.pick_brackets), "len": 16, "width": 3}
			return _frame("pick_layers", p.get("pick_fill", p.win_fill), 10, extra)
		"badge":
			var b := box(ACCENT if not is_retro() else Color(p.badge), 4 if not is_retro() else 0, Color(0, 0, 0, 0), 0, 6)
			b.content_margin_top = 1
			b.content_margin_bottom = 1
			return b
		"frame":
			return box(BG1, 10, LINE, 1, 0) if not is_retro() else window(6)
		"modal":
			return box(BG2, 10, LINE, 1, 20) if not is_retro() else window(20)
		"toast":
			return box(BG3, 8, LINE, 1, 14) if not is_retro() else window(12)
		"code":
			return box(BG0, 6, LINE, 1, 10) if not is_retro() else _frame("input_layers", p.input_fill, 10)
		"screen":
			if look == "console":
				var s := box(Color(p.screen), 10, Color(0, 0, 0, 0), 0, 6)
				s.anti_aliasing = false
				s.content_margin_top = 6
				s.content_margin_bottom = 6
				return s
			return empty(0)
	return empty(0)

## Tiled pattern behind the windows (null for Clean).
static func page_texture() -> Texture2D:
	var p := _p()
	match look:
		"crystal": return RetroSkin.checker(Color(p.page), Color(p.page2))
		"console": return RetroSkin.ribs(Color(p.page), Color(p.page2))
		"night": return RetroSkin.stars(Color(p.page), _cols(p.stars))
	return null

## The pointing hand that marks the selected row and the picked candidate (null when the look has none).
static func hand_texture() -> Texture2D:
	var h: Array = _p().get("hand", [])
	if h.is_empty():
		return null
	return RetroSkin.hand(Color(h[0]), Color(h[1]), Color(h[2]))

static func section_prefix() -> String:
	return str(_p().get("prefix", ""))

static func scanlines_on_screen() -> bool:
	return look == "night" and scanlines_on

static func scanlines_on_previews() -> bool:
	return look == "console" and scanlines_on

static func scanline_texture() -> Texture2D:
	return RetroSkin.scanlines(0.16 if look == "night" else 0.22)

# ---------------------------------------------------------------- theme

static func build() -> Theme:
	return _build_clean() if not is_retro() else _build_retro()

static func _build_clean() -> Theme:
	var t := Theme.new()
	t.default_font_size = 14
	# buttons
	t.set_stylebox("normal", "Button", box(BG3, 6, LINE, 1, 10))
	t.set_stylebox("hover", "Button", box(BG3.lightened(0.08), 6, MUTED.darkened(0.3), 1, 10))
	t.set_stylebox("pressed", "Button", box(ACCENT_DIM, 6, ACCENT, 1, 10))
	t.set_stylebox("hover_pressed", "Button", box(ACCENT_DIM.lightened(0.08), 6, ACCENT, 1, 10))
	t.set_stylebox("disabled", "Button", box(BG2, 6, LINE, 1, 10))
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), 6, ACCENT, 2, 10))
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_hover_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", FAINT)
	# accent button variation
	t.set_type_variation("AccentButton", "Button")
	t.set_stylebox("normal", "AccentButton", box(ACCENT, 6, ACCENT, 1, 12))
	t.set_stylebox("hover", "AccentButton", box(ACCENT.lightened(0.12), 6, ACCENT.lightened(0.12), 1, 12))
	t.set_stylebox("pressed", "AccentButton", box(ACCENT.darkened(0.15), 6, ACCENT, 1, 12))
	t.set_stylebox("disabled", "AccentButton", box(BG3, 6, LINE, 1, 12))
	t.set_color("font_color", "AccentButton", Color("1a1006"))
	t.set_color("font_hover_color", "AccentButton", Color("1a1006"))
	t.set_color("font_pressed_color", "AccentButton", Color("1a1006"))
	t.set_color("font_disabled_color", "AccentButton", FAINT)
	# flat (toolbar) button variation
	t.set_type_variation("FlatButton", "Button")
	t.set_stylebox("normal", "FlatButton", box(Color(0, 0, 0, 0), 6, Color(0, 0, 0, 0), 0, 8))
	t.set_stylebox("hover", "FlatButton", box(BG3, 6, Color(0, 0, 0, 0), 0, 8))
	t.set_stylebox("pressed", "FlatButton", box(BG3.lightened(0.05), 6, ACCENT_DIM, 1, 8))
	t.set_stylebox("disabled", "FlatButton", box(Color(0, 0, 0, 0), 6, Color(0, 0, 0, 0), 0, 8))
	t.set_type_variation("PlayButton", "Button")
	# panels
	t.set_stylebox("panel", "Panel", box(BG1, 0))
	t.set_stylebox("panel", "PanelContainer", box(BG1, 0, Color(0, 0, 0, 0), 0, 0))
	t.set_type_variation("Card", "PanelContainer")
	t.set_stylebox("panel", "Card", box(BG2, 8, LINE, 1, 14))
	t.set_type_variation("Section", "PanelContainer")
	t.set_stylebox("panel", "Section", box(BG2, 8, LINE, 1, 12))
	# labels
	t.set_color("font_color", "Label", TEXT)
	t.set_type_variation("Muted", "Label")
	t.set_color("font_color", "Muted", MUTED)
	t.set_font_size("font_size", "Muted", 13)
	t.set_type_variation("Heading", "Label")
	t.set_font_size("font_size", "Heading", 18)
	t.set_type_variation("Title", "Label")
	t.set_font_size("font_size", "Title", 30)
	t.set_type_variation("SectionTitle", "Label")
	t.set_font_size("font_size", "SectionTitle", 12)
	t.set_color("font_color", "SectionTitle", MUTED)
	# inputs
	t.set_stylebox("normal", "LineEdit", box(BG0, 5, LINE, 1, 8))
	t.set_stylebox("focus", "LineEdit", box(BG0, 5, ACCENT, 1, 8))
	t.set_stylebox("read_only", "LineEdit", box(BG1, 5, LINE, 1, 8))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_color("selection_color", "LineEdit", ACCENT_DIM)
	t.set_stylebox("normal", "OptionButton", box(BG3, 6, LINE, 1, 10))
	t.set_stylebox("hover", "OptionButton", box(BG3.lightened(0.08), 6, MUTED.darkened(0.3), 1, 10))
	t.set_stylebox("pressed", "OptionButton", box(BG3, 6, ACCENT, 1, 10))
	t.set_stylebox("focus", "OptionButton", box(Color(0, 0, 0, 0), 6, ACCENT, 2, 10))
	# sliders
	var track := box(BG0, 3, LINE, 1, 0)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	var fill := box(ACCENT_DIM, 3, Color(0, 0, 0, 0), 0, 0)
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	t.set_icon("grabber", "HSlider", _dot(14, ACCENT))
	t.set_icon("grabber_highlight", "HSlider", _dot(14, ACCENT.lightened(0.2)))
	# lists, popups, check boxes
	t.set_stylebox("panel", "ItemList", box(BG1, 0, Color(0, 0, 0, 0), 0, 4))
	t.set_stylebox("panel", "PopupMenu", box(BG2, 6, LINE, 1, 6))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_stylebox("hover", "PopupMenu", box(ACCENT_DIM, 4, Color(0, 0, 0, 0), 0, 4))
	t.set_stylebox("panel", "TooltipPanel", box(BG3, 5, LINE, 1, 8))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_color("font_color", "CheckBox", TEXT)
	t.set_color("font_hover_color", "CheckBox", Color.WHITE)
	t.set_color("font_pressed_color", "CheckBox", TEXT)
	t.set_color("font_hover_pressed_color", "CheckBox", Color.WHITE)
	t.set_stylebox("normal", "CheckBox", box(Color(0, 0, 0, 0), 4, Color(0, 0, 0, 0), 0, 4))
	t.set_stylebox("hover", "CheckBox", box(BG3, 4, Color(0, 0, 0, 0), 0, 4))
	t.set_stylebox("pressed", "CheckBox", box(Color(0, 0, 0, 0), 4, Color(0, 0, 0, 0), 0, 4))
	t.set_stylebox("hover_pressed", "CheckBox", box(BG3, 4, Color(0, 0, 0, 0), 0, 4))
	t.set_stylebox("focus", "CheckBox", box(Color(0, 0, 0, 0), 4, ACCENT, 1, 4))
	t.set_icon("unchecked", "CheckBox", _check_icon(false, false))
	t.set_icon("checked", "CheckBox", _check_icon(true, false))
	t.set_icon("unchecked_disabled", "CheckBox", _check_icon(false, true))
	t.set_icon("checked_disabled", "CheckBox", _check_icon(true, true))
	t.set_stylebox("panel", "ScrollContainer", box(Color(0, 0, 0, 0), 0, Color(0, 0, 0, 0), 0, 0))
	t.set_constant("separation", "VBoxContainer", 8)
	t.set_constant("separation", "HBoxContainer", 8)
	return t

static func _build_retro() -> Theme:
	var p := _p()
	var t := Theme.new()
	t.default_font = pixel_font()
	t.default_font_size = fs("default")
	var bp := [10, 7, 10, 7]
	var btn := _frame("btn_layers", p.btn_fill, bp)
	var btn_hover := _frame("btn_hover_layers", p.btn_hover_fill, bp)
	var on := _frame("on_layers", p.on_fill, bp)
	var off := _frame("off_layers", p.off_fill, bp)
	var primary := _frame("primary_layers", p.primary_fill, [12, 7, 12, 7])
	var primary_hover := _frame("primary_layers", p.primary_hover_fill, [12, 7, 12, 7])
	var focus := _frame("input_focus_layers", Color(0, 0, 0, 0), bp)
	for type in ["Button", "FlatButton", "OptionButton", "MenuButton"]:
		if type == "FlatButton":
			t.set_type_variation("FlatButton", "Button")
		t.set_stylebox("normal", type, btn)
		t.set_stylebox("hover", type, btn_hover)
		t.set_stylebox("pressed", type, on)
		t.set_stylebox("hover_pressed", type, on)
		t.set_stylebox("disabled", type, off)
		t.set_stylebox("focus", type, focus)
		t.set_color("font_color", type, TEXT)
		t.set_color("font_hover_color", type, TEXT)
		t.set_color("font_focus_color", type, TEXT)
		t.set_color("font_pressed_color", type, ON_TEXT)
		t.set_color("font_hover_pressed_color", type, ON_TEXT)
		t.set_color("font_disabled_color", type, FAINT)
	t.set_type_variation("AccentButton", "Button")
	t.set_stylebox("normal", "AccentButton", primary)
	t.set_stylebox("hover", "AccentButton", primary_hover)
	t.set_stylebox("pressed", "AccentButton", primary)
	t.set_stylebox("hover_pressed", "AccentButton", primary_hover)
	t.set_stylebox("disabled", "AccentButton", off)
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(c, "AccentButton", PRIMARY_TEXT)
	t.set_color("font_disabled_color", "AccentButton", FAINT)
	t.set_type_variation("PlayButton", "Button")
	if p.has("play_fill"):
		t.set_stylebox("normal", "PlayButton", _frame("play_layers", p.play_fill, bp))
		t.set_stylebox("hover", "PlayButton", _frame("play_layers", p.play_hover_fill, bp))
		t.set_stylebox("pressed", "PlayButton", _frame("play_layers", p.play_fill, bp))
		for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			t.set_color(c, "PlayButton", Color.WHITE)
	# panels
	t.set_stylebox("panel", "Panel", empty(0))
	t.set_stylebox("panel", "PanelContainer", empty(0))
	t.set_type_variation("Card", "PanelContainer")
	t.set_stylebox("panel", "Card", window(14))
	t.set_type_variation("Section", "PanelContainer")
	t.set_stylebox("panel", "Section", window(12))
	# labels
	t.set_color("font_color", "Label", TEXT)
	if str(p.shadow) != "":
		t.set_color("font_shadow_color", "Label", Color(p.shadow))
		t.set_constant("shadow_offset_x", "Label", 1)
		t.set_constant("shadow_offset_y", "Label", 1)
		t.set_constant("shadow_outline_size", "Label", 0)
	t.set_type_variation("Muted", "Label")
	t.set_color("font_color", "Muted", MUTED)
	t.set_font_size("font_size", "Muted", fs("muted"))
	t.set_type_variation("Heading", "Label")
	t.set_font_size("font_size", "Heading", fs("heading"))
	t.set_type_variation("Title", "Label")
	t.set_font_size("font_size", "Title", fs("title"))
	t.set_type_variation("SectionTitle", "Label")
	t.set_font_size("font_size", "SectionTitle", fs("section"))
	t.set_color("font_color", "SectionTitle", TITLE)
	# inputs
	var input := _frame("input_layers", p.input_fill, [8, 6, 8, 6])
	var input_focus := _frame("input_focus_layers", p.input_fill, [8, 6, 8, 6])
	for type in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", type, input)
		t.set_stylebox("focus", type, input_focus)
		t.set_stylebox("read_only", type, input)
		t.set_color("font_color", type, TEXT)
		t.set_color("font_readonly_color", type, TEXT)
		t.set_color("caret_color", type, ACCENT)
		t.set_color("selection_color", type, Color(ACCENT, 0.35))
	# gauges
	var track := _frame("track_layers", p.track_fill, [0, 5, 0, 5])
	t.set_stylebox("slider", "HSlider", track)
	var gauge: StyleBox
	if p.has("gauge_blocks"):
		var bc := Color(p.gauge_blocks)
		gauge = RetroSkin.frame({"layers": [], "centre": Vector2i(10, 4), "tile_x": true, "pad": [0, 5, 0, 5],
			"centre_px": func(x: int, _y: int) -> Color: return bc if x < 8 else Color(0, 0, 0, 0)})
	else:
		gauge = RetroSkin.frame({"layers": [], "hfill": _cols(p.gauge), "pad": [0, 5, 0, 5]})
	t.set_stylebox("grabber_area", "HSlider", gauge)
	t.set_stylebox("grabber_area_highlight", "HSlider", gauge)
	var k: Array = p.knob
	t.set_icon("grabber", "HSlider", RetroSkin.knob(k[0], Color(k[1]), Color(k[2])))
	t.set_icon("grabber_highlight", "HSlider", RetroSkin.knob(k[0], Color(k[1]).lightened(0.2), Color(k[2])))
	# check boxes and menus
	var cl: Array = _cols(p.check_layers)
	var cf := Color(p.check_fill)
	var cm := Color(p.check_mark)
	var dim := Color(FAINT)
	t.set_icon("unchecked", "CheckBox", RetroSkin.box_icon(14, cl, cf))
	t.set_icon("checked", "CheckBox", RetroSkin.box_icon(14, cl, cf, cm))
	t.set_icon("unchecked_disabled", "CheckBox", RetroSkin.box_icon(14, [dim], cf))
	t.set_icon("checked_disabled", "CheckBox", RetroSkin.box_icon(14, [dim], cf, dim))
	for s in ["normal", "pressed", "focus"]:
		t.set_stylebox(s, "CheckBox", empty(4, 3))
	var hov := box(Color(p.row_sel) if not p.has("row_sel_bar") else Color(p.row_sel), 0, Color(0, 0, 0, 0), 0, 4)
	hov.content_margin_top = 3
	hov.content_margin_bottom = 3
	t.set_stylebox("hover", "CheckBox", hov)
	t.set_stylebox("hover_pressed", "CheckBox", hov)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(c, "CheckBox", TEXT)
	t.set_color("font_disabled_color", "CheckBox", FAINT)
	t.set_stylebox("panel", "PopupMenu", window(8))
	var ph := box(Color(p.popup_hover), 0, Color(0, 0, 0, 0), 0, 4)
	t.set_stylebox("hover", "PopupMenu", ph)
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color(p.get("popup_hover_text", p.text)))
	t.set_color("font_disabled_color", "PopupMenu", FAINT)
	t.set_icon("radio_checked", "PopupMenu", RetroSkin.box_icon(12, cl, cf, cm, true))
	t.set_icon("radio_unchecked", "PopupMenu", RetroSkin.box_icon(12, cl, cf))
	t.set_icon("checked", "PopupMenu", RetroSkin.box_icon(12, cl, cf, cm))
	t.set_icon("unchecked", "PopupMenu", RetroSkin.box_icon(12, cl, cf))
	var sep_line := StyleBoxLine.new()
	sep_line.color = Color(p.sep)
	sep_line.thickness = 1
	t.set_stylebox("separator", "PopupMenu", sep_line)
	t.set_stylebox("panel", "TooltipPanel", window(8))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", 12)
	t.set_stylebox("panel", "ScrollContainer", empty(0))
	t.set_stylebox("panel", "ItemList", empty(4))
	# scroll bars and separators
	for bar in ["VScrollBar", "HScrollBar"]:
		var track_s := empty(0)
		if bar == "VScrollBar":
			track_s.content_margin_left = 4
			track_s.content_margin_right = 4
		else:
			track_s.content_margin_top = 4
			track_s.content_margin_bottom = 4
		t.set_stylebox("scroll", bar, track_s)
		t.set_stylebox("scroll_focus", bar, track_s)
		var g := box(LINE, 0, Color(0, 0, 0, 0), 0, 0)
		t.set_stylebox("grabber", bar, g)
		t.set_stylebox("grabber_highlight", bar, box(ACCENT, 0, Color(0, 0, 0, 0), 0, 0))
		t.set_stylebox("grabber_pressed", bar, box(ACCENT, 0, Color(0, 0, 0, 0), 0, 0))
	var vline := StyleBoxLine.new()
	vline.vertical = true
	vline.color = Color(p.sep)
	vline.thickness = 2
	t.set_stylebox("separator", "VSeparator", vline)
	t.set_constant("separation", "VBoxContainer", 8)
	t.set_constant("separation", "HBoxContainer", 8)
	return t

# ---------------------------------------------------------------- readability check

## [what, foreground, background] pairs whose contrast must reach 4.5:1 (normal-size text). Retro looks list
## every panel colour a text colour is drawn on (each gradient's lightest and darkest band).
static func contrast_pairs() -> Array:
	var out := []
	if not is_retro():
		for fg in [["text", TEXT], ["muted", MUTED], ["accent", ACCENT], ["success", SUCCESS], ["danger", DANGER], ["cyan", CYAN]]:
			for bg in [["bg0", BG0], ["bg1", BG1], ["bg2", BG2]]:
				out.append(["%s on %s" % [fg[0], bg[0]], fg[1], bg[1]])
		out.append(["button text", TEXT, BG3])
		out.append(["accent button", Color("1a1006"), ACCENT])
		return out
	var p := _p()
	var s: Dictionary = p.samples
	for fg in [["text", TEXT], ["muted", MUTED], ["title", TITLE], ["accent", ACCENT], ["success", SUCCESS],
			["danger", DANGER], ["cyan", CYAN]]:
		for c in s.window:
			out.append(["%s on window %s" % [fg[0], c], fg[1], Color(c)])
	# straight on the page: the home screen's title and texts, the top bar of a look without a bar colour
	for fg in [["text", TEXT], ["muted", MUTED], ["title", TITLE]]:
		for c in s.page:
			out.append(["%s on page %s" % [fg[0], c], fg[1], Color(c)])
	for c in s.button:
		out.append(["button text on " + c, TEXT, Color(c)])
	for c in s.on:
		out.append(["selected text on " + c, ON_TEXT, Color(c)])
	for c in s.primary:
		out.append(["accent button text on " + c, PRIMARY_TEXT, Color(c)])
	for c in s.badge:
		out.append(["badge text on " + c, PICK_TEXT, Color(c)])
	for c in s.get("play", []):
		out.append(["play button text on " + c, Color.WHITE, Color(c)])
	for c in s.get("bar", []):
		for fg in [["text", TEXT], ["muted", MUTED], ["accent", ACCENT]]:
			out.append(["%s on top bar" % fg[0], fg[1], Color(c)])
	if p.has("pick_fill"):
		out.append(["text on picked tile", TEXT, Color(p.pick_fill)])
		out.append(["muted on picked tile", MUTED, Color(p.pick_fill)])
	if str(p.row_sel).length() == 6:
		out.append(["text on selected row", TEXT, Color(p.row_sel)])
		out.append(["muted on selected row", MUTED, Color(p.row_sel)])
	if p.has("popup_hover_text"):
		out.append(["menu hover text", Color(p.popup_hover_text), Color(p.popup_hover)])
	return out

static func contrast(a: Color, b: Color) -> float:
	var la := _lum(a)
	var lb := _lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)

static func _lum(c: Color) -> float:
	var f := func(v: float) -> float: return v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * f.call(c.r) + 0.7152 * f.call(c.g) + 0.0722 * f.call(c.b)

# ---------------------------------------------------------------- Clean's drawn icons

static func _dot(size: int, c: Color) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var r := size / 2.0
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			var a := clampf(r - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(c, a))
	return ImageTexture.create_from_image(img)

## 18 px check box: a light outline when off, an accent square with a dark tick when on.
static func _check_icon(on: bool, disabled: bool) -> ImageTexture:
	var n := 18
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var edge := (ACCENT if on else MUTED) if not disabled else FAINT
	var fill := (ACCENT if on else BG0) if not disabled else BG2
	for y in n:
		for x in n:
			var inside := x >= 1 and y >= 1 and x <= n - 2 and y <= n - 2
			var border := inside and (x <= 2 or y <= 2 or x >= n - 3 or y >= n - 3)
			if inside:
				img.set_pixel(x, y, edge if border else fill)
	if on:
		var tick := Color("1a1006") if not disabled else MUTED
		var pts := [Vector2(4.5, 9.0), Vector2(7.5, 12.5), Vector2(13.5, 5.5)]
		for i in 2:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			for k in 40:
				var p := a.lerp(b, k / 39.0)
				for dy in [-1, 0, 1]:
					for dx in [-1, 0, 1]:
						if absi(dx) + absi(dy) <= 1:
							img.set_pixel(clampi(int(p.x) + dx, 0, n - 1), clampi(int(p.y) + dy, 0, n - 1), tick)
	return ImageTexture.create_from_image(img)
