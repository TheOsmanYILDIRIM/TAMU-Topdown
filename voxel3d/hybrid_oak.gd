extends RefCounted
## A01/A02 active hybrid trees: authored 5cm wood and two crossed cards per cluster.
const VARIANTS := ["oak_hybrid_06","oak_hybrid_07","oak_hybrid_08","oak_hybrid_09","oak_hybrid_10","pine_hybrid_01","pine_hybrid_02","pine_hybrid_03","pine_hybrid_04","pine_hybrid_05"]
const OAK_VARIANTS := ["oak_hybrid_06","oak_hybrid_07","oak_hybrid_08","oak_hybrid_09","oak_hybrid_10"]
const PINE_VARIANTS := ["pine_hybrid_01","pine_hybrid_02","pine_hybrid_03","pine_hybrid_04","pine_hybrid_05"]
const AGE_VARIANTS := ["willow_01_age0","willow_01_age1","willow_01_age2","willow_01_age3","willow_02_age0","willow_02_age1","willow_02_age2","willow_02_age3","willow_03_age0","willow_03_age1","willow_03_age2","willow_03_age3","willow_04_age0","willow_04_age1","willow_04_age2","willow_04_age3","willow_05_age0","willow_05_age1","willow_05_age2","willow_05_age3","birch_01_age0","birch_01_age1","birch_01_age2","birch_01_age3","birch_02_age0","birch_02_age1","birch_02_age2","birch_02_age3","birch_03_age0","birch_03_age1","birch_03_age2","birch_03_age3","birch_04_age0","birch_04_age1","birch_04_age2","birch_04_age3","birch_05_age0","birch_05_age1","birch_05_age2","birch_05_age3","oak_01_age0","oak_01_age1","oak_01_age3","oak_02_age0","oak_02_age1","oak_02_age3","oak_03_age0","oak_03_age1","oak_03_age3","oak_04_age0","oak_04_age1","oak_04_age3","oak_05_age0","oak_05_age1","oak_05_age3","pine_01_age0","pine_01_age1","pine_01_age3","pine_02_age0","pine_02_age1","pine_02_age3","pine_03_age0","pine_03_age1","pine_03_age3","pine_04_age0","pine_04_age1","pine_04_age3","pine_05_age0","pine_05_age1","pine_05_age3"]
const ALL_VARIANTS := ["oak_hybrid_06","oak_hybrid_07","oak_hybrid_08","oak_hybrid_09","oak_hybrid_10","pine_hybrid_01","pine_hybrid_02","pine_hybrid_03","pine_hybrid_04","pine_hybrid_05","willow_01_age0","willow_01_age1","willow_01_age2","willow_01_age3","willow_02_age0","willow_02_age1","willow_02_age2","willow_02_age3","willow_03_age0","willow_03_age1","willow_03_age2","willow_03_age3","willow_04_age0","willow_04_age1","willow_04_age2","willow_04_age3","willow_05_age0","willow_05_age1","willow_05_age2","willow_05_age3","birch_01_age0","birch_01_age1","birch_01_age2","birch_01_age3","birch_02_age0","birch_02_age1","birch_02_age2","birch_02_age3","birch_03_age0","birch_03_age1","birch_03_age2","birch_03_age3","birch_04_age0","birch_04_age1","birch_04_age2","birch_04_age3","birch_05_age0","birch_05_age1","birch_05_age2","birch_05_age3","oak_01_age0","oak_01_age1","oak_01_age3","oak_02_age0","oak_02_age1","oak_02_age3","oak_03_age0","oak_03_age1","oak_03_age3","oak_04_age0","oak_04_age1","oak_04_age3","oak_05_age0","oak_05_age1","oak_05_age3","pine_01_age0","pine_01_age1","pine_01_age3","pine_02_age0","pine_02_age1","pine_02_age3","pine_03_age0","pine_03_age1","pine_03_age3","pine_04_age0","pine_04_age1","pine_04_age3","pine_05_age0","pine_05_age1","pine_05_age3"]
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
static var species_materials: Dictionary = {}

static func variant(cell: Vector2i, family: String = "oak") -> String:
	if family in ["willow","birch","oak","pine"]:
		if family=="oak" and cell==Vector2i(2,0): return OAK_VARIANTS[0]
		# Independent deterministic age and variant; age is a visual stage, not a new species.
		var v := 1 + posmod(cell.x*31+cell.y*47,5)
		var stage_roll := posmod(cell.x*73+cell.y*19+cell.x*cell.y*37+floori(float(cell.x)/5.0)*17+floori(float(cell.y)/5.0)*29,10)
		var stage := 0 if stage_roll==0 else (1 if stage_roll<4 else (2 if stage_roll<8 else 3))
		if stage==2 and family=="oak": return OAK_VARIANTS[v-1]
		if stage==2 and family=="pine": return PINE_VARIANTS[v-1]
		return "%s_%02d_age%d" % [family,v,stage]
	if family == "pine": return PINE_VARIANTS[posmod(cell.x*31+cell.y*47, PINE_VARIANTS.size())]
	if cell == Vector2i(2,0): return OAK_VARIANTS[0]
	return OAK_VARIANTS[posmod(cell.x*31+cell.y*47,OAK_VARIANTS.size())]

static func read_source(family: String) -> Dictionary:
	assert(family in ALL_VARIANTS)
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
	for species: String in ["willow","birch"]:
		var bark := bark_material.duplicate() as StandardMaterial3D
		bark.albedo_texture = load("res://voxel3d/data/"+species+"_bark.png") as Texture2D
		var leaves := leaf_material.duplicate() as StandardMaterial3D
		leaves.albedo_texture = load("res://voxel3d/data/"+species+"_leaf.png") as Texture2D
		assert(bark.albedo_texture != null and leaves.albedo_texture != null)
		species_materials[species] = {"bark":bark,"leaf":leaves}

static func add_quad(tool: SurfaceTool, points: Array[Vector3], normal: Vector3, uv: Array[Vector2]) -> void:
	# Godot uses clockwise front-face winding (glTF uses counterclockwise).
	for j: int in [0,2,1,0,3,2]:
		tool.set_normal(godot_axis(normal))
		tool.set_uv(uv[j])
		tool.add_vertex(godot_axis(points[j]))

# Analytic AABB uses the same source coordinates and card math as source(),
# avoiding allocation of all 40 large mesh arrays during packaged startup.
static func bounds(family: String) -> AABB:
	var data := read_source(family)
	var first := true
	var box := AABB()
	for row: Array in data["wood_voxels"]:
		var pos := godot_axis(v3(row)*UNIT)
		var cell_box := AABB(pos-Vector3(0,0,UNIT),Vector3.ONE*UNIT)
		box = cell_box if first else box.merge(cell_box)
		first = false
	for cluster: Dictionary in data["leaf_clusters"]:
		var anchor := v3(cluster["anchor_m"])
		var axis := v3(cluster["axis"]).normalized()
		var basis := axis.cross(Vector3(0,1,0)).normalized()
		var other := axis.cross(basis)
		var w := float(cluster["width_m"])
		var h := float(cluster["height_m"])
		for k: int in range(2):
			var t := float(cluster["rotation_rad"])+k*PI/2.0
			var u := basis*cos(t)+other*sin(t)
			for point: Vector3 in [anchor-u*w*0.5,anchor+u*w*0.5,anchor+u*w*0.5+axis*h,anchor-u*w*0.5+axis*h]:
				box=box.expand(godot_axis(point))
	return box

static func source(family: String) -> Dictionary:
	if cache.has(family): return cache[family]
	init_materials()
	var data := read_source(family)
	var cells: Dictionary = {}
	for row: Array in data["wood_voxels"]:
		cells[Vector3i(int(row[0]),int(row[1]),int(row[2]))] = true
	var species := "willow" if family.begins_with("willow_") else ("birch" if family.begins_with("birch_") else "")
	var leaves: StandardMaterial3D = (pine_leaf_material if family.begins_with("pine_") else leaf_material) if species.is_empty() else species_materials[species]["leaf"]
	var wood := build_wood(family,cells)
	var leaf_tool := SurfaceTool.new()
	leaf_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	leaf_tool.set_material(leaves)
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
			if species=="willow": uv=[Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)]
			add_quad(leaf_tool, points, u.cross(axis), uv)
	leaf_tool.index()
	var foliage := leaf_tool.commit()
	var full := ArrayMesh.new()
	for part: ArrayMesh in [wood, foliage]:
		full.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,part.surface_get_arrays(0))
		full.surface_set_material(full.get_surface_count()-1,part.surface_get_material(0))
	cache[family] = {"wood":wood,"foliage":foliage,"full":full}
	return cache[family]

# Shared mesher: standing and trimmed fallen cells have identical UVs/materials.
static func build_wood(family: String, cells: Dictionary) -> ArrayMesh:
	init_materials()
	var wood_tool := SurfaceTool.new()
	wood_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var species := "willow" if family.begins_with("willow_") else ("birch" if family.begins_with("birch_") else "")
	var bark: StandardMaterial3D = bark_material if species.is_empty() else species_materials[species]["bark"]
	wood_tool.set_material(bark)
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
				uv.append(Vector2((p.y if n.x != 0 else p.x)/(10.0 if species=="birch" else 8.0), -(p.z if n.z == 0 else p.y)/(20.0 if species=="birch" else 12.0)))
			add_quad(wood_tool,points,Vector3(n),uv)
	wood_tool.index()
	return wood_tool.commit()
