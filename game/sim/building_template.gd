class_name BuildingTemplate
extends RefCounted
## A building's floor plan with a slot for each room, from data/buildings.json.
##
## The plan is a drawing seen from above, with the front at the bottom. Every
## second character of every second line is a 2 m tile, named by its room's
## letter; the characters between are the edges: - and | are walls, W a window,
## D a doorway, G an opening as wide as the tile, and a space is nothing. A room
## is a rectangle.

enum Opening { NONE, WINDOW, DOOR, GATE }

const PATH := "res://data/buildings.json"
const TILE := 2.0 # metres
const WALL := 0.1 # how thick inside walls are, as scent counts them; outside ones have their own
const DOOR_WIDTH := 1.2
const GATE_WIDTH := 1.8 # less where a thick wall's corner comes into it
const OPENINGS: Dictionary[String, Opening] = {
	"-": Opening.NONE, "|": Opening.NONE, "W": Opening.WINDOW, "D": Opening.DOOR, "G": Opening.GATE,
}


class Slot:
	var type := ""
	var rect := Rect2i() # in tiles


## One tile's width of wall, from a corner of the tile grid towards +x or +z.
class Wall:
	var at := Vector2i.ZERO
	var along_x := false
	var opening := Opening.NONE
	var outside := false


var id: String
var name: String
var kind: String # what it's for, which decides where it stands
var storeys: Vector2i # least and most; only the ground floor can be entered
var height: float # of each storey
var material: String # of the outside walls, one of ScentField.MATERIALS
var thickness: float # of the outside walls, metres
var roof: String # "gable" or "flat"
var setback: float # metres from the street's edge to the front
var tower: bool
var chimney: bool
var sign_colour: String # of a band over the front, or ""
var wall_colours: Array[Color] = []
var roof_colours: Array[Color] = []
var size: Vector2i # tiles
var slots: Array[Slot] = []
var walls: Array[Wall] = []

var _faults := PackedStringArray()
var _wall_places: Dictionary[Vector3i, Wall] = {}
var _breaks := PackedVector2Array()

static var _all: Array[BuildingTemplate] = []
static var _by_id: Dictionary[String, BuildingTemplate] = {}


static func all() -> Array[BuildingTemplate]:
	if _all.is_empty():
		for data: Dictionary in TemplateFile.read(PATH):
			_all.append(BuildingTemplate.new(data))
	return _all


static func of(p_id: String) -> BuildingTemplate:
	if _by_id.is_empty():
		for template in all():
			_by_id[template.id] = template
	if not _by_id.has(p_id):
		push_error("No building template called %s" % p_id)
	return _by_id.get(p_id)


static func of_kind(p_kind: String) -> Array[BuildingTemplate]:
	return all().filter(func(t: BuildingTemplate) -> bool: return t.kind == p_kind)


func _init(data: Dictionary) -> void:
	id = data.id
	name = data.name
	kind = data.kind
	storeys = Vector2i(int(data.storeys[0]), int(data.storeys[1]))
	height = data.height
	material = data.get("material", "")
	thickness = data.get("thickness", 0.0)
	roof = data.roof
	setback = data.setback
	tower = data.get("tower", false)
	chimney = data.get("chimney", false)
	sign_colour = data.get("sign", "")
	for colour: String in data.walls:
		wall_colours.append(Color(colour))
	for colour: String in data.roofs:
		roof_colours.append(Color(colour))
	_read_plan(data.plan, data.rooms)
	if not ScentField.MATERIALS.has(material):
		_faults.append("no wall is made of '%s'" % material)
	if thickness <= 0.0:
		_faults.append("the walls have no thickness")


## What's wrong with the plan; empty when it's right.
func faults() -> PackedStringArray:
	return _faults


## The wall from a corner of the tile grid towards +x or +z, or null.
func wall_at(at: Vector2i, along_x: bool) -> Wall:
	return _wall_places.get(Vector3i(at.x, at.y, int(along_x)))


## Where what a straight line meets changes: the places walls meet at an angle and
## the sides of the ways through, in metres from the building's middle.
func breaks() -> PackedVector2Array:
	if _breaks.is_empty():
		var found: Dictionary[Vector2, bool] = {}
		var ends: Dictionary[Vector2i, int] = {} # 1 for a wall along x, 2 along z, 3 both
		for wall in walls:
			var step := Vector2i(1, 0) if wall.along_x else Vector2i(0, 1)
			for at: Vector2i in [wall.at, wall.at + step]:
				ends[at] = ends.get(at, 0) | (1 if wall.along_x else 2)
			if wall.opening >= Opening.DOOR:
				var half := (DOOR_WIDTH if wall.opening == Opening.DOOR else TILE) / 2
				for side: float in [-half, half]:
					found[corner(wall.at) + Vector2(step) * (TILE / 2 + side)] = true
		for at in ends:
			if ends[at] == 3:
				found[corner(at)] = true
		_breaks = PackedVector2Array(found.keys())
	return _breaks


## Metres, as it's drawn and as furniture stands against it.
func thickness_of(wall: Wall) -> float:
	return thickness if wall.outside else WALL


## Half the size of the post where walls meet at a corner of the tile grid, along x
## and z: each way, half the thickest wall that runs across.
func post_half(at: Vector2i) -> Vector2:
	var half := Vector2.ZERO
	for along_x: bool in [true, false]:
		var back := Vector2i.LEFT if along_x else Vector2i.UP
		for wall: Wall in [wall_at(at, along_x), wall_at(at + back, along_x)]:
			if wall:
				var across := 1 if along_x else 0
				half[across] = maxf(half[across], thickness_of(wall) / 2)
	for axis in 2:
		if half[axis] == 0.0:
			half[axis] = WALL / 2
	return half


## Metres, width and depth.
func extent() -> Vector2:
	return Vector2(size) * TILE


## A corner of the tile grid, in metres from the building's middle.
func corner(at: Vector2i) -> Vector2:
	return Vector2(at) * TILE - extent() / 2


func _read_plan(plan: Array, rooms: Dictionary) -> void:
	size = Vector2i((plan[0].length() - 1) / 2, (plan.size() - 1) / 2)
	if plan.size() % 2 == 0 or plan.any(func(line: String) -> bool: return line.length() != plan[0].length() or line.length() % 2 == 0):
		_faults.append("the lines aren't all as long as each other, or one is missing")
		return
	var tiles: Dictionary[String, Rect2i] = {}
	var number: Dictionary[String, int] = {}
	for z in size.y:
		for x in size.x:
			var letter: String = plan[2 * z + 1][2 * x + 1]
			if not rooms.has(letter):
				_faults.append("no room is called '%s'" % letter)
				continue
			var tile := Rect2i(x, z, 1, 1)
			tiles[letter] = tiles[letter].merge(tile) if tiles.has(letter) else tile
			number[letter] = number.get(letter, 0) + 1
	for letter in tiles:
		if tiles[letter].get_area() != number[letter]:
			_faults.append("room '%s' isn't a rectangle" % letter)
		var slot := Slot.new()
		slot.type = rooms[letter]
		slot.rect = tiles[letter]
		slots.append(slot)
	var ways_in := 0
	for z in size.y + 1:
		for x in size.x + 1:
			if x < size.x:
				_read_edge(plan, Vector2i(x, z), true)
			if z < size.y:
				_read_edge(plan, Vector2i(x, z), false)
	for wall in walls:
		ways_in += int(wall.along_x and wall.at.y == size.y and wall.opening >= Opening.DOOR)
	if ways_in == 0:
		_faults.append("there's no way in at the front")


func _read_edge(plan: Array, at: Vector2i, along_x: bool) -> void:
	var line := 2 * at.y + (0 if along_x else 1)
	var drawn: String = plan[line][2 * at.x + (1 if along_x else 0)]
	var last := at.y == size.y if along_x else at.x == size.x
	var outside := last or (at.y == 0 if along_x else at.x == 0)
	var divides := outside
	if not outside:
		var before: String = plan[line - 1][2 * at.x + 1] if along_x else plan[line][2 * at.x - 1]
		var after: String = plan[line + 1][2 * at.x + 1] if along_x else plan[line][2 * at.x + 1]
		divides = before != after
	if divides != OPENINGS.has(drawn):
		_faults.append("'%s' at line %d, tile %d" % [drawn, line + 1, at.x + 1])
	if not OPENINGS.has(drawn):
		return
	var wall := Wall.new()
	wall.at = at
	wall.along_x = along_x
	wall.opening = OPENINGS[drawn]
	wall.outside = outside
	walls.append(wall)
	_wall_places[Vector3i(at.x, at.y, int(along_x))] = wall
