class_name RivalState
extends RefCounted
## Autonomous rivals and their release pipelines.

## Maps rival id to its mutable runtime record, seeded from data/rivals.json.
var rivals: Dictionary = {}
var upcoming_launches: Array[Dictionary] = []
var launched_rival_products: Array[Dictionary] = []
## Maps a company tech id to the rival that patented it first.
var patents: Dictionary = {}


static func from_catalog(entries: Array[Dictionary]) -> RivalState:
	var state: RivalState = RivalState.new()
	for entry: Dictionary in entries:
		state.rivals[str(entry["rival_id"])] = entry.duplicate(true)
	return state
