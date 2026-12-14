class_name ModelLibrary
extends RefCounted
## Hands out the generated 3D models of assets/models. Their meshes are named after what they are made of:
## "solid", "glow", "glass" and "window". See ModelAnimator for those that move.

const MODEL_PATH: String = "res://assets/models/%s.glb"
const WINDOW_MESH: String = "window"

## Models stay in memory once they were used: reading those of the city again takes seconds.
static var _scenes: Dictionary[String, PackedScene] = {}


static func has_model(model_id: String) -> bool:
	return ResourceLoader.exists(MODEL_PATH % model_id, "PackedScene")


## Returns null when there is no such model. Copies share their meshes and materials.
static func create(model_id: String) -> Node3D:
	if not _scenes.has(model_id):
		if not has_model(model_id):
			return null
		var scene: PackedScene = load(MODEL_PATH % model_id) as PackedScene
		if scene == null:
			return null
		_scenes[model_id] = scene
	var model: Node3D = _scenes[model_id].instantiate() as Node3D
	ModelAnimator.attach(model)
	return model
