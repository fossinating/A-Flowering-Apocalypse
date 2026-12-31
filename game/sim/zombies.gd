class_name Zombies
extends SimSystem
## Every zombie in the world. Add it to the simulation after the scent field.

var minds: Dictionary[String, ZombieMind] = {}
## The land zombies without a body walk over. Null on a map without one.
var ground: WorldMap

var _field: ScentField
var _next_id := 1


func _init(field: ScentField) -> void:
	_field = field


## Returns the id it goes by.
func add(position: Vector3) -> String:
	var id := "zombie_%d" % _next_id
	_next_id += 1
	minds[id] = ZombieMind.new(position)
	return id


func remove(id: String) -> void:
	minds.erase(id)


func tick(sim: Simulation) -> void:
	for mind: ZombieMind in minds.values():
		mind.tick(_field, sim.rng)
		if ground and not mind.has_body:
			mind.walk(ground, 1.0 / Simulation.TICKS_PER_SECOND)


func to_dict() -> Dictionary:
	var saved := {}
	for id in minds:
		saved[id] = minds[id].to_dict()
	return {"minds": saved, "next_id": _next_id}


func from_dict(data: Dictionary) -> void:
	_next_id = data["next_id"]
	minds.clear()
	for id: String in data["minds"]:
		minds[id] = ZombieMind.new()
		minds[id].from_dict(data["minds"][id])
