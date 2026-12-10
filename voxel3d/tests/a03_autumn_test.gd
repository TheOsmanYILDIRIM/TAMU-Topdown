extends SceneTree
const Autumn = preload("res://voxel3d/tests/a03_autumn.gd")
const Trees = preload("res://voxel3d/tests/legacy_tree_sources.gd")
const DIRS := [Vector3i.LEFT,Vector3i.RIGHT,Vector3i.UP,Vector3i.DOWN,Vector3i.FORWARD,Vector3i.BACK]
var failures := 0

func check(ok: bool,label: String) -> void:
	if ok: print("PASS: ",label)
	else:
		failures += 1
		push_error("FAIL: "+label)

func connected(cells: Dictionary) -> bool:
	if cells.is_empty(): return false
	var start: Vector3i = cells.keys()[0]
	var queue: Array[Vector3i] = [start]
	var seen: Dictionary = {start:true}
	var index := 0
	while index < queue.size():
		var p := queue[index]
		index += 1
		for delta: Vector3i in DIRS:
			var q := p+delta
			if cells.has(q) and not seen.has(q):
				seen[q]=true
				queue.append(q)
	return seen.size()==cells.size()

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	check(FileAccess.get_sha256(Autumn.SOURCE)=="c1a602cdd183e7bd353c1e4ca319d339d1bc7e1edc1d9fb2ab63f56b79463c5c","A03 exact approved V02 source bytes")
	var d := Autumn.read_source()
	var occupied: Dictionary = {}
	var ids: Dictionary = {}
	var leaves: Dictionary = {}
	var wood_count := 0
	var leaf_count := 0
	var valid := true
	var each_connected := true
	for part: Dictionary in d["parts"]:
		var id := str(part["id"])
		if ids.has(id) or (part["parent"]!=null and not ids.has(str(part["parent"]))): valid=false
		ids[id]=part
		var own: Dictionary = {}
		for row: Array in part["cells"]:
			var p := Autumn.cell(row)
			if occupied.has(p) or p.y<0 or int(row[3])<0 or int(row[3])>=d["palette"].size(): valid=false
			occupied[p]=id
			own[p]=true
			if part["kind"]=="foliage":
				leaves[p]=id
				leaf_count+=1
			else: wood_count+=1
		each_connected=each_connected and connected(own)
	check(valid and ids.size()==23 and wood_count==778 and leaf_count==2700 and occupied.size()==3478,"A03 unique approved cells and part ownership")
	check(each_connected and connected(occupied),"A03 each part and full model face connected")
	var separated := true
	var parent_contact: Dictionary = {}
	for p: Vector3i in leaves:
		var id: String = leaves[p]
		for x: int in range(-1,2):
			for y: int in range(-1,2):
				for z: int in range(-1,2):
					var q := p+Vector3i(x,y,z)
					if leaves.has(q) and leaves[q]!=id: separated=false
		for delta: Vector3i in DIRS:
			var q := p+delta
			if occupied.has(q) and not leaves.has(q):
				if occupied[q]!=ids[id]["parent"]: separated=false
				else: parent_contact[id]=true
	check(separated and parent_contact.size()==6,"A03 six crowns separate even at corners and attached only to own parent")
	check(d["palette"]==Trees.AUTUMN_PALETTE,"A03 approved world palette unchanged")
	var model := Autumn.make_mesh()
	check(is_equal_approx(model.get_aabb().size.y,3.15) and is_equal_approx(model.get_aabb().position.y,0.0),"A03 authored height and ground pivot")
	var parts := Autumn.make_parts()
	check(parts.find_children("*","MeshInstance3D",true,false).size()==23,"A03 independent editable mesh parts")
	parts.free()
	var cached := Trees.source("autumn")
	var full: ArrayMesh = cached["full"]
	check(full.get_surface_count()==2 and is_same(cached["wood"],Trees.source("autumn")["wood"]),"A03 cached shared wood and leaf meshes")
	var allowed: Dictionary = {}
	for i: int in range(5,11): allowed[Trees.world_color("autumn",i)]=true
	var colors: PackedColorArray = full.surface_get_arrays(1)[Mesh.ARRAY_COLOR]
	var palette_ok := not colors.is_empty()
	for c: Color in colors:
		if not allowed.has(c): palette_ok=false
	check(palette_ok,"A03 runtime foliage vertices use exact approved autumn colors")
	print("TAMU_TREE_TRIANGLES autumn ",int(cached["wood"].surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3.0)+int(cached["foliage"].surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3.0))
	print("A03_AUTUMN_TEST_FAILURES=",failures)
	quit(1 if failures else 0)
