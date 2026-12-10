extends RefCounted
## App settings in user://settings.cfg: language, recent files, export target, preview options.

const PATH := "user://settings.cfg"
const MAX_RECENT := 8

static var _cfg: ConfigFile = null

static func _c() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(PATH)
	return _cfg

static func get_value(key: String, default: Variant = null) -> Variant:
	return _c().get_value("app", key, default)

static func set_value(key: String, value: Variant) -> void:
	_c().set_value("app", key, value)
	_c().save(PATH)

static func recent() -> Array:
	var r: Variant = get_value("recent", [])
	if typeof(r) != TYPE_ARRAY:
		return []
	return r.filter(func(p): return typeof(p) == TYPE_STRING and FileAccess.file_exists(p))

static func add_recent(path: String) -> void:
	var r := recent()
	r.erase(path)
	r.push_front(path)
	set_value("recent", r.slice(0, MAX_RECENT))

static func remove_recent(path: String) -> void:
	var r := recent()
	r.erase(path)
	set_value("recent", r)
