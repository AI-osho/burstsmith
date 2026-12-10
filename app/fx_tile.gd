extends PanelContainer
## One candidate in the picker: a live preview with its number, a short description and a "Picked" badge.
## Clicking it picks this candidate.

signal chosen(index: int)

const Th := preload("res://app/theme.gd")
const FxView := preload("res://app/fx_view.gd")
const T := preload("res://app/i18n.gd")
const Hand := preload("res://app/hand.gd")

var index := 1
var view: FxView
var picked := false
var _hover := false
var _num: Label
var _desc: Label
var _badge: Label
var _hint: Label
var _hitstop: Label
var _zoom: Label
var _hand: Control = null
var _hitstop_left := 0.0

func _init(i: int, description: String) -> void:
	index = i
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(220, 150)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_num = Label.new()
	_num.text = str(i)
	_num.add_theme_font_size_override("font_size", Th.fs("number"))
	_num.add_theme_color_override("font_color", Th.ACCENT)
	_desc = Label.new()
	_desc.text = description
	_desc.theme_type_variation = "Muted"
	_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_desc.clip_text = true
	_badge = Label.new()
	_badge.text = T.t("Picked")
	_badge.add_theme_color_override("font_color", Th.PICK_TEXT)
	_badge.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	_badge.add_theme_stylebox_override("normal", Th.panel("badge"))
	_hint = Label.new()
	_hint.text = T.t("Click or press %d to pick") % i
	_hint.theme_type_variation = "Muted"
	_zoom = Label.new()
	_zoom.theme_type_variation = "Muted"
	_zoom.tooltip_text = T.t("Preview zoom (Fit). Switch to Actual size to see real pixels.")
	var hand_tex := Th.hand_texture()
	if hand_tex != null:
		_hand = Hand.new(hand_tex)
		head.add_child(_hand)
	for c in [_num, _desc, _zoom, _badge, _hint]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(c)
	v.add_child(head)
	view = FxView.new()
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.custom_minimum_size = Vector2(160, 100)
	# the preview's frame: a TV bezel in the Console look (an empty box otherwise), with optional scanlines on top
	var screen := PanelContainer.new()
	screen.add_theme_stylebox_override("panel", Th.panel("screen"))
	screen.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(view)
	if Th.scanlines_on_previews():
		var lines := TextureRect.new()
		lines.texture = Th.scanline_texture()
		lines.stretch_mode = TextureRect.STRETCH_TILE
		lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		screen.add_child(lines)
	v.add_child(screen)
	_hitstop = Label.new()
	_hitstop.add_theme_color_override("font_color", Th.CYAN)
	_hitstop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hitstop.text = " "  # keeps its line so the preview does not jump
	v.add_child(_hitstop)
	view.hitstop.connect(_on_hitstop)
	mouse_entered.connect(func():
		_hover = true
		_restyle())
	mouse_exited.connect(func():
		_hover = false
		_restyle())
	_restyle()

func set_picked(on: bool) -> void:
	picked = on
	_restyle()

func _restyle() -> void:
	add_theme_stylebox_override("panel", Th.panel("tile_picked" if picked else ("tile_hover" if _hover else "tile")))
	_badge.visible = picked
	if _hand != null:
		_hand.modulate.a = 1.0 if picked else 0.0
	_hint.visible = not picked and _hover

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		chosen.emit(index)
		accept_event()

func _on_hitstop(d: float) -> void:
	_hitstop.text = T.t("Hit stop %.3f s") % d
	_hitstop_left = maxf(0.6, d * 4.0)

func _process(delta: float) -> void:
	var z := view.zoom_factor()
	_zoom.text = "" if is_equal_approx(z, 1.0) else "×%.2f" % z
	if _hitstop_left > 0.0:
		_hitstop_left -= delta
		if _hitstop_left <= 0.0:
			_hitstop.text = " "
