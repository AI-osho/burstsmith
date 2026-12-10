extends Control
## The retro looks' pointing hand: drawn at the left of its slot and nudged 2 px every 0.3 s, like a menu cursor.

var texture: Texture2D
var _off := -1

func _init(tex: Texture2D) -> void:
	texture = tex
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(tex.get_width() + 4, tex.get_height())
	size_flags_vertical = Control.SIZE_SHRINK_CENTER

func _process(_delta: float) -> void:
	var o := (Time.get_ticks_msec() / 300) % 2 * 2
	if o != _off:
		_off = o
		queue_redraw()

func _draw() -> void:
	draw_texture(texture, Vector2(_off, floorf((size.y - texture.get_height()) / 2.0)))
