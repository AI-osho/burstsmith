extends "res://tests/godot/test_case.gd"

const T := preload("res://app/i18n.gd")
const Editor := preload("res://app/editor.gd")

## Every literal passed to T.t() in app/ has a Japanese entry, and so does every name shown from a table.
func test_every_ui_string_has_japanese() -> void:
	var re := RegEx.create_from_string("T\\.t\\(\"((?:[^\"\\\\]|\\\\.)*)\"\\)")
	var missing := []
	for f in DirAccess.get_files_at("res://app"):
		if f.get_extension() != "gd" or f == "i18n.gd":
			continue
		var src := FileAccess.get_file_as_string("res://app".path_join(f))
		for m in re.search_all(src):
			var key := m.get_string(1).replace("\\\"", "\"").replace("\\n", "\n")
			if not T.JA.has(key):
				missing.append("%s: %s" % [f, key])
	var tables: Array = Editor.KIND_NAMES.values() + Editor.STRENGTH_NAMES + Editor.VARIANT_NAMES + Editor.SLASH_VARIANT_NAMES
	for v in Editor.TUNE_INFO.values() + Editor.DIRECTION_INFO.values():
		tables.append_array(v)
	tables.append_array(Editor.KIND_INFO.values())
	for g in Editor.KIND_GROUPS:
		tables.append(g[0])
	for k in tables:
		if not T.JA.has(k):
			missing.append("table: " + str(k))
	assert_eq(missing, [], "\n".join(missing))

func test_format_markers_match() -> void:
	var re := RegEx.create_from_string("%[0-9.]*[dsf]")
	var bad := []
	for k in T.JA:
		var a := re.search_all(k).map(func(m): return m.get_string())
		var b := re.search_all(T.JA[k]).map(func(m): return m.get_string())
		if a != b:
			bad.append(k)
	assert_eq(bad, [])
