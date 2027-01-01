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
## Start in the nearest "hamlet", "town" or "city" instead of in the wild.
@export var start_at := ""

var sim := Simulation.new()
var scent := ScentField.new()
var zombies := Zombies.new(scent)
var containers := Containers.new()
var pack := Pack.new()
var doors := Doors.new()
var zombie_nodes: Dictionary[String, Zombie] = {}

@onready var _player: Player = $Player
@onready var _terrain: Terrain = get_node_or_null("Terrain")


func _ready() -> void:
	process_physics_priority = 1 # tick after the player and zombies have moved
	doors.changed.connect(func(_key: Vector2i) -> void: scent.rebuilt())
	doors.replaced.connect(scent.rebuilt)
	if _terrain:
		_terrain.buildings.doors = doors
		sim = Simulation.new(pick_seed(OS.get_cmdline_user_args()))
		_match_world()
		_player.position = _terrain.map.spawn_point()
		var place := pick_place(OS.get_cmdline_user_args())
		if place != "":
			_start_in(place)
		_terrain.load_around(_player.position)
	sim.add_system("player_body", _player.body)
	sim.add_system("scent", scent)
	sim.add_system("zombies", zombies)
	sim.add_system("containers", containers)
	sim.add_system("pack", pack)
	sim.add_system("doors", doors)
	scent.add_body("player", _player.body.smell)
	_player.body.smell.sweat = start_sweat
	for at in zombies_at:
		zombies.add(at)
	$HUD.body = _player.body
	if has_node("Looter"):
		$Looter.player = _player
		$Looter.terrain = _terrain
		$Looter.containers = containers
		$Looter.pack = pack
	if has_node("DoorUser"):
		$DoorUser.player = _player
		$DoorUser.terrain = _terrain
		$DoorUser.doors = doors
		$DoorUser.pack = pack
		$DoorUser.looter = $Looter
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


## Where to start, asked for with `-- --at=`, or the scene's own.
func pick_place(args: PackedStringArray) -> String:
	for arg in args:
		if arg.begins_with("--at="):
			return arg.trim_prefix("--at=")
	return start_at


# Stands the player in the street nearest the middle of the nearest settlement of
# that size, looking along it.
func _start_in(size_name: String) -> void:
	var map := _terrain.map
	var found: Settlement = null
	for settlement in map.settlements:
		if settlement.size_name() == size_name and (found == null
				or settlement.position.distance_to(map.spawn_point()) < found.position.distance_to(map.spawn_point())):
			found = settlement
	if found == null:
		push_warning("World %d has no %s to start in" % [map.world_seed, size_name])
		return
	var number := map.settlements.find(found)
	var best := Vector3.INF
	for street in map.streets:
		if street.settlement != number:
			continue
		var near := Geometry3D.get_closest_point_to_segment(found.position, street.from, street.to)
		if near.distance_to(found.position) < best.distance_to(found.position):
			best = near
			_player.basis = Basis.looking_at((street.to - street.from) * Vector3(1, 0, 1))
	_player.position = Vector3(best.x, map.height_at(best.x, best.z), best.z)


# The simulation's own world, also after a load.
func _match_world() -> void:
	if _terrain.map == null or _terrain.map.world_seed != sim.world_seed:
		_terrain.map = WorldGenerator.generate(sim.world_seed)
		$ScentOverlay.world = _terrain.map
		containers.world = _terrain.map
		doors.world = _terrain.map
		scent.world = _terrain.map
	zombies.ground = _terrain.map
	$ScentOverlay.ground = _terrain.map


# One node for each zombie in the simulation whose ground is loaded, also after a
# load. The others have no body, and the simulation walks them.
func _match_zombies() -> void:
	for id: String in zombie_nodes.keys():
		var node := zombie_nodes[id]
		if zombies.minds.get(id) != node.mind or not _has_ground(node.mind.position):
			node.mind.has_body = false
			node.mind.way_left = 0.0
			node.queue_free()
			zombie_nodes.erase(id)
	for id in zombies.minds:
		if not zombie_nodes.has(id) and _has_ground(zombies.minds[id].position) and _stand(zombies.minds[id]):
			var zombie: Zombie = ZOMBIE.instantiate()
			zombie.mind = zombies.minds[id]
			zombie.paths = _terrain.paths if _terrain else null
			zombie.doors = doors
			zombie_nodes[id] = zombie
			add_child(zombie)


# Puts a mind that is to get a body where one can stand: indoors that's on the
# floor, and clear of walls and furniture, which needs the walking map there.
# False if it isn't there yet.
func _stand(mind: ZombieMind) -> bool:
	if _terrain == null or _terrain.map.building_at(mind.position) == null:
		return true
	if not _terrain.paths.covers(mind.position):
		return false
	var nav := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(nav) == 0:
		return false
	var floor_there := _terrain.map.standing_at(mind.position)
	var clear := NavigationServer3D.map_get_closest_point(nav, floor_there)
	# Nothing near means the server hasn't taken the tile in yet.
	if Vector2(clear.x - floor_there.x, clear.z - floor_there.z).length() > 3.0:
		return false
	mind.position = Vector3(clear.x, floor_there.y, clear.z)
	return true


func _has_ground(at: Vector3) -> bool:
	return _terrain == null or _terrain.chunks.has(_terrain.chunk_at(at))
