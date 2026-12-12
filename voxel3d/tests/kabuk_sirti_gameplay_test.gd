extends SceneTree
## Exercises the actual main scene, real terrain, population tick and shader
## frame selection. Test stimuli set destinations, never animate or move the mob.
const Visual = preload("res://voxel3d/kabuk_sirti.gd")
const Population = preload("res://voxel3d/kabuk_sirti_population.gd")
const S = preload("res://voxel3d/scale.gd")
const DT := 1.0/60.0
var failures := 0
var image: Image
var game: Node3D
var previous_feet: Array[Vector3] = []
var previous_support: Array[bool] = []
var plant_origin: Array[Vector3] = []
var last_clip := ""
var peak_step := 0.0
var peak_plant := 0.0
var peak_frame := 0.0
var samples := 0
var moved := 0.0
var yaw_total := 0.0
var last_root := Vector3.ZERO
var last_yaw := 0.0
var clip_counts: Dictionary = {}
var captures := false
var frame_dir := ""
var frames := 0
func check(ok: bool,label: String) -> void:
	if ok: print("PASS: "+label)
	else: failures+=1; push_error("FAIL: "+label)
func _initialize() -> void: call_deferred("run")
func atlas_position(index: int, frame: int) -> Vector3:
	var w := int(Visual.data["width"]); var rows := int(Visual.data["rows"])
	@warning_ignore("integer_division")
	var color := image.get_pixel(index%w,frame*rows+index/w)
	return Vector3(color.r,color.g,color.b)
func sample_position(index: int,sample: Vector3) -> Vector3:
	return atlas_position(index,int(sample.x)).lerp(atlas_position(index,int(sample.y)),sample.z)
func mesh_foot(v: Visual,leg: int) -> Vector3:
	var sum := Vector3.ZERO
	var ids: Array = Visual.data["sole_indices"][leg]
	for value: Variant in ids:
		var index := int(value)
		var old := sample_position(index,v.previous)
		var now := sample_position(index,v.current)
		sum+=old.lerp(now,smoothstep(0.0,1.0,v.blend_time))
	return sum/float(ids.size())
func record(v: Visual) -> void:
	var feet: Array[Vector3] = []; var support: Array[bool] = []
	for leg: int in range(4):
		var p := v.global_transform * mesh_foot(v,leg)
		var planted := v.foot_supported(leg)
		feet.append(p); support.append(planted)
		if previous_feet.size()==4:
			peak_frame=maxf(peak_frame,p.distance_to(previous_feet[leg]))
			if planted and previous_support[leg] and last_clip==v.clip:
				peak_step=maxf(peak_step,p.distance_to(previous_feet[leg]))
				peak_plant=maxf(peak_plant,p.distance_to(plant_origin[leg])); samples+=1
			else: plant_origin[leg]=p
		else: plant_origin.append(p)
	if previous_feet.size()==4:
		moved+=Vector2(v.global_position.x-last_root.x,v.global_position.z-last_root.z).length()
		yaw_total+=absf(angle_difference(last_yaw,v.heading))
	previous_feet=feet; previous_support=support; last_root=v.global_position; last_yaw=v.heading; last_clip=v.clip
	clip_counts[v.clip]=int(clip_counts.get(v.clip,0))+1
func capture(v: Visual) -> void:
	# Actual scene, terrain and lighting; keep the original camera orientation.
	# Normal camera scale for the first part, a close tracking view afterwards.
	var offset: Vector3 = game.region_camera_offset()
	game.camera.position=v.global_position+offset
	game.camera.look_at(v.global_position+Vector3(0,0.5,0),Vector3.UP)
	game.camera.size=20.0 if frames<60 else 4.0
	game.world.viewer.position=v.global_position
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img.save_png(frame_dir.path_join("%04d.png"%frames))!=OK: failures+=1
	frames+=1
func run() -> void:
	captures=DisplayServer.get_name()!="headless"
	game=load("res://voxel3d/main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false); game.set_process(false)
	game.paused_game=false
	await process_frame
	# Unthreatened gait fixture; the active predator is covered separately.
	if is_instance_valid(game.hunting) and game.hunting.hunters.has("surface:iz_avcisi:0"):
		var hunter_body: Node3D=game.hunting.hunters["surface:iz_avcisi:0"]["body"]
		game.world.objects.erase("surface:iz_avcisi:0")
		game.hunting.hunters.erase("surface:iz_avcisi:0")
		hunter_body.queue_free()
	var population: Population=game.armored_wildlife
	check(is_instance_valid(population) and not population.animals.is_empty(),"actual surface main scene spawned Kabuk Sirti with exit")
	if not is_instance_valid(population) or population.animals.is_empty(): quit(1); return
	var id: String=population.animals.keys()[0]
	var a: Dictionary=population.animals[id]
	var body: StaticBody3D=a["body"]; var visual: Visual=a["visual"]
	image=Visual.pose_texture.get_image()
	if captures:
		frame_dir=OS.get_environment("RUNNER_TEMP").path_join("kabuk-gameplay-frames")
		DirAccess.make_dir_recursive_absolute(frame_dir)
		game.paused_game=true
		game.clock.time_of_day=0.42; game.apply_lighting()
		game.world.viewer.position=body.position
		game.camera.position=body.position+game.region_camera_offset(); game.camera.look_at(body.position+Vector3(0,0.5,0),Vector3.UP)
		var deadline := Time.get_ticks_msec()+150000
		var ready := false
		while Time.get_ticks_msec()<deadline:
			await physics_frame
			var voxel := body.position/0.2
			if game.tree_bake_finished and game.world.terrain.is_area_meshed(AABB(voxel-Vector3(12,4,12),Vector3(24,12,24))): ready=true; break
		check(ready,"real gameplay terrain ready")
		if not ready: quit(1); return
		game.paused_game=false
	# Deterministic valid destination stimulus for each gait; all travel, steering,
	# braking, clip changes and floor queries run through the actual game code.
	for mode: String in ["walk","trot","charge"]:
		var p: Vector2i=a["cell"]
		var target := population.choose_neighbor(id,a,game.player.position,"wander")
		check(target!=p,"reachable "+mode+" waypoint")
		if target==p: break
		var direction := target-p
		var wanted := atan2(float(direction.x),float(direction.y))
		# Set initial facing only; the actual game must step-turn to destination.
		var yaw := wanted+PI*0.5
		a["yaw"]=yaw; a["previous_yaw"]=yaw; a["render_yaw"]=yaw; visual.heading=yaw; visual.rotation.y=yaw
		previous_feet.clear(); previous_support.clear(); plant_origin.clear(); last_clip=""
		population.change(a,"wander",mode); a["velocity"]=0.0
		population.plan_segment(id,a,target,game.player.position)
		var initial := body.position; var crossed := false
		for frame: int in range(600):
			game._physics_process(DT)
			game.render_motion(DT,1.0)
			record(visual)
			if captures and frame%2==0: await capture(visual)
			if a["cell"]!=p: crossed=true
			# End at the segment's last reached centre, before the next plan moves.
			if crossed and float(a["velocity"])==0.0 and body.position.distance_to(game.world.center(a["cell"]))<0.00001: break
		check(crossed and body.position.distance_to(initial)>=0.79,mode+" moved through real terrain cell")
		check(absf(body.position.y-game.world.surface_y_at(body.position))<0.0001,mode+" authoritative ground height")
	check(int(clip_counts.get("turn_left",0))+int(clip_counts.get("turn_right",0))>20,"real step-turn selected")
	for mode: String in ["walk","trot","charge"]: check(int(clip_counts.get(mode,0))>10,"live "+mode+" samples")
	check(samples>100 and peak_step<0.003 and peak_plant<0.006,"planted sole centre drift: step=%.4f m total=%.4f m n=%d"%[peak_step,peak_plant,samples])
	check(peak_frame<0.13,"bounded rendered foot frame displacement %.4f m"%peak_frame)
	print("KABUK_GAMEPLAY_METRICS ",JSON.stringify({"move_m":moved,"turn_rad":yaw_total,"steady_support_pairs":samples,"max_step_m":peak_step,"max_stance_m":peak_plant,"max_foot_frame_m":peak_frame,"clips":clip_counts,"frames":frames}))
	if captures: print("KABUK_GAMEPLAY_FRAMES=",frames)
	print("KABUK_GAMEPLAY_FAILURES=",failures)
	game.queue_free(); await process_frame
	quit(0 if failures==0 else 1)
