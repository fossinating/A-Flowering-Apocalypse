extends Node3D
## Runs the simulation. The world is a placeholder field to try movement on.

var sim := Simulation.new()
var scent := ScentField.new()

@onready var _player: Player = $Player


func _ready() -> void:
	process_physics_priority = 1 # tick after the player has moved
	sim.add_system("player_body", _player.body)
	sim.add_system("scent", scent)
	scent.add_body("player", _player.body.smell)
	$HUD.body = _player.body
	$ScentOverlay.field = scent
	$ScentOverlay.player = _player


func _physics_process(delta: float) -> void:
	_player.body.smell.position = _player.global_position
	sim.advance(delta)
