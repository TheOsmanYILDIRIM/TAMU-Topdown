extends SceneTree
const Cards=preload("res://voxel3d/foliage_cards.gd")
var fails:=0
func check(ok:bool,label:String)->void:
	if ok: print("PASS: ",label)
	else:
		fails+=1
		push_error("FAIL: "+label)
func _initialize()->void:
	call_deferred("run")
func run()->void:
	for mesh:ArrayMesh in [Cards.crown_mesh(),Cards.pine_crown_mesh()]:
		var bounds:=mesh.get_aabb()
		check(bounds.size.x>1.8 and bounds.size.z>1.8 and bounds.size.y>1.0,"crown occupies substantial X Y Z volume")
		var v:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var normal:=(v[1]-v[0]).cross(v[2]-v[0]).normalized()
		var plane:=Plane(normal,v[0])
		var distance:=0.0
		for p:Vector3 in v: distance=maxf(distance,absf(plane.distance_to(p)))
		check(distance>0.8,"not coplanar geometry")
		var mat:=mesh.surface_get_material(0) as StandardMaterial3D
		check(mat.billboard_mode==BaseMaterial3D.BILLBOARD_DISABLED,"billboard disabled")
		check(mat.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR,"alpha-cutout material")
		print("CROWN_TRIANGLES=",v.size()/3," AABB=",bounds)
	# Verify the tip cards have real sloped surfaces, not vertical billboards.
	var pine_vertices:PackedVector3Array=Cards.pine_crown_mesh().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for i:int in range(pine_vertices.size()-18,pine_vertices.size(),6):
		var n:Vector3=(pine_vertices[i+1]-pine_vertices[i]).cross(pine_vertices[i+2]-pine_vertices[i]).normalized()
		check(absf(n.y)>0.25 and absf(n.y)<0.85,"pine tip card is oblique")
	var oak_normals:PackedVector3Array=Cards.crown_mesh().surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	check(oak_normals[0].distance_to(oak_normals[oak_normals.size()-1])>0.1,"oak canopy volume normals vary")
	var oak_triangles:int=(Cards.crown_mesh().surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()+Cards.trunk_mesh().surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size())/3
	check(oak_triangles==97 and oak_triangles<100,"oak total geometry stays below 100 triangles")
	var trunk_vertices:PackedVector3Array=Cards.trunk_mesh().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var foot:=AABB(Vector3.ZERO,Vector3.ZERO)
	var foot_count:=0
	var min_y:=INF
	for v:Vector3 in trunk_vertices:
		min_y=minf(min_y,v.y)
		if absf(v.y)<0.0001:
			foot=foot.expand(v)
			foot_count+=1
	check(foot_count>=4 and is_zero_approx(min_y),"flat ground contact, no below-ground protrusion")
	check(is_equal_approx(foot.size.x,0.25) and is_equal_approx(foot.size.z,0.25),"compact 25cm square voxel foot")
	print("OAK_TOTAL_TRIANGLES=",oak_triangles)
	print("OAK_TRUNK_TRIANGLES=",Cards.trunk_mesh().surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()/3)
	print("PINE_TRUNK_TRIANGLES=",Cards.pine_trunk_mesh().surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()/3)
	quit(1 if fails else 0)
