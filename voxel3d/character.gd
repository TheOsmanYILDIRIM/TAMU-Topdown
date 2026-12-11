extends Node3D
# TAMU V16.1 non-crossing lateral locomotion, +Z forward, metres.
# The gameplay actor owns position; this node is presentation only.
const Data = preload("res://voxel3d/character_data.gd")
const ActionPlayer = preload("res://voxel3d/o01_action_player.gd")
var action_player := ActionPlayer.new()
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
var facing_target := 0.0
var turn_rate := 0.0
var direction_blend := Vector3.ZERO
var direction_velocity := Vector3.ZERO
var turn_steps := 0
var facing_locked := false
var lateral_mode := false
var lateral_lead := 1
var lateral_next := 1
var lateral_phase := 0.0
const LATERAL_HALF_STANCE := 0.20
const LATERAL_MIN_GAP := 0.265
var filtered_velocity := Vector3.ZERO
var clock := 0.0
var foot: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
var foot_yaw: Array[float] = [0.0,0.0]
var foot_pitch: Array[float] = [0.0,0.0]
# Independent leg cycles; duty below 0.5 permits running flight.
var swinging: Array[bool] = [false,false]
var swing_u: Array[float] = [0.0,0.0]
var swing_span: Array[float] = [0.24,0.24]
var starts: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
var ends: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
var start_yaws: Array[float] = [0.0,0.0]
var end_yaws: Array[float] = [0.0,0.0]
var peaks: Array[float] = [0.0,0.0]
var step_clock := 0.0
var gait_phase := 0.0
var moving := false
var next_side := 0
var step_index := 0
var launch_count := 0
var emergency_steps := 0
var stance_clamps := 0
var ground_y := 0.0
var swing := -1 # Diagnostic compatibility; contacts use is_planted().
var pelvis_shift := Vector3.ZERO
var pelvis_shift_velocity := Vector3.ZERO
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
static var death_samples: Array = []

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
	action_player.setup(self,rig)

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
	var width := LATERAL_HALF_STANCE if lateral_mode else 0.125
	return pose+Basis(Vector3.UP,heading)*Vector3(-width if side == 0 else width,0,0)

# x: distance between consecutive footfalls (m); y: stance duty per leg.
# Cadence calibrated for actual game speed (4.5 m/s), not offline V14 demo.
static func gait_profile(speed: float) -> Vector2:
	var cadence: float
	var duty: float
	if speed <= 0.65:
		cadence = 1.8
		duty = 0.64
	elif speed <= 1.4:
		cadence = lerpf(1.8,2.55,(speed-0.65)/0.75)
		duty = 0.64
	elif speed <= 2.475:
		var blend := (speed-1.4)/1.075
		cadence = lerpf(2.55,3.4,blend)
		duty = lerpf(0.64,0.48,blend)
	else:
		var blend := clampf((speed-2.475)/2.025,0.0,1.0)
		cadence = lerpf(3.4,4.5,blend)
		duty = lerpf(0.48,0.32,blend)
	return Vector2(clampf(speed/cadence,0.20,1.0),duty)

# Integrated smoothstep velocity ramps: zero endpoint velocity, almost
# linear mid-swing. Avoids the long reach of a full quintic position curve.
static func swing_curve(u: float) -> float:
	const RAMP := 0.14
	var t := clampf(u,0.0,1.0)
	if t < RAMP:
		var a := t/RAMP
		return RAMP*(a*a*a-0.5*a*a*a*a)/(1.0-RAMP)
	if t > 1.0-RAMP:
		var a := (1.0-t)/RAMP
		return 1.0-RAMP*(a*a*a-0.5*a*a*a*a)/(1.0-RAMP)
	return (t-0.5*RAMP)/(1.0-RAMP)

func is_planted(side: int) -> bool:
	return not swinging[side]

# Local direction weights are continuous, not eight snapped animations.
# Forward/backward and sideways components blend smoothly through diagonals.
static func local_motion(velocity: Vector3, yaw: float) -> Vector3:
	var v := velocity
	v.y=0.0
	return Basis(Vector3.UP,-yaw)*v.normalized() if v.length_squared()>0.0016 else Vector3.ZERO

# A lateral pair is a lead step then a close step. Unlike a forward gait,
# the two feet are not half a cycle apart (which would cross the legs).
# x is half of the pair's travelled distance; y is each foot's stance duty.
static func lateral_profile(speed: float) -> Vector2:
	var cycle := clampf(0.32+0.25*speed,0.40,1.45)
	var duty: float
	if speed<=0.65:
		duty=0.76
	elif speed<=1.4:
		duty=lerpf(0.76,0.64,(speed-0.65)/0.75)
	elif speed<=2.475:
		duty=lerpf(0.64,0.44,(speed-1.4)/1.075)
	else:
		duty=lerpf(0.44,0.30,clampf((speed-2.475)/2.025,0.0,1.0))
	return Vector2(cycle*0.5,duty)

func directional_profile(velocity: Vector3) -> Vector2:
	if lateral_mode: return lateral_profile(velocity.length())
	var profile := gait_profile(velocity.length())
	if not facing_locked: return profile
	var direction := local_motion(velocity,heading)
	# Shorter lateral/backward steps, retaining the real gameplay speed.
	# Do not change the established forward gait.
	var side := absf(direction.x)
	var back := maxf(0.0,-direction.z)
	profile.x *= 1.0-0.17*side-0.10*back
	profile.y = lerpf(profile.y,minf(profile.y,0.44),smoothstep(1.5,3.5,velocity.length())*side)
	return profile

func desired_foot_yaw(velocity: Vector3) -> float:
	if not facing_locked or velocity.length_squared()<0.0016: return heading
	var direction := local_motion(velocity,heading)
	if lateral_mode: return heading+deg_to_rad(7.0)*direction.x*absf(direction.z)
	return heading+deg_to_rad(22.0)*direction.x*(0.5+0.5*maxf(0.0,direction.z))

func update_heading(target: float, speed: float, dt: float) -> void:
	var old := heading
	var error := wrapf(target-heading,-PI,PI)
	var limit := deg_to_rad(420.0 if speed>0.04 else 155.0)*dt
	var step := clampf(error*(1.0-exp(-18.0*dt)), -limit,limit)
	# Stationary turns are paced by planted foot orientation. Lift and
	# reposition a foot before exceeding the allowed twist.
	if speed<=0.04:
		for side: int in range(2):
			if not is_planted(side): continue
			var twist := wrapf(heading-foot_yaw[side],-PI,PI)
			var budget := deg_to_rad(48.0)
			step=clampf(step,minf(0.0,-budget-twist),maxf(0.0,budget-twist))
	heading=wrapf(heading+step,-PI,PI)
	turn_rate=lerpf(turn_rate,wrapf(heading-old,-PI,PI)/maxf(dt,0.001),1.0-exp(-14.0*dt))

func reset_motion(pose: Vector3, floor_at: Callable) -> void:
	initialized = true
	last_pose = pose
	filtered_velocity = Vector3.ZERO
	facing_target=heading
	turn_rate=0.0
	direction_blend=Vector3.ZERO
	direction_velocity=Vector3.ZERO
	turn_steps=0
	facing_locked=false
	lateral_mode=false
	lateral_lead=1
	lateral_next=1
	lateral_phase=0.0
	clock = 0.0
	swing = -1
	next_side = 0
	step_index = 0
	launch_count = 0
	emergency_steps = 0
	reach_clamps = 0
	stance_clamps = 0
	moving = false
	step_clock = 0.0
	gait_phase = 0.0
	pelvis_shift = Vector3.ZERO
	pelvis_shift_velocity = Vector3.ZERO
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
	ground_y = float(floor_at.call(pose))
	for side: int in range(2):
		var p := rest_foot(pose,side)
		p.y = support(p,heading,floor_at)
		foot[side] = p
		foot_yaw[side] = heading
		foot_pitch[side] = 0.0
		swinging[side] = false
		swing_u[side] = 0.0
		starts[side] = p
		ends[side] = p
		peaks[side] = p.y
	rig.reset_bone_poses()
	action_player.clear_props()
	rotation.y = heading
	apply_pose(pose,Vector3.ZERO,0.0,0.0,0.0)

func update_landing(side: int, target: Vector3, yaw: float, floor_at: Callable) -> void:
	target.y = support(target,yaw,floor_at)
	ends[side] = target
	end_yaws[side] = yaw
	peaks[side] = maxf(peaks[side],target.y)
	# Swept sole samples only on launch / meaningful target changes.
	for i: int in range(1,8):
		var u := float(i)/8.0
		peaks[side] = maxf(peaks[side],support(starts[side].lerp(target,u),lerp_angle(start_yaws[side],yaw,u),floor_at))

func begin_step(pose: Vector3, side: int, velocity: Vector3, profile: Vector2, first: bool, floor_at: Callable) -> void:
	var speed := velocity.length()
	swinging[side] = true
	swing_u[side] = 0.0
	swing_span[side] = maxf(0.10,profile.x*(1.0-profile.y)*(1.0 if first and not lateral_mode else 2.0))
	starts[side] = foot[side]
	start_yaws[side] = foot_yaw[side]
	peaks[side] = foot[side].y
	var target := rest_foot(pose,side)
	if speed > 0.04:
		target += velocity.normalized()*(swing_span[side]+profile.x*profile.y)
	update_landing(side,target,desired_foot_yaw(velocity),floor_at)
	launch_count += 1
	if speed<=0.04 and absf(wrapf(heading-foot_yaw[side],-PI,PI))>0.15: turn_steps+=1

func advance_step(pose: Vector3, side: int, velocity: Vector3, profile: Vector2, distance: float, dt: float, floor_at: Callable) -> void:
	if not swinging[side]: return
	var speed := velocity.length()
	var pace := distance/swing_span[side] if speed>0.04 else dt/0.20
	var u := minf(1.0,swing_u[side]+pace)
	swing_u[side] = u
	# Constant velocity gives a fixed predicted landing point in world space.
	var target := rest_foot(pose,side)
	if speed > 0.04:
		target += velocity.normalized()*(swing_span[side]*(1.0-u)+profile.x*profile.y)
	var old_end := ends[side]
	var difference := Vector2(target.x-old_end.x,target.z-old_end.z).length()
	var target_yaw := desired_foot_yaw(velocity)
	var turn := absf(wrapf(target_yaw-end_yaws[side],-PI,PI))
	if difference > 0.045 or turn > 0.16:
		var updated := old_end.lerp(target,1.0-exp(-24.0*dt))
		update_landing(side,updated,lerp_angle(end_yaws[side],target_yaw,1.0-exp(-24.0*dt)),floor_at)
	var a := starts[side]
	var b := ends[side]
	var rise := absf(a.y-b.y)>0.001 or peaks[side]>maxf(a.y,b.y)+0.001
	var lift := lerpf(0.055,0.15,smoothstep(0.7,4.5,speed))
	var blend := swing_curve(u)
	var height: float
	if rise:
		blend = swing_curve(clampf((u-0.20)/0.60,0.0,1.0))
		var peak := peaks[side]+lift
		height = a.y+(peak-a.y)*quint(u/0.20)-(peak-b.y)*quint((u-0.80)/0.20)
		foot_pitch[side] = 0.0
	else:
		height = lerpf(a.y,b.y,blend)+lift*64.0*pow(u,3)*pow(1.0-u,3)
		foot_pitch[side] = deg_to_rad(lerpf(12.0,23.0,smoothstep(1.4,4.5,speed)))*sin(TAU*u)*pow(sin(PI*u),2)
	foot[side] = a.lerp(b,blend)
	foot[side].y = height
	foot_yaw[side] = lerp_angle(start_yaws[side],end_yaws[side],blend)
	if u >= 1.0:
		foot[side] = b
		foot_yaw[side] = end_yaws[side]
		foot_pitch[side] = 0.0
		swinging[side] = false
		step_index += 1

# Resolve only airborne feet (including their just-landed frame). Never
# slide a previously planted world-space anchor to fake separation.
func separate_lateral_feet(old_left: bool, old_right: bool, floor_at: Callable) -> void:
	var axis := Basis(Vector3.UP,heading)*Vector3.RIGHT
	var gap := (foot[1]-foot[0]).dot(axis)
	if gap>=LATERAL_MIN_GAP: return
	var can_l := old_left or swinging[0]
	var can_r := old_right or swinging[1]
	if not can_l and not can_r: return
	var correction := LATERAL_MIN_GAP-gap
	for i: int in range(2):
		if (i==0 and not can_l) or (i==1 and not can_r): continue
		foot[i] += axis*correction*(-1.0 if i==0 else 1.0)*(0.5 if can_l and can_r else 1.0)
		var floor_y := support(foot[i],foot_yaw[i],floor_at)
		if swinging[i]:
			foot[i].y=maxf(foot[i].y,floor_y)
		else:
			foot[i].y=floor_y
			ends[i]=foot[i]

func lateral_tick(pose: Vector3, velocity: Vector3, profile: Vector2, distance: float, floor_at: Callable) -> void:
	var cycle := profile.x*2.0
	var local := local_motion(velocity,heading)
	var lead := 1 if local.x>0.0 else 0
	# Stagger the trailing step by <=11.5 cm of lateral travel. Shorter
	# at running speeds, yielding a side gallop rather than crossover.
	var lag := minf(1.0-profile.y,0.115/(cycle*maxf(absf(local.x),0.65)))
	if not moving or lead!=lateral_lead:
		lateral_lead=lead
		lateral_next=lead
		lateral_phase=1.0
		moving=true
	else:
		lateral_phase+=distance/cycle
	if lateral_next==lateral_lead:
		if lateral_phase>=1.0 and not swinging[lateral_lead]:
			begin_step(pose,lateral_lead,velocity,profile,false,floor_at)
			lateral_phase=0.0
			lateral_next=1-lateral_lead
	elif lateral_phase>=lag and not swinging[lateral_next]:
		begin_step(pose,lateral_next,velocity,profile,false,floor_at)
		lateral_next=lateral_lead
	gait_phase=fposmod(lateral_phase*TAU,TAU)
	# A sharp speed change can exhaust support; release rather than slide.
	for side: int in range(2):
		if swinging[side]: continue
		var diff := foot[side]-rest_foot(pose,side)
		diff.y=0.0
		if diff.length()>0.39:
			begin_step(pose,side,velocity,profile,false,floor_at)
			emergency_steps+=1

func gait_tick(pose: Vector3, velocity: Vector3, distance: float, dt: float, floor_at: Callable) -> void:
	var speed := velocity.length()
	var local := local_motion(velocity,heading)
	var was_lateral := lateral_mode
	lateral_mode=facing_locked and speed>0.04 and absf(local.x)>(0.42 if lateral_mode else 0.55)
	if lateral_mode!=was_lateral:
		moving=false
		step_clock=0.0
	var profile := directional_profile(velocity)
	var old_left := swinging[0]
	var old_right := swinging[1]
	for side: int in range(2):
		advance_step(pose,side,velocity,profile,distance,dt,floor_at)
	if lateral_mode:
		lateral_tick(pose,velocity,profile,distance,floor_at)
		separate_lateral_feet(old_left,old_right,floor_at)
		return
	if was_lateral: separate_lateral_feet(old_left,old_right,floor_at)
	if speed > 0.04:
		gait_phase = fposmod(gait_phase+PI*distance/profile.x,TAU)
		if not moving:
			var side := next_side
			if swinging[side]: side=1-side
			if not swinging[side]:
				begin_step(pose,side,velocity,profile,true,floor_at)
				next_side=1-side
				step_clock=1.0-profile.y
				gait_phase=fposmod(PI*(float(side)+step_clock),TAU)
				moving=true
		else:
			step_clock += distance/profile.x
			if step_clock >= 1.0 and not swinging[next_side]:
				step_clock = fposmod(step_clock,1.0)
				begin_step(pose,next_side,velocity,profile,false,floor_at)
				next_side=1-next_side
		# Release a stance at its reach limit instead of dragging its anchor.
		for side: int in range(2):
			if swinging[side]: continue
			var diff := foot[side]-rest_foot(pose,side)
			diff.y=0.0
			if diff.length()>0.39:
				begin_step(pose,side,velocity,profile,false,floor_at)
				next_side=1-side
				step_clock=0.0
				gait_phase=PI*float(side)
				emergency_steps+=1
	else:
		moving=false
		step_clock=0.0
		if not swinging[0] and not swinging[1]:
			var side := -1
			var error := 0.020
			for i: int in range(2):
				var diff := rest_foot(pose,i)-foot[i]
				diff.y=0.0
				var amount := diff.length()+0.10*absf(wrapf(heading-foot_yaw[i],-PI,PI))
				if amount>error:
					error=amount
					side=i
			if side>=0: begin_step(pose,side,Vector3.ZERO,profile,false,floor_at)

func advance(pose: Vector3, delta: float, floor_at: Callable, look_yaw: float=NAN) -> void:
	if delta <= 0.0: return
	var displacement := pose-last_pose
	displacement.y=0.0
	if not initialized or displacement.length()>0.8:
		reset_motion(pose,floor_at)
		return
	var previous_pose := last_pose
	last_pose=pose
	var distance := displacement.length()
	var velocity := displacement/maxf(delta,0.001)
	var speed := velocity.length()
	var dt := minf(delta,0.10)
	clock+=dt
	var old_velocity := filtered_velocity
	filtered_velocity=filtered_velocity.lerp(velocity,1.0-exp(-13.0*dt))
	facing_locked=is_finite(look_yaw)
	if facing_locked: facing_target=look_yaw
	elif speed>0.04: facing_target=atan2(velocity.x,velocity.z)
	else: facing_target=heading
	# Preserve event ordering at 30/60/120 Hz; pose the rig once per frame.
	var substeps := clampi(ceili(dt*120.0-0.00001),1,12)
	for i: int in range(substeps):
		var sub_dt := dt/float(substeps)
		update_heading(facing_target,speed,sub_dt)
		gait_tick(previous_pose.lerp(pose,float(i+1)/float(substeps)),velocity,distance/float(substeps),sub_dt,floor_at)
	rotation.y=heading
	swing=-1
	for i: int in range(2):
		if swinging[i]:
			if swing<0: swing=i
		else:
			foot[i].y=support(foot[i],foot_yaw[i],floor_at)
	ground_y=float(floor_at.call(pose))
	var acceleration := (filtered_velocity-old_velocity)/maxf(dt,0.001)
	var amp := clampf(filtered_velocity.length()/0.65,0.0,1.0)
	var run := smoothstep(1.2,4.5,filtered_velocity.length())
	apply_pose(pose,acceleration,amp,run,dt)
	# Approved source upper-body track; live terrain IK retains ground contacts.
	if speed>0.04:
		var local := local_motion(velocity,heading)
		var clip := "walk_0p65" if speed<1.0 else "walk_1p4" if speed<1.95 else "run_2p475" if speed<3.4 else "run_4p5"
		if lateral_mode:
			clip="strafe_"+("0p65" if speed<1.0 else "1p4" if speed<1.95 else "2p475" if speed<3.4 else "4p5")+("_r" if local.x>0.0 else "_l")
		if lateral_mode or local.z>0.25:
			action_player.apply_gait(clip,gait_phase/TAU,amp,facing_locked)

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
	var phase := gait_phase
	var wave := sin(phase)
	var wave2 := cos(phase)
	var inverse := Basis(Vector3.UP,-heading)
	var acc := inverse*acceleration
	var blend_target := local_motion(filtered_velocity,heading)
	var d := spring(direction_blend,direction_velocity,blend_target,19.0,dt)
	direction_blend=d[0]
	direction_velocity=d[1]
	var forward_weight := clampf(direction_blend.z,-1.0,1.0)
	var side_weight := clampf(direction_blend.x,-1.0,1.0)
	var turning := clampf(turn_rate/4.0,-1.0,1.0)
	var target := Vector3(amp*(2.0+7.0*run)*forward_weight+clampf(acc.z*2.2,-7,8),amp*wave*5.0+turning*9.0,amp*wave2*2.3+clampf(-acc.x*1.2,-5,5)-side_weight*amp*(3.0+4.0*run)-turning*3.0)
	target.x += 0.35*sin(TAU*0.28*clock)*(1.0-amp)
	target.z += 0.5*sin(TAU*0.19*clock)*(1.0-amp)
	var r := spring(upper_pose,upper_velocity,target,14.0,dt)
	upper_pose=r[0]
	upper_velocity=r[1]
	var look_offset := clampf(rad_to_deg(wrapf(facing_target-heading,-PI,PI)),-35.0,35.0)
	r=spring(head_pose,head_velocity,-upper_pose*0.82+Vector3(0,look_offset*0.65,0),20.0,dt)
	head_pose=r[0]
	head_velocity=r[1]
	r=spring(arms_pose,arms_velocity,Vector3(amp*(23.0+18.0*run)*wave*forward_weight,amp*(2.0+5.0*run)*wave,amp*side_weight*wave*7.0),17.0,dt)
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
	# Shift pelvis over support. Airborne feet do not pull it toward terrain.
	var support_count := 0
	var support_sum := Vector3.ZERO
	var support_height := 0.0
	for i: int in range(2):
		if is_planted(i):
			var rest_x := -0.125 if i==0 else 0.125
			support_sum += Vector3(ankles[i].x-rest_x,0,ankles[i].z)
			support_height += foot[i].y
			support_count += 1
	var target_shift := Vector3.ZERO
	if support_count>0:
		target_shift=(support_sum/float(support_count))*0.32
		if target_shift.length()>0.105: target_shift=target_shift.normalized()*0.105
	r=spring(pelvis_shift,pelvis_shift_velocity,target_shift,24.0,dt)
	pelvis_shift=r[0]
	pelvis_shift_velocity=r[1]
	var hip_offset := Vector3(sway_pose.x,0,0)+pelvis_shift
	# Bounded correction protects reach at sudden path turns.
	for i: int in range(2):
		if not is_planted(i): continue
		var rest_x := -0.125 if i==0 else 0.125
		var horizontal := Vector3(ankles[i].x-rest_x-hip_offset.x,0,ankles[i].z-hip_offset.z)
		if horizontal.length()>0.36:
			hip_offset += horizontal.normalized()*(horizontal.length()-0.36)
	if hip_offset.length()>0.17: hip_offset=hip_offset.normalized()*0.17
	var base_y := ground_y-pose.y
	if support_count>0: base_y=support_height/float(support_count)-pose.y
	var flight := 0.0
	if support_count==0:
		flight=0.035*run*sin(PI*minf(swing_u[0],swing_u[1]))
	var hip_y := base_y+0.5925-0.026*amp-0.045*run+0.009*amp*cos(phase*2.0)+flight
	for i: int in range(2):
		if not is_planted(i): continue
		var hip_x := hip_offset.x+(-0.125 if i==0 else 0.125)
		var horizontal := Vector2(ankles[i].x-hip_x,ankles[i].z-hip_offset.z).length_squared()
		hip_y=minf(hip_y,ankles[i].y+sqrt(maxf(0.0,MAX_REACH*MAX_REACH-horizontal)))
	rig.set_bone_pose_position(0,Vector3(hip_offset.x,hip_y,hip_offset.z))
	rig.set_bone_pose_rotation(0,Quaternion.IDENTITY)
	rig.set_bone_pose_rotation(1,rotvec(upper_pose))
	rig.set_bone_pose_rotation(2,rotvec(head_pose))
	for i: int in range(2):
		var leg := 6 if i == 0 else 12
		var arm := 3 if i == 0 else 9
		var sign_side := 1.0 if i == 0 else -1.0
		var hip := Vector3(hip_offset.x-0.125*sign_side,hip_y,hip_offset.z)
		var v := ankles[i]-hip
		var length := v.length()
		var reach := clampf(length,absf(UPPER-LOWER)+0.001,MAX_REACH+0.0005)
		if absf(reach-length)>0.001:
			reach_clamps+=1
			if is_planted(i): stance_clamps+=1
		var direction := v.normalized() if length>0.00001 else Vector3.DOWN
		var forward := Basis(Vector3.UP,wrapf(foot_yaw[i]-heading,-PI,PI))*Vector3(0,0,1)
		if lateral_mode: forward=(forward+Vector3(-sign_side*0.65,0,0)).normalized()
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
		if lateral_mode: swing_angle+=sign_side*amp*4.0*wave
		rig.set_bone_pose_rotation(arm,rotvec(Vector3(swing_angle+2.0*amp+5.0*run,sign_side*arms_pose.y*0.25,-sign_side*(2.0+1.5*run)+arms_pose.z)))
		rig.set_bone_pose_rotation(arm+1,rotvec(Vector3(-6.0-12.0*amp-36.0*run+0.22*swing_angle,0,0)))
		rig.set_bone_pose_rotation(arm+2,rotvec(Vector3(sign_side*wrist_pose.x,0,0)))

## Corpse placement against the actual terrain. Use canonical weighted vertices;
## only the visual pelvis moves, never the gameplay actor or navigation cell.
func settle_death_on_terrain(floor_at: Callable, settled: bool) -> float:
	if death_samples.is_empty():
		var seen: Dictionary={}
		for quad: Array in Data.QUADS:
			var part: int=int(quad[0])
			var raw: Array=quad[3]
			for i: int in range(4):
				var voxel := Vector3(float(raw[i*3]),float(raw[i*3+1]),float(raw[i*3+2]))
				var key := Vector4(part,voxel.x,voxel.y,voxel.z)
				if seen.has(key): continue
				seen[key]=true
				var influence := influences(part,voxel.y)
				death_samples.append([(voxel-Vector3(0.5,0,0))*0.05,int(influence.x),int(influence.y),float(roundi(influence.z*65535.0))/65535.0])
	rig.force_update_all_bone_transforms()
	var transforms: Array[Transform3D]=[]
	for i: int in range(15):
		transforms.append(rig.get_bone_global_pose(i)*Transform3D(Basis.IDENTITY,-PIVOTS[i]))
	var clearance := -INF
	for s: Array in death_samples:
		var v: Vector3=s[0]
		var w: float=s[3]
		var pos := to_global((transforms[int(s[1])]*v)*w+(transforms[int(s[2])]*v)*(1.0-w))
		clearance=maxf(clearance,float(floor_at.call(pos))-pos.y)
	var shift := clearance if settled else maxf(0.0,clearance)
	if is_finite(shift):
		rig.set_bone_pose_position(0,rig.get_bone_pose_position(0)+Vector3.UP*shift)
	model.custom_aabb=AABB(Vector3(-1.25,-0.7,-1.8),Vector3(2.5,3.0,3.6))
	return shift
