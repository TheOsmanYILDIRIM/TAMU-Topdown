extends SceneTree
const C = preload("res://voxel3d/mob_config.gd")
const Visual = preload("res://voxel3d/woodland_deer.gd")
const Data = preload("res://voxel3d/woodland_deer_data.gd")
const Definition = preload("res://voxel3d/woodland_deer_definition.gd")
const Population = preload("res://voxel3d/woodland_deer_population.gd")
const World = preload("res://voxel3d/world.gd")
const FIXTURES = [[0.0,[[0.0,0.0,0.0],[0.0,13.0,0.0],[0.0,15.0,6.0],[0.0,18.0,9.0],[-2.0,5.0,6.0],[-2.0,3.0,-6.0],[3.0,5.0,6.0],[3.0,3.0,-6.0]]],[0.36,[[0.0,-0.5390625,0.0],[0.0,12.4609375,0.0],[0.0,14.3480925,6.0364431],[0.0,17.1048053,9.2614292],[-2.0,5.0,5.734375],[-2.0,3.0,-5.75],[3.0,5.0,5.734375],[3.0,3.0,-5.75]]],[0.75,[[1.7717698,-2.5635982,0.0],[-0.2340933,10.2807201,0.0],[-0.4489216,11.6563491,6.1693998],[-0.6954099,13.0829949,10.1573724],[-1.4484038,5.0944196,4.4906105],[-1.1398095,3.1183706,-4.5793981],[3.4879561,5.8899981,4.4906105],[3.7965504,3.9139491,-4.5793981]]],[1.2,[[10.4588018,1.7769869,0.0],[-1.8952855,5.8237789,0.0],[-3.4598545,6.3362802,6.1065102],[-4.9281579,6.617943,10.0769952],[1.8060617,2.5067729,4.3],[3.7066905,1.8841895,-4.4],[3.1749038,7.3198019,4.3],[5.0755326,6.6972185,-4.4]]],[1.8,[[10.59802,4.0605459,0.0],[-2.4,3.8336646,0.0],[-4.1460444,3.8031873,6.0786841],[-6.3258597,3.5253579,9.7079011],[2.1842118,1.9133777,4.3],[4.1839072,1.9482825,-4.4],[1.8469879,6.9082531,4.3],[3.8466833,6.9431579,-4.4]]]]
var failures := 0
var ground_queries := 0
func check(value: bool,label: String) -> void:
	if not value: failures+=1; push_error("FAIL: "+label)
	else: print("PASS: "+label)
func floor_at(_point: Vector3) -> float: return 0.0
func counted_floor(_point: Vector3) -> float:
	ground_queries+=1
	return 0.0

func step_floor(point: Vector3) -> float:
	return 0.2 if point.z>=0.0 else 0.0

# Use the actual approved skeletal rig, its authored hoof corners and
# existing analytic IK; this is not a placeholder model or FPS claim.
func measure_step(hz: int,descending: bool) -> Dictionary:
	var visual := Visual.new(); root.add_child(visual)
	visual.heading=PI if descending else 0.0
	var physical := Vector3(0,0,0.7 if descending else -0.7)
	physical.y=step_floor(physical)
	var y := physical.y
	var dt := 1.0/float(hz)
	var floor_fn := Callable(self,"step_floor")
	visual.reset_motion(physical,floor_fn)
	var peak := 0.0; var penetration := 0.0; var max_root_speed := 0.0
	for frame: int in range(hz*6):
		if frame<hz*5:
			physical.z+=(-1.0 if descending else 1.0)*0.28*dt
		physical.y=step_floor(physical)
		var old_y := y
		y=visual.terrain_root_y(physical,y,dt,floor_fn)
		max_root_speed=maxf(max_root_speed,absf(y-old_y)/dt)
		var at := Vector3(physical.x,y,physical.z)
		visual.advance(at,dt,"walk",floor_fn)
		peak=maxf(peak,visual.reach_error)
		var yaw := Basis(Vector3.UP,visual.heading)
		for leg: int in range(4):
			var foot: int=Visual.LEGS[leg][-1]
			for row: Array in Data.FEET[leg]:
				var local := Vector3(row[0],row[1],row[2])-visual.pivots[foot]
				var corner := at+yaw*((visual.transforms[foot]*local)*Visual.UNIT)
				penetration=maxf(penetration,step_floor(corner)-corner.y)
	var result := {"hz":hz,"descending":descending,"reach_error":peak,"penetration":penetration,"root_speed":max_root_speed,"end_error":absf(y-physical.y)}
	visual.queue_free()
	return result
# Exact rendered hoof corners on the controlled ledge gait. Unlike the
# original diagnostic, these are explicit quality gates for the candidate.
func measure_controlled_step(hz: int,descending: bool) -> Dictionary:
	var visual := Visual.new(); root.add_child(visual)
	var yaw := PI if descending else 0.0
	var basis := Basis(Vector3.UP,yaw)
	var dt := 1.0/float(hz)
	var peak := 0.0; var penetration := 0.0; var max_root_speed := 0.0
	var previous_y := 0.0
	for frame: int in range(hz*7+1):
		var progress := -0.7+float(frame)*dt*0.2
		var at := basis*Vector3(0,0,progress)
		at.y=step_floor(at)
		visual.ledge_pose(at,Vector3.ZERO,yaw,Callable(self,"step_floor"))
		peak=maxf(peak,visual.reach_error)
		var body_y := at.y+visual.transforms[1].origin.y*Visual.UNIT
		if frame>0: max_root_speed=maxf(max_root_speed,absf(body_y-previous_y)/dt)
		previous_y=body_y
		for leg: int in range(4):
			var foot: int=Visual.LEGS[leg][-1]
			for row: Array in Data.FEET[leg]:
				var local := Vector3(row[0],row[1],row[2])-visual.pivots[foot]
				var corner := at+basis*((visual.transforms[foot]*local)*Visual.UNIT)
				penetration=maxf(penetration,step_floor(corner)-corner.y)
	visual.queue_free()
	return {"hz":hz,"descending":descending,"reach_error":peak,"penetration":penetration,"root_speed":max_root_speed}

func _initialize() -> void: call_deferred("run")
func run() -> void:
	var a := Visual.new()
	root.add_child(a)
	await process_frame
	check(Data.VOXELS==1056 and Data.TRIANGLES==1274,"approved cells and safe greedy triangles")
	check(a.rig.get_bone_count()==21 and a.model.mesh==Visual.source_mesh(),"21-bone shared mesh")
	var mesh := Visual.source_mesh()
	var arrays := mesh.surface_get_arrays(0)
	var weight: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var good := true
	for i: int in range(0,weight.size(),4):
		good=good and absf(weight[i]+weight[i+1]+weight[i+2]+weight[i+3]-1.0)<0.0001
	for point: Vector2 in uv: good=good and point.x>=0.0 and point.x<=1.0 and point.y>=0.0 and point.y<=1.0
	check(good and mesh.surface_get_array_index_len(0)==1274*3,"normalized packed skin and UV range")
	var image := Visual.skin_material().albedo_texture.get_image()
	image.convert(Image.FORMAT_RGB8)
	if image.has_mipmaps(): image.clear_mipmaps()
	var hash := HashingContext.new(); hash.start(HashingContext.HASH_SHA256); hash.update(image.get_data())
	check(image.get_size()==Vector2i(256,256) and hash.finish().hex_encode()=="c518efca788f10238f3297b6732b768534a7559231482a4f1c3bd33cd840481d","exact approved V05 RGB pixels")
	var selected_bones := [0,1,4,5,11,14,17,20]
	var max_error := 0.0
	for fixture: Array in FIXTURES:
		a.death_pose(float(fixture[0]))
		for i: int in range(selected_bones.size()):
			var p: Array = fixture[1][i]
			var expected := Vector3(p[0],p[1],p[2])*0.05
			max_error=maxf(max_error,a.rig.get_bone_global_pose(selected_bones[i]).origin.distance_to(expected))
	check(max_error<0.001,"native death pose matches approved Python joints within 1 mm: %f"%max_error)
	a.death_pose(1.8)
	var final := a.rig.get_bone_global_pose(1)
	a.death_pose(3.0)
	check(a.rig.get_bone_global_pose(1).is_equal_approx(final),"death final hold")
	for clip: String in ["walk","trot","run"]:
		var b := Visual.new(); root.add_child(b)
		var point := Vector3.ZERO; b.reset_motion(point,Callable(self,"floor_at"))
		var speed := 0.3 if clip=="walk" else (0.62 if clip=="trot" else 1.15)
		var peak := 0.0; var steady := 0.0; var slide := 0.0
		for frame: int in range(300):
			var old: Array[Vector3] = b.anchors.duplicate()
			var old_planted: Array[bool] = b.planted.duplicate()
			point.z+=minf(speed,float(frame)/60.0*1.6)/60.0
			b.advance(point,1.0/60.0,clip,Callable(self,"floor_at"))
			peak=maxf(peak,b.reach_error)
			if frame>90: steady=maxf(steady,b.reach_error)
			for i: int in range(4):
				if old_planted[i] and b.planted[i]: slide=maxf(slide,old[i].distance_to(b.anchors[i]))
		check(is_finite(peak) and peak<0.035 and steady<0.002 and slide<0.0001,"%s flat gait reach peak %.5f steady %.5f stance slide %.5f"%[clip,peak,steady,slide])
		b.queue_free()
	# Fast flight uses original stride and a faster phase, not skating.
	var fast := Visual.new(); root.add_child(fast)
	var fast_at := Vector3.ZERO; fast.reset_motion(fast_at,Callable(self,"floor_at"))
	var fast_slide := 0.0; var fast_reach := 0.0
	for frame: int in range(300):
		var old: Array[Vector3]=fast.anchors.duplicate()
		var planted_before: Array[bool]=fast.planted.duplicate()
		fast_at.z+=minf(C.DEER_ESCAPE_ADULT,float(frame)/60.0*C.DEER_ESCAPE_ACCEL)/60.0
		fast.advance(fast_at,1.0/60.0,"run",Callable(self,"floor_at"))
		if frame>90: fast_reach=maxf(fast_reach,fast.reach_error)
		for i: int in range(4):
			if planted_before[i] and fast.planted[i]: fast_slide=maxf(fast_slide,old[i].distance_to(fast.anchors[i]))
	check(is_finite(fast_reach) and fast_reach<0.035 and fast_slide<0.0001,"fast flight gait has bounded reach and planted feet")
	print("DEER_FLIGHT_METRICS ",JSON.stringify({"speed":C.DEER_ESCAPE_ADULT,"reach":fast_reach,"slide":fast_slide}))
	fast.queue_free()
	# Same real mesh/gait, same flat support, no fine terrain calls while
	# distant. Returning to precise anchors must restore terrain sampling.
	var lod := Visual.new(); root.add_child(lod)
	var lod_at := Vector3.ZERO
	var floor_fn := Callable(self,"counted_floor")
	lod.reset_motion(lod_at,floor_fn)
	ground_queries=0
	for frame: int in range(120):
		lod_at.z+=0.3/60.0
		lod.advance(lod_at,1.0/60.0,"walk",floor_fn,true)
	var fine_queries := ground_queries
	ground_queries=0
	for frame: int in range(120):
		lod_at.z+=0.3/60.0
		lod.advance(lod_at,1.0/60.0,"walk",floor_fn,false)
	check(fine_queries>0 and ground_queries==0 and lod.reach_error<0.035,"distant flat pose removes fine terrain queries without stretching")
	lod.advance(lod_at,1.0/60.0,"idle",floor_fn,true)
	check(ground_queries>0 and lod.precise_ground and lod.rig.get_bone_global_pose(1).origin.is_finite(),"near wake restores exact hoof anchors")
	print("DEER_GROUND_LOD_METRICS ",JSON.stringify({"near_queries_120_poses":fine_queries,"far_queries_120_poses":0}))
	lod.queue_free()
	# Experimental one-voxel step: keep the live profile flat until the
	# resulting geometric measurements and real gameplay view are accepted.
	for descending: bool in [false,true]:
		for hz: int in [30,60]:
			var metrics := measure_step(hz,descending)
			print("DEER_STEP_METRICS ",JSON.stringify(metrics))
			check(is_finite(float(metrics["reach_error"])) and is_finite(float(metrics["penetration"])) and float(metrics["root_speed"])<=0.751 and float(metrics["end_error"])<0.001,"candidate step root is finite, bounded and settles (%d Hz, down=%s)"%[hz,str(descending)])
	for descending: bool in [false,true]:
		for hz: int in [30,60]:
			var metrics := measure_controlled_step(hz,descending)
			print("DEER_CONTROLLED_STEP_METRICS ",JSON.stringify(metrics))
			check(float(metrics["reach_error"])<0.005 and float(metrics["penetration"])<0.005 and float(metrics["root_speed"])<2.0,"controlled ledge quality: max 5mm reach/penetration (%d Hz, down=%s)"%[hz,str(descending)])
	# Use real world fixture: first-party surface population, stable IDs and lethal damage.
	var world := World.new(); root.add_child(world); world.setup(20261205,false,{},false)
	var population := Population.new(); world.add_child(population)
	var removed := {}; population.setup(world,removed,Vector2i.ZERO,20261205)
	check(not population.animals.is_empty(),"real surface spawn")
	if not population.animals.is_empty():
		var id: String = population.animals.keys()[0]
		check(id.begins_with("surface:woodland_deer:") and world.objects.has(id),"stable independent deer id")
		var hit := population.hurt(id,45.0,Vector3.ZERO)
		check(hit.get("dead",false) and removed.has(id) and not world.objects.has(id),"death persists removed ID, removes pick authority")
		check(not population.hurt(id,1.0,Vector3.ZERO).get("ok",false),"duplicate lethal damage rejected")
		population.render(2.0,1.0,false)
		var animal: Visual = population.animals[id]["visual"]
		check(animal.death_time==1.8,"death animation finishes and corpse holds")
	world.queue_free(); a.queue_free()
	await process_frame
	print("WOODLAND_DEER_FAILURES=",failures)
	quit(0 if failures==0 else 1)
