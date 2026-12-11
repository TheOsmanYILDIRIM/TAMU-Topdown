extends Node3D
## Eight approved Python poses, baked at 30 Hz and sampled in a native vertex shader.
## One shared mesh + texture set, per-animal frame selection and plate mask.
const PATH := "res://voxel3d/data/kabuk_sirti_animation.zip"
const SHADER := preload("res://voxel3d/kabuk_sirti.gdshader")
static var data: Dictionary = {}
static var shared_mesh: ArrayMesh
static var pose_texture: ImageTexture
static var skin_texture: ImageTexture
var model: MeshInstance3D
var material: ShaderMaterial
var clip := "idle"
var elapsed := 0.0
var blend_time := 1.0
var previous := Vector3.ZERO
var current := Vector3.ZERO
var broken_mask := 0
var heading := 0.0
var death_time := 0.0
var dead := false

static func load_source() -> bool:
	if shared_mesh != null: return true
	var zip := ZIPReader.new()
	if zip.open(PATH) != OK:
		push_error("Kabuk Sirti animation archive missing; run tools/bake_kabuk_sirti.py")
		return false
	var decoded: Variant = JSON.parse_string(zip.read_file("manifest.json").get_string_from_utf8())
	if not decoded is Dictionary: zip.close(); return false
	data=decoded
	var w := int(data["width"]); var h := int(data["height"])
	var raw := zip.read_file("frames.rgba16f")
	if w<=0 or h<=0 or raw.size()!=w*h*8: zip.close(); return false
	var pose_image := Image.create_from_data(w,h,false,Image.FORMAT_RGBAH,raw)
	var skin := Image.new()
	var err := skin.load_webp_from_buffer(zip.read_file("skin.webp"))
	zip.close()
	if err!=OK or skin.get_size()!=Vector2i(256,256): return false
	pose_texture=ImageTexture.create_from_image(pose_image)
	skin.generate_mipmaps()
	skin_texture=ImageTexture.create_from_image(skin)
	var pos := PackedVector3Array(); var normals := PackedVector3Array(); var uv := PackedVector2Array(); var ids := PackedVector2Array(); var colors := PackedColorArray(); var triangles := PackedInt32Array()
	for i: int in range(int(data["triangles"])):
		var points: Array[Vector3]=[]
		for j: int in range(3):
			var p: Array=data["rest"][i*3+j]
			points.append(Vector3(p[0],p[1],p[2]))
		var normal := (points[1]-points[0]).cross(points[2]-points[0]).normalized()
		var tint: Array=data["tint"][i]
		var c := Color(tint[0],tint[1],tint[2],float(data["plate"][i])/255.0)
		for j: int in range(3):
			var k := i*3+j
			var t: Array=data["uv"][k]
			pos.append(points[j]); normals.append(normal); uv.append(Vector2(t[0],t[1])); colors.append(c)
			ids.append(Vector2(float(data["indices"][k]),float(int(data["position_count"])+i)))
		triangles.append_array(PackedInt32Array([i*3,i*3+2,i*3+1]))
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=pos; arrays[Mesh.ARRAY_NORMAL]=normals; arrays[Mesh.ARRAY_COLOR]=colors; arrays[Mesh.ARRAY_TEX_UV]=uv; arrays[Mesh.ARRAY_TEX_UV2]=ids; arrays[Mesh.ARRAY_INDEX]=triangles
	shared_mesh=ArrayMesh.new(); shared_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	shared_mesh.custom_aabb=AABB(Vector3(-1.5,-0.05,-1.5),Vector3(3,1.5,3))
	return true

func _ready() -> void:
	if not load_source(): return
	model=MeshInstance3D.new(); model.mesh=shared_mesh; add_child(model)
	material=ShaderMaterial.new(); material.shader=SHADER
	material.set_shader_parameter("pose_atlas",pose_texture); material.set_shader_parameter("skin_atlas",skin_texture)
	material.set_shader_parameter("atlas_width",int(data["width"])); material.set_shader_parameter("frame_rows",int(data["rows"]))
	model.material_override=material
	current=sample("idle",0.0); previous=current; publish()

static func sample(name: String,t: float) -> Vector3:
	var c: Dictionary=data["clips"][name]
	var duration := float(c["duration"]); var count := int(c["count"]); var start := int(c["start"])
	var local := fposmod(t,duration) if bool(c["loop"]) else clampf(t,0.0,duration)
	# Idle's approved oscillators do not close exactly. Blend its final 0.2s
	# back to the first sample without changing the source clips.
	if name=="idle" and local>duration-0.2:
		return Vector3(start+roundi((duration-0.2)/duration*float(count-1)),start,clampf((local-duration+0.2)/0.2,0,1))
	var p := local/duration*float(count-1); var k := mini(count-1,floori(p))
	return Vector3(start+k,start+mini(k+1,count-1),p-float(k))

func publish() -> void:
	if material==null: return
	material.set_shader_parameter("frames",Vector2(current.x,current.y)); material.set_shader_parameter("frame_mix",current.z)
	material.set_shader_parameter("previous_frames",Vector2(previous.x,previous.y)); material.set_shader_parameter("previous_mix",previous.z)
	material.set_shader_parameter("transition",smoothstep(0.0,1.0,blend_time)); material.set_shader_parameter("broken_mask",broken_mask)

func advance(dt: float,requested: String,speed: float=0.0) -> void:
	if material==null: return
	if dead:
		death_time=minf(1.8,death_time+dt); elapsed=death_time
	else:
		if requested!=clip:
			previous=current; clip=requested; elapsed=0.0; blend_time=0.0
		var nominal := float(data["clips"][clip]["speed"])
		elapsed+=dt*(clampf(speed/nominal,0.0,1.5) if nominal>0.0 else 1.0)
	current=sample(clip,elapsed); blend_time=minf(1.0,blend_time+dt/0.16); publish()

func die(alternative: int=2) -> void:
	if dead: return
	dead=true; previous=current; blend_time=0.0; death_time=0.0; elapsed=0.0
	clip="death_side" if alternative==1 else "death_collapse"

func detach_plate(index: int) -> void:
	if index>=0 and index<14: broken_mask|=1<<index; publish()
