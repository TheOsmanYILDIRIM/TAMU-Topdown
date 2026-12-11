extends SceneTree
const Character = preload("res://voxel3d/character.gd")
const TriangleSAT = preload("res://voxel3d/tests/skinned_triangle_test.gd")
var failures := 0
var leg_samples: Array = [[],[]]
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
	var old_planted: Array[bool] = [true,true]
	for frame: int in range(360):
		var speed := 0.65 if frame<180 else (1.4 if frame<300 else 0.0)
		pose.z+=speed/60.0
		actor.position=pose
		actor.advance(pose,1.0/60.0,flat)
		actor.rig.force_update_all_bone_transforms()
		for side: int in range(2):
			var t := actor.rig.get_bone_global_pose(8 if side==0 else 14)
			finite = finite and t.origin.is_finite()
			if actor.is_planted(side):
				var actual := actor.to_global(t.origin)
				max_error=maxf(max_error,absf(actual.y-0.15))
				if old_planted[side]:
					locked = locked and Vector2(previous[side].x,previous[side].z).is_equal_approx(Vector2(actor.foot[side].x,actor.foot[side].z))
		previous=actor.foot.duplicate()
		old_planted=[actor.is_planted(0),actor.is_planted(1)]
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
	for speed: float in [0.65,1.4,2.475,4.5]:
		for fps: int in [30,60,120]:
			verify_gait(actor,speed,fps)
	verify_transition(actor)
	verify_turns(actor)
	verify_directions(actor)
	check(TriangleSAT.fixtures(),"triangle SAT detects crossed and coplanar geometry")
	verify_lateral_geometry(actor)
	actor.free()
	print("CHARACTER_FAILURES=",failures)
	quit(1 if failures else 0)

# Test the actual bone transform, not just the desired foot anchors.
func stance_error(actor: Character, side: int) -> float:
	var t := actor.rig.get_bone_global_pose(8 if side==0 else 14)
	var actual := actor.to_global(t.origin)
	return actual.distance_to(actor.foot[side]+Vector3(0,0.15,0))

# The boot soles are fully weighted to their ankle bones. Measure transformed
# corners, not only target position or nominal ankle height.
func sole_min_y(actor: Character, side: int) -> float:
	var bone := actor.rig.get_bone_global_pose(8 if side==0 else 14)
	var low := INF
	for x: float in [-0.10,0.10]:
		for z: float in [-0.10,0.15]:
			low=minf(low,actor.to_global(bone*Vector3(x,-0.15,z)).y)
	return low

func verify_gait(actor: Character, speed: float, fps: int) -> void:
	var pose := Vector3.ZERO
	actor.position=pose
	actor.heading=0.0
	actor.reset_motion(pose,flat)
	var dt := 1.0/float(fps)
	var max_error := 0.0
	var max_slide := 0.0
	var flights := 0
	var real_flights := 0
	var min_sole := INF
	var max_planted_sole := 0.0
	var finite := true
	var old_feet: Array[Vector3] = actor.foot.duplicate()
	var old_planted: Array[bool] = [true,true]
	for frame: int in range(fps*8):
		pose.z+=speed*dt
		actor.position=pose
		actor.advance(pose,dt,flat)
		actor.rig.force_update_all_bone_transforms()
		if frame>=fps:
			if not actor.is_planted(0) and not actor.is_planted(1): flights+=1
			var low_l := sole_min_y(actor,0)
			var low_r := sole_min_y(actor,1)
			min_sole=minf(min_sole,minf(low_l,low_r))
			if low_l>0.005 and low_r>0.005: real_flights+=1
			if actor.is_planted(0): max_planted_sole=maxf(max_planted_sole,absf(low_l))
			if actor.is_planted(1): max_planted_sole=maxf(max_planted_sole,absf(low_r))
			for side: int in range(2):
				var ankle := actor.rig.get_bone_global_pose(8 if side==0 else 14).origin
				finite=finite and ankle.is_finite()
				if actor.is_planted(side):
					max_error=maxf(max_error,stance_error(actor,side))
					if old_planted[side]:
						max_slide=maxf(max_slide,actor.foot[side].distance_to(old_feet[side]))
		old_feet=actor.foot.duplicate()
		old_planted=[actor.is_planted(0),actor.is_planted(1)]
	var cadence := float(actor.launch_count)/8.0
	var label := "%.3f m/s @ %dHz"%[speed,fps]
	print("V15_GAIT ",label," cadence=",cadence," flight=",float(flights)/float(fps*7)," stance_error=",max_error," anchor_slide=",max_slide," stance_clamps=",actor.stance_clamps," emergency=",actor.emergency_steps)
	check(finite and max_error<0.015 and max_slide<0.001,label+" world-space contact")
	var expected := speed/Character.gait_profile(speed).x
	check(absf(cadence-expected)<0.65,label+" calibrated cadence")
	if speed<=1.4: check(flights==0,label+" walking retains ground support")
	print("V15_SOLE ",label," min_y=",min_sole," planted_height_error=",max_planted_sole," actual_flight=",float(real_flights)/float(fps*7)," reach_clamps=",actor.reach_clamps)
	check(min_sole>-0.015 and max_planted_sole<0.015,label+" actual boot sole clearance")
	if speed>=4.5: check(flights>fps/2 and real_flights>fps/2,label+" running has actual flight")
	# Abrupt gameplay stop: complete swing, then settle both feet.
	for frame: int in range(fps*2):
		actor.advance(pose,dt,flat)
	check(actor.is_planted(0) and actor.is_planted(1) and actor.foot[0].distance_to(actor.rest_foot(pose,0))<0.08 and actor.foot[1].distance_to(actor.rest_foot(pose,1))<0.08,label+" stop settles")

func verify_transition(actor: Character) -> void:
	var pose := Vector3.ZERO
	actor.position=pose
	actor.heading=0.0
	actor.reset_motion(pose,flat)
	var finite := true
	var max_error := 0.0
	for i: int in range(360):
		var velocity := Vector3(0,0,0.65) if i<60 else (Vector3(0,0,4.5) if i<180 else (Vector3(4.5,0,0) if i<240 else Vector3.ZERO))
		pose+=velocity/60.0
		actor.position=pose
		actor.advance(pose,1.0/60.0,flat)
		actor.rig.force_update_all_bone_transforms()
		for side: int in range(2):
			finite=finite and actor.rig.get_bone_global_pose(8 if side==0 else 14).origin.is_finite()
			if actor.is_planted(side): max_error=maxf(max_error,stance_error(actor,side))
	print("V15_TRANSITION stance_error=",max_error," emergency=",actor.emergency_steps)
	check(finite and max_error<0.05 and actor.is_planted(0) and actor.is_planted(1),"speed change / right angle / stop")

func verify_turns(actor: Character) -> void:
	for fps: int in [30,60,120]:
		var pose := Vector3.ZERO
		actor.position=pose
		actor.heading=0.0
		actor.reset_motion(pose,flat)
		var max_error := 0.0
		var max_slide := 0.0
		var max_twist := 0.0
		var flight := 0
		var previous: Array[Vector3] = actor.foot.duplicate()
		var planted: Array[bool] = [true,true]
		for target: float in [PI/4,PI/2,PI,-PI/2,0.0]:
			for frame: int in range(fps*3):
				actor.advance(pose,1.0/float(fps),flat,target)
				actor.rig.force_update_all_bone_transforms()
				if not actor.is_planted(0) and not actor.is_planted(1): flight+=1
				for side: int in range(2):
					if actor.is_planted(side):
						max_error=maxf(max_error,stance_error(actor,side))
						max_twist=maxf(max_twist,absf(wrapf(actor.heading-actor.foot_yaw[side],-PI,PI)))
						if planted[side]: max_slide=maxf(max_slide,previous[side].distance_to(actor.foot[side]))
				previous=actor.foot.duplicate()
				planted=[actor.is_planted(0),actor.is_planted(1)]
			check(absf(wrapf(actor.heading-target,-PI,PI))<0.025 and actor.is_planted(0) and actor.is_planted(1),"V16 turn settles "+str(rad_to_deg(target))+" @"+str(fps))
		print("V16_TURN fps=",fps," steps=",actor.turn_steps," contact_error=",max_error," slide=",max_slide," twist_deg=",rad_to_deg(max_twist))
		check(actor.turn_steps>4 and flight==0 and actor.position==pose and max_error<0.015 and max_slide<0.001 and max_twist<=deg_to_rad(49.0),"V16 stationary turning contacts @"+str(fps))

func verify_directions(actor: Character) -> void:
	for speed: float in [1.4,2.475,4.5]:
		for octant: int in range(8):
			var direction := Vector3(sin(float(octant)*PI/4),0,cos(float(octant)*PI/4))
			var pose := Vector3.ZERO
			actor.position=pose
			actor.heading=0.0
			actor.reset_motion(pose,flat)
			var max_error := 0.0
			var max_slide := 0.0
			var min_sole := INF
			var previous: Array[Vector3] = actor.foot.duplicate()
			var planted: Array[bool] = [true,true]
			for frame: int in range(240):
				pose+=direction*speed/60.0
				actor.position=pose
				actor.advance(pose,1.0/60.0,flat,0.0)
				actor.rig.force_update_all_bone_transforms()
				if frame>=60:
					for side: int in range(2):
						min_sole=minf(min_sole,sole_min_y(actor,side))
						if actor.is_planted(side):
							max_error=maxf(max_error,stance_error(actor,side))
							if planted[side]: max_slide=maxf(max_slide,previous[side].distance_to(actor.foot[side]))
				previous=actor.foot.duplicate()
				planted=[actor.is_planted(0),actor.is_planted(1)]
			var label := "%.3f m/s octant %d"%[speed,octant]
			print("V16_DIRECTION ",label," blend=",actor.direction_blend," stance_error=",max_error," slide=",max_slide," sole=",min_sole)
			check(absf(actor.heading)<0.01 and actor.direction_blend.distance_to(direction)<0.025 and max_error<0.015 and max_slide<0.001 and min_sole>-0.015,label+" facing independent from travel")
			for frame: int in range(120): actor.advance(pose,1.0/60.0,flat,0.0)
			check(actor.is_planted(0) and actor.is_planted(1),label+" stops")

# Exact authored mesh vertices with the same skin influences as source_mesh.
# A positive X separation between transformed left/right vertex sets proves
# that their triangles cannot intersect (not just that ankle centres differ).
func build_leg_samples() -> void:
	for q: Array in Character.Data.QUADS:
		var part := int(q[0])
		if part<4: continue
		var p: Array = q[3]
		for i: int in range(4):
			var v := Vector3(float(p[3*i]),float(p[3*i+1]),float(p[3*i+2]))
			var influence := Character.influences(part,v.y)
			var pos := (v-Vector3(0.5,0,0))*0.05
			var weight := float(roundi(influence.z*65535.0))/65535.0
			leg_samples[part-4].append([pos,int(influence.x),int(influence.y),weight])

func skin_leg_vertices(actor: Character) -> Array[PackedVector3Array]:
	var transforms: Array[Transform3D] = []
	for i: int in range(15):
		transforms.append(actor.rig.get_bone_global_pose(i)*Transform3D(Basis.IDENTITY,-Character.PIVOTS[i]))
	var out: Array[PackedVector3Array]=[]
	for side in range(2):
		var vertices := PackedVector3Array()
		for sample: Array in leg_samples[side]:
			var pos: Vector3 = sample[0]
			var weight := float(sample[3])
			vertices.append((transforms[int(sample[1])]*pos)*weight+(transforms[int(sample[2])]*pos)*(1.0-weight))
		out.append(vertices)
	return out

func skin_gap(vertices: Array[PackedVector3Array]) -> float:
	var edge_l := -INF
	var edge_r := INF
	for v in vertices[0]: edge_l=maxf(edge_l,v.x)
	for v in vertices[1]: edge_r=minf(edge_r,v.x)
	return edge_r-edge_l

func verify_lateral_geometry(actor: Character) -> void:
	build_leg_samples()
	for speed: float in [0.65,1.4,2.475,4.5]:
		for sign_x: float in [-1.0,1.0]:
			var pose := Vector3.ZERO
			actor.position=pose
			actor.heading=0.0
			actor.reset_motion(pose,flat)
			var min_gap := INF
			var intersection_frames := 0
			var min_ankle := INF
			var min_knee := INF
			var min_sole := INF
			var max_error := 0.0
			var max_slide := 0.0
			var previous: Array[Vector3] = actor.foot.duplicate()
			var planted: Array[bool] = [true,true]
			for frame: int in range(300):
				pose.x+=sign_x*speed/60.0
				actor.position=pose
				actor.advance(pose,1.0/60.0,flat,0.0)
				actor.rig.force_update_all_bone_transforms()
				if frame>=60:
					var vertices := skin_leg_vertices(actor)
					var gap := skin_gap(vertices)
					min_gap=minf(min_gap,gap)
					if gap<=0.000001 and TriangleSAT.hit(vertices[0],vertices[1]): intersection_frames+=1
					min_ankle=minf(min_ankle,actor.rig.get_bone_global_pose(14).origin.x-actor.rig.get_bone_global_pose(8).origin.x)
					min_knee=minf(min_knee,actor.rig.get_bone_global_pose(13).origin.x-actor.rig.get_bone_global_pose(7).origin.x)
					for side: int in range(2):
						min_sole=minf(min_sole,sole_min_y(actor,side))
						if actor.is_planted(side):
							max_error=maxf(max_error,stance_error(actor,side))
							if planted[side]: max_slide=maxf(max_slide,previous[side].distance_to(actor.foot[side]))
				previous=actor.foot.duplicate()
				planted=[actor.is_planted(0),actor.is_planted(1)]
			var label := "%.3f m/s sign %.0f"%[speed,sign_x]
			print("V161_LATERAL ",label," mesh_gap=",min_gap," ankle_gap=",min_ankle," knee_gap=",min_knee," sole=",min_sole," contact_error=",max_error," slide=",max_slide)
			print("V161_TRIANGLE_INTERSECTION_FRAMES ",label," ",intersection_frames)
			# X projection remains a fast sufficient proof. If it overlaps,
			# exact triangle SAT must still prove no intersecting surfaces.
			check(actor.lateral_mode and intersection_frames==0,label+" actual skinned legs separated")
			check(min_sole>-0.015 and max_error<0.015 and max_slide<0.001,label+" lateral ground contact")
			for frame: int in range(120): actor.advance(pose,1.0/60.0,flat,0.0)
			check(actor.is_planted(0) and actor.is_planted(1),label+" lateral settles")
