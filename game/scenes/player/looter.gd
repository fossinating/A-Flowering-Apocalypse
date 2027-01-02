class_name Looter
extends CanvasLayer
## Searching containers: a prompt for the one you're looking at, and a panel with
## what's in the open one. E opens it and takes the picked thing, the mouse wheel
## picks, R takes everything, and Esc or walking away closes it.

const REACH := 2.2 # metres from the eyes
const TOO_FAR := 3.2 # an open one closes
const INTO := 0.02 # past the surface you look at, to be inside what it belongs to
const COLOURS: Dictionary[String, String] = {"common": "#e8e6de", "uncommon": "#8fd18a", "rare": "#f0b35a"}

var player: Player
var terrain: Terrain
var containers: Containers
var pack: Pack

var _looked_at := Containers.NOWHERE
var _looked_from := Vector3.ZERO # where on it the eyes rest
var _open := Containers.NOWHERE
var _opened_at := Vector3.ZERO
var _picked := 0


func _physics_process(_delta: float) -> void:
	if terrain == null:
		return
	_look()
	if _open == Containers.NOWHERE:
		return
	var at_another := _looked_at != Containers.NOWHERE and _looked_at != _open
	if at_another or player.camera.global_position.distance_to(_opened_at) > TOO_FAR:
		close()


func _unhandled_input(event: InputEvent) -> void:
	if terrain == null or event.is_echo():
		return
	if _open == Containers.NOWHERE:
		if event.is_action_pressed("interact") and _looked_at != Containers.NOWHERE:
			_open = _looked_at
			_opened_at = _looked_from
			_picked = 0
			if containers.contents(_open).is_empty():
				containers.take_all(_open) # so the prompt knows from now on
			get_viewport().set_input_as_handled()
		return
	var inside := containers.contents(_open).keys()
	if event.is_action_pressed("free_mouse"):
		close()
	elif event.is_action_pressed("interact"):
		if inside.is_empty():
			close()
		elif containers.take(_open, inside[_picked_of(inside)]):
			pack.add(inside[_picked_of(inside)])
	elif event.is_action_pressed("take_all"):
		pack.add_all(containers.take_all(_open))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_picked = mini(_picked_of(inside) + 1, maxi(inside.size() - 1, 0))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
		_picked = maxi(_picked_of(inside) - 1, 0)
	else:
		return
	get_viewport().set_input_as_handled()


## Whether E is for a container now.
func busy() -> bool:
	return _open != Containers.NOWHERE or _looked_at != Containers.NOWHERE


func close() -> void:
	_open = Containers.NOWHERE


# Fewer may be left than when it was picked.
func _picked_of(inside: Array) -> int:
	return clampi(_picked, 0, maxi(inside.size() - 1, 0))


func _look() -> void:
	_looked_at = Containers.NOWHERE
	var eyes := player.camera.global_position
	var ahead := -player.camera.global_basis.z
	var ray := PhysicsRayQueryParameters3D.create(eyes, eyes + ahead * REACH, 0xffffffff, [player.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.get("collider") is StaticBody3D: # nothing, or a zombie
		return
	var building: Building = terrain.buildings.shown.find_key(hit.collider)
	if building:
		_looked_at = containers.key_at(building, hit.position + ahead * INTO)
		_looked_from = hit.position


func _process(_delta: float) -> void:
	if terrain == null:
		return
	%Panel.visible = _open != Containers.NOWHERE
	%Prompt.visible = not %Panel.visible and _looked_at != Containers.NOWHERE
	if %Prompt.visible:
		var name_of := LootTable.name_of(containers.furniture(_looked_at).kind)
		%Prompt.text = "%s (empty)" % name_of if containers.emptied(_looked_at) else "E  Search: %s" % name_of
	if %Panel.visible:
		_show_open()


func _show_open() -> void:
	var building := containers.world.buildings[_open.x]
	%Title.text = LootTable.name_of(containers.furniture(_open).kind)
	%Where.text = "%s, %s" % [building.plan().name, containers.room(_open).type.replace("_", " ")]
	var inside := containers.contents(_open)
	var lines := PackedStringArray()
	for id in inside:
		var item: Dictionary = Item.kinds()[id]
		var mark := "> " if lines.size() == _picked_of(inside.keys()) else "   "
		lines.append("[color=%s]%s%s[/color]" % [COLOURS[item.rarity], mark, _named(id, inside[id])])
	%List.text = "\n".join(lines) if lines else "[color=#9a9d96]Empty[/color]"
	%Keys.text = "E take   R take all   Wheel pick" if lines else "E close"
	var carried := PackedStringArray()
	for id in pack.items:
		carried.append(_named(id, pack.items[id]))
	%Carried.text = "You carry: " + (", ".join(carried) if carried else "nothing")


func _named(id: String, count: int) -> String:
	return Item.kinds()[id].name + (" x%d" % count if count > 1 else "")
