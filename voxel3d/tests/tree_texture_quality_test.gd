extends SceneTree
const H = preload("res://voxel3d/hybrid_oak.gd")
const T = preload("res://voxel3d/voxel_trees.gd")
var failures := 0
func check(ok: bool,label: String) -> void:
	if ok: print("PASS: ",label)
	else:
		failures+=1
		push_error("FAIL: "+label)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	H.init_materials()
	for species: String in ["willow","birch"]:
		var expected := Vector2i(1024,1536) if species=="willow" else Vector2i(1199,1312)
		var rg := Image.load_from_file("res://voxel3d/data/"+species+"_RG.png")
		var leaf := Image.load_from_file("res://voxel3d/data/"+species+"_leaf.png")
		var bark := Image.load_from_file("res://voxel3d/data/"+species+"_bark.png")
		var mat: StandardMaterial3D = H.species_materials[species]["leaf"]
		var bark_mat: StandardMaterial3D = H.species_materials[species]["bark"]
		check(rg.get_size()==expected and leaf.get_size()==expected and Vector2i(mat.albedo_texture.get_size())==expected,species+" native RG and leaf resolution preserved through Godot import")
		check(bark.get_size()==Vector2i(1254,1254) and Vector2i(bark_mat.albedo_texture.get_size())==Vector2i(1254,1254),species+" native bark resolution preserved through Godot import")
		rg.convert(Image.FORMAT_RGBA8)
		leaf.convert(Image.FORMAT_RGBA8)
		var ra := rg.get_data()
		var la := leaf.get_data()
		var exact := ra.size()==la.size()
		var visible := 0
		if exact:
			for i: int in range(3,ra.size(),4):
				if ra[i]!=la[i]:
					exact=false
					break
				if la[i]>127: visible+=1
		check(exact and visible>1000,species+" source alpha preserved pixel-for-pixel")
	for family: String in T.BAKE_FAMILIES:
		var refreshed := family.begins_with("willow_") or family.begins_with("birch_")
		var old_size := 256 if family in H.AGE_VARIANTS else 512
		var color_size := (1024 if family.ends_with("_age2") or family.ends_with("_age3") else 512) if refreshed else old_size
		check(T.bake_size(family,"color")==color_size and T.bake_size(family,"shadow")==old_size,family+" correct separate color and shadow budget")
	print("TAMU_TREE_TEXTURE_FAILURES=",failures)
	quit(1 if failures else 0)
