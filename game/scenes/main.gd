extends Node3D
## Runs the simulation on a map. The maps are placeholders: a field to try
## movement on, and a yard with a zombie (maps/scent_test.tscn).

const ZOMBIE := preload("res://scenes/zombie/zombie.tscn")

## Sweat the player starts with, in metres of smell.
@export var start_sweat := 0.0
## Where zombies start.
@export var zombies_at: Array[Vector3] = []

var sim := Simulation.new()
var scent := ScentField.new()
var zombies := Zombies.new(scent)
var zombie_nodes: Dictionary[String, Zombie] = {}

@onready var _player: Player = $Player


func _ready() -> void:
	process_physics_priority = 1 # tick after the player and zombies have moved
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
	# Zombies can only find their way on a map with a navigation region.
	if has_node("Navigation"):
		$ScentOverlay.zombies = zombies
	_match_zombies()
	if has_node("Navigation"):
		$Navigation.bake_navigation_mesh(false)


func _physics_process(delta: float) -> void:
	_player.body.smell.position = _player.global_position
	sim.advance(delta)
	_match_zombies()


# One node for each zombie in the simulation, also after a load.
func _match_zombies() -> void:
	for id: String in zombie_nodes.keys():
		if zombies.minds.get(id) != zombie_nodes[id].mind:
			zombie_nodes[id].queue_free()
			zombie_nodes.erase(id)
	for id in zombies.minds:
		if not zombie_nodes.has(id):
			var zombie: Zombie = ZOMBIE.instantiate()
			zombie.mind = zombies.minds[id]
			zombie_nodes[id] = zombie
			add_child(zombie)
