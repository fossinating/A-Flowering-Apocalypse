class_name DoorUser
extends CanvasLayer
## Doors and barricades: E opens and shuts, holding B builds, holding E takes a
## barricade down, and the left mouse button hits. It goes before the Looter in the
## scene, which takes E first when there's a container to search.

const REACH := 2.2 # metres from the eyes, as the Looter's
const HOLD_SECONDS := 2.0
const SWING_EVERY := 0.6 # seconds
const DAMAGE := 20.0
const TOOLS: Array[String] = ["crowbar", "hammer"] # carrying one doubles the damage
const NOTICE_SECONDS := 1.5
const PARTS: Dictionary[Doors.Part, String] = {Doors.Part.DOOR: "Door", Doors.Part.BARRICADE: "Barricade"}

var player: Player
var terrain: Terrain
var doors: Doors
var pack: Pack
var looter: Looter

var _looked_at := Doors.NOWHERE
var _holding := "" # "build" or "interact"
var _held := 0.0 # seconds
var _hold_at := Doors.NOWHERE
var _mouse_down := false
var _clicked := false # since the last swing
var _swing_wait := 0.0
var _notice := ""
var _notice_left := 0.0


func _unhandled_input(event: InputEvent) -> void:
	if terrain == null or event.is_echo():
		return
	if event.is_action_released("hit"):
		_mouse_down = false
	elif event.is_action_pressed("hit"):
		# The click that takes the mouse back is the player's.
		_mouse_down = player.mouse_captured
		_clicked = player.mouse_captured
	elif event.is_action_pressed("interact") and _looked_at != Doors.NOWHERE:
		if doors.barricaded(_looked_at):
			_hold("interact")
		else:
			_toggle()
	elif event.is_action_pressed("build") and _looked_at != Doors.NOWHERE:
		if doors.buildable(_looked_at, pack) != Doors.Part.NOTHING:
			_hold("build")
	elif _holding != "" and event.is_action_released(_holding):
		_holding = ""


func _physics_process(delta: float) -> void:
	if terrain == null:
		return
	_look()
	_notice_left -= delta
	_swing_wait -= delta
	if _holding != "":
		_held += delta
		if _looked_at != _hold_at:
			_holding = ""
		elif _held >= HOLD_SECONDS:
			_finish_hold()
	if (_mouse_down or _clicked) and _swing_wait <= 0.0:
		_clicked = false
		_swing()


func _hold(action: String) -> void:
	_holding = action
	_hold_at = _looked_at
	_held = 0.0


func _finish_hold() -> void:
	if _holding == "interact":
		doors.take_down(_hold_at, pack)
	elif doors.blocks(_hold_at) or _is_clear(_hold_at): # nobody can stand in a shut one
		doors.build(_hold_at, pack)
	_holding = ""


func _toggle() -> void:
	if doors.leaf(_looked_at) != Doors.Leaf.OPEN or _is_clear(_looked_at):
		doors.toggle(_looked_at)


func _swing() -> void:
	var there := _looked_at != Doors.NOWHERE and (doors.barricaded(_looked_at) or doors.leaf(_looked_at) != Doors.Leaf.NONE)
	if not there or not player.body.swing():
		return
	_swing_wait = SWING_EVERY
	var has_tool := TOOLS.any(func(id: String) -> bool: return pack.items.has(id))
	doors.hit(_looked_at, DAMAGE * (2.0 if has_tool else 1.0), pack)


# Nobody stands where a shut door or a barricade would go. Says so if they do.
func _is_clear(key: Vector2i) -> bool:
	var own := doors.wall(key)
	var box := BoxShape3D.new()
	box.size = Vector3(doors.building(key).plan().opening_width(own.opening), 1.6, 0.15)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = Transform3D(Basis.looking_at(doors.facing(key)), doors.middle(key) + Vector3.UP)
	for hit in player.get_world_3d().direct_space_state.intersect_shape(query):
		if hit.collider is CharacterBody3D:
			_notice = "Something's in the way" if hit.collider != player else "You're in the way"
			_notice_left = NOTICE_SECONDS
			return false
	return true


func _look() -> void:
	var eyes := player.camera.global_position
	var ahead := -player.camera.global_basis.z
	_looked_at = doors.looked_at(eyes, ahead, REACH)
	if _looked_at == Doors.NOWHERE:
		return
	var ray := PhysicsRayQueryParameters3D.create(eyes, eyes + ahead * doors.distance_through(_looked_at, eyes, ahead), 0xffffffff, [player.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	var node: DoorNode = hit.collider as DoorNode if hit else null
	if hit.get("collider") is StaticBody3D and (node == null or node.key != _looked_at):
		_looked_at = Doors.NOWHERE


func _process(_delta: float) -> void:
	if terrain == null:
		return
	var text := "" if _looked_at == Doors.NOWHERE or looter.busy() else _say(_looked_at)
	%Prompt.visible = text != ""
	%Prompt.text = text
	%Progress.visible = _holding != ""
	%Progress.value = _held / HOLD_SECONDS


func _say(key: Vector2i) -> String:
	if _notice_left > 0.0:
		return _notice
	var lines := PackedStringArray()
	var leaf := doors.leaf(key)
	if doors.barricaded(key):
		lines.append("Hold E  Take down barricade")
	elif leaf != Doors.Leaf.NONE:
		lines.append("E  Shut door" if leaf == Doors.Leaf.OPEN else "E  Open door")
	var part := doors.buildable(key, pack)
	if part != Doors.Part.NOTHING:
		lines.append("Hold B  %s (%s)" % [PARTS[part], _cost(part)])
	elif leaf == Doors.Leaf.NONE and not doors.barricaded(key):
		part = doors.missing(key)[0]
		lines.append("%s needs %s" % [PARTS[part], _cost(part)])
	if doors.blocks(key):
		lines.append("Click  Break")
	return "\n".join(lines)


func _cost(part: Doors.Part) -> String:
	var items := PackedStringArray()
	for id: String in Doors.COSTS[part]:
		items.append("%d %s" % [Doors.COSTS[part][id], Item.kinds()[id].name.to_lower()])
	return ", ".join(items)
