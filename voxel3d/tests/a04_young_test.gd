extends SceneTree
const Young = preload("res://voxel3d/tests/a04_young.gd")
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
	check(FileAccess.get_sha256(Young.SOURCE)=="e8ab82d8319a183c3090b19b0ba1780c36aade0b2194e54054466276bc827287","A04 exact approved V01 source bytes")
	var d := Young.read_source()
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
			var p := Young.cell(row)
			if occupied.has(p) or p.y<0 or int(row[3])<0 or int(row[3])>=d["palette"].size(): valid=false
			occupied[p]=id
			own[p]=true
			if part["kind"]=="foliage":
				leaves[p]=id
				leaf_count+=1
			else: wood_count+=1
		each_connected=each_connected and connected(own)
	check(valid and ids.size()==10 and wood_count==53 and leaf_count==81 and occupied.size()==134,"A04 unique approved cells and part ownership")
	check(each_connected and connected(occupied),"A04 each part and full model face connected")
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
	check(separated and parent_contact.size()==3,"A04 three crowns separate even at corners and attached only to own parent")
	check(d["palette"]==["#42382f","#4d4237","#594b3e","#645543","#70604b","#7a6b54","#445433","#4c5c37","#5d6d40","#72814e","#7e8c56"],"A04 approved world palette unchanged")
	var model := Young.make_mesh()
	check(is_equal_approx(model.get_aabb().size.y,1.10) and is_equal_approx(model.get_aabb().position.y,0.0),"A04 authored height and ground pivot")
	var parts := Young.make_parts()
	check(parts.find_children("*","MeshInstance3D",true,false).size()==10,"A04 independent editable mesh parts")
	parts.free()
	check(model.get_surface_count()==1 and model.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()>0,"A04 greedy mesh")
	print("TAMU_TREE_TRIANGLES young ",int(model.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3.0))
	print("A04_YOUNG_TEST_FAILURES=",failures)
	quit(1 if failures else 0)
