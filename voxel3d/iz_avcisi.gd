extends Node3D
## Shared native ArrayMesh + Skin. Original source poses; only a small bone bank
## is sampled on CPU. No per-animal mesh rebuilding or animation textures.
const PATH := "res://voxel3d/data/iz_avcisi_animation.zip"
const GAITS := ["stalk","walk","trot","gallop","backstep","limp"]
static var data: Dictionary = {}
static var bank := PackedFloat32Array()
static var shared_mesh: ArrayMesh
static var shared_skin: Skin
static var shared_material: StandardMaterial3D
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
