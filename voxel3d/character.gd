extends Node3D
# TAMU V14 original model and continuous locomotion, +Z forward, metres.
# The gameplay actor owns position; this node is presentation only.
const Data = preload("res://voxel3d/character_data.gd")
const JOINTS := ["pelvis","torso","head","arm_l","elbow_l","wrist_l","leg_l","knee_l","ankle_l","arm_r","elbow_r","wrist_r","leg_r","knee_r","ankle_r"]
const PARENTS := [-1,0,1,1,3,4,0,6,7,1,9,10,0,12,13]
const PIVOTS := [Vector3(0,0.6,0),Vector3(0,0.6,0),Vector3(0,1.15,0),Vector3(-0.3,1.1,0),Vector3(-0.3,0.925,0),Vector3(-0.3,0.775,0),Vector3(-0.125,0.6,0),Vector3(-0.125,0.35,0),Vector3(-0.125,0.15,0),Vector3(0.3,1.1,0),Vector3(0.3,0.925,0),Vector3(0.3,0.775,0),Vector3(0.125,0.6,0),Vector3(0.125,0.35,0),Vector3(0.125,0.15,0)]
const PART_BONES := [2,1,3,9,6,12]
const UPPER := 0.25
const LOWER := 0.20
const MAX_REACH := 0.448
static var cached_mesh: ArrayMesh
static var cached_material: StandardMaterial3D
var rig := Skeleton3D.new()
var model := MeshInstance3D.new()
var initialized := false
var last_pose := Vector3.ZERO
var heading := 0.0
var filtered_velocity := Vector3.ZERO
var clock := 0.0
var foot: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
var foot_yaw: Array[float] = [0.0,0.0]
var foot_pitch: Array[float] = [0.0,0.0]
var swing := -1
var next_side := 0
var step_index := 0
var progress := 0.0
var step_distance := 0.24
var duration := 0.3
var start_foot := Vector3.ZERO
var end_foot := Vector3.ZERO
var start_yaw := 0.0
var end_yaw := 0.0
var step_peak := 0.0
var upper_pose := Vector3.ZERO
var upper_velocity := Vector3.ZERO
var head_pose := Vector3.ZERO
var head_velocity := Vector3.ZERO
var arms_pose := Vector3.ZERO
var arms_velocity := Vector3.ZERO
var wrist_pose := Vector3.ZERO
var wrist_velocity := Vector3.ZERO
var sway_pose := Vector3.ZERO
var sway_velocity := Vector3.ZERO
var reach_clamps := 0

func _ready() -> void:
	rig.name = "CharacterSkeleton"
	add_child(rig)
	for i: int in range(JOINTS.size()):
		rig.add_bone(String(JOINTS[i]))
		var p: int = int(PARENTS[i])
		if p >= 0: rig.set_bone_parent(i,p)
		var origin: Vector3 = PIVOTS[i]
		if p >= 0: origin -= PIVOTS[p]
		rig.set_bone_rest(i,Transform3D(Basis.IDENTITY,origin))
	rig.reset_bone_poses()
	model.name = "CharacterMesh"
	rig.add_child(model)
	model.mesh = source_mesh()
	model.skin = rig.create_skin_from_rest_transforms()
	model.skeleton = NodePath("..")
	model.material_override = default_material()
	model.custom_aabb = AABB(Vector3(-0.8,-0.6,-0.8),Vector3(1.6,2.7,1.6))

# Blend bands are exactly the V12 prototype's split at elbow/wrist/knee/ankle.
static func influences(part: int, y: float) -> Vector3:
	var bone: int = int(PART_BONES[part])
	if part < 2: return Vector3(bone,0,1)
	var bands: Array = [[17.5,19.5],[15.0,16.0]] if part < 4 else [[6.0,8.0],[3.0,4.0]]
	for band: Array in bands:
		var lo: float = float(band[0])
		var hi: float = float(band[1])
		if y >= hi: break
		if y > lo: return Vector3(bone,bone+1,(y-lo)/(hi-lo))
		bone += 1
	return Vector3(bone,0,1)

static func source_mesh() -> ArrayMesh:
	if cached_mesh != null: return cached_mesh
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	for q: Array in Data.QUADS:
		var p: Array = q[3]
		var t: Array = q[4]
		var n := Vector3.ZERO
		n[int(q[1])] = float(q[2])
		var offset := vertices.size()
		for i: int in range(4):
			var v := Vector3(float(p[3*i]),float(p[3*i+1]),float(p[3*i+2]))
			var influence := influences(int(q[0]),v.y)
			vertices.append((v-Vector3(0.5,0,0))*0.05)
			normals.append(n)
			uv.append(Vector2(float(t[2*i]),float(t[2*i+1]))/256.0)
			bones.append_array(PackedInt32Array([int(influence.x),int(influence.y),0,0]))
			# Godot packs weights into UNORM16. Complement integer weights so
			# the read-back sum is exactly one, including half-weight joints.
			var w0 := roundi(influence.z*65535.0)
			var w1 := 65535-w0
			weights.append_array(PackedFloat32Array([float(w0)/65535.0,float(w1)/65535.0,0,0]))
		# Godot front faces are clockwise; source quads are counterclockwise.
		indices.append_array(PackedInt32Array([offset,offset+2,offset+1,offset,offset+3,offset+2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_BONES]=bones
	arrays[Mesh.ARRAY_WEIGHTS]=weights
	arrays[Mesh.ARRAY_INDEX]=indices
	cached_mesh = ArrayMesh.new()
	cached_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return cached_mesh

# A deliberately simple, code-authored colour atlas. No external PNG/GLB.
# The 36 canonical face slots are independent of the changed physical silhouette.
static func rect_band(img: Image, r: Rect2i, top: float, bottom: float, colour: Color) -> void:
	var y := roundi(float(r.size.y)*top)
	var h := roundi(float(r.size.y)*bottom)-y
	if h > 0: img.fill_rect(Rect2i(r.position+Vector2i(0,y),Vector2i(r.size.x,h)),colour)

static func default_material() -> StandardMaterial3D:
	if cached_material != null: return cached_material
	var img := Image.create(256,256,false,Image.FORMAT_RGBA8)
	img.fill(Color("#b6a07c"))
	var skin := Color("#daa574")
	var shirt := Color("#c3b28d")
	var pants := Color("#575044")
	var belt := Color("#58412b")
	var boot := Color("#705334")
	for part: int in range(6):
		for f: int in range(6):
			var slot: Array = Data.SLOTS[part][f]
			var r := Rect2i(int(slot[0]),int(slot[1]),int(slot[2]),int(slot[3]))
			var col := skin if part == 0 else (shirt if part < 4 else pants)
			if part >= 4 and f == 5: col = Color("#4d3b2b")
			if (part == 2 or part == 3) and f == 5: col = skin
			if part == 1 and f == 5: col = pants
			img.fill_rect(r,col)
			if f >= 4: continue
			if part == 0 and f == 1:
				for x: int in [8,22]:
					img.fill_rect(Rect2i(r.position+Vector2i(x,13),Vector2i(3,7)),Color("#41362c"))
			if part == 1:
				rect_band(img,r,0.77,0.91,belt)
				rect_band(img,r,0.91,1.0,pants)
				if f == 1:
					img.fill_rect(Rect2i(r.position+Vector2i(10,0),Vector2i(7,5)),skin)
					img.fill_rect(Rect2i(r.position+Vector2i(12,5),Vector2i(3,3)),skin)
					img.fill_rect(Rect2i(r.position+Vector2i(11,24),Vector2i(5,3)),Color("#bb914e"))
			if part == 2 or part == 3:
				rect_band(img,r,0.56,0.67,Color("#b8a581"))
				rect_band(img,r,0.67,1.0,skin)
			if part >= 4:
				rect_band(img,r,0.74,0.82,Color("#84603b"))
				rect_band(img,r,0.82,0.93,boot)
				rect_band(img,r,0.93,1.0,Color("#4d3b2b"))
	cached_material = StandardMaterial3D.new()
	cached_material.albedo_texture = ImageTexture.create_from_image(img)
	cached_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	cached_material.roughness = 1.0
	return cached_material

# Future generated skins use the same atlas without changing any geometry.
func set_skin_texture(texture: Texture2D) -> void:
	if texture == null:
		model.material_override = default_material()
		return
	var mat := default_material().duplicate() as StandardMaterial3D
	mat.albedo_texture = texture
	model.material_override = mat

static func quint(u: float) -> float:
	var t := clampf(u,0,1)
	return t*t*t*(10.0+t*(-15.0+6.0*t))

# Actual 20 cm stepped support, not the smoothed actor height.
# Sample boot sole centre, sides, toe and heel (9 samples).
static func support(p: Vector3, yaw: float, floor_at: Callable) -> float:
	var b := Basis(Vector3.UP,yaw)
	var top := -INF
	for x: float in [-0.099,0.0,0.099]:
		for z: float in [-0.099,0.025,0.149]:
			top = maxf(top,float(floor_at.call(p+b*Vector3(x,0,z))))
	return top

func rest_foot(pose: Vector3, side: int) -> Vector3:
	return pose+Basis(Vector3.UP,heading)*Vector3(-0.125 if side == 0 else 0.125,0,0)

func reset_motion(pose: Vector3, floor_at: Callable) -> void:
	initialized = true
	last_pose = pose
	filtered_velocity = Vector3.ZERO
	clock = 0.0
	swing = -1
	next_side = 0
	step_index = 0
	progress = 0.0
	upper_pose = Vector3.ZERO
	upper_velocity = Vector3.ZERO
	head_pose = Vector3.ZERO
	head_velocity = Vector3.ZERO
	arms_pose = Vector3.ZERO
	arms_velocity = Vector3.ZERO
	wrist_pose = Vector3.ZERO
	wrist_velocity = Vector3.ZERO
	sway_pose = Vector3.ZERO
	sway_velocity = Vector3.ZERO
	for side: int in range(2):
		var p := rest_foot(pose,side)
		p.y = support(p,heading,floor_at)
		foot[side] = p
		foot_yaw[side] = heading
		foot_pitch[side] = 0.0
	rig.reset_bone_poses()
	apply_pose(pose,Vector3.ZERO,0.0,0.0,0.0)

func begin_step(pose: Vector3, side: int, velocity: Vector3, speed: float, floor_at: Callable) -> void:
	swing = side
	progress = 0.0
	step_distance = lerpf(0.22,0.44,smoothstep(0.6,3.0,speed))
	duration = clampf(step_distance/maxf(speed,0.65),0.095,0.34)
	start_foot = foot[side]
	start_yaw = foot_yaw[side]
	end_yaw = heading
	end_foot = rest_foot(pose,side)
	if speed > 0.04:
		# Predict the landing root, then place ahead for the next support interval.
		var travel := velocity.normalized()*minf(speed*duration,0.44)
		end_foot += travel+velocity.normalized()*minf(step_distance*0.45,0.20)
	end_foot.y = support(end_foot,end_yaw,floor_at)
	step_peak = maxf(start_foot.y,end_foot.y)
	for i: int in range(1,8):
		var u := float(i)/8.0
		step_peak = maxf(step_peak,support(start_foot.lerp(end_foot,u),lerp_angle(start_yaw,end_yaw,u),floor_at))

func advance(pose: Vector3, delta: float, floor_at: Callable) -> void:
	if delta <= 0.0: return
	var displacement := pose-last_pose
	displacement.y = 0.0
	if not initialized or displacement.length() > 0.8:
		reset_motion(pose,floor_at)
		return
	last_pose = pose
	var distance := displacement.length()
	var velocity := displacement/maxf(delta,0.001)
	var speed := velocity.length()
	var dt := minf(delta,0.05)
	clock += dt
	var old_velocity := filtered_velocity
	filtered_velocity = filtered_velocity.lerp(velocity,1.0-exp(-13.0*dt))
	if speed > 0.04:
		heading = lerp_angle(heading,atan2(velocity.x,velocity.z),1.0-exp(-18.0*dt))
	rotation.y = heading
	if swing >= 0:
		var pace := distance/maxf(step_distance,0.01)
		if speed < 0.04: pace = dt/duration
		else: pace = maxf(pace,0.35*dt/duration)
		progress = minf(1.0,progress+pace)
		var u := progress
		var t := quint(u)
		var rise := absf(start_foot.y-end_foot.y)>0.001 or step_peak>maxf(start_foot.y,end_foot.y)+0.001
		var lift := lerpf(0.055,0.14,smoothstep(0.6,3.0,speed))
		var height: float
		if rise:
			t = quint((u-0.22)/0.56)
			var peak := step_peak+lift
			height = start_foot.y+(peak-start_foot.y)*quint(u/0.22)-(peak-end_foot.y)*quint((u-0.78)/0.22)
			foot_pitch[swing] = 0.0
		else:
			height = lerpf(start_foot.y,end_foot.y,t)+lift*64.0*pow(u,3)*pow(1.0-u,3)
			foot_pitch[swing] = deg_to_rad(16.0)*sin(TAU*u)*pow(sin(PI*u),2)
		foot[swing] = start_foot.lerp(end_foot,t)
		foot[swing].y = height
		foot_yaw[swing] = lerp_angle(start_yaw,end_yaw,t)
		if progress >= 1.0:
			foot[swing] = end_foot
			foot_yaw[swing] = end_yaw
			foot_pitch[swing] = 0.0
			next_side = 1-swing
			swing = -1
			step_index += 1
			progress = 0.0
	if swing < 0:
		if speed > 0.04:
			begin_step(pose,next_side,velocity,speed,floor_at)
		else:
			var side := -1
			var error := 0.025
			for i: int in range(2):
				var diff := rest_foot(pose,i)-foot[i]
				diff.y = 0
				var amount := diff.length()+0.06*absf(wrapf(heading-foot_yaw[i],-PI,PI))
				if amount > error:
					side = i
					error = amount
			if side >= 0: begin_step(pose,side,Vector3.ZERO,0.0,floor_at)
	# Re-evaluate only planted ground height (terrain edits), not their XZ anchor.
	for i: int in range(2):
		if i != swing: foot[i].y = support(foot[i],foot_yaw[i],floor_at)
	var acceleration := (filtered_velocity-old_velocity)/maxf(dt,0.001)
	var amp := clampf(filtered_velocity.length()/0.65,0,1)
	var run := smoothstep(0.8,2.7,filtered_velocity.length())
	var phase := (float(step_index)+progress)*PI
	apply_pose(pose,acceleration,amp,run,dt)

# Exact critically damped spring, continuous and frame-rate independent for
# a constant target over dt. Do not apply springs to locked foot positions.
static func spring(x: Vector3, v: Vector3, target: Vector3, omega: float, dt: float) -> Array[Vector3]:
	var d := x-target
	var b := v+omega*d
	var e := exp(-omega*dt)
	return [target+(d+b*dt)*e,(v-omega*b*dt)*e]

static func rotvec(degrees: Vector3) -> Quaternion:
	var a := degrees*PI/180.0
	return Quaternion(a.normalized(),a.length()) if a.length_squared()>0.00000001 else Quaternion.IDENTITY

func apply_pose(pose: Vector3, acceleration: Vector3, amp: float, run: float, dt: float) -> void:
	var phase := (float(step_index)+progress)*PI
	var wave := sin(phase)
	var wave2 := cos(phase)
	var inverse := Basis(Vector3.UP,-heading)
	var acc := inverse*acceleration
	var target := Vector3(amp*(2.0+7.0*run)+clampf(acc.z*2.2,-7,8),amp*wave*5.0,amp*wave2*2.3+clampf(-acc.x*1.2,-5,5))
	target.x += 0.35*sin(TAU*0.28*clock)*(1.0-amp)
	target.z += 0.5*sin(TAU*0.19*clock)*(1.0-amp)
	var r := spring(upper_pose,upper_velocity,target,14.0,dt)
	upper_pose=r[0]
	upper_velocity=r[1]
	r=spring(head_pose,head_velocity,-upper_pose*0.82,20.0,dt)
	head_pose=r[0]
	head_velocity=r[1]
	r=spring(arms_pose,arms_velocity,Vector3(amp*(23.0+18.0*run)*wave,amp*(2.0+5.0*run)*wave,0),17.0,dt)
	arms_pose=r[0]
	arms_velocity=r[1]
	r=spring(wrist_pose,wrist_velocity,arms_pose*0.15,10.0,dt)
	wrist_pose=r[0]
	wrist_velocity=r[1]
	r=spring(sway_pose,sway_velocity,Vector3(amp*wave2*0.019,0,0),15.0,dt)
	sway_pose=r[0]
	sway_velocity=r[1]
	var ankles: Array[Vector3] = []
	var desired: Array[Quaternion] = []
	for i: int in range(2):
		var pitch := foot_pitch[i]
		var b := Basis(Vector3.RIGHT,pitch)
		var min_y := INF
		for y: float in [-0.15,0.0]:
			for z: float in [-0.1,0.15]:
				min_y = minf(min_y,(b*Vector3(0,y,z)).y)
		var p := foot[i]
		p.y -= min_y
		ankles.append(inverse*(p-pose))
		desired.append(Quaternion(Vector3.UP,foot_yaw[i]-heading)*Quaternion(Vector3.RIGHT,pitch))
	var base_y := minf(foot[0].y,foot[1].y)+0.35*absf(foot[0].y-foot[1].y)-pose.y
	var hip_y := base_y+0.5925-0.029*amp-0.024*run+0.005*amp*cos(phase*2.0)
	for i: int in range(2):
		var hip_x := sway_pose.x+(-0.125 if i == 0 else 0.125)
		var horizontal := Vector2(ankles[i].x-hip_x,ankles[i].z).length_squared()
		hip_y = minf(hip_y,ankles[i].y+sqrt(maxf(0.0,MAX_REACH*MAX_REACH-horizontal)))
	rig.set_bone_pose_position(0,Vector3(sway_pose.x,hip_y,0))
	rig.set_bone_pose_rotation(1,rotvec(upper_pose))
	rig.set_bone_pose_rotation(2,rotvec(head_pose))
	for i: int in range(2):
		var leg := 6 if i == 0 else 12
		var arm := 3 if i == 0 else 9
		var sign_side := 1.0 if i == 0 else -1.0
		var hip := Vector3(sway_pose.x-0.125*sign_side,hip_y,0)
		var v := ankles[i]-hip
		var length := v.length()
		var reach := clampf(length,absf(UPPER-LOWER)+0.001,MAX_REACH+0.0005)
		if absf(reach-length)>0.001: reach_clamps+=1
		var direction := v.normalized() if length>0.00001 else Vector3.DOWN
		var forward := Vector3(0,0,1)
		var bend := forward-direction*direction.dot(forward)
		if bend.length_squared()<0.00001: bend=Vector3.RIGHT-direction*direction.x
		bend=bend.normalized()
		var along := (UPPER*UPPER-LOWER*LOWER+reach*reach)/(2.0*reach)
		var knee := direction*along+bend*sqrt(maxf(0.0,UPPER*UPPER-along*along))
		var thigh := Quaternion(Vector3.DOWN,knee.normalized())
		var shin := Quaternion(Vector3.DOWN,(direction*reach-knee).normalized())
		rig.set_bone_pose_rotation(leg,thigh)
		rig.set_bone_pose_rotation(leg+1,thigh.inverse()*shin)
		rig.set_bone_pose_rotation(leg+2,shin.inverse()*desired[i])
		var swing_angle := sign_side*arms_pose.x
		rig.set_bone_pose_rotation(arm,rotvec(Vector3(swing_angle+2.0*amp+5.0*run,sign_side*arms_pose.y*0.25,-sign_side*(2.0+1.5*run))))
		rig.set_bone_pose_rotation(arm+1,rotvec(Vector3(-6.0-12.0*amp-36.0*run+0.22*swing_angle,0,0)))
		rig.set_bone_pose_rotation(arm+2,rotvec(Vector3(sign_side*wrist_pose.x,0,0)))
