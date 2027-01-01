class_name District
extends RefCounted
## The parts of a city. WorldMap.districts has one for each point.

enum Kind { NONE, DOWNTOWN, SUBURBS, INDUSTRIAL, HOSPITAL, MALL, PORT }


static func name_of(kind: Kind) -> String:
	return (Kind.find_key(kind) as String).to_lower()
