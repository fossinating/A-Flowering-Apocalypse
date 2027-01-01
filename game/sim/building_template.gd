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
const WALL := 0.2
const DOOR_WIDTH := 1.2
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

static var _all: Array[BuildingTemplate] = []


static func all() -> Array[BuildingTemplate]:
	if _all.is_empty():
		for data: Dictionary in TemplateFile.read(PATH):
			_all.append(BuildingTemplate.new(data))
	return _all


static func of(p_id: String) -> BuildingTemplate:
	for template in all():
		if template.id == p_id:
			return template
	push_error("No building template called %s" % p_id)
	return null


static func of_kind(p_kind: String) -> Array[BuildingTemplate]:
	return all().filter(func(t: BuildingTemplate) -> bool: return t.kind == p_kind)


func _init(data: Dictionary) -> void:
	id = data.id
	name = data.name
	kind = data.kind
	storeys = Vector2i(int(data.storeys[0]), int(data.storeys[1]))
	height = data.height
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


## What's wrong with the plan; empty when it's right.
func faults() -> PackedStringArray:
	return _faults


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
