extends HeadlessTestCase
## Verifies the Skeleton2D -> SubViewport -> Sprite3D bridge and the camera modes without a GPU.

const PLACEHOLDER_RIG_PATH: String = "res://src/world/rig/placeholder_rig_2d.tscn"
const FINAL_RIG_PATH: String = "res://src/world/rig/character_rig_2d.tscn"
const ACTOR_PATH: String = "res://src/world/actors/base_actor_3d.tscn"
const PROOF_PATH: String = "res://src/world/proof/visual_proof_25d.tscn"


func test_rigs_satisfy_contract() -> bool:
	var rig_paths: Array[String] = [PLACEHOLDER_RIG_PATH]
	# The final rig is made by hand in the editor and is validated as soon as it appears.
	if ResourceLoader.exists(FINAL_RIG_PATH):
		rig_paths.append(FINAL_RIG_PATH)
	for rig_path: String in rig_paths:
		var rig: Node = (load(rig_path) as PackedScene).instantiate()
		check_empty(RigContract.validate(rig), "Contract violations in %s" % rig_path)
		rig.free()
	return true


func test_contract_detects_broken_rigs() -> bool:
	var rig: Node = (load(PLACEHOLDER_RIG_PATH) as PackedScene).instantiate()
	rig.find_child("TorsoPoly").free()
	rig.find_child("HairSprite").free()
	check_equal(RigContract.validate(rig).size(), 2, "Violations after removing two nodes")
	rig.free()
	return true


func test_every_animation_moves_the_skeleton() -> bool:
	var rig: Node = (load(PLACEHOLDER_RIG_PATH) as PackedScene).instantiate()
	tree.root.add_child(rig)
	var player: AnimationPlayer = rig.find_child(RigContract.ANIMATION_PLAYER_NODE) as AnimationPlayer
	for animation_name: String in RigContract.REQUIRED_ANIMATIONS:
		check(player.get_animation(animation_name).loop_mode == Animation.LOOP_LINEAR, "%s must loop" % animation_name)
		player.play(animation_name)
		player.seek(0.0, true)
		var first_pose: Array[Transform2D] = _capture_pose(rig)
		player.seek(player.current_animation_length * 0.3, true)
		check(_capture_pose(rig) != first_pose, "Animation %s does not move any bone" % animation_name)
	rig.free()
	return true


func test_actor_bridges_rig_to_billboard() -> bool:
	var actor: BaseActor3D = _spawn_actor()
	var viewport: SubViewport = actor.get_node("RigViewport") as SubViewport
	var billboard: Sprite3D = actor.get_node("Billboard") as Sprite3D
	check_equal(actor.get_rig().get_parent(), viewport, "Rig lives inside the SubViewport")
	check(viewport.transparent_bg, "SubViewport background is transparent")
	check_equal(viewport.size, RigContract.CANVAS_SIZE, "SubViewport size")
	check(billboard.texture is ViewportTexture, "Billboard shows the viewport texture")
	check_equal(billboard.billboard, BaseMaterial3D.BILLBOARD_FIXED_Y, "Billboard mode")
	check(billboard.shaded, "Billboard receives light")
	check_equal(billboard.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "Billboard casts shadows")
	actor.free()
	return true


func test_actor_animation_follows_movement() -> bool:
	var actor: BaseActor3D = _spawn_actor()
	check_equal(actor.get_current_animation(), &"idle", "Animation at rest")
	actor.set_move_direction(Vector3.RIGHT)
	await tree.physics_frame
	await tree.physics_frame
	check_equal(actor.get_current_animation(), &"walk", "Animation while moving")
	check(actor.global_position.x > 0.0, "Actor moves")
	actor.set_move_direction(Vector3.ZERO)
	actor.set_resting_animation(&"typing")
	check_equal(actor.get_current_animation(), &"typing", "Custom resting animation")
	actor.free()
	return true


func test_appearance_is_applied_per_actor() -> bool:
	var first: BaseActor3D = _spawn_actor()
	var second: BaseActor3D = _spawn_actor()
	first.set_appearance({"top": "top_coral_sweater", "hair_style": "hair_none", "prop": "prop_coffee_mug"})
	var first_torso: Polygon2D = first.get_rig().find_child("TorsoPoly") as Polygon2D
	var second_torso: Polygon2D = second.get_rig().find_child("TorsoPoly") as Polygon2D
	check_equal(first_torso.color, Color("#F43F5E"), "Top color is applied")
	check(second_torso.color != first_torso.color, "Other actors keep their own look")
	check(not (first.get_rig().find_child(RigContract.HAIR_SPRITE) as Sprite2D).visible, "Empty part hides its sprite")
	check((first.get_rig().find_child(RigContract.PROP_SPRITE) as Sprite2D).visible, "Prop is shown")
	first.free()
	second.free()
	return true


func test_proof_scene_camera_modes() -> bool:
	var proof: Node3D = (load(PROOF_PATH) as PackedScene).instantiate() as Node3D
	tree.root.add_child(proof)
	var controller: CameraController3D = proof.get_node("CameraController3D") as CameraController3D
	var player: BaseActor3D = proof.get_node("Actors/Player") as BaseActor3D
	var talker: BaseActor3D = proof.get_node("Actors/Talker") as BaseActor3D
	check_equal(controller.follow_target, player, "Camera follows the player")
	check_equal(controller.mode, CameraController3D.CameraMode.FOLLOW_PLAYER, "Initial camera mode")
	EventBus.build_mode_toggled.emit(true)
	controller.snap_to_target()
	check_equal(controller.mode, CameraController3D.CameraMode.BUILD_OVERVIEW, "Camera mode in build mode")
	check(controller.global_position.is_equal_approx(controller.overview_center), "Overview is centered")
	check(is_equal_approx(controller.get_camera().size, controller.size_overview), "Overview zoom")
	EventBus.build_mode_toggled.emit(false)
	controller.focus_dialogue(talker)
	controller.snap_to_target()
	var midpoint: Vector3 = (player.global_position + talker.global_position) * 0.5
	var view: Camera3D = controller.get_camera()
	var seen: Vector3 = view.global_transform.affine_inverse() * (midpoint + Vector3.UP * controller.look_height)
	check(is_zero_approx(snappedf(seen.x, 0.001)), "Dialogue frames both actors")
	check(is_equal_approx(snappedf(seen.y / view.size, 0.001), controller.dialogue_lift), "Above the dialogue window")
	EventBus.dialogue_ended.emit("test")
	check_equal(controller.mode, CameraController3D.CameraMode.FOLLOW_PLAYER, "Camera returns after dialogue")
	proof.free()
	return true


func _spawn_actor() -> BaseActor3D:
	var actor: BaseActor3D = (load(ACTOR_PATH) as PackedScene).instantiate() as BaseActor3D
	tree.root.add_child(actor)
	return actor


func _capture_pose(rig: Node) -> Array[Transform2D]:
	var pose: Array[Transform2D] = []
	var skeleton: Skeleton2D = rig.find_child(RigContract.SKELETON_NODE) as Skeleton2D
	for index: int in range(skeleton.get_bone_count()):
		pose.append(skeleton.get_bone(index).transform)
	return pose
