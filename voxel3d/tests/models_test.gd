extends SceneTree
const Models=preload("res://voxel3d/models.gd")
var failed:=0
func check(ok:bool,msg:String)->void:
	if not ok:
		failed+=1
		push_error("FAIL: "+msg)
	else: print("PASS: ",msg)
func _initialize()->void:
	call_deferred("run")
func run()->void:
	for kind:String in ["pine_trunk","pine_canopy","oak_trunk","oak_canopy","autumn_trunk","autumn_canopy","rock","rock_moss","berry","grass","flowers","mushrooms","chest","bench","portal","enemy"]:
		var mesh:=Models.get_mesh(kind)
		var arrays:=mesh.surface_get_arrays(0)
		var count:int=arrays[Mesh.ARRAY_INDEX].size()/3
		print("MODEL ",kind," ",count," triangles, ",mesh.get_aabb().size)
		check(count>0 and count<=1600 and mesh.get_surface_count()==1,"mesh budget "+kind)
		check(is_same(mesh,Models.get_mesh(kind)),"cached "+kind)
	var single:=Models.new()
	single.box(Vector3i.ZERO,Vector3i(9,9,9),Color.WHITE)
	check(single.bake().surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()==36,"10x10x10 solid voxels greedy merge to 12 triangles")
	print("MODEL_TEST_FAILURES=",failed)
	quit(1 if failed else 0)
