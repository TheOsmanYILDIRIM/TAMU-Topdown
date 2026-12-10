extends RefCounted
## A01/A02 active hybrid trees: authored 5cm wood and two crossed cards per cluster.
const VARIANTS := ["oak_hybrid_06","oak_hybrid_07","oak_hybrid_08","oak_hybrid_09","oak_hybrid_10","pine_hybrid_01","pine_hybrid_02","pine_hybrid_03","pine_hybrid_04","pine_hybrid_05"]
const OAK_VARIANTS := ["oak_hybrid_06","oak_hybrid_07","oak_hybrid_08","oak_hybrid_09","oak_hybrid_10"]
const PINE_VARIANTS := ["pine_hybrid_01","pine_hybrid_02","pine_hybrid_03","pine_hybrid_04","pine_hybrid_05"]
const UNIT := 0.05
const FACE_DIRS := [Vector3i(1,0,0),Vector3i(-1,0,0),Vector3i(0,1,0),Vector3i(0,-1,0),Vector3i(0,0,1),Vector3i(0,0,-1)]
const FACE_POINTS := [
	[Vector3(1,0,0),Vector3(1,1,0),Vector3(1,1,1),Vector3(1,0,1)],
	[Vector3(0,1,0),Vector3(0,0,0),Vector3(0,0,1),Vector3(0,1,1)],
	[Vector3(1,1,0),Vector3(0,1,0),Vector3(0,1,1),Vector3(1,1,1)],
	[Vector3(0,0,0),Vector3(1,0,0),Vector3(1,0,1),Vector3(0,0,1)],
	[Vector3(0,0,1),Vector3(1,0,1),Vector3(1,1,1),Vector3(0,1,1)],
	[Vector3(0,1,0),Vector3(1,1,0),Vector3(1,0,0),Vector3(0,0,0)]
]
static var cache: Dictionary = {}
static var bark_material: StandardMaterial3D
static var leaf_material: StandardMaterial3D
static var pine_leaf_material: StandardMaterial3D

static func variant(cell: Vector2i, family: String = "oak") -> String:
	if family == "pine": return PINE_VARIANTS[posmod(cell.x*31+cell.y*47, PINE_VARIANTS.size())]
	if cell == Vector2i(2,0): return OAK_VARIANTS[0]
	return OAK_VARIANTS[posmod(cell.x*31+cell.y*47,OAK_VARIANTS.size())]

static func read_source(family: String) -> Dictionary:
	assert(family in VARIANTS)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://voxel3d/data/"+family+".json"))
	assert(data is Dictionary and is_equal_approx(float(data["voxel_size_m"]), UNIT) and data["up_axis"] == "Z")
	return data

static func v3(a: Array) -> Vector3:
	return Vector3(float(a[0]),float(a[1]),float(a[2]))

# Preserve the original right-handed Z-up -> Godot Y-up transform, including the ground pivot.
static func godot_axis(p: Vector3) -> Vector3:
	return Vector3(p.x,p.z,-p.y)

static func init_materials() -> void:
	if bark_material != null: return
	bark_material = StandardMaterial3D.new()
	bark_material.albedo_texture = preload("res://voxel3d/data/hybrid_oak_bark.png")
	bark_material.roughness = 1.0
	bark_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	bark_material.texture_repeat = true
	leaf_material = StandardMaterial3D.new()
	leaf_material.albedo_texture = preload("res://voxel3d/data/hybrid_oak_leaf.png")
	leaf_material.roughness = 1.0
	leaf_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	leaf_material.texture_repeat = false
	leaf_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	leaf_material.alpha_scissor_threshold = 0.5
	leaf_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	pine_leaf_material = leaf_material.duplicate() as StandardMaterial3D
	pine_leaf_material.albedo_texture = preload("res://voxel3d/data/hybrid_pine_leaf.png")

static func add_quad(tool: SurfaceTool, points: Array[Vector3], normal: Vector3, uv: Array[Vector2]) -> void:
	# Godot uses clockwise front-face winding (glTF uses counterclockwise).
	for j: int in [0,2,1,0,3,2]:
		tool.set_normal(godot_axis(normal))
		tool.set_uv(uv[j])
		tool.add_vertex(godot_axis(points[j]))

static func source(family: String) -> Dictionary:
	if cache.has(family): return cache[family]
	init_materials()
	var data := read_source(family)
	var cells: Dictionary = {}
	for row: Array in data["wood_voxels"]:
		cells[Vector3i(int(row[0]),int(row[1]),int(row[2]))] = true
	var wood_tool := SurfaceTool.new()
	wood_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	wood_tool.set_material(bark_material)
	for key: Variant in cells:
		var cell: Vector3i = key
		for i: int in range(FACE_DIRS.size()):
			var n: Vector3i = FACE_DIRS[i]
			if cells.has(cell+n): continue
			var points: Array[Vector3] = []
			var uv: Array[Vector2] = []
			for offset: Vector3 in FACE_POINTS[i]:
				var p := Vector3(cell)+offset
				points.append(p*UNIT)
				uv.append(Vector2((p.y if n.x != 0 else p.x)/8.0, -(p.z if n.z == 0 else p.y)/12.0))
			add_quad(wood_tool,points,Vector3(n),uv)
	wood_tool.index()
	var wood := wood_tool.commit()
	var leaf_tool := SurfaceTool.new()
	leaf_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	leaf_tool.set_material(pine_leaf_material if family in PINE_VARIANTS else leaf_material)
	for cluster: Dictionary in data["leaf_clusters"]:
		var anchor := v3(cluster["anchor_m"])
		var axis := v3(cluster["axis"]).normalized()
		var basis := axis.cross(Vector3(0,1,0)).normalized()
		var other := axis.cross(basis)
		var w := float(cluster["width_m"])
		var h := float(cluster["height_m"])
		assert(int(cluster["planes"]) == 2)
		for k: int in range(2):
			var t := float(cluster["rotation_rad"]) + k*PI/2.0
			var u := basis*cos(t)+other*sin(t)
			var points: Array[Vector3] = [anchor-u*w*0.5, anchor+u*w*0.5, anchor+u*w*0.5+axis*h, anchor-u*w*0.5+axis*h]
			var uv: Array[Vector2] = [Vector2(0,1),Vector2(1,1),Vector2(1,0),Vector2(0,0)]
			add_quad(leaf_tool, points, u.cross(axis), uv)
	leaf_tool.index()
	var foliage := leaf_tool.commit()
	var full := ArrayMesh.new()
	for part: ArrayMesh in [wood, foliage]:
		full.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,part.surface_get_arrays(0))
		full.surface_set_material(full.get_surface_count()-1,part.surface_get_material(0))
	cache[family] = {"wood":wood,"foliage":foliage,"full":full}
	return cache[family]
