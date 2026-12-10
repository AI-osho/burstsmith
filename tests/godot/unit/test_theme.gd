extends "res://tests/godot/test_case.gd"
## The app's looks: every look builds, its text is readable (contrast 4.5:1), the pixel font is set up to draw
## without smoothing at whole-number sizes, and it has every character the app shows.

const Th := preload("res://app/theme.gd")
const T := preload("res://app/i18n.gd")

func after_each() -> void:
	Th.set_look("clean")

func test_every_look_builds_a_theme() -> void:
	for l in Th.LOOKS:
		Th.set_look(l)
		var t := Th.build()
		assert_true(t != null, l)
		assert_true(t.has_stylebox("normal", "Button"), l + " button")
		for role in ["bar", "side", "inspector", "centre", "group", "row", "row_sel", "tile", "tile_hover", "tile_picked",
				"badge", "frame", "modal", "toast", "code", "screen"]:
			assert_true(Th.panel(role) is StyleBox, "%s %s" % [l, role])
		assert_true(T.JA.has(Th.LOOK_NAMES[l]), "Japanese name of " + l)

func test_unknown_look_falls_back_to_the_default() -> void:
	Th.set_look("nope")
	assert_eq(Th.look, Th.DEFAULT_LOOK)
	assert_eq(Th.DEFAULT_LOOK, "crystal")

func test_text_is_readable_in_every_look() -> void:
	var bad := []
	var n := 0
	for l in Th.LOOKS:
		Th.set_look(l)
		for pair in Th.contrast_pairs():
			n += 1
			var c := Th.contrast(pair[1], pair[2])
			if c < 4.5:
				bad.append("%s: %s %.2f" % [l, pair[0], c])
	assert_true(n > 60, "pairs checked: %d" % n)
	assert_eq(bad, [], "\n".join(bad))

func test_retro_font_is_crisp_and_sizes_are_whole_multiples() -> void:
	for l in ["crystal", "console", "night"]:
		Th.set_look(l)
		for role in ["default", "muted", "heading", "title", "section", "number"]:
			assert_eq(Th.fs(role) % 12, 0, "%s %s size %d" % [l, role, Th.fs(role)])
	for bold in [false, true]:
		var f := Th.pixel_font(bold)
		assert_eq(f.antialiasing, TextServer.FONT_ANTIALIASING_NONE)
		assert_eq(f.fixed_size, 12)
		assert_eq(f.fixed_size_scale_mode, TextServer.FIXED_SIZE_SCALE_INTEGER_ONLY)
		assert_eq(f.subpixel_positioning, TextServer.SUBPIXEL_POSITIONING_DISABLED)

## Every character in the app's text (both languages, plus the look's own marks) is in the pixel font or its
## pixel symbol fallback, so nothing falls back to a smooth system font.
func test_pixel_font_has_every_character_the_app_shows() -> void:
	var f := Th.pixel_font()
	var fb: Font = f.fallbacks[0]
	var text := "▶ ▾ 0123456789"
	for k in T.JA:
		text += k + T.JA[k]
	for file in DirAccess.get_files_at("res://app"):
		if file.get_extension() == "gd":
			text += FileAccess.get_file_as_string("res://app".path_join(file))
	var missing := {}
	for i in text.length():
		var c := text.unicode_at(i)
		if c < 32 or c == 127:
			continue
		if not f.has_char(c) and not fb.has_char(c):
			missing[String.chr(c)] = true
	assert_eq(missing.keys(), [], "missing: " + "".join(missing.keys()))
