class_name RoomTemplate
extends RefCounted
## What a kind of room can hold, from data/rooms.json. It fits any slot of its
## type that's big enough.
##
## Each piece of furniture says where it goes: "wall" (against one), "end"
## (against the wall furthest from the way in), "rows" (lines across the middle of
## the room), "middle", "doorway" (one shallow piece beside a way in, against a
## side wall) or "wall_or_beside" (as "wall", but with no free tile it shares one
## that has a piece, if there's room). Pieces that don't fit are left out, the
## last ones first.

const PATH := "res://data/rooms.json"

var id: String
var type: String
var least: Vector2i # tiles, either way round
var furniture: Array # of {kind, at, count}

static var _all: Array[RoomTemplate] = []


static func all() -> Array[RoomTemplate]:
	if _all.is_empty():
		for data: Dictionary in TemplateFile.read(PATH):
			_all.append(RoomTemplate.new(data))
	return _all


static func fitting(p_type: String, size: Vector2i) -> Array[RoomTemplate]:
	return all().filter(func(t: RoomTemplate) -> bool:
		return t.type == p_type and mini(size.x, size.y) >= mini(t.least.x, t.least.y) \
				and maxi(size.x, size.y) >= maxi(t.least.x, t.least.y))


func _init(data: Dictionary) -> void:
	id = data.id
	type = data.type
	least = Vector2i(int(data.min[0]), int(data.min[1]))
	furniture = data.furniture
