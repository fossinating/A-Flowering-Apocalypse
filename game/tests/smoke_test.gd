extends SceneTree
# Smoke test for the fresh project. Run it through tests/run_smoke.sh.
# GUT replaces this in M0.2.

const MAIN_SCENE := "res://scenes/main.tscn"
const LOADABLE := ["png", "wav", "obj", "glb", "svg"]
const KEY_ASSETS := [
	"res://assets/logo.png",
	"res://assets/models/zombie/zombie.glb",
	"res://assets/models/flowers/rose/rose.obj",
]
const FOLDERS := ["res://sim", "res://data", "res://scenes", "res://tests"]

var _failed := 0


func _init() -> void:
	_check(ProjectSettings.get_setting("application/run/main_scene", "") == MAIN_SCENE, "main scene is " + MAIN_SCENE)
	var scene: PackedScene = load(MAIN_SCENE) if ResourceLoader.exists(MAIN_SCENE) else null
	var node: Node = scene.instantiate() if scene else null
	_check(node != null, "main scene loads and instantiates")
	if node:
		node.free()

	for folder in FOLDERS:
		_check(DirAccess.dir_exists_absolute(folder), folder + " exists")
	for path in KEY_ASSETS:
		_check(ResourceLoader.exists(path), path + " exists")

	var assets := _files("res://assets")
	_check(assets.any(func(p: String) -> bool: return p.begins_with("res://assets/sounds/") and p.ends_with(".wav")), "a wav is under res://assets/sounds")
	var loaded := 0
	for path in assets:
		if path.get_extension() in LOADABLE:
			if ResourceLoader.load(path) == null:
				_check(false, "loads " + path)
			else:
				loaded += 1
	_check(loaded > 0, "loaded %d assets" % loaded)

	print("smoke: %d failed" % _failed)
	quit(1 if _failed else 0)


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		_failed += 1


func _files(dir: String) -> Array[String]:
	var found: Array[String] = []
	if not DirAccess.dir_exists_absolute(dir):
		return found
	for file in DirAccess.get_files_at(dir):
		found.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		found.append_array(_files(dir.path_join(sub)))
	return found
