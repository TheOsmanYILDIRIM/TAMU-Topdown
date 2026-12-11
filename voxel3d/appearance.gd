extends RefCounted
const Data = preload("res://voxel3d/appearance_data.gd")
const HAIR := ["Kel","Yana ayrılmış","Kısa ve düzenli","Geri taranmış","Dağınık perçem","Ortadan ayrılmış","Topuzlu uzun saç"]
const BEARD := ["Sakalsız","Klasik bıyık","Geniş bıyık","Çene sakalı","Keçi sakalı + bıyık","Çene hattı sakalı","Kısa tam sakal","Uzun sivri sakal","Geniş gür sakal"]
const COLORS := ["#664c36","#342c28","#987044","#b68e53","#8b4933","#a3a09a","#ded3bc","#4f4a42"]
const COLOR_NAMES := ["Kahverengi","Siyah","Kumral","Sarı","Kızıl","Gri","Beyaz","Koyu kül"]
static var meshes: Dictionary = {}
static var materials: Dictionary = {}

static func defaults() -> Dictionary:
	return {"hair":1,"beard":0,"hair_color":0,"beard_color":0}

static func valid(value: Variant) -> bool:
	if not value is Dictionary: return false
	for key: String in ["hair","beard","hair_color","beard_color"]:
		var v: Variant = value.get(key)
		if not (v is int or v is float) or not is_finite(float(v)): return false
		var limit := HAIR.size() if key=="hair" else (BEARD.size() if key=="beard" else COLORS.size())
		if float(v)<0 or float(v)>=limit or float(v)!=floorf(float(v)): return false
	return true

static func canonical(value: Dictionary) -> Dictionary:
	return {"hair":int(value.hair),"beard":int(value.beard),"hair_color":int(value.hair_color),"beard_color":int(value.beard_color)}

static func source_mesh(id: String) -> ArrayMesh:
	if meshes.has(id): return meshes[id] as ArrayMesh
	if not Data.MODELS.has(id): return null
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for q: Array in Data.MODELS[id]["quads"]:
		var offset := vertices.size()
		var normal := Vector3(q[0],q[1],q[2])
		for i: int in range(4):
			var k := 3+i*3
			vertices.append((Vector3(q[k],q[k+1],q[k+2])-Vector3(0.5,0,0))*0.05-Vector3(0,1.15,0))
			normals.append(normal)
		indices.append_array(PackedInt32Array([offset,offset+2,offset+1,offset,offset+3,offset+2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	meshes[id]=mesh
	return mesh

static func material(index: int) -> StandardMaterial3D:
	if materials.has(index): return materials[index] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color=Color(COLORS[index])
	mat.roughness=1.0
	materials[index]=mat
	return mat

static func equip(rig: Skeleton3D, slot: String, id: String, color_index: int) -> void:
	var socket := rig.get_node_or_null(slot) as BoneAttachment3D
	if socket == null:
		socket=BoneAttachment3D.new()
		socket.name=slot
		socket.bone_name="head"
		rig.add_child(socket)
		var node := MeshInstance3D.new()
		node.name="Visual"
		socket.add_child(node)
	var visual := socket.get_node("Visual") as MeshInstance3D
	visual.mesh=source_mesh(id)
	visual.material_override=material(color_index)
	socket.visible=visual.mesh!=null

static func apply(rig: Skeleton3D, value: Dictionary) -> void:
	assert(valid(value))
	equip(rig,"HairSocket","h%02d"%int(value.hair),int(value.hair_color))
	equip(rig,"BeardSocket","b%02d"%int(value.beard),int(value.beard_color))
