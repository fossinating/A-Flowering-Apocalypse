class_name Pack
extends SimSystem
## What the player carries: how many of each item. There's no limit yet.

var items: Dictionary[String, int] = {}


func add(id: String, count := 1) -> void:
	items[id] = items.get(id, 0) + count


func add_all(more: Dictionary[String, int]) -> void:
	for id in more:
		add(id, more[id])


func to_dict() -> Dictionary:
	return {"items": items}


func from_dict(data: Dictionary) -> void:
	items.assign(data["items"])
