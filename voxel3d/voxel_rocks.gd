extends RefCounted
## Exact approved Froxel cells; only world palette and existing material are applied.
const Models = preload("res://voxel3d/models.gd")
const Rocks = preload("res://voxel3d/rock_models.gd")
const FAMILIES := ["rock_v2_small","rock_v2_medium"]
const SOURCES := {"rock_v2_small":"res://voxel3d/data/K01_small.json","rock_v2_medium":"res://voxel3d/data/K02_medium.json"}
static var cache: Dictionary = {}

static func read_source(kind: String) -> Dictionary:
	var file := FileAccess.open(str(SOURCES[kind]),FileAccess.READ)
	assert(file != null)
	var data: Dictionary = JSON.parse_string(file.get_as_text())
	assert(is_equal_approx(float(data["unit_m"]),Models.V2_MODEL_UNIT))
	return data

static func get_mesh(kind: String) -> ArrayMesh:
	if cache.has(kind):
		return cache[kind]
	var data := read_source(kind)
	var builder := Models.new()
	builder.unit = Models.V2_MODEL_UNIT
	var palette: Array = data["world_palette"]
	for part: Dictionary in data["parts"]:
		for row: Array in part["cells"]:
			var p := Vector3i(int(row[0]),int(row[1]),int(row[2]))
			assert(not builder.cells.has(p))
			var tint := Color(str(palette[int(row[3])]))
			tint.a = 0.0 # No accidental moss activation in shared rock shader.
			builder.cells[p] = tint
	var greedy := builder.bake()
	var arrays := greedy.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv := PackedVector2Array()
	for i: int in range(vertices.size()):
		var n := normals[i]
		var axis := Vector3.UP if absf(n.y)<0.85 else Vector3.RIGHT
		var u := axis.cross(n).normalized()
		var v := n.cross(u).normalized()
		uv.append(Vector2(vertices[i].dot(u),vertices[i].dot(v))/0.72)
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,Rocks.shared_material())
	cache[kind] = mesh
	return mesh

static func spawn(root: Node3D,kind: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "VoxelRock"
	node.mesh = get_mesh(kind)
	root.add_child(node)
	return node
