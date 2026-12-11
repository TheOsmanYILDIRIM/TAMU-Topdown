extends SceneTree
# Render the real native V16.1 rig at fixed 60 Hz, no external animation assets.
const Character = preload("res://voxel3d/character.gd")
const Appearance = preload("res://voxel3d/appearance.gd")
var actors: Array[Character] = []
var cameras: Array[Camera3D] = []
var poses: Array[Vector3] = []
var caption: Label
var frame_dir := ""
func _initialize() -> void:
	call_deferred("run")

func floor_at(_p: Vector3) -> float:
	return 0.0

func make_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color=color
	m.roughness=1.0
	return m

func make_view(parent: Control, title: String, camera_size: float, direction: Vector3) -> void:
	var col := VBoxContainer.new()
	col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation",4)
	parent.add_child(col)
	var label := Label.new()
	label.text=title
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",18)
	col.add_child(label)
	var container := SubViewportContainer.new()
	container.stretch=true
	container.size_flags_vertical=Control.SIZE_EXPAND_FILL
	container.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	col.add_child(container)
	var viewport := SubViewport.new()
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)
	var stage := Node3D.new()
	viewport.add_child(stage)
	var env := WorldEnvironment.new()
	env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_COLOR
	env.environment.background_color=Color("#36463c")
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color("#e7dfc9")
	env.environment.ambient_light_energy=0.68
	stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-48,-40,0)
	sun.light_color=Color("#fff0d5")
	sun.light_energy=1.0
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=18.0
	stage.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size=Vector2(44,44)
	ground.mesh=plane
	ground.material_override=make_material(Color("#7c885f"))
	stage.add_child(ground)
	# 0.5 m reference grid is static and shows genuine root travel and foot lock.
	var grid := ImmediateMesh.new()
	var mat := make_material(Color("#58644a"))
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	grid.surface_begin(Mesh.PRIMITIVE_LINES,mat)
	for n: int in range(-40,41):
		var p := float(n)*0.5
		grid.surface_add_vertex(Vector3(p,0.001,-20))
		grid.surface_add_vertex(Vector3(p,0.001,20))
		grid.surface_add_vertex(Vector3(-20,0.001,p))
		grid.surface_add_vertex(Vector3(20,0.001,p))
	grid.surface_end()
	var grid_node := MeshInstance3D.new()
	grid_node.mesh=grid
	stage.add_child(grid_node)
	var actor := Character.new()
	stage.add_child(actor)
	Appearance.apply(actor.rig,Appearance.defaults())
	actor.reset_motion(Vector3.ZERO,floor_at)
	actors.append(actor)
	poses.append(Vector3.ZERO)
	var cam := Camera3D.new()
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=camera_size
	stage.add_child(cam)
	cam.position=direction.normalized()*8.0+Vector3(0,0.8,0)
	cam.look_at(Vector3(0,0.8,0),Vector3.UP)
	cam.current=true
	cameras.append(cam)

func run() -> void:
	frame_dir=OS.get_environment("RUNNER_TEMP").path_join("v161-frames")
	if DirAccess.make_dir_recursive_absolute(frame_dir)!=OK:
		push_error("V16.1 preview frame directory could not be created")
		quit(1)
		return
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(panel)
	var style := StyleBoxFlat.new()
	style.bg_color=Color("#1b2721")
	panel.add_theme_stylebox_override("panel",style)
	var main := VBoxContainer.new()
	main.add_theme_constant_override("separation",6)
	panel.add_child(main)
	caption=Label.new()
	caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size",22)
	main.add_child(caption)
	var row := HBoxContainer.new()
	row.size_flags_vertical=Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation",4)
	main.add_child(row)
	make_view(row,"FRONT / LEG CLEARANCE",2.3,Vector3(0,0.12,-1))
	make_view(row,"ISOMETRIC / CLOSE",2.5,Vector3(1,0.85,1))
	make_view(row,"GAME CAMERA SCALE",9.5,Vector3(1,1.02,1))
	await process_frame
	await RenderingServer.frame_post_draw
	const FPS := 60
	const DT := 1.0/60.0
	for frame: int in range(1080):
		var sec := float(frame)/FPS
		var velocity := Vector3.ZERO
		var name := "IDLE"
		var look_yaw := NAN
		if sec>=0.6 and sec<2.0:
			velocity.z=0.65
			name="WALK"
		elif sec>=2.0 and sec<3.3:
			velocity.z=1.4
			name="BRISK WALK"
		elif sec>=3.3 and sec<4.3:
			velocity.z=2.475
			name="JOG"
		elif sec>=4.3 and sec<5.6:
			velocity.z=4.5
			name="RUN"
		elif sec>=5.6 and sec<6.15:
			velocity.x=4.5
			name="90 DEG TURN"
		elif sec>=6.15 and sec<7.2:
			name="STOP"
		elif sec>=7.2 and sec<9.4:
			look_yaw=PI
			name="TURN IN PLACE"
		elif sec>=9.4 and sec<10.5:
			look_yaw=PI
			velocity.z=1.4
			name="BACKWARD"
		elif sec>=10.5 and sec<11.6:
			look_yaw=PI
			velocity.x=2.475
			name="STRAFE"
		elif sec>=11.6 and sec<12.8:
			look_yaw=PI
			velocity=Vector3(-1,0,-1).normalized()*2.475
			name="DIAGONAL"
		elif sec>=12.8 and sec<13.7:
			look_yaw=PI
			velocity.x=-4.5
			name="FAST STRAFE"
		elif sec>=13.7 and sec<14.6:
			look_yaw=PI
			name="SETTLE"
		elif sec>=14.6 and sec<16.0:
			look_yaw=PI
			velocity.x=0.65
			name="SLOW SIDE STEP"
		elif sec>=16.0 and sec<17.3:
			look_yaw=PI
			velocity.x=-1.4
			name="SIDE STEP REVERSE"
		elif sec>=17.3:
			look_yaw=PI
			name="SETTLE"
		for i: int in range(actors.size()):
			var actor := actors[i]
			poses[i]+=velocity*DT
			var offset := cameras[i].position-actor.position
			actor.position=poses[i]
			actor.advance(poses[i],DT,floor_at,look_yaw)
			cameras[i].position=actor.position+offset
		var a := actors[0]
		caption.text="TAMU V16.1   %s   %.3f m/s   %s%s"%[name,velocity.length(),"L" if a.is_planted(0) else "–","R" if a.is_planted(1) else "–"]
		await process_frame
		await RenderingServer.frame_post_draw
		var file := frame_dir.path_join("%04d.png"%frame)
		if root.get_texture().get_image().save_png(file)!=OK:
			push_error("V16.1 preview frame write failed")
			quit(1)
			return
	print("V16.1_PREVIEW_FRAMES=1080")
	quit(0)
