class_name RoomFiller
extends RefCounted
## Picks a room template for each slot of a building and sets out its furniture.
## A tile takes one piece, unless a "wall_or_beside" one has nowhere else to go.
## Only a shallow one stands by a doorway, against a side wall, so there's always
## a way through.

const LOW := 0.95 # metres: what may stand under a window
const AGAINST := 0.03 # metres left behind it
const SHALLOW := 0.5 # metres: the deepest piece that may stand beside a doorway
const BETWEEN := 0.05 # metres: left between two pieces on one tile
const IN_FRONT := 0.5 # metres: clear before a piece that shares a tile

var _rng: RandomNumberGenerator
var _room: Room
var _tiles: Rect2i
var _free: Dictionary[Vector2i, bool] = {}
var _backs: Dictionary[Vector2i, Array] = {} # the walls at a tile: [turns, has a window]
var _faces: Dictionary[Vector2i, Dictionary] = {} # how far each wall comes into a tile, by turns
var _ways_in: Array[Vector2i] = []


static func fill(template: BuildingTemplate, rng: RandomNumberGenerator) -> Array[Room]:
	var rooms: Array[Room] = []
	for slot in template.slots:
		var fits := RoomTemplate.fitting(slot.type, slot.rect.size)
		if fits.is_empty():
			push_error("%s: no %s is small enough" % [template.id, slot.type])
			continue
		var filler := RoomFiller.new()
		filler._rng = rng
		filler._tiles = slot.rect
		filler._room = Room.new()
		filler._room.type = slot.type
		filler._room.rect = Rect2(template.corner(slot.rect.position), Vector2(slot.rect.size) * BuildingTemplate.TILE)
		filler._look_at_walls(template)
		filler._furnish(fits[rng.randi_range(0, fits.size() - 1)])
		rooms.append(filler._room)
	return rooms


func _look_at_walls(template: BuildingTemplate) -> void:
	for z in range(_tiles.position.y, _tiles.end.y):
		for x in range(_tiles.position.x, _tiles.end.x):
			_free[Vector2i(x, z)] = true
			_backs[Vector2i(x, z)] = []
			_faces[Vector2i(x, z)] = {}
	for wall in template.walls:
		var sides: Array = [[wall.at, 0], [wall.at + Vector2i.UP, 2]] if wall.along_x else [[wall.at, 1], [wall.at + Vector2i.LEFT, 3]]
		for side: Array in sides:
			var tile: Vector2i = side[0]
			if not _free.has(tile):
				continue
			_faces[tile][side[1]] = template.thickness_of(wall) / 2
			if wall.opening >= BuildingTemplate.Opening.DOOR:
				_ways_in.append(tile)
			else:
				_backs[tile].append([side[1], wall.opening == BuildingTemplate.Opening.WINDOW])
	for tile in _ways_in:
		_free[tile] = false


func _furnish(template: RoomTemplate) -> void:
	_room.template = template.id
	for item: Dictionary in template.furniture:
		var size: Vector3 = Furniture.kinds()[item.kind].size
		var places: Array = [] # of [tile, turns]
		match item.at:
			"wall", "end", "wall_or_beside":
				places = _by_walls(size.y <= LOW)
				if item.at == "end":
					places.sort_custom(func(a: Array, b: Array) -> bool: return _far_in(a[0]) > _far_in(b[0]))
			"doorway":
				places = _by_doorways(size)
			"rows":
				places = _inner()
			"middle":
				places = _inner()
				var middle := Vector2(_tiles.get_center())
				places.sort_custom(func(a: Array, b: Array) -> bool:
					return (Vector2(a[0]) + Vector2.ONE / 2).distance_squared_to(middle) < (Vector2(b[0]) + Vector2.ONE / 2).distance_squared_to(middle))
		var left := int(item.count)
		var in_middle: bool = item.at == "rows" or item.at == "middle"
		for place: Array in places:
			if left == 0:
				break
			if not in_middle and not _fits(size.x, place[0], place[1]):
				continue
			if _free[place[0]] or item.at == "doorway": # a doorway tile is never free
				_stand(item.kind, size, place[0], place[1], in_middle)
				left -= 1
		if item.at == "wall_or_beside":
			for i in left:
				_stand_beside(item.kind, size)


func _by_walls(low: bool) -> Array:
	var places := []
	for tile in _free:
		for back: Array in _backs[tile]:
			if _free[tile] and (low or not back[1]):
				places.append([tile, back[0]])
	for i in range(places.size() - 1, 0, -1): # Array.shuffle() would use the global numbers
		var j := _rng.randi_range(0, i)
		var other: Array = places[i]
		places[i] = places[j]
		places[j] = other
	return places


# One place on a doorway tile, against a wall with no door in it. At most one, as
# doorway tiles aren't marked taken.
func _by_doorways(size: Vector3) -> Array:
	var places := []
	if size.z > SHALLOW:
		return places
	for tile in _ways_in:
		for back: Array in _backs[tile]:
			if size.y <= LOW or not back[1]:
				places.append([tile, back[0]])
	if places.is_empty():
		return places
	return [places[_rng.randi_range(0, places.size() - 1)]]


# Away from every wall, so there's always a way round.
func _inner() -> Array:
	var places := []
	var inner := _tiles.grow(-1)
	for tile in _free:
		if inner.has_point(tile) and _free[tile]:
			places.append([tile, 2])
	return places


# Straight in from the doorway counts for more than off to one side.
func _far_in(tile: Vector2i) -> float:
	if _ways_in.is_empty():
		return 0.0
	var off := (tile - _ways_in[-1]).abs()
	return maxi(off.x, off.y) - 0.6 * mini(off.x, off.y)


# Whether a piece this wide has room between the walls to its left and right.
func _fits(wide: float, tile: Vector2i, turns: int) -> bool:
	var faces := _faces[tile]
	var between: float = BuildingTemplate.TILE - faces.get((turns + 1) % 4, 0.0) - faces.get((turns + 3) % 4, 0.0)
	return wide <= between + 0.001 # an exact fit counts


func _stand(kind: String, size: Vector3, tile: Vector2i, turns: int, in_middle: bool) -> void:
	_free[tile] = false
	var item := Furniture.new()
	item.kind = kind
	item.turns = turns
	var from := Vector2(tile - _tiles.position) + Vector2.ONE / 2
	item.position = _room.rect.position + from * BuildingTemplate.TILE
	if not in_middle:
		var back := Vector2.UP.rotated(-turns * PI / 2).round()
		var faces := _faces[tile]
		item.position += back * ((BuildingTemplate.TILE - size.z) / 2 - faces[turns] - AGAINST)
		# A wide piece in a corner slides out of a thick side wall.
		for side: int in [1, 3]:
			var into: float = faces.get((turns + side) % 4, 0.0) + size.x / 2 - BuildingTemplate.TILE / 2
			if into > 0.0:
				item.position -= back.rotated(-side * PI / 2).round() * into
	_room.furniture.append(item)


# On a tile that already has a piece, where there's room left against a wall: as far
# from the ways in as it can. Takes no random numbers. Left out if it doesn't fit.
func _stand_beside(kind: String, size: Vector3) -> void:
	var best: Furniture = null
	var furthest := -INF
	for tile in _free:
		if _free[tile] or tile in _ways_in:
			continue
		var faces := _faces[tile]
		var middle := _room.rect.position + (Vector2(tile - _tiles.position) + Vector2.ONE / 2) * BuildingTemplate.TILE
		for wall: Array in _backs[tile]:
			if wall[1] and size.y > LOW:
				continue
			var turns: int = wall[0]
			var back := Vector2.UP.rotated(-turns * PI / 2).round()
			var along := back.orthogonal()
			var spare := (BuildingTemplate.TILE - size.x) / 2
			for step in range(-10, 11):
				var item := Furniture.new()
				item.kind = kind
				item.turns = turns
				item.position = middle + back * ((BuildingTemplate.TILE - size.z) / 2 - faces[turns] - AGAINST) + along * spare * step / 10.0
				if not _has_room(item, tile, back):
					continue
				var far := INF
				for way_in in _ways_in:
					var door := _room.rect.position + (Vector2(way_in - _tiles.position) + Vector2.ONE / 2) * BuildingTemplate.TILE
					far = minf(far, item.position.distance_to(door))
				if far > furthest + 0.001:
					furthest = far
					best = item
	if best:
		_room.furniture.append(best)


# Whether a piece is between the walls of its tile, apart from the other pieces and
# with clear floor before it.
func _has_room(item: Furniture, tile: Vector2i, back: Vector2) -> bool:
	var own := item.footprint()
	var floor_area := Rect2(_room.rect.position + Vector2(tile - _tiles.position) * BuildingTemplate.TILE, Vector2.ONE * BuildingTemplate.TILE)
	for turns: int in _faces[tile]: # 0 is the wall to the north, then west, south, east
		floor_area = floor_area.grow_side([SIDE_TOP, SIDE_LEFT, SIDE_BOTTOM, SIDE_RIGHT][turns], -_faces[tile][turns])
	if not floor_area.encloses(own):
		return false
	var needs := own.grow(BETWEEN).merge(Rect2(own.position - back * IN_FRONT, own.size))
	return not _room.furniture.any(func(other: Furniture) -> bool: return needs.intersects(other.footprint()))
