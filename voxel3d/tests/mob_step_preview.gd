extends SceneTree
const Deer = preload("res://voxel3d/woodland_deer.gd")
const DeerData = preload("res://voxel3d/woodland_deer_data.gd")
const Cat = preload("res://voxel3d/iz_avcisi.gd")
const Kabuk = preload("res://voxel3d/kabuk_sirti.gd")
const Step = preload("res://voxel3d/mob_step.gd")
const C = preload("res://voxel3d/mob_config.gd")
const DT := 1.0/30.0
var ground_nodes: Array[MeshInstance3D]=[]
var cat_paw_vertices: Array[int]=[]
var kabuk_atlas: Image
func _initialize() -> void: call_deferred("run")

func platform(at: Vector3,size: Vector3,color: Color) -> void:
	var box := BoxMesh.new(); box.size=size
	var material := StandardMaterial3D.new(); material.albedo_color=color; material.roughness=1.0
	var mesh := MeshInstance3D.new(); mesh.mesh=box; mesh.material_override=material
	root.add_child(mesh); mesh.position=at; ground_nodes.append(mesh)

func terrain(two: bool) -> void:
	for node: MeshInstance3D in ground_nodes: node.free()
	ground_nodes.clear()
	platform(Vector3(0,-0.15,-3.0),Vector3(4.0,0.3,6.0),Color(0.23,0.29,0.19))
	if two:
		platform(Vector3(0,-0.05,0.4),Vector3(4.0,0.5,0.8),Color(0.35,0.41,0.25))
		platform(Vector3(0,0.05,3.4),Vector3(4.0,0.7,5.2),Color(0.42,0.47,0.30))
	else: platform(Vector3(0,-0.05,3.0),Vector3(4.0,0.5,6.0),Color(0.35,0.41,0.25))

# Test-only exact contact geometry. Never called in the runtime gait.
func kabuk_vertex(index: int,sample: Vector3) -> Vector3:
	var w := int(Kabuk.data["width"]); var rows := int(Kabuk.data["rows"])
	@warning_ignore("integer_division")
	var row := index/w
	var a := kabuk_atlas.get_pixel(index%w,int(sample.x)*rows+row)
	var b := kabuk_atlas.get_pixel(index%w,int(sample.y)*rows+row)
	return Vector3(a.r,a.g,a.b).lerp(Vector3(b.r,b.g,b.b),sample.z)

func contact_error(visual: Variant,species: int,at: Vector3,basis: Basis,floor_fn: Callable) -> float:
	var worst := 0.0
	match species:
		0:
			for leg: int in range(4):
				var foot: int=Deer.LEGS[leg][-1]
				for row: Array in DeerData.FEET[leg]:
					var local := Vector3(row[0],row[1],row[2])-Vector3(visual.pivots[foot])
					var transform: Transform3D=visual.transforms[foot]
					var p := at+basis*((transform*local)*Deer.UNIT)
					worst=maxf(worst,float(floor_fn.call(p))-p.y)
		1:
			for i: int in cat_paw_vertices:
				var bone := int(Cat.data["bones"][i]); var transform: Transform3D=visual.pose[bone]
				var p := at+basis*(transform*Cat.vec(Cat.data["vertices"][i]))
				worst=maxf(worst,float(floor_fn.call(p))-p.y)
		_:
			for ids: Array in Kabuk.data["sole_indices"]:
				for value: Variant in ids:
					var index := int(value)
					var a := kabuk_vertex(index,visual.previous)
					var b := kabuk_vertex(index,visual.current)
					var p := at+basis*a.lerp(b,smoothstep(0.0,1.0,float(visual.blend_time)))
					worst=maxf(worst,float(floor_fn.call(p))-p.y)
	return worst

func run() -> void:
	var captures := DisplayServer.get_name()!="headless"
	var folder := OS.get_environment("RUNNER_TEMP").path_join("mob-step-frames")
	if captures and DirAccess.make_dir_recursive_absolute(folder)!=OK and not DirAccess.dir_exists_absolute(folder): quit(1); return
	var env := WorldEnvironment.new()
	env.environment=Environment.new(); env.environment.background_mode=Environment.BG_COLOR; env.environment.background_color=Color(0.16,0.19,0.22)
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color=Color(0.9,0.92,1.0); env.environment.ambient_light_energy=0.65
	root.add_child(env)
	var camera := Camera3D.new(); root.add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL; camera.size=3.0; camera.current=true
	var light := DirectionalLight3D.new(); root.add_child(light)
	light.rotation_degrees=Vector3(-55,-35,0); light.shadow_enabled=true
	var label := Label.new(); root.add_child(label); label.position=Vector2(15,12); label.add_theme_font_size_override("font_size",18)
	var frame_index := 0
	for species: int in range(3):
		for mode: int in range(4):
			var slow := mode<2
			var descending := mode%2==1
			var two := false
			terrain(two)
			var visual: Variant
			var name := ""
			var gait := ""
			var speed := 0.0
			var front := 0.0; var rear := 0.0
			match species:
				0:
					visual=Deer.new(); name="Woodland Deer"; gait="walk" if slow else "run"
					speed=C.DEER_WALK if slow else C.DEER_RUN
					front=0.40 if slow else 0.58; rear=0.35 if slow else 0.55
				1:
					visual=Cat.new(); name="Iz Avcisi"; gait="walk" if slow else "gallop"
					speed=C.C05_WALK if slow else C.C05_RUN
					front=0.74 if slow else 0.95; rear=0.70 if slow else 0.90
				_:
					visual=Kabuk.new(); name="Kabuk Sirti"; gait="trot" if slow else "charge"
					speed=C.KABUK_SPEEDS["trot"] if slow else C.KABUK_SPEEDS["charge"]
					front=0.55; rear=0.65
			root.add_child(visual)
			if species==1 and cat_paw_vertices.is_empty():
				var bones: Array[int]=[]
				for leg: Dictionary in Cat.data["legs"]: bones.append(int(leg["bones"][-1]))
				for i: int in range(Cat.data["vertices"].size()):
					if int(Cat.data["bones"][i]) in bones: cat_paw_vertices.append(i)
			if species==2 and kabuk_atlas==null: kabuk_atlas=Kabuk.pose_texture.get_image()
			var yaw := PI if descending else 0.0; var basis := Basis(Vector3.UP,yaw)
			var direction := basis*Vector3.BACK
			var base := 0.4 if descending and two else (0.2 if descending else 0.0)
			var changes := PackedVector2Array([Vector2(-0.8 if descending and two else 0.0,-0.2 if descending else 0.2)])
			if two: changes.append(Vector2(0.0 if descending else 0.8,-0.2 if descending else 0.2))
			var profile := Step.AdaptiveGait.new()
			if not profile.prepare(Vector3.ZERO,direction,base,changes,speed,front,rear,not slow): quit(1); return
			var floor_fn := Callable(profile,"floor_at")
			var clip_name := "step_down" if descending else "step_up"
			var span := 0.95 if species==0 else (1.5 if species==1 else 1.15)
			var count := ceili(2.0*span/speed/DT)+1
			label.text=name+" | "+gait+" / "+clip_name+" | %.2f m/s"%speed
			var worst := 0.0; var reach := 0.0; var distance := 0.0
			var last_at := Vector3.ZERO; var root_speed := 0.0; var last_body_y := 0.0
			var mixed_support_frames := 0
			for frame: int in range(count):
				var p := -span+float(frame)*DT*speed
				var at := direction*p
				at.y=0.0
				visual.position=at
				visual.terrain_pose(clip_name,at,Vector3.ZERO,yaw,floor_fn,gait)
				# Both elevations must be occupied by actual soles, not just
				# by the guide/root. Count mixed support during the crossing.
				var low := 0; var high := 0
				for leg: int in range(4):
					var sole := Vector3.ZERO
					match species:
						0:
							var foot: int=Deer.LEGS[leg][-1]
							var transform: Transform3D=visual.transforms[foot]
							var n := 0
							for row: Array in DeerData.FEET[leg]:
								if absf(float(row[1]))>0.001: continue
								var local := Vector3(row[0],row[1],row[2])-Vector3(visual.pivots[foot])
								sole+=at+basis*((transform*local)*Deer.UNIT); n+=1
							sole/=float(maxi(1,n))
						1:
							var leg_def: Dictionary=Cat.data["legs"][leg]
							var transform: Transform3D=visual.pose[int(leg_def["bones"][-1])]
							sole=at+basis*(transform*Vector3(Cat.step_feet[leg]["sole"]))
						_: sole=at+basis*Vector3(visual.foot_centre(leg))
					var h := float(floor_fn.call(sole))
					if absf(sole.y-h)<0.025:
						if h<0.1: low+=1
						else: high+=1
				if low>0 and high>0: mixed_support_frames+=1
				worst=maxf(worst,contact_error(visual,species,at,basis,floor_fn))
				if species!=2: reach=maxf(reach,float(visual.reach_error))
				var body_y := at.y
				if species==0:
					var torso: Transform3D=visual.transforms[1]
					body_y+=torso.origin.y*Deer.UNIT
				elif species==1:
					var torso_bone: int=Cat.data["keys"].find("torso")
					var torso: Transform3D=visual.pose[torso_bone]
					body_y+=(torso*Vector3(0,0.73,0)).y
				else:
					# Baked texture does not expose a torso bone. Use sampled
					# sole height aggregate only as an explicitly named proxy.
					for i: int in range(4): body_y+=float(visual.foot_centre(i).y)*0.25
				if frame>0:
					distance+=Vector2(at.x-last_at.x,at.z-last_at.z).length()
					root_speed=maxf(root_speed,absf(body_y-last_body_y)/DT)
				last_at=at; last_body_y=body_y
				if captures:
					var focus := Vector3(at.x,0.5,at.z)
					camera.position=focus+Vector3(3.6,1.7,1.6); camera.look_at(focus)
					await process_frame
					await RenderingServer.frame_post_draw
					var img := root.get_texture().get_image()
					if img.is_empty() or img.save_png(folder.path_join("%04d.png"%frame_index))!=OK: quit(1); return
				frame_index+=1
			var measured_speed := distance/(float(count-1)*DT)
			var metrics := {"species":name,"gait":gait,"down":descending,"risers":changes.size(),"speed_m_s":measured_speed,"penetration_m":worst,"reach_error_m":reach,"body_or_sole_proxy_speed_m_s":root_speed,"mixed_support_frames":mixed_support_frames,"candidate_geometry_ok":worst<0.005 and reach<0.005 and mixed_support_frames>0}
			print("TERRAIN_CLIP_METRICS ",JSON.stringify(metrics))
			if not is_finite(worst) or not is_finite(reach) or not is_finite(root_speed) or absf(measured_speed-speed)>0.001:
				push_error("FAIL: terrain clip candidate speed or geometry nonfinite"); quit(1); return
			visual.free()
	print("MOB_STEP_PREVIEW_FRAMES=",frame_index)
	quit(0)
