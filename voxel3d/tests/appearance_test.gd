extends SceneTree
const Appearance = preload("res://voxel3d/appearance.gd")
const Character = preload("res://voxel3d/character.gd")
const Screen = preload("res://voxel3d/character_customization.gd")
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	if ok: print("PASS: ",label)
	else:
		failures+=1
		push_error("FAIL: "+label)
func run() -> void:
	var actor := Character.new()
	root.add_child(actor)
	var detail := Appearance.Detail.texture()
	var pixels := detail.get_image()
	check(pixels.get_size()==Vector2i(64,64) and pixels.get_format()==Image.FORMAT_R8 and pixels.has_mipmaps() and pixels.get_data().size()==5461,"one 64px R8 detail with full mip chain")
	var bytes := Marshalls.base64_to_raw(Appearance.Detail.PNG_BASE64)
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	check(hash.finish().hex_encode()==Appearance.Detail.PNG_SHA256,"approved exact PNG bytes")
	for i: int in range(Appearance.COLORS.size()):
		var mat := Appearance.material(i)
		check(mat==Appearance.material(i) and mat.get_shader_parameter("detail_map")==detail and is_equal_approx(float(mat.get_shader_parameter("detail_strength")),0.7),"shared 70 percent detail and cached palette "+str(i))
	for id: String in Appearance.Data.MODELS:
		var mesh := Appearance.source_mesh(id)
		check(mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()==int(Appearance.Data.MODELS[id]["tri"])*3,id+" exact triangle count")
		check(mesh==Appearance.source_mesh(id),id+" cached mesh")
		var arrays := mesh.surface_get_arrays(0)
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var valid_uv: bool = uv.size()==arrays[Mesh.ARRAY_VERTEX].size()
		for p: Vector2 in uv: valid_uv=valid_uv and p.is_finite()
		check(valid_uv,id+" finite continuous detail UV")
	var value := Appearance.defaults()
	value.beard=8
	Appearance.apply(actor.rig,value)
	var hair := actor.rig.get_node("HairSocket") as BoneAttachment3D
	var beard := actor.rig.get_node("BeardSocket") as BoneAttachment3D
	actor.rig.set_bone_pose_rotation(2,Quaternion(Vector3.UP,0.5))
	actor.rig.force_update_all_bone_transforms()
	await process_frame
	check(hair.bone_name=="head" and beard.bone_name=="head" and hair.transform.is_equal_approx(actor.rig.get_bone_global_pose(2)) and beard.transform.is_equal_approx(hair.transform),"both accessories follow animated head")
	value.hair=0
	value.beard=0
	Appearance.apply(actor.rig,value)
	check(not hair.visible and not beard.visible and actor.rig.get_child_count()==3,"bald/clean shaven hide existing sockets")
	check(not Appearance.valid({"hair":99,"beard":0,"hair_color":0,"beard_color":0}) and not Appearance.valid({"hair":1.5,"beard":0,"hair_color":0,"beard_color":0}),"invalid appearance rejected")
	var ui := Screen.new()
	ui.setup(Appearance.defaults())
	root.add_child(ui)
	ui.cycle("hair",1,Appearance.HAIR.size())
	ui.cycle("beard",2,Appearance.BEARD.size())
	ui.draft.beard_color=4
	ui.refresh_preview()
	check(ui.draft.hair==2 and ui.draft.beard==2 and Appearance.valid(ui.draft),"live preview choices")
	check(ui.avatar.rig.get_node("BeardSocket").visible,"actual preview accessory")
	if DisplayServer.get_name()!="headless":
		await process_frame
		await RenderingServer.frame_post_draw
		await process_frame
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://voxel-captures"))
		check(root.get_texture().get_image().save_png("res://voxel-captures/character-customization.png")==OK,"real customization screen capture")
	ui.free()
	actor.free()
	print("APPEARANCE_FAILURES=",failures)
	quit(1 if failures else 0)
