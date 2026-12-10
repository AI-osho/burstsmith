extends RefCounted
## Small builders for the app's controls (code-built UI, house style).

const Th := preload("res://app/theme.gd")

static func label(text: String, variation := "", wrap := false) -> Label:
	var l := Label.new()
	if variation != "":
		l.theme_type_variation = variation
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 60
	l.text = text
	return l

static func button(text: String, cb: Callable, variation := "", tooltip := "", focus := false) -> Button:
	var b := Button.new()
	b.text = text
	if variation != "":
		b.theme_type_variation = variation
	if tooltip != "":
		b.tooltip_text = tooltip
	if not focus:
		b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b

static func hbox(children: Array = [], sep := -1) -> HBoxContainer:
	var h := HBoxContainer.new()
	if sep >= 0:
		h.add_theme_constant_override("separation", sep)
	for c in children:
		h.add_child(c)
	return h

static func vbox(children: Array = [], sep := -1) -> VBoxContainer:
	var v := VBoxContainer.new()
	if sep >= 0:
		v.add_theme_constant_override("separation", sep)
	for c in children:
		v.add_child(c)
	return v

static func spacer(h := true) -> Control:
	var c := Control.new()
	if h:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c

## A small upper-case section heading (the Night look puts a marker in front).
static func section_title(text: String) -> Label:
	return label(Th.section_prefix() + text.to_upper(), "SectionTitle")

## A titled panel; returns the panel, its content box is panel.get_meta("box").
static func section(title: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "Section"
	var v := vbox([], 8)
	if title != "":
		v.add_child(section_title(title))
	p.add_child(v)
	p.set_meta("box", v)
	return p

## Segmented control: one toggle button per option. on_select(index) runs on user clicks only.
static func segmented(options: Array, selected: int, on_select: Callable, tooltips: Array = []) -> HBoxContainer:
	var h := hbox([], 4)
	var group := ButtonGroup.new()
	for i in options.size():
		var b := Button.new()
		b.text = str(options[i])
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.button_pressed = i == selected
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if i < tooltips.size():
			b.tooltip_text = str(tooltips[i])
		b.pressed.connect(func(): on_select.call(i))
		h.add_child(b)
	return h

## A labelled slider. log_scale: the slider moves in log2 space (for multipliers such as size 0.25-4).
## on_change(value) runs while dragging; on_done() when the drag ends. Double-click the value to reset.
static func slider_row(title: String, lo: float, hi: float, value: float, on_change: Callable, on_done: Callable,
		log_scale := false, fmt := "%.2f", default := NAN, tooltip := "", step := 0.01) -> VBoxContainer:
	var v := vbox([], 2)
	var head := hbox([], 4)
	var t := label(title)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if tooltip != "":
		t.tooltip_text = tooltip
		t.mouse_filter = Control.MOUSE_FILTER_PASS
	var val := label(fmt % value, "Muted")
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.custom_minimum_size.x = 52
	head.add_child(t)
	head.add_child(val)
	var s := HSlider.new()
	s.focus_mode = Control.FOCUS_NONE
	s.custom_minimum_size.y = 20
	if log_scale:
		s.min_value = log(lo) / log(2.0)
		s.max_value = log(hi) / log(2.0)
		s.step = 0.01
		s.value = log(value) / log(2.0)
	else:
		s.min_value = lo
		s.max_value = hi
		s.step = step
		s.value = value
	var to_value := func(x: float) -> float:
		return snappedf(pow(2.0, x), 0.01) if log_scale else snappedf(x, step)
	s.value_changed.connect(func(x: float):
		var y: float = to_value.call(x)
		val.text = fmt % y
		on_change.call(y))
	s.drag_ended.connect(func(_changed: bool): on_done.call())
	if not is_nan(default):
		val.tooltip_text = "Double-click: %s" % (fmt % default)
		val.mouse_filter = Control.MOUSE_FILTER_STOP
		val.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.double_click and ev.button_index == MOUSE_BUTTON_LEFT:
				s.value = log(default) / log(2.0) if log_scale else default
				on_done.call())
	v.add_child(head)
	v.add_child(s)
	v.set_meta("slider", s)
	v.set_meta("value_label", val)
	return v
