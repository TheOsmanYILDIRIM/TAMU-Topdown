extends Node3D
## Shared native ArrayMesh + Skin. Original source poses; only a small bone bank
## is sampled on CPU. No per-animal mesh rebuilding or animation textures.
const PATH := "res://voxel3d/data/iz_avcisi_animation.zip"
const Step = preload("res://voxel3d/mob_step.gd")
const GAITS := ["stalk","walk","trot","gallop","backstep","limp"]
static var data: Dictionary = {}
static var bank := PackedFloat32Array()
static var shared_mesh: ArrayMesh
static var shared_skin: Skin
static var shared_material: StandardMaterial3D
static var step_feet: Array[Dictionary]=[]
static var step_stride := 0.2
static var terrain_cycles: Dictionary={}
var rig: Skeleton3D
var model: MeshInstance3D
var clip := "idle"
var time := 0.0
var blend := 1.0
var prior: Array[Transform3D] = []
var pose: Array[Transform3D] = []
var planted: Array[bool] = [false,false,false,false]
var anchors: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]
var paw_basis: Array[Basis] = [Basis.IDENTITY,Basis.IDENTITY,Basis.IDENTITY,Basis.IDENTITY]
var previous_at := Vector3.ZERO
var heading := 0.0
var reach_error := 0.0
var initialized := false
var event_serial := -1

static func vec(a: Array) -> Vector3:
	return Vector3(float(a[0]),float(a[1]),float(a[2]))

static func load_source() -> bool:
	if shared_mesh != null: return true
	var z := ZIPReader.new()
	if z.open(PATH)!=OK:
		push_error("C05 source bake missing: run tools/bake_iz_avcisi.py")
		return false
	var value: Variant=JSON.parse_string(z.read_file("manifest.json").get_string_from_utf8())
	var raw := z.read_file("poses.f32")
	var img := Image.new()
	var err := img.load_webp_from_buffer(z.read_file("skin.webp"))
	z.close()
	if not value is Dictionary or err!=OK or img.get_size()!=Vector2i(512,512): return false
	data=value
	var count := int(data["keys"].size())
	if int(data["version"])!=1 or count<39 or raw.size()!=int(data["frames"])*count*28 or data["clips"].size()!=34: return false
	bank=raw.to_float32_array()
	# Derive paw extents once from the approved rigid skin, not guessed
	# dimensions or an extra per-frame mesh scan.
	step_feet.clear(); step_stride=0.2
	for leg: Dictionary in data["legs"]:
		var foot := int(leg["bones"][-1])
		var lo := Vector3(INF,INF,INF); var hi := -lo
		for i: int in range(data["vertices"].size()):
			if int(data["bones"][i])!=foot: continue
			var v := vec(data["vertices"][i])
			lo=lo.min(v); hi=hi.max(v)
		if not lo.is_finite() or not hi.is_finite(): return false
		var sole := Vector3((lo.x+hi.x)*0.5,lo.y,(lo.z+hi.z)*0.5)
		var extent := (hi-lo)*0.5
		step_stride=maxf(step_stride,ceilf((extent.z*2.0+0.02)/0.2)*0.2)
		step_feet.append({"sole":sole,"extent":extent})
	# Extract each leg's touchdown, duty and actual touchdown sole from
	# the approved clip bank once. No invented four-leg phase pattern.
	terrain_cycles.clear()
	for gait_name: String in ["walk","trot","gallop"]:
		var source: Dictionary=data["clips"][gait_name]
		var count_frames := int(source["count"])-1
		var start_frame := int(source["start"])
		var cycle_legs: Array[Dictionary]=[]
		for i: int in range(4):
			var touchdown := -1; var support_count := 0
			for k: int in range(count_frames):
				var active := bool(data["support"][start_frame+k][i])
				if active:
					support_count+=1
					if not bool(data["support"][start_frame+posmod(k-1,count_frames)][i]): touchdown=k
			if touchdown<0 or support_count==count_frames: return false
			var leg: Dictionary=data["legs"][i]
			var foot := int(leg["bones"][-1])
			var sole: Vector3=step_feet[i]["sole"]
			var anchor := frame_pose(start_frame+touchdown,foot)*sole
			cycle_legs.append({"phase":float(touchdown)/float(count_frames),"duty":float(support_count)/float(count_frames),"anchor":anchor})
		terrain_cycles[gait_name]=cycle_legs
	var positions := PackedVector3Array(); var normals := PackedVector3Array(); var uv := PackedVector2Array()
	var weights := PackedFloat32Array(); var bones := PackedInt32Array(); var indices := PackedInt32Array()
	for i: int in range(data["vertices"].size()):
		positions.append(vec(data["vertices"][i])); normals.append(vec(data["normals"][i]))
		var u: Array=data["uv"][i]; uv.append(Vector2(float(u[0]),float(u[1])))
		bones.append_array(PackedInt32Array([int(data["bones"][i]),0,0,0])); weights.append_array(PackedFloat32Array([1,0,0,0]))
	for i: Variant in data["indices"]: indices.append(int(i))
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=positions; arrays[Mesh.ARRAY_NORMAL]=normals; arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_BONES]=bones; arrays[Mesh.ARRAY_WEIGHTS]=weights; arrays[Mesh.ARRAY_INDEX]=indices
	var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.custom_aabb=AABB(Vector3(-1.8,-0.3,-1.8),Vector3(3.6,2.4,3.6))
	shared_skin=Skin.new()
	for i: int in range(count): shared_skin.add_bind(i,Transform3D.IDENTITY)
	img.generate_mipmaps()
	shared_material=StandardMaterial3D.new(); shared_material.albedo_texture=ImageTexture.create_from_image(img)
	shared_material.roughness=0.91; shared_material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	shared_mesh=mesh
	return true

func _ready() -> void:
	if not load_source(): return
	rig=Skeleton3D.new(); rig.name="Rig"; add_child(rig)
	for key: Variant in data["keys"]:
		var index := rig.get_bone_count(); rig.add_bone(str(key)); rig.set_bone_rest(index,Transform3D.IDENTITY)
	model=MeshInstance3D.new(); model.mesh=shared_mesh; model.skin=shared_skin; model.material_override=shared_material
	add_child(model); model.skeleton=model.get_path_to(rig)
	pose=sample("idle",0.0); prior=pose.duplicate(); publish()

static func frame_pair(name: String,t: float) -> Vector3:
	var c: Dictionary=data["clips"][name]; var duration := float(c["duration"])
	var count := int(c["count"]); var start := int(c["start"])
	var local := fposmod(t,duration) if bool(c["loop"]) else clampf(t,0.0,duration)
	var f := local/duration*float(count-1); var i := mini(floori(f),count-1)
	return Vector3(start+i,start+mini(i+1,count-1),f-float(i))

static func frame_pose(frame: int,bone: int) -> Transform3D:
	var i: int = (frame*int(data["keys"].size())+bone)*7
	var q := Quaternion(bank[i],bank[i+1],bank[i+2],bank[i+3]).normalized()
	return Transform3D(Basis(q),Vector3(bank[i+4],bank[i+5],bank[i+6]))

static func sample(name: String,t: float) -> Array[Transform3D]:
	var f := frame_pair(name,t); var result: Array[Transform3D]=[]
	for i: int in range(data["keys"].size()):
		result.append(frame_pose(int(f.x),i).interpolate_with(frame_pose(int(f.y),i),f.z))
	return result

func publish() -> void:
	if rig==null: return
	for i: int in range(pose.size()):
		rig.set_bone_pose_position(i,pose[i].origin)
		rig.set_bone_pose_rotation(i,pose[i].basis.get_rotation_quaternion())

func reset_motion(at: Vector3,yaw: float) -> void:
	previous_at=at; heading=yaw; rotation.y=yaw; initialized=true; planted.fill(false)

# Re-solve only the four legs against cached planted world anchors. Rotation
# of the foot is locked too. Preserve the source knee bend plane and lengths.
func correct_leg(index: int,goal: Vector3,foot_r: Basis) -> void:
	var leg: Dictionary=data["legs"][index]; var ids: Array=leg["bones"]
	var upper := int(ids[0]); var lower := int(ids[1]); var foot := int(ids[-1]); var hind: bool=leg["kind"]=="hind"
	var a0 := vec(leg["a"]); var b0 := vec(leg["b"]); var c0 := vec(leg["c"]); var p0 := vec(leg["paw"])
	var a: Vector3=pose[upper]*a0; var b: Vector3=pose[lower]*b0; var c: Vector3=pose[lower]*c0
	var hock_r := pose[int(ids[2])].basis if hind else Basis.IDENTITY
	var target := goal-hock_r*(p0-c0) if hind else goal
	var l := a0.distance_to(b0); var m := b0.distance_to(c0); var diff := target-a
	if diff.length_squared()<0.00000001: return
	var dist := diff.length(); var u := diff/dist; var d := clampf(dist,absf(l-m)+0.000001,l+m-0.000001)
	reach_error=maxf(reach_error,absf(dist-d))
	var pole := b-a; pole-=u*pole.dot(u)
	if pole.length_squared()<0.0000001: pole=Vector3.FORWARD-u*Vector3.FORWARD.dot(u)
	if pole.length_squared()<0.0000001: return
	var x := (l*l+d*d-m*m)/(2.0*d); var mid := a+u*x+pole.normalized()*sqrt(maxf(0.0,l*l-x*x)); var end := a+u*d
	var ur := Basis(Quaternion((b-a).normalized(),(mid-a).normalized()))*pose[upper].basis
	var lr := Basis(Quaternion((c-b).normalized(),(end-mid).normalized()))*pose[lower].basis
	pose[upper]=Transform3D(ur,a-ur*a0); pose[lower]=Transform3D(lr,mid-lr*b0)
	if hind: pose[int(ids[2])]=Transform3D(hock_r,end-hock_r*c0)
	var actual := end+hock_r*(p0-c0) if hind else end
	pose[foot]=Transform3D(foot_r,actual-foot_r*p0)

func ground_feet(at: Vector3,ground: Callable) -> void:
	var f := frame_pair(clip,time); var yaw := Basis(Vector3.UP,heading); var inv := yaw.inverse(); reach_error=0.0
	for i: int in range(4):
		var leg: Dictionary=data["legs"][i]; var ids: Array=leg["bones"]; var foot := int(ids[-1]); var p0 := vec(leg["paw"])
		var target: Vector3=pose[foot]*p0; var fr := pose[foot].basis
		var support: bool=bool(data["support"][int(f.x)][i]) and bool(data["support"][int(f.y)][i])
		var world_at := at+yaw*target
		if support:
			if not planted[i]:
				anchors[i]=world_at; anchors[i].y=float(ground.call(world_at))+p0.y
				paw_basis[i]=yaw*fr
			var local := inv*(anchors[i]-at)
			# Unsupported terrain or abrupt steering is a step, not an unlimited
			# stretch. Preserve a finite correction and let the next plant reset.
			if local.distance_to(target)>0.12:
				planted[i]=false; continue
			correct_leg(i,local,inv*paw_basis[i])
		else:
			var delta := clampf(float(ground.call(world_at))-at.y,-0.08,0.08)
			if absf(delta)>0.0001: correct_leg(i,target+Vector3.UP*delta,fr)
		planted[i]=support

# Controlled single riser pose, using the same shared contact sampler as
# the deer. Native skin transforms and authored knee bend planes remain.
# Distance-keyed non-looping terrain clips. Same approved skin/rig, separate
# front/rear foot placements on the lower and upper tread.
const TERRAIN_CLIPS := ["step_up","step_down"]
const TERRAIN_HALF_SPAN := 1.00

func terrain_pose(name: String,at: Vector3,origin: Vector3,yaw: float,ground: Callable,base_gait: String="walk") -> void:
	if name not in TERRAIN_CLIPS or rig==null or not terrain_cycles.has(base_gait): return
	heading=yaw; rotation.y=yaw
	var basis := Basis(Vector3.UP,yaw); var inv := basis.inverse()
	var progress := (inv*(at-origin)).z
	var source: Dictionary=data["clips"][base_gait]
	var stride := float(source["duration"])*float(source["speed"])
	var cycle := progress/stride
	# The original spine, head, tail, joint poses and cadence remain.
	pose=sample(base_gait,cycle*float(source["duration"]))
	var contacts: Array[Vector4]=[]
	var fore := 0.0; var hind := 0.0
	var fore_z := 0.0; var hind_z := 0.0
	var pivot := Vector3.ZERO
	for i: int in range(4):
		var leg: Dictionary=data["legs"][i]
		var foot: Dictionary=step_feet[i]
		var native: Dictionary=terrain_cycles[base_gait][i]
		var sole: Vector3=foot["sole"]; var extent: Vector3=foot["extent"]
		var anchor: Vector3=native["anchor"]
		var u := fposmod(cycle-float(native["phase"]),1.0)
		var foot_bone := int(leg["bones"][-1])
		var lift := maxf(0.0,(pose[foot_bone]*sole).y)
		var c := Step.gait_contact(progress,anchor,u,stride,float(native["duty"]),maxf(0.035,lift),origin,basis,extent.x,extent.z,ground)
		contacts.append(c)
		if leg["kind"]=="hind": hind+=c.w*0.5; hind_z+=sole.z*0.5
		else: fore+=c.w*0.5; fore_z+=sole.z*0.5
		pivot+=(pose[int(leg["bones"][0])]*vec(leg["a"]))*0.25
	var slope := Basis(Vector3.RIGHT,-atan2(fore-hind,maxf(0.2,absf(fore_z-hind_z))))
	var shift := Vector3.UP*((fore+hind)*0.5-at.y)
	var align := Transform3D(slope,pivot-slope*pivot+shift)
	for i: int in range(pose.size()): pose[i]=align*pose[i]
	var goals: Array[Vector3]=[]
	var lower := -0.12; var upper := 0.12
	for i: int in range(4):
		var leg: Dictionary=data["legs"][i]; var ids: Array=leg["bones"]
		var sole: Vector3=step_feet[i]["sole"]
		var point := Vector3(contacts[i].x,contacts[i].y,contacts[i].z)
		var goal := inv*(point-at)+vec(leg["paw"])-sole
		goals.append(goal)
		var a0 := vec(leg["a"]); var b0 := vec(leg["b"]); var c0 := vec(leg["c"])
		var hip := pose[int(ids[0])]*a0
		var target := goal
		if leg["kind"]=="hind": target-=pose[int(ids[2])].basis*(vec(leg["paw"])-c0)
		var horizontal := Vector2(hip.x-target.x,hip.z-target.z).length_squared()
		var l1 := a0.distance_to(b0); var l2 := b0.distance_to(c0)
		var max_v := sqrt(maxf(0.0,pow(l1+l2-0.0001,2)-horizontal))
		var min_v := sqrt(maxf(0.0,pow(absf(l1-l2)+0.0001,2)-horizontal))
		lower=maxf(lower,target.y+min_v-hip.y)
		upper=minf(upper,target.y+max_v-hip.y)
	var correction := clampf(0.0,lower,upper) if lower<=upper else clampf((lower+upper)*0.5,-0.12,0.12)
	for i: int in range(pose.size()): pose[i].origin.y+=correction
	reach_error=0.0
	for i: int in range(4): correct_leg(i,goals[i],Basis.IDENTITY)
	publish()

func ledge_pose(at: Vector3,origin: Vector3,yaw: float,ground: Callable) -> void:
	if rig==null or step_feet.size()!=4: return
	heading=yaw; rotation.y=yaw
	var basis := Basis(Vector3.UP,yaw); var inv := basis.inverse()
	var progress := (inv*(at-origin)).z
	var contacts: Array[Vector4]=[]
	var fore := 0.0; var hind := 0.0; var fore_z := 0.0; var hind_z := 0.0
	var pivot := Vector3.ZERO
	pose=sample("idle",0.0)
	for i: int in range(4):
		var leg: Dictionary=data["legs"][i]; var foot: Dictionary=step_feet[i]
		var sole: Vector3=foot["sole"]; var extent: Vector3=foot["extent"]
		var c := Step.contact(progress,sole,0 if sole.x<0 else 1,origin,basis,extent.x,extent.z,ground,step_stride)
		contacts.append(c)
		if leg["kind"]=="hind": hind+=c.w*0.5; hind_z+=sole.z*0.5
		else: fore+=c.w*0.5; fore_z+=sole.z*0.5
		pivot+=(pose[int(leg["bones"][0])]*vec(leg["a"]))*0.25
	var slope := Basis(Vector3.RIGHT,-atan2(fore-hind,maxf(0.2,absf(fore_z-hind_z))))
	var shift := Vector3.UP*((fore+hind)*0.5-at.y-0.04)
	var align := Transform3D(slope,pivot-slope*pivot+shift)
	for i: int in range(pose.size()): pose[i]=align*pose[i]
	var goals: Array[Vector3]=[]
	var extra := 0.0
	for i: int in range(4):
		var leg: Dictionary=data["legs"][i]; var ids: Array=leg["bones"]
		var sole: Vector3=step_feet[i]["sole"]
		var point := Vector3(contacts[i].x,contacts[i].y,contacts[i].z)
		var goal := inv*(point-at)+vec(leg["paw"])-sole
		goals.append(goal)
		var a0 := vec(leg["a"]); var b0 := vec(leg["b"]); var c0 := vec(leg["c"])
		var hip := pose[int(ids[0])]*a0
		var target := goal
		if leg["kind"]=="hind": target-=pose[int(ids[2])].basis*(vec(leg["paw"])-c0)
		var horizontal := Vector2(hip.x-target.x,hip.z-target.z).length_squared()
		var reach := a0.distance_to(b0)+b0.distance_to(c0)-0.001
		var vertical := sqrt(maxf(0.0,reach*reach-horizontal))
		extra=maxf(extra,hip.y-target.y-vertical)
	# A bounded analytic reach adjustment. No iterative IK or bone scaling.
	extra=clampf(extra,0.0,0.12)
	for i: int in range(pose.size()): pose[i].origin.y-=extra
	reach_error=0.0
	for i: int in range(4): correct_leg(i,goals[i],Basis.IDENTITY)
	publish()

func phase_for(name: String) -> float:
	if name not in GAITS: return 0.0
	var c: Dictionary=data["clips"][name]; var best := INF; var index := 0
	# At a clip change only: nearest actual paw pose. 4 contacts, <=109 samples.
	for k: int in range(0,int(c["count"])-1,3):
		var score := 0.0
		for i: int in range(4):
			var leg: Dictionary=data["legs"][i]; var ids: Array=leg["bones"]; var foot := int(ids[-1]); var p := vec(leg["paw"])
			score+=(pose[foot]*p).distance_squared_to(vec(data["contacts"][int(c["start"])+k][i]))
		if score<best: best=score; index=k
	return float(index)*float(c["duration"])/float(int(c["count"])-1)

func advance(at: Vector3,yaw: float,dt: float,requested: String,serial: int,ground: Callable,precise: bool=true) -> void:
	if rig==null or dt<=0.0: return
	if not initialized: reset_motion(at,yaw)
	var distance := Vector2(at.x-previous_at.x,at.z-previous_at.z).length(); previous_at=at
	# Keep the stepping phase advancing during slow in-place heading changes.
	if requested=="walk": distance=maxf(distance,absf(angle_difference(heading,yaw))*0.20)
	heading=yaw; rotation.y=yaw
	if not data["clips"].has(requested): requested="idle"
	if requested!=clip or serial!=event_serial:
		prior=pose.duplicate(); blend=0.0; time=phase_for(requested); clip=requested; event_serial=serial
		if clip not in GAITS: planted.fill(false)
	var c: Dictionary=data["clips"][clip]
	if clip in GAITS and absf(float(c["speed"]))>0.001:
		time+=distance/absf(float(c["speed"]))
	else: time+=dt
	var target := sample(clip,time); blend=minf(1.0,blend+dt/0.18)
	var w := smoothstep(0.0,1.0,blend)
	for i: int in range(target.size()): pose[i]=prior[i].interpolate_with(target[i],w) if blend<1.0 else target[i]
	if clip in GAITS and precise: ground_feet(at,ground)
	elif not precise: planted.fill(false)
	publish()
