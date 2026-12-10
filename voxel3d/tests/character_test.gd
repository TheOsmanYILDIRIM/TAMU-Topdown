extends SceneTree
const Character = preload("res://voxel3d/character.gd")
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	if ok: print("PASS: ",label)
	else:
		failures += 1
		push_error("FAIL: "+label)
func flat(_p: Vector3) -> float:
	return 0.0
func step_floor(p: Vector3) -> float:
	return 0.2 if p.z>=0.8 else 0.0
func run() -> void:
	var actor := Character.new()
	root.add_child(actor)
	var mesh := Character.source_mesh()
	var a := mesh.surface_get_arrays(0)
	check(mesh.get_surface_count()==1 and a[Mesh.ARRAY_INDEX].size()==1506,"502 source triangles")
	check(actor.rig.get_bone_count()==15,"15 native skeleton joints")
	check(Character.Data.VOXELS==1271 and is_equal_approx(mesh.get_aabb().size.y,1.55),"1271 cells and 1.55m source height")
	var weights_ok := true
	var max_weight_error := 0.0
	for i: int in range(0,a[Mesh.ARRAY_WEIGHTS].size(),4):
		var sum := 0.0
		for j: int in range(4):
			sum += float(a[Mesh.ARRAY_WEIGHTS][i+j])
			weights_ok = weights_ok and int(a[Mesh.ARRAY_BONES][i+j])>=0 and int(a[Mesh.ARRAY_BONES][i+j])<15
		max_weight_error=maxf(max_weight_error,absf(sum-1.0))
		weights_ok = weights_ok and is_equal_approx(sum,1.0)
	print("CHARACTER_WEIGHT_MAX_ERROR=",max_weight_error)
	check(weights_ok,"normalised skin influences")
	var uv_ok := true
	for v: Vector2 in a[Mesh.ARRAY_TEX_UV]:
		uv_ok = uv_ok and v.x>=0.0 and v.x<=1.0 and v.y>=0.0 and v.y<=1.0
	check(uv_ok and Character.Data.SLOTS.size()==6,"stable six-part UV slots")
	var pose := Vector3.ZERO
	actor.reset_motion(pose,flat)
	var finite := true
	var locked := true
	var max_error := 0.0
	var previous: Array[Vector3] = actor.foot.duplicate()
	var old_swing := -1
	for frame: int in range(360):
		var speed := 0.65 if frame<180 else (1.4 if frame<300 else 0.0)
		pose.z+=speed/60.0
		actor.position=pose
		actor.advance(pose,1.0/60.0,flat)
		actor.rig.force_update_all_bone_transforms()
		for side: int in range(2):
			var t := actor.rig.get_bone_global_pose(8 if side==0 else 14)
			finite = finite and t.origin.is_finite()
			if side!=actor.swing:
				var actual := actor.to_global(t.origin)
				max_error=maxf(max_error,absf(actual.y-0.15))
				if side!=old_swing:
					locked = locked and Vector2(previous[side].x,previous[side].z).is_equal_approx(Vector2(actor.foot[side].x,actor.foot[side].z))
		previous=actor.foot.duplicate()
		old_swing=actor.swing
	check(finite and actor.step_index>8,"continuous walk/run/stop produces finite poses")
	check(locked,"planted XZ positions remain fixed")
	print("CHARACTER_FLAT_MAX_STANCE_ERROR_M=",max_error," reach_clamps=",actor.reach_clamps)
	check(max_error<0.035,"flat planted ankle height tolerance")
	pose=Vector3.ZERO
	actor.position=pose
	actor.reset_motion(pose,step_floor)
	for frame: int in range(180):
		pose.z+=0.65/60.0
		pose.y=step_floor(pose)
		actor.position=pose
		actor.advance(pose,1.0/60.0,step_floor)
		finite=finite and actor.rig.get_bone_pose_position(0).is_finite()
	check(finite and actor.foot[0].y>=0.199 and actor.foot[1].y>=0.199,"20cm terrain step support")
	pose=Vector3(8,0,8)
	actor.position=pose
	actor.advance(pose,1.0/60.0,flat)
	check(actor.swing==-1 and actor.foot[0].distance_to(pose)<0.2 and actor.foot[1].distance_to(pose)<0.2,"teleport clears step history")
	actor.free()
	print("CHARACTER_FAILURES=",failures)
	quit(1 if failures else 0)
