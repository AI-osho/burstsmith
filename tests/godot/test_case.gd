extends RefCounted
## Base class for dependency-free GDScript unit tests.
## Test files live in res://tests/godot/unit/test_*.gd, `extends "res://tests/godot/test_case.gd"`,
## and define methods named test_*. Tests may use `await` (e.g. `await tree.process_frame`).
## Optional `before_each()` / `after_each()` run before / after every test.

var _failures: Array[String] = []
var tree: SceneTree


func set_tree(t: SceneTree) -> void:
	tree = t


func get_failures() -> Array[String]:
	return _failures


func fail(message: String) -> void:
	_failures.append(message)


func assert_true(value: Variant, message: String = "") -> void:
	if not value:
		fail("expected true, got %s %s" % [str(value), message])


func assert_false(value: Variant, message: String = "") -> void:
	if value:
		fail("expected false, got %s %s" % [str(value), message])


## Strict: types must match too (JSON numbers are floats!).
func assert_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	if typeof(actual) != typeof(expected) or actual != expected:
		fail("expected %s (%s), got %s (%s) %s" % [
			var_to_str(expected), type_string(typeof(expected)),
			var_to_str(actual), type_string(typeof(actual)), message])


func assert_almost_eq(actual: float, expected: float, tolerance: float, message: String = "") -> void:
	if absf(actual - expected) > tolerance:
		fail("expected %s (+/- %s), got %s %s" % [expected, tolerance, actual, message])

func assert_has(container: Variant, key: Variant, message: String = "") -> void:
	if not container.has(key):
		fail("expected %s to contain %s %s" % [var_to_str(container), var_to_str(key), message])
