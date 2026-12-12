extends SceneTree
const Deer = preload("res://voxel3d/woodland_deer.gd")
const Cat = preload("res://voxel3d/iz_avcisi.gd")
const Kabuk = preload("res://voxel3d/kabuk_sirti.gd")
const Step = preload("res://voxel3d/mob_step.gd")
const C = preload("res://voxel3d/mob_config.gd")
const DT := 1.0/30.0
var ground_nodes: Array[MeshInstance3D]=[]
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

func run() -> void:
	var folder := OS.get_environment("RUNNER_TEMP").path_join("mob-step-frames")
	if DirAccess.make_dir_recursive_absolute(folder)!=OK and not DirAccess.dir_exists_absolute(folder): quit(1); return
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
		for mode: int in range(3):
			var slow := mode==0
			var descending := mode==2
			var two := not slow and species!=2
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
					visual=Kabuk.new(); name="Kabuk Sirti"; gait="walk" if slow else "charge"
					speed=C.KABUK_SPEEDS["walk"] if slow else C.KABUK_SPEEDS["charge"]
					front=0.55; rear=0.65
			root.add_child(visual)
			var yaw := PI if descending else 0.0; var basis := Basis(Vector3.UP,yaw)
			var direction := basis*Vector3.BACK
			var base := 0.4 if descending and two else (0.2 if descending else 0.0)
			var changes := PackedVector2Array([Vector2(-0.8 if descending and two else 0.0,-0.2 if descending else 0.2)])
			if two: changes.append(Vector2(0.0 if descending else 0.8,-0.2 if descending else 0.2))
			var profile := Step.AdaptiveGait.new()
			if not profile.prepare(Vector3.ZERO,direction,base,changes,speed,front,rear,not slow): quit(1); return
			var floor_fn := Callable(profile,"floor_at")
			var middle := -0.4 if descending and two else (0.4 if two else 0.0)
			var start := middle-speed*DT*89.0*0.5
			label.text=name+" | "+gait+" | %.2f m/s | "%speed+("down" if descending else "up")+(" 40 cm" if two else " 20 cm")
			for frame: int in range(90):
				var p := start+float(frame)*DT*speed
				var at := direction*p
				at.y=profile.height_at(p)
				visual.position=at
				match species:
					0:
						visual.heading=yaw; visual.rotation.y=yaw
						if frame==0: visual.reset_motion(at,floor_fn)
						visual.advance(at,DT,gait,floor_fn,not (profile.fast and profile.crossing(p)))
					1:
						if frame==0: visual.reset_motion(at,yaw)
						visual.advance(at,yaw,DT,gait,0,floor_fn,not (profile.fast and profile.crossing(p)))
					_:
						visual.rotation.y=yaw
						visual.advance_motion(DT,gait,speed*DT,0.0)
				var focus := Vector3(at.x,0.5,at.z)
				camera.position=focus+Vector3(3.6,1.7,1.6); camera.look_at(focus)
				await process_frame
				await RenderingServer.frame_post_draw
				var img := root.get_texture().get_image()
				if img.is_empty() or img.save_png(folder.path_join("%04d.png"%frame_index))!=OK: quit(1); return
				frame_index+=1
			visual.free()
	print("MOB_STEP_PREVIEW_FRAMES=",frame_index)
	quit(0)
