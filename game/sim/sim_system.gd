class_name SimSystem
extends RefCounted
## One part of the simulation (scent, needs, NPCs...). Extend it, override these
## three, and register it with Simulation.add_system().
##
## State must be plain data (numbers, strings, vectors, arrays, dictionaries):
## objects and nodes can't be saved. Take randomness from sim.rng only, so a
## loaded game rolls the same as the one that was saved.


## Advance by one tick. sim.tick_count is the number of ticks completed before
## this one.
func tick(_sim: Simulation) -> void:
	pass


## Everything needed to carry on exactly from here.
func to_dict() -> Dictionary:
	return {}


## Restore what to_dict() returned.
func from_dict(_data: Dictionary) -> void:
	pass
