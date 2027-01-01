class_name Item
extends RefCounted
## The things you can find and carry, from data/items.json: each has a name, a
## category, which the loot tables use, and a rarity.

const PATH := "res://data/items.json"

static var _kinds: Dictionary = {}


static func kinds() -> Dictionary:
	if _kinds.is_empty():
		_kinds = TemplateFile.read(PATH)
	return _kinds
