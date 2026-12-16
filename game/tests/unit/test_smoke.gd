extends GutTest
# The project opens: main scene, folders and the copied assets all load.

const MAIN_SCENE := "res://scenes/main.tscn"
const LOADABLE := ["png", "wav", "obj", "glb", "svg"]
const KEY_ASSETS := [
	"res://assets/logo.png",
	"res://assets/models/zombie/zombie.glb",
	"res://assets/models/flowers/rose/rose.obj",
]
const FOLDERS := ["res://sim", "res://data", "res://scenes", "res://tests"]


func test_main_scene_is_set() -> void:
	assert_eq(ProjectSettings.get_setting("application/run/main_scene", ""), MAIN_SCENE)


func test_main_scene_instantiates() -> void:
	var scene: PackedScene = load(MAIN_SCENE)
	assert_not_null(scene, "main scene loads")
	if scene:
		var node := scene.instantiate()
		assert_not_null(node, "main scene instantiates")
		node.free()


func test_folders_exist() -> void:
	for folder in FOLDERS:
		assert_true(DirAccess.dir_exists_absolute(folder), folder + " exists")


func test_key_assets_exist() -> void:
	for path in KEY_ASSETS:
		assert_true(ResourceLoader.exists(path), path + " exists")


func test_assets_load() -> void:
	var assets := _files("res://assets")
	assert_true(assets.any(func(p: String) -> bool: return p.begins_with("res://assets/sounds/") and p.ends_with(".wav")), "a wav is under res://assets/sounds")
	var loaded := 0
	for path in assets:
		if path.get_extension() in LOADABLE:
			var res := ResourceLoader.load(path)
			assert_not_null(res, "loads " + path)
			if res:
				loaded += 1
	assert_gt(loaded, 0, "loaded some assets")


func _files(dir: String) -> Array[String]:
	var found: Array[String] = []
	if not DirAccess.dir_exists_absolute(dir):
		return found
	for file in DirAccess.get_files_at(dir):
		found.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		found.append_array(_files(dir.path_join(sub)))
	return found
