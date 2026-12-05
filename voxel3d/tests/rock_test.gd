extends SceneTree
const Models=preload("res://voxel3d/models.gd")
const Rocks=preload("res://voxel3d/rock_models.gd")
var failures:=0
func check(ok:bool,msg:String)->void:
	if ok: print("PASS: ",msg)
	else:
		failures+=1
		push_error("FAIL: "+msg)
func _initialize()->void:
	call_deferred("run")
func run()->void:
	var expected: Dictionary={"rock":32,"rock_moss":88,"rock_large":96}
	for kind: String in expected:
		var mesh:=Models.get_mesh(kind)
		var arrays:=mesh.surface_get_arrays(0)
		var idx:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
		var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
		var valid:=true
		for i:int in range(0,idx.size(),3):
			var a:=idx[i];var b:=idx[i+1];var c:=idx[i+2]
			var n:Vector3=(verts[c]-verts[a]).cross(verts[b]-verts[a])
			if n.length_squared()<0.0000000001 or n.normalized().dot(normals[a])<0.99:valid=false
		check(idx.size()/3==expected[kind] and idx.size()/3<100,kind+" triangle count "+str(idx.size()/3))
		check(mesh.get_surface_count()==1 and mesh.surface_get_material(0)==Rocks.shared_material(),kind+" shared single material")
		check(absf(mesh.get_aabb().position.y)<0.00001 and mesh.get_aabb().size.y>0.2,kind+" ground contact")
		check(valid and uv.size()==verts.size(),kind+" valid faces and UVs")
		check(is_same(mesh,Models.get_mesh(kind)),kind+" cached")
	var tex:Texture2D=load("res://voxel3d/rock_detail.png")
	var img:=tex.get_image()
	check(img.get_size()==Vector2i(128,128) and img.get_format()==Image.FORMAT_L8,"grayscale L8 128 square")
	check(img.has_mipmaps(),"mipmaps")
	var tones:Dictionary={}
	for y:int in range(128):
		for x:int in range(128): tones[img.get_pixel(x,y).r8]=true
	check(tones.size()==7,"seven gray tones")
	print("ROCK_TEST_FAILURES=",failures)
	quit(1 if failures else 0)
