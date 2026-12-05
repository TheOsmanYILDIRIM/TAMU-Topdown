extends SceneTree
const Cards=preload("res://voxel3d/foliage_cards.gd")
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
	DirAccess.make_dir_recursive_absolute("res://voxel-captures/bark")
	var model:=Node3D.new()
	stage.add_child(model)
	var trunk:=Cards.trunk(model)
	Cards.instance(model)
	var bark:=trunk.mesh.surface_get_material(0) as ShaderMaterial
	for strength: float in [0.0,1.0]:
		bark.set_shader_parameter("detail_strength",strength)
		var target:=Vector3(0,1.75,0)
		camera.position=target+Vector3(7,4.9,7)
		camera.look_at(target)
		camera.size=4.8
		for i: int in range(10): await RenderingServer.frame_post_draw
		var image:=root.get_texture().get_image()
		if image.save_png("res://voxel-captures/bark/tree_%d.png"%int(strength*100))!=OK:
			quit(1)
			return
		target=Vector3(0,0.75,0)
		camera.position=target+Vector3(7,4.9,7)
		camera.look_at(target)
		camera.size=1.75
		for i: int in range(10): await RenderingServer.frame_post_draw
		image=root.get_texture().get_image()
		if image.save_png("res://voxel-captures/bark/trunk_%d.png"%int(strength*100))!=OK:
			quit(1)
			return
		print("BARK_CAPTURE_OK ",strength)
	stage.free()
	quit(0)
