extends Node3D
## Runs the simulation on a map: the generated wilderness (main.tscn), or a test
## map: a flat field to try movement on (maps/field.tscn), and a yard with a
## building and a zombie (maps/scent_test.tscn).

const ZOMBIE := preload("res://scenes/zombie/zombie.tscn")

## Sweat the player starts with, in metres of smell.
@export var start_sweat := 0.0
## Where zombies start.
@export var zombies_at: Array[Vector3] = []
## Which world to make, on a map with terrain. 0 picks a new one each time.
@export var start_seed := 0

var sim := Simulation.new()
var scent := ScentField.new()
var zombies := Zombies.new(scent)
var zombie_nodes: Dictionary[String, Zombie] = {}

@onready var _player: Player = $Player
@onready var _terrain: Terrain = get_node_or_null("Terrain")


func _ready() -> void:
	process_physics_priority = 1 # tick after the player and zombies have moved
	if _terrain:
		sim = Simulation.new(pick_seed(OS.get_cmdline_user_args()))
		_match_world()
		_player.position = _terrain.map.spawn_point()
		_terrain.load_around(_player.position)
	sim.add_system("player_body", _player.body)
	sim.add_system("scent", scent)
	sim.add_system("zombies", zombies)
	scent.add_body("player", _player.body.smell)
	_player.body.smell.sweat = start_sweat
	for at in zombies_at:
		zombies.add(at)
	$HUD.body = _player.body
	$ScentOverlay.field = scent
	$ScentOverlay.player = _player
	# Zombies need ground they can find their way over: open wilderness, or a
	# test map's navigation region.
	if _terrain or has_node("Navigation"):
		$ScentOverlay.zombies = zombies
	_match_zombies()
	if has_node("Navigation"):
		$Navigation.bake_navigation_mesh(false)


func _physics_process(delta: float) -> void:
	if _terrain:
		_match_world()
		_terrain.load_around(_player.global_position)
	_player.body.smell.position = _player.global_position
	sim.advance(delta)
	_match_zombies()


## The seed asked for with `-- --seed=`, which may be words, or the scene's own.
func pick_seed(args: PackedStringArray) -> int:
	for arg in args:
		if arg.begins_with("--seed="):
			var asked := arg.trim_prefix("--seed=")
			return asked.to_int() if asked.is_valid_int() else asked.hash()
	return start_seed if start_seed != 0 else randi()


# The simulation's own world, also after a load.
func _match_world() -> void:
	if _terrain.map == null or _terrain.map.world_seed != sim.world_seed:
		_terrain.map = WorldGenerator.generate(sim.world_seed)
		$ScentOverlay.world_seed = sim.world_seed
	zombies.ground = _terrain.map
	$ScentOverlay.ground = _terrain.map


# One node for each zombie in the simulation whose ground is loaded, also after a
# load. The others have no body, and the simulation walks them.
func _match_zombies() -> void:
	for id: String in zombie_nodes.keys():
		var node := zombie_nodes[id]
		if zombies.minds.get(id) != node.mind or not _has_ground(node.mind.position):
			node.mind.has_body = false
			node.queue_free()
			zombie_nodes.erase(id)
	for id in zombies.minds:
		if not zombie_nodes.has(id) and _has_ground(zombies.minds[id].position):
			var zombie: Zombie = ZOMBIE.instantiate()
			zombie.mind = zombies.minds[id]
			zombie_nodes[id] = zombie
			add_child(zombie)


func _has_ground(at: Vector3) -> bool:
	return _terrain == null or _terrain.chunks.has(_terrain.chunk_at(at))
