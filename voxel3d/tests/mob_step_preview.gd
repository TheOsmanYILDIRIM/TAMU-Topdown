extends SceneTree
const Deer = preload("res://voxel3d/woodland_deer.gd")
const Cat = preload("res://voxel3d/iz_avcisi.gd")
func _initialize() -> void: call_deferred("run")

func floor_at(p: Vector3) -> float:
	return 0.2 if p.z>=0.0 else 0.0

func platform(at: Vector3,size: Vector3,color: Color) -> void:
	var box := BoxMesh.new(); box.size=size
	var material := StandardMaterial3D.new(); material.albedo_color=color; material.roughness=1.0
	var mesh := MeshInstance3D.new(); mesh.mesh=box; mesh.material_override=material
	root.add_child(mesh); mesh.position=at

func run() -> void:
	var folder := OS.get_environment("RUNNER_TEMP").path_join("mob-step-frames")
	if DirAccess.make_dir_recursive_absolute(folder)!=OK and not DirAccess.dir_exists_absolute(folder): quit(1); return
	var env := WorldEnvironment.new()
	env.environment=Environment.new(); env.environment.background_mode=Environment.BG_COLOR; env.environment.background_color=Color(0.16,0.19,0.22)
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color=Color(0.9,0.92,1.0); env.environment.ambient_light_energy=0.65
	root.add_child(env)
	platform(Vector3(0,-0.15,-1.5),Vector3(2.6,0.3,3.0),Color(0.23,0.29,0.19))
	platform(Vector3(0,-0.05,1.5),Vector3(2.6,0.5,3.0),Color(0.37,0.41,0.25))
	var camera := Camera3D.new(); root.add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL; camera.size=2.7; camera.current=true
	camera.position=Vector3(3.6,2.1,1.6); camera.look_at(Vector3(0,0.52,0))
	var light := DirectionalLight3D.new(); root.add_child(light)
	light.rotation_degrees=Vector3(-55,-35,0); light.shadow_enabled=true
	var deer := Deer.new(); var cat := Cat.new(); root.add_child(deer); root.add_child(cat)
	var label := Label.new(); root.add_child(label); label.position=Vector2(15,12); label.add_theme_font_size_override("font_size",18)
	var frame_index := 0
	for species: int in range(2):
		deer.visible=species==0; cat.visible=species==1
		for descending: bool in [false,true]:
			label.text=("Woodland Deer" if species==0 else "Iz Avcisi")+"  |  20 cm ledge  |  "+("down" if descending else "up")+"  |  candidate"
			var yaw := PI if descending else 0.0; var basis := Basis(Vector3.UP,yaw)
			for frame: int in range(150):
				var at := basis*Vector3(0,0,-0.65+float(frame)/149.0*1.3)
				at.y=floor_at(at)
				if species==0:
					deer.position=at; deer.ledge_pose(at,Vector3.ZERO,yaw,Callable(self,"floor_at"))
				else:
					cat.position=at; cat.ledge_pose(at,Vector3.ZERO,yaw,Callable(self,"floor_at"))
				await process_frame
				await RenderingServer.frame_post_draw
				var img := root.get_texture().get_image()
				if img.is_empty() or img.save_png(folder.path_join("%04d.png"%frame_index))!=OK: quit(1); return
				frame_index+=1
	print("MOB_STEP_PREVIEW_FRAMES=",frame_index)
	quit(0)
