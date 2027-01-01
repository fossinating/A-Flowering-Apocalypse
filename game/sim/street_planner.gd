class_name StreetPlanner
extends RefCounted
## Lays out the streets inside each settlement, along the ground's grid: one lane
## in a hamlet, a main street with others across it in a town, and blocks in a
## city. Then shares a city's blocks out into districts.

const LANE := 7 # points from the middle to each end
const MAIN_STREET := 17
const CROSS_STREET := 11
const CROSSINGS: Array = [[-9, 9], [-10, 0, 10]] # along the main street, in points
const BLOCK := 14 # points from street to street
const BLOCKS_OUT := 3 # from the middle
const BLOCK_WITHIN := 145.0 # metres from the city's middle to a block's
const EDGE := 6.0 # metres kept clear inside the radius

const INDUSTRIAL_BLOCKS := 5
const PORT_BLOCKS := 3
const PORT_WET := 6 # points of water a port block has, at least
const PORT_MOST_WET := 0.55 # of a block


class CityBlock:
	var at := Vector2i.ZERO
	var middle := Vector2.ZERO # metres from the city's middle
	var wet := 0
	var points := 0
	var sides := 0 # with a street
	var district := District.Kind.NONE


var _map: WorldMap
var _rng := RandomNumberGenerator.new()
var _number := 0
var _settlement: Settlement
var _middle := 0 # the grid point the streets are laid out from


static func plan(map: WorldMap) -> void:
	var planner := StreetPlanner.new()
	planner._map = map
	planner._rng.seed = map.world_seed ^ 0x57ee7
	for number in map.settlements.size():
		planner._number = number
		planner._settlement = map.settlements[number]
		planner._middle = map.cell_at(planner._settlement.position.x, planner._settlement.position.z)
		match planner._settlement.size:
			Settlement.Size.HAMLET:
				planner._add_cross(LANE, [], 0)
			Settlement.Size.TOWN:
				planner._add_cross(MAIN_STREET, CROSSINGS[planner._rng.randi_range(0, CROSSINGS.size() - 1)], CROSS_STREET)
			Settlement.Size.CITY:
				planner._lay_grid()


func _add_cross(half: int, crossings: Array, cross_half: int) -> void:
	var along := Vector2i(1, 0) if _rng.randf() < 0.5 else Vector2i(0, 1)
	var across := Vector2i(along.y, along.x)
	_add(-along * half, along * half)
	for at: int in crossings:
		_add(along * at - across * cross_half, along * at + across * cross_half)


func _cell(at: Vector2i) -> int:
	return _middle + at.y * _map.side + at.x


# Ends are in points from the middle.
func _add(from: Vector2i, to: Vector2i) -> void:
	var street := Street.new()
	street.settlement = _number
	street.from = _map.point_of(_cell(from))
	street.to = _map.point_of(_cell(to))
	_map.streets.append(street)
	_map.mark_way(street.from, street.to)


func _lay_grid() -> void:
	var links: Dictionary[Vector2i, Array] = {}
	for z in range(-BLOCKS_OUT, BLOCKS_OUT + 1):
		for x in range(-BLOCKS_OUT, BLOCKS_OUT + 1):
			for way: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				var from := Vector2i(x, z)
				if _is_open(from, from + way):
					for pair: Array in [[from, from + way], [from + way, from]]:
						if not links.has(pair[0]):
							links[pair[0]] = []
						links[pair[0]].append(pair[1])
	# Water can cut some off: keep the biggest part that joins up.
	var best: Array[Vector2i] = []
	var seen: Dictionary[Vector2i, bool] = {}
	for start in links:
		if seen.has(start):
			continue
		var part: Array[Vector2i] = [start]
		seen[start] = true
		var next := 0
		while next < part.size():
			for near: Vector2i in links[part[next]]:
				if not seen.has(near):
					seen[near] = true
					part.append(near)
			next += 1
		if part.size() > best.size():
			best = part
	var kept: Dictionary[Array, bool] = {}
	for from in best:
		for to: Vector2i in links[from]:
			if from < to:
				kept[[from, to]] = true
				_add(from * BLOCK, to * BLOCK)
	_share_out(kept)


func _is_open(from: Vector2i, to: Vector2i) -> bool:
	for i in BLOCK + 1:
		var at := from * BLOCK + (to - from) * i
		if Vector2(at).length() * WorldMap.CELL > _settlement.radius - EDGE or _map.is_water(_cell(at)):
			return false
	return true


func _share_out(streets: Dictionary[Array, bool]) -> void:
	var blocks: Dictionary[Vector2i, CityBlock] = {}
	for z in range(-BLOCKS_OUT, BLOCKS_OUT):
		for x in range(-BLOCKS_OUT, BLOCKS_OUT):
			var block := CityBlock.new()
			block.at = Vector2i(x, z)
			block.middle = (Vector2(x, z) + Vector2.ONE / 2) * BLOCK * WorldMap.CELL
			if block.middle.length() > BLOCK_WITHIN:
				continue
			for side: Array in [[block.at, block.at + Vector2i(1, 0)], [block.at, block.at + Vector2i(0, 1)],
					[block.at + Vector2i(1, 0), block.at + Vector2i.ONE], [block.at + Vector2i(0, 1), block.at + Vector2i.ONE]]:
				block.sides += int(streets.has(side))
			blocks[block.at] = block
	var cells := _map.cells_within(_settlement.position, _settlement.radius)
	for cell in cells:
		var block: CityBlock = blocks.get(_block_of(cell))
		if block:
			block.points += 1
			block.wet += int(_map.is_water(cell))
	_name(blocks.values())
	for cell in cells:
		var block: CityBlock = blocks.get(_block_of(cell))
		_map.districts[cell] = block.district if block else District.Kind.SUBURBS


func _block_of(cell: int) -> Vector2i:
	var x := cell % _map.side - _middle % _map.side
	var z := cell / _map.side - _middle / _map.side
	return Vector2i(floori(x / float(BLOCK)), floori(z / float(BLOCK)))


func _name(blocks: Array) -> void:
	var inner := 1.1 * BLOCK * WorldMap.CELL
	var whole := blocks.filter(func(b: CityBlock) -> bool: return b.wet == 0 and b.sides >= 3)
	# The two that need the most room choose first, outside the middle if they can.
	whole.sort_custom(func(a: CityBlock, b: CityBlock) -> bool: return a.middle.length() < b.middle.length())
	var outside := whole.filter(func(b: CityBlock) -> bool: return b.middle.length() > inner)
	var choice: Array = outside if outside.size() >= 2 else whole
	if choice.size() < 2:
		push_error("World %d: %s has no room for a hospital and a mall" % [_map.world_seed, _settlement.name])
		choice = blocks
	var hospital: CityBlock = choice[_rng.randi_range(0, mini(choice.size(), 8) - 1)]
	hospital.district = District.Kind.HOSPITAL
	var mall: CityBlock = null
	for block: CityBlock in choice:
		if mall == null or block.middle.distance_to(hospital.middle) > mall.middle.distance_to(hospital.middle):
			mall = block
	mall.district = District.Kind.MALL
	for block: CityBlock in blocks:
		if block.district == District.Kind.NONE and block.middle.length() < inner:
			block.district = District.Kind.DOWNTOWN
	var free := blocks.filter(func(b: CityBlock) -> bool: return b.district == District.Kind.NONE and b.sides > 0)
	var shore := free.filter(func(b: CityBlock) -> bool: return b.wet >= PORT_WET and b.wet < b.points * PORT_MOST_WET)
	shore.sort_custom(func(a: CityBlock, b: CityBlock) -> bool: return a.wet > b.wet)
	for block: CityBlock in shore.slice(0, PORT_BLOCKS):
		block.district = District.Kind.PORT
		free.erase(block)
	# Industry keeps to one side, and off the shore where it can.
	var side := Vector2.RIGHT.rotated(_rng.randf() * TAU)
	free.sort_custom(func(a: CityBlock, b: CityBlock) -> bool:
		return a.middle.dot(side) - a.wet * 10 > b.middle.dot(side) - b.wet * 10)
	for block: CityBlock in free.slice(0, mini(INDUSTRIAL_BLOCKS, free.size() / 2)):
		block.district = District.Kind.INDUSTRIAL
	for block: CityBlock in blocks:
		if block.district == District.Kind.NONE:
			block.district = District.Kind.SUBURBS
