extends SceneTree
const Visual = preload("res://voxel3d/kabuk_sirti.gd")
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var visual := Visual.new(); root.add_child(visual)
	var camera := Camera3D.new(); root.add_child(camera)
	camera.position=Vector3(2.7,1.6,2.3); camera.look_at(Vector3(0,0.45,0)); camera.projection=Camera3D.PROJECTION_ORTHOGONAL; camera.size=2.5; camera.current=true
	var light := DirectionalLight3D.new(); root.add_child(light); light.rotation_degrees=Vector3(-48,-35,0)
	if visual.model==null: push_error("FAIL: visual not loaded"); quit(1); return
	for name: String in ["idle","walk","trot","charge","graze","threat"]:
		visual.advance(0.4,name,float(Visual.data["clips"][name]["speed"]))
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var center := image.get_pixel(image.get_width()/2,image.get_height()/2)
	var corner := image.get_pixel(5,5)
	if absf(center.r-corner.r)+absf(center.g-corner.g)+absf(center.b-corner.b)<0.02:
		push_error("FAIL: model not visible"); quit(1); return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://voxel-captures"))
	image.save_png("res://voxel-captures/kabuk-sirti.png")
	print("KABUK_RENDER_OK")
	quit()
