extends RefCounted
## Native open/save/folder pickers. Tests put answers in `answers` (a path, or "" for Cancel) and no panel opens.

static var answers: Array = []
static var test_mode := false

## mode: "open" | "save" | "folder". Calls done(path) with "" when cancelled.
static func pick(mode: String, title: String, filters: PackedStringArray, current_dir: String, file_name: String,
		done: Callable) -> void:
	if test_mode or not answers.is_empty():
		var a: String = answers.pop_front() if not answers.is_empty() else ""
		done.call_deferred(a)
		return
	var m := DisplayServer.FILE_DIALOG_MODE_OPEN_FILE
	if mode == "save":
		m = DisplayServer.FILE_DIALOG_MODE_SAVE_FILE
	elif mode == "folder":
		m = DisplayServer.FILE_DIALOG_MODE_OPEN_DIR
	# macOS panels opened with an empty filter list never call back (Godot 4.7.2): always pass one
	if filters.is_empty():
		filters = PackedStringArray(["* ; All files"])
	if current_dir == "" or not DirAccess.dir_exists_absolute(current_dir):
		current_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	DisplayServer.file_dialog_show(title, current_dir, file_name, false, m, filters,
		func(status: bool, paths: PackedStringArray, _filter: int):
			done.call_deferred(paths[0] if status and paths.size() > 0 else ""))
