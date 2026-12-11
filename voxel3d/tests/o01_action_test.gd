extends SceneTree
const Character = preload("res://voxel3d/character.gd")
const Player = preload("res://voxel3d/o01_action_player.gd")
const Director = preload("res://voxel3d/o01_ambient_director.gd")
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
	for name in ["walk_0p65","walk_1p4","run_2p475","run_4p5","strafe_0p65_l","strafe_4p5_r","jump","fall","crouch","dash","dodge_left","dodge_right","back","step","axe","pick","hammer","pickup","slash","diagonal","stab","craft","build","carry","block","parry","hit","death","idle","listen_left","listen_right","search","startle","guard","relax","swim","tread"]:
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
	for name in ["axe","pick","hammer","pickup","craft","build","idle","listen_left","listen_right","search","startle","guard","relax"]:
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
	# Live hit must leave planted/moving feet and the authoritative root intact.
	for fps: int in [30,60,120]:
		actor.reset_motion(Vector3.ZERO,flat)
		for frame: int in range(roundi(Player.duration("hit")*fps)+1):
			actor.advance(Vector3.ZERO,1.0/fps,flat,0.0)
			actor.rig.force_update_all_bone_transforms()
			var left := actor.rig.get_bone_global_pose(8).origin
			var right := actor.rig.get_bone_global_pose(14).origin
			check(actor.action_player.apply_hit(float(frame)/fps,true,0.0),"live hit pose")
			actor.rig.force_update_all_bone_transforms()
			check(actor.rig.get_bone_global_pose(8).origin.distance_to(left)<0.001 and actor.rig.get_bone_global_pose(14).origin.distance_to(right)<0.001,"hit keeps stance")
		var corpse := actor.action_player.apply_exact("death",Player.duration("death"),false)
		check(not corpse.is_empty() and absf(actor.rig.get_bone_pose_rotation(0).x)>0.6,"death lies back")
		actor.settle_death_on_terrain(flat,true)
		check(actor.position==Vector3.ZERO,"death preserves game root")
		var settled := actor.rig.get_bone_pose_position(0)
		actor.settle_death_on_terrain(flat,true)
		check(actor.rig.get_bone_pose_position(0).distance_to(settled)<0.0001,"corpse floor settle is stable")
	for fps: int in [30,60,120]:
		for name: String in ["swim","tread"]:
			actor.reset_motion(Vector3.ZERO,flat)
			for frame: int in range(roundi(Player.duration(name)*fps)+1):
				actor.advance(Vector3.ZERO,1.0/fps,flat,0.0)
				check(actor.action_player.apply_water(name,float(frame)/fps,1.0,1.5),"water sample")
				check(actor.position==Vector3.ZERO,"water never changes game root")
				var exact := Player.sample(name,float(frame)/fps)
				check(actor.rig.get_bone_pose_position(0).distance_to(exact["pelvis"]+Vector3.UP*1.5)<0.0001,"surface-relative pelvis")
		for degrees: int in range(-180,180,45):
			var director := Director.new()
			director.hear(deg_to_rad(float(degrees)))
			director.update(1.0/fps,false,false,false,false,NAN,0.0)
			check(director.clip==("listen_left" if degrees<0 else "listen_right"),"directional noise")
			for i: int in range(ceili(2.6*fps)): director.update(1.0/fps,false,false,false,false,NAN,0.0)
			check(director.clip=="search","listen becomes search")
		var director := Director.new()
		for i: int in range(ceili(1.4*fps)): director.update(1.0/fps,false,false,false,true,0.7,0.0)
		check(director.clip=="guard","startle becomes guard")
		for i: int in range(ceili(2.5*fps)): director.update(1.0/fps,false,false,false,false,NAN,0.0)
		check(director.clip=="idle","relax returns to idle")
		director.update(1.0/fps,false,true,false,false,NAN,0.0)
		check(director.clip=="tread","water idle")
		director.update(1.0/fps,false,true,true,false,NAN,0.0)
		check(director.clip=="swim","water motion")
		director.update(1.0/fps,true,true,true,true,0.0,0.0)
		check(director.clip=="idle","busy action priority")
	actor.queue_free()
	print("O01_ACTION_FAILURES=",failures," clips=",names.size())
	quit(0 if failures==0 else 1)
