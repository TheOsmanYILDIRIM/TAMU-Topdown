extends RefCounted
## Generated native pose bank. Does not own actor/root position or game events.
const BANK_PATH := "res://voxel3d/data/o01_actions.zip"
const DEFENSE_PATH := "res://voxel3d/data/o01_defense.zip"
const AMBIENT_PATH := "res://voxel3d/data/o01_ambient.zip"
const UPPER_BONES := [1,3,4,5,9,10,11]
static var bank: Dictionary = {}
static var bank_attempted := false
static var meshes: Dictionary = {}
var host: Node3D
var rig: Skeleton3D
var prop_nodes: Array[MeshInstance3D] = []

func setup(owner_node: Node3D, skeleton: Skeleton3D) -> void:
	host=owner_node
	rig=skeleton
	load_bank()

static func load_bank() -> bool:
	if bank_attempted: return not bank.is_empty()
	bank_attempted=true
	var reader := ZIPReader.new()
	if reader.open(BANK_PATH)!=OK:
		push_warning("O01 action bank missing; run tools/bake_o01.py")
		return false
	var value: Variant=JSON.parse_string(reader.read_file("actions.json").get_string_from_utf8())
	reader.close()
	if not value is Dictionary or int(value.get("schema",0))!=2: return false
	bank=value
	for path: String in [DEFENSE_PATH,AMBIENT_PATH]:
		if not merge_bank(path):
			bank.clear()
			return false
	return true

static func merge_bank(path: String) -> bool:
	var reader := ZIPReader.new()
	if reader.open(path)!=OK:
		push_error("Missing O01 bank "+path)
		return false
	var extra: Variant=JSON.parse_string(reader.read_file("actions.json").get_string_from_utf8())
	reader.close()
	if not extra is Dictionary or int(extra.get("schema",0))!=2 or extra.get("joints")!=bank["joints"] or extra.get("fps")!=bank["fps"]:
		push_error("Invalid O01 bank "+path)
		return false
	for name: String in extra["clips"]:
		if bank["clips"].has(name):
			push_error("Duplicate O01 clip "+name)
			return false
	var offset: int=bank["meshes"].size()
	for name: String in extra["clips"]:
		var clip: Dictionary=extra["clips"][name]
		for frame: Dictionary in clip["frames"]:
			for prop: Array in frame["props"]: prop[0]=int(prop[0])+offset
		bank["clips"][name]=clip
	bank["meshes"].append_array(extra["meshes"])
	return true

static func names() -> Array:
	if not load_bank(): return []
	return bank["clips"].keys()

static func v(a: Array) -> Vector3:
	return Vector3(float(a[0]),float(a[1]),float(a[2]))

static func q(a: Array) -> Quaternion:
	return Quaternion(float(a[0]),float(a[1]),float(a[2]),float(a[3])).normalized()

static func sample(name: String, t: float) -> Dictionary:
	if not load_bank() or not bank["clips"].has(name): return {}
	var clip: Dictionary=bank["clips"][name]
	var duration := float(clip["duration"])
	var time := fposmod(t,duration) if bool(clip["loop"]) else clampf(t,0.0,duration)
	var frames: Array=clip["frames"]
	var frame := time*float(bank["fps"])
	var i := mini(floori(frame),frames.size()-1)
	var j := mini(i+1,frames.size()-1)
	var u := clampf(frame-float(i),0.0,1.0)
	var a: Dictionary=frames[i]
	var b: Dictionary=frames[j]
	var rotations: Array[Quaternion]=[]
	for bone in range(15): rotations.append(q(a["q"][bone]).slerp(q(b["q"][bone]),u))
	var props: Array=[]
	for k in range(a["props"].size()):
		var x: Array=a["props"][k]
		var y: Array=b["props"][k] if k<b["props"].size() else x
		if int(x[0])!=int(y[0]): y=x
		props.append([int(x[0]),v(x[1]).lerp(v(y[1]),u),q(x[2]).slerp(q(y[2]),u)])
	return {"pelvis":v(a["p"]).lerp(v(b["p"]),u),"q":rotations,"root":v(a["r"]).lerp(v(b["r"]),u),"contacts":a["f"],"props":props}

static func duration(name: String) -> float:
	if not load_bank() or not bank["clips"].has(name): return 0.0
	return float(bank["clips"][name]["duration"])

func valid_rig() -> bool:
	if rig==null or not load_bank() or rig.get_bone_count()!=15: return false
	for i in range(15):
		if rig.get_bone_name(i)!=String(bank["joints"][i]): return false
	return true

func clear_props() -> void:
	for node in prop_nodes: node.hide()

static func mesh_for(index: int) -> ArrayMesh:
	if meshes.has(index): return meshes[index]
	var data: Dictionary=bank["meshes"][index]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rgb: Array=data["c"]
	var mat := StandardMaterial3D.new()
	mat.albedo_color=Color(float(rgb[0])/255.0,float(rgb[1])/255.0,float(rgb[2])/255.0)
	mat.roughness=0.9
	st.set_material(mat)
	for tri: Array in data["t"]:
		var a := v(data["v"][int(tri[0])])
		var b := v(data["v"][int(tri[1])])
		var c := v(data["v"][int(tri[2])])
		var normal := (b-a).cross(c-a).normalized()
		for point: Vector3 in [a,c,b]:
			st.set_normal(normal)
			st.add_vertex(point)
	var mesh := st.commit()
	meshes[index]=mesh
	return mesh

func show_props(props: Array, offset: Vector3, omit_pickup: bool=false) -> void:
	clear_props()
	var i := 0
	for p: Array in props:
		var index := int(p[0])
		if omit_pickup and String(bank["meshes"][index]["tag"])=="item": continue
		if i>=prop_nodes.size():
			var node := MeshInstance3D.new()
			node.name="O01ActionProp%d"%i
			host.add_child(node)
			prop_nodes.append(node)
		var node := prop_nodes[i]
		var mesh := mesh_for(index)
		if node.mesh!=mesh: node.mesh=mesh
		node.transform=Transform3D(Basis(p[2]),p[1]+offset)
		node.show()
		i+=1

## Source-exact pose API for native previews and future mechanics. Root is
## returned as data; only the gameplay controller may move the actor.
func apply_exact(name: String, time: float, props: bool=true) -> Dictionary:
	if not valid_rig(): return {}
	var s := sample(name,time)
	if s.is_empty(): return {}
	for i in range(15):
		rig.set_bone_pose_position(i,s["pelvis"] if i==0 else rig.get_bone_rest(i).origin)
		rig.set_bone_pose_rotation(i,s["q"][i])
		rig.set_bone_pose_scale(i,Vector3.ONE)
	if props: show_props(s["props"],Vector3.ZERO)
	else: clear_props()
	return s

## Live action overlay: native locomotion supplies actual world-locked ankles
## and their rotations. Solve the legs again after applying the source pose.
## This is a presentation retarget, not an authored gameplay hit or root motion.
func apply_stationary(name: String, time: float, weight: float, floor_offset: float) -> bool:
	if not valid_rig(): return false
	var s := sample(name,time)
	if s.is_empty(): return false
	var w := clampf(weight,0.0,1.0)
	if w<=0.0:
		clear_props()
		return true
	rig.force_update_all_bone_transforms()
	var ankles: Array[Vector3]=[]
	var ankle_q: Array[Quaternion]=[]
	for bone in [8,14]:
		var tr := rig.get_bone_global_pose(bone)
		ankles.append(tr.origin)
		ankle_q.append(tr.basis.get_rotation_quaternion())
	var src_q: Array=s["q"]
	var root_q := rig.get_bone_pose_rotation(0).slerp(src_q[0],w)
	var hip := rig.get_bone_pose_position(0).lerp(s["pelvis"]+Vector3(0,floor_offset,0),w)
	var hip_offsets: Array[Vector3]=[]
	for side in range(2):
		var leg := 6 if side==0 else 12
		var off: Vector3=root_q*rig.get_bone_rest(leg).origin
		hip_offsets.append(off)
		var dx := ankles[side]-hip-off
		var horizontal := Vector2(dx.x,dx.z).length_squared()
		if horizontal>=0.448*0.448: return false
		hip.y=minf(hip.y,ankles[side].y-off.y+sqrt(0.448*0.448-horizontal))
	var solved: Array[Quaternion]=[]
	for side in range(2):
		var leg := 6 if side==0 else 12
		var d := ankles[side]-hip-hip_offsets[side]
		var reach := d.length()
		if reach<0.051 or reach>0.449: return false
		var n := d/reach
		var pole: Vector3=(src_q[0]*src_q[leg])*Vector3.DOWN
		pole-=n*n.dot(pole)
		if pole.length_squared()<0.000001: pole=Vector3(0,0,1)-n*n.z
		if pole.length_squared()<0.000001: pole=Vector3.RIGHT-n*n.x
		pole=pole.normalized()
		var along := (0.25*0.25-0.20*0.20+reach*reach)/(2.0*reach)
		var knee := n*along+pole*sqrt(maxf(0.0,0.25*0.25-along*along))
		var thigh := Quaternion(Vector3.DOWN,knee.normalized())
		var shin := Quaternion(Vector3.DOWN,(d-knee).normalized())
		solved.append(root_q.inverse()*thigh)
		solved.append(thigh.inverse()*shin)
		solved.append(shin.inverse()*ankle_q[side])
	rig.set_bone_pose_position(0,hip)
	rig.set_bone_pose_rotation(0,root_q)
	for i in [1,2,3,4,5,9,10,11]: rig.set_bone_pose_rotation(i,rig.get_bone_pose_rotation(i).slerp(src_q[i],w))
	for side in range(2):
		var leg := 6 if side==0 else 12
		for j in range(3): rig.set_bone_pose_rotation(leg+j,solved[side*3+j])
	if w>=0.99:
		show_props(s["props"],hip-s["pelvis"],name=="pickup")
	else: clear_props()
	return true

## The approved source arm/torso tracks supplement native terrain-aware gait.
## Never overwrite the native leg IK with a flat-floor clip during gameplay.
func apply_gait(name: String, phase: float, amount: float, locked_facing: bool) -> void:
	var s := sample(name,phase)
	if s.is_empty(): return
	for bone in UPPER_BONES:
		if locked_facing and bone==1: continue
		rig.set_bone_pose_rotation(bone,rig.get_bone_pose_rotation(bone).slerp(s["q"][bone],clampf(amount,0.0,1.0)))

## Non-blocking hit reaction. Walking keeps native leg/contact IK.
func apply_hit(time: float, stationary: bool, floor_offset: float) -> bool:
	var s := sample("hit",time)
	if s.is_empty() or not valid_rig(): return false
	var weight := smoothstep(0.0,0.06,time)*(1.0-smoothstep(0.78,duration("hit"),time))
	clear_props()
	if stationary and apply_stationary("hit",time,weight,floor_offset): return true
	for bone: int in [1,2,3,4,5,9,10,11]:
		rig.set_bone_pose_rotation(bone,rig.get_bone_pose_rotation(bone).slerp(s["q"][bone],weight))
	return true

## Water clips are authored relative to the surface, not the seabed.
## Blend visual bones only; navigation and gameplay root remain authoritative.
func apply_water(name: String,time: float,weight: float,surface_offset: float) -> bool:
	if not valid_rig(): return false
	var s := sample(name,time)
	if s.is_empty() or name not in ["swim","tread"]: return false
	var w := clampf(weight,0.0,1.0)
	var target: Vector3=s["pelvis"]+Vector3.UP*surface_offset
	rig.set_bone_pose_position(0,rig.get_bone_pose_position(0).lerp(target,w))
	for i: int in range(15):
		rig.set_bone_pose_rotation(i,rig.get_bone_pose_rotation(i).slerp(s["q"][i],w))
	clear_props()
	return true
