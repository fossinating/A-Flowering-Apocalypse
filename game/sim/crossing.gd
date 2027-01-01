class_name Crossing
extends RefCounted
## One wall on a straight line from one place to another.

var at := 0.0 # how far along the line, 0 to 1
var through := 1.0 # the share of a scent's remaining distance it lets through


func _init(p_at: float, p_through: float) -> void:
	at = p_at
	through = p_through
