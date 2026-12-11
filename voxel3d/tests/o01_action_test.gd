extends SceneTree
const Character = preload("res://voxel3d/character.gd")
const Player = preload("res://voxel3d/o01_action_player.gd")
var failures := 0
func check(ok: bool, label: String) -> void:
	if not ok:
		failures+=1
		push_error("FAIL: "+label)
func _initialize() -> void:
	call_deferred("run")
func flat(_p: Vector3) -> float: return 0.0
func run() -> void:
	check(Player.load_bank(),"pose bank available")
	var actor := Character.new()
	root.add_child(actor)
	await process_frame
	var names := Player.names()
	for name in ["walk_0p65","walk_1p4","run_2p475","run_4p5","strafe_0p65_l","strafe_4p5_r","jump","fall","crouch","dash","dodge_left","dodge_right","back","step","axe","pick","hammer","pickup","slash","diagonal","stab","craft","build","carry"]:
		check(names.has(name),"required clip "+name)
	for name: String in names:
		var duration := Player.duration(name)
		check(duration>0,"positive duration "+name)
		for phase: float in [0.0,0.25,0.5,0.75,0.999]:
			var s := actor.action_player.apply_exact(name,duration*phase)
			check(not s.is_empty() and actor.position==Vector3.ZERO,"native pose without gameplay root change "+name)
			if s.is_empty(): continue
			actor.rig.force_update_all_bone_transforms()
			for i in range(15):
				check(actor.rig.get_bone_global_pose(i).origin.is_finite(),"finite transform "+name)
	actor.action_player.clear_props()
	for name in ["axe","pick","hammer","pickup","craft","build"]:
		for fps: int in [30,60,120]:
			actor.reset_motion(Vector3.ZERO,flat)
			for frame in range(roundi(Player.duration(name)*fps)+1):
				actor.advance(Vector3.ZERO,1.0/fps,flat,0.0)
				actor.rig.force_update_all_bone_transforms()
				var a := actor.rig.get_bone_global_pose(8).origin
				var b := actor.rig.get_bone_global_pose(14).origin
				var ok := actor.action_player.apply_stationary(name,float(frame)/fps,1.0,0.0)
				check(ok,"stationary IK "+name)
				actor.rig.force_update_all_bone_transforms()
				check(actor.rig.get_bone_global_pose(8).origin.distance_to(a)<0.001 and actor.rig.get_bone_global_pose(14).origin.distance_to(b)<0.001,"live ankle lock "+name)
				check(actor.position==Vector3.ZERO,"root preserved")
	actor.queue_free()
	print("O01_ACTION_FAILURES=",failures," clips=",names.size())
	quit(0 if failures==0 else 1)
