extends SceneTree
const Models=preload("res://voxel3d/models.gd")
func _initialize()->void:
	call_deferred("capture")
func capture()->void:
	var stage:=Node3D.new()
	root.add_child(stage)
	var env:=WorldEnvironment.new()
	env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_COLOR
	env.environment.background_color=Color("#39453f")
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color("#e0dfca")
	env.environment.ambient_light_energy=0.48
	stage.add_child(env)
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-54,-40,0)
	sun.light_energy=0.68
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
	mat.albedo_color=Color("#66704d")
	mat.roughness=1.0
	floor_node.material_override=mat
	stage.add_child(floor_node)
	DirAccess.make_dir_recursive_absolute("res://voxel-captures/gallery")
	for kind: String in ["pine","oak","autumn","rock","rock_moss","berry","grass","flowers","mushrooms","chest","bench","portal","enemy"]:
		var model:=Node3D.new()
		stage.add_child(model)
		var bounds:=AABB()
		if kind in ["pine","oak","autumn"]:
			bounds=Models.instance(model,kind+"_trunk").get_aabb()
			bounds=bounds.merge(Models.instance(model,kind+"_canopy").get_aabb())
		else: bounds=Models.instance(model,kind).get_aabb()
		var target:=bounds.get_center()
		camera.position=target+Vector3(5,4.5,5)
		camera.look_at(target)
		camera.size=maxf(0.46,maxf(bounds.size.y,bounds.size.x)*1.65)
		for i: int in range(5): await RenderingServer.frame_post_draw
		var img:=root.get_texture().get_image()
		if img.save_png("res://voxel-captures/gallery/"+kind+".png")!=OK:
			push_error("GALLERY FAILED "+kind)
			quit(1)
			return
		model.free()
		print("GALLERY_OK ",kind)
	stage.free()
	quit(0)
