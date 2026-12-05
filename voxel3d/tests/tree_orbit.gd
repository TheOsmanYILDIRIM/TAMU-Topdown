extends SceneTree
const Cards=preload("res://voxel3d/foliage_cards.gd")
func _initialize()->void:
	call_deferred("capture")
func capture()->void:
	root.size=Vector2i(480,480)
	var stage:=Node3D.new()
	root.add_child(stage)
	var env:=WorldEnvironment.new()
	env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_COLOR
	env.environment.background_color=Color("#414a40")
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color("#e0dfca")
	env.environment.ambient_light_energy=0.55
	stage.add_child(env)
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-54,-40,0)
	sun.light_energy=0.72
	sun.light_color=Color("#fff0d5")
	sun.shadow_enabled=true
	stage.add_child(sun)
	var camera:=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	stage.add_child(camera)
	camera.current=true
	var floor_node:=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	plane.size=Vector2(30,30)
	floor_node.mesh=plane
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("#646d4e")
	mat.roughness=1.0
	floor_node.material_override=mat
	stage.add_child(floor_node)
	var out:="res://voxel-captures/orbit"
	DirAccess.make_dir_recursive_absolute(out)
	for species:String in ["oak","pine"]:
		var model:=Node3D.new()
		stage.add_child(model)
		if species=="oak":
			Cards.trunk(model)
			Cards.instance(model)
		else:
			Cards.pine_trunk(model)
			Cards.pine_crown(model)
		var target:=Vector3(0,1.7 if species=="oak" else 2.0,0)
		camera.size=4.8 if species=="oak" else 5.2
		for i:int in range(48):
			var angle:=TAU*float(i)/48.0+PI*0.25
			# Rotate the camera only. Foliage and lighting stay in world space.
			camera.position=target+Vector3(cos(angle)*8.0,4.9+1.1*cos(angle*2.0),sin(angle)*8.0)
			camera.look_at(target)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var im:=root.get_texture().get_image()
			if im.save_png(out+"/%s_%03d.png"%[species,i])!=OK:
				quit(1)
				return
		print("ORBIT_OK ",species," 48 frames")
		model.free()
	stage.free()
	quit(0)
