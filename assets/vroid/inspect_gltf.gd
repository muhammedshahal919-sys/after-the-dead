extends SceneTree
func _initialize() -> void:
	call_deferred("_inspect")
func _inspect() -> void:
	var packed := load("res://assets/vroid/mc_character.glb") as PackedScene
	var instance := packed.instantiate()
	root.add_child(instance)
	await process_frame
	var sk := instance.find_child("Skeleton3D", true, false) as Skeleton3D
	for name in ["J_Bip_R_Hand", "J_Bip_R_UpperArm", "J_Bip_L_Hand"]:
		var i := sk.find_bone(name)
		var rest := sk.get_bone_rest(i)
		var pose := sk.get_bone_global_pose(i)
		print("BONE",name," INDEX",i,"REST_ORIGIN",rest.origin,"REST_X",rest.basis.x,"REST_Y",rest.basis.y,"REST_Z",rest.basis.z,"POSE_ORIGIN",pose.origin,"POSE_X",pose.basis.x,"POSE_Y",pose.basis.y,"POSE_Z",pose.basis.z)
	quit()
