extends SceneTree
## BurstSmith command mode (headless).
##   godot --headless --path <app> -s res://cli.gd -- check --set=<set.json>
##   godot --headless --path <app> -s res://cli.gd -- build --set=<set.json> --out=<abs folder in project> --res=<res:// path of that folder>
## Prints one line "BURSTSMITH <json>" and exits with 0 on success, 1 on a refusal.
## Request mode (used by the MCP server, see cli_ops.gd):
##   godot --headless --path <app> -s res://cli.gd -- --request=<request.json> --out=<reply.json> --root=<work folder>

const FxSet := preload("res://fx/lib/fx_set.gd")
const Exporter := preload("res://fx/lib/exporter.gd")
const Recipes := preload("res://fx/lib/recipes.gd")
const CliOps := preload("res://cli_ops.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var opts := {}
	for a in args:
		if a.begins_with("--") and "=" in a:
			opts[a.substr(2, a.find("=") - 2)] = a.substr(a.find("=") + 1)
	if opts.has("request"):
		_request(opts)
		return
	var cmd: String = args[0] if args.size() > 0 else ""
	var result: Dictionary
	match cmd:
		"check":
			result = _check(opts)
		"build":
			result = _build(opts)
		_:
			result = {"ok": false, "error": "Usage: check --set=<set.json> | build --set=<set.json> --out=<abs folder> --res=<res://folder>"}
	print("BURSTSMITH ", JSON.stringify(result))
	quit(0 if result.ok else 1)

## One request from the MCP server: read it, handle it, write the reply, quit.
func _request(opts: Dictionary) -> void:
	var reply: Dictionary
	var f := FileAccess.open(str(opts.request), FileAccess.READ)
	if f == null or f.get_length() > 1024 * 1024:
		reply = CliOps.fail("BAD_REQUEST", "Cannot read the request file.")
	else:
		var j := JSON.new()
		if j.parse(f.get_as_text()) != OK or typeof(j.data) != TYPE_DICTIONARY or typeof(j.data.get("args", {})) != TYPE_DICTIONARY:
			reply = CliOps.fail("BAD_REQUEST", "The request is not {\"op\": ..., \"args\": {...}}.")
		else:
			reply = CliOps.handle(str(j.data.get("op", "")), j.data.get("args", {}), str(opts.get("root", "")))
	var out := FileAccess.open(str(opts.get("out", "")), FileAccess.WRITE)
	if out != null:
		out.store_string(JSON.stringify(reply))
		out.close()
	quit(0)

func _load(opts: Dictionary) -> Dictionary:
	var path: String = opts.get("set", "")
	if path.is_empty() or not FileAccess.file_exists(path):
		return {"ok": false, "error": "--set must name an existing set file."}
	return FxSet.parse_text(FileAccess.get_file_as_string(path))

func _check(opts: Dictionary) -> Dictionary:
	var parsed := _load(opts)
	if not parsed.ok:
		return parsed
	var r := CliOps.check_rows(parsed)
	r.ok = true
	return r

func _build(opts: Dictionary) -> Dictionary:
	var parsed := _load(opts)
	if not parsed.ok:
		return parsed
	var out: String = opts.get("out", "")
	var res: String = opts.get("res", "")
	if not out.is_absolute_path() or not res.begins_with("res://") or res == "res://" or ".." in res or ".." in out:
		return {"ok": false, "error": "--out must be an absolute folder and --res its res:// path (not the project root, no \"..\")."}
	return Exporter.save_set(parsed, out, res)
