class_name Bridge
extends RefCounted
## A straight deck over a river, from one bank to the other, as plain data.

const WIDTH := 5.0

## The middle of each end, on top of the deck.
var from := Vector3.ZERO
var to := Vector3.ZERO


func to_array() -> Array:
	return [from, to]
