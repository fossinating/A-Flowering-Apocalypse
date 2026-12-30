extends Node3D
## Runs the simulation. The world is a placeholder field to try movement on.

var sim := Simulation.new()

@onready var _player: Player = $Player


func _ready() -> void:
	process_physics_priority = 1 # tick after the player has moved
	sim.add_system("player_body", _player.body)
	$HUD.body = _player.body


func _physics_process(delta: float) -> void:
	sim.advance(delta)
