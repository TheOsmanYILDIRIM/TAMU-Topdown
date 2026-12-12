extends Node3D
const C = preload("res://voxel3d/mob_config.gd")
## C02 quadruped base: approved V05 voxel skin, V03 IK, death V01.
## Gameplay owns position. Render-only, 5 cm lattice, +Z forward.
const Data = preload("res://voxel3d/woodland_deer_data.gd")
const Step = preload("res://voxel3d/mob_step.gd")
const UNIT := 0.05
const LEGS := [[9,10,11],[15,16,17],[12,13,14],[18,19,20]]
const GAITS := {"walk":[1.10,0.70,6.0,1.05,[0.0,0.5,0.75,0.25],0.85,0.8],"trot":[0.70,0.55,12.4,1.6,[0.0,0.5,0.5,0.0],1.0,1.6],"run":[0.56,0.40,23.0,2.35,[0.0,0.08,0.50,0.58],1.25,3.0]}
static var cached_mesh: ArrayMesh
static var cached_material: StandardMaterial3D
var rig := Skeleton3D.new()
var model := MeshInstance3D.new()
var pivots: Array[Vector3] = []
var transforms: Array[Transform3D] = []
var clock := 0.0
var phase := 0.0
var amount := 0.0
var graze := 0.0
var death_time := -1.0
var last_position := Vector3.ZERO
var initialized := false
var precise_ground := true
var coarse_ground_y := 0.0
var heading := 0.0
var gait := "walk"
var planted: Array[bool] = [true,true,true,true]
var anchors: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]
var takeoff: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]
var landing: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]
var reach_error := 0.0
var last_points: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]
var settle_u: Array[float] = [-1.0,-1.0,-1.0,-1.0]
var settle_start: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]
var settle_end: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]

static func source_mesh() -> ArrayMesh:
	if cached_mesh != null: return cached_mesh
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for row: Array in Data.VERTICES:
		positions.append(Vector3(row[0],row[1],row[2])*UNIT)
		normals.append(Vector3(row[3],row[4],row[5]))
		uv.append(Vector2(row[6],row[7])/256.0)
		for k: int in range(4):
			bones.append(row[8+k])
			weights.append(float(row[12+k])/65535.0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=positions
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_BONES]=bones
	arrays[Mesh.ARRAY_WEIGHTS]=weights
	arrays[Mesh.ARRAY_INDEX]=PackedInt32Array(Data.INDICES)
	cached_mesh=ArrayMesh.new()
	cached_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return cached_mesh

static func skin_material() -> StandardMaterial3D:
	if cached_material == null:
		cached_material=StandardMaterial3D.new()
		cached_material.albedo_texture=preload("res://voxel3d/assets/woodland_deer_skin.webp")
		# Exact V05 padded atlas; no cross-island mip bleed.
		cached_material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR
		cached_material.roughness=1.0
	return cached_material

func _ready() -> void:
	rig.name="QuadrupedSkeleton"
	add_child(rig)
	for i: int in range(Data.NAMES.size()):
		var p: Array = Data.PIVOTS[i]
		pivots.append(Vector3(p[0],p[1],p[2]))
		rig.add_bone(Data.NAMES[i])
		var parent: int = Data.PARENTS[i]
		if parent>=0: rig.set_bone_parent(i,parent)
		var offset := pivots[i]-(pivots[parent] if parent>=0 else Vector3.ZERO)
		rig.set_bone_rest(i,Transform3D(Basis.IDENTITY,offset*UNIT))
	rig.reset_bone_poses()
	model.name="WoodlandDeerMesh"
	rig.add_child(model)
	model.mesh=source_mesh()
	model.skin=rig.create_skin_from_rest_transforms()
	model.skeleton=NodePath("..")
	model.material_override=skin_material()
	model.custom_aabb=AABB(Vector3(-1.1,-0.3,-1.2),Vector3(2.2,2.0,2.4))
	fk({},0.0)

static func _smooth_step(x: float) -> float:
	var u := clampf(x,0.0,1.0)
	return u*u*(3.0-2.0*u)

func fk(angles: Dictionary,lift: float) -> void:
	transforms.clear()
	for i: int in range(pivots.size()):
		var a: Vector3 = angles.get(i,Vector3.ZERO)
		var basis := Basis(Vector3.RIGHT,a.x)*Basis(Vector3.UP,a.y)*Basis(Vector3.BACK,a.z)
		var parent: int = Data.PARENTS[i]
		var offset := pivots[i]-(pivots[parent] if parent>=0 else Vector3.ZERO)
		var local := Transform3D(basis,offset)
		transforms.append(transforms[parent]*local if parent>=0 else Transform3D(basis,offset+Vector3.UP*lift))

# V03 analytic two-bone solve; lower hoof segment retains independently controlled pitch.
func solve_leg(index: int,foot: Vector3,tilt: float) -> float:
	var chain: Array = LEGS[index]
	var a: int = chain[0]; var b: int = chain[1]; var c: int = chain[2]
	var p: int = Data.PARENTS[a]
	var origin := transforms[p]*(pivots[a]-pivots[p])
	var v1 := pivots[b]-pivots[a]; var v2 := pivots[c]-pivots[b]
	var sole := Vector3(pivots[c].x,0.0,6.5 if index<2 else -5.5)-pivots[c]
	var rlow := Basis(Vector3.RIGHT,tilt)
	var local_min := INF
	for row: Array in Data.FEET[index]:
		var corner := Vector3(row[0],row[1],row[2])-pivots[c]
		local_min=minf(local_min,(rlow*corner).y)
	var target := Vector3(foot.x,foot.y-local_min,foot.z-(rlow*sole).z)-origin
	# Roll the sagittal plane to accommodate modest lateral offsets during turns.
	var roll := atan2(target.x,-target.y)
	var plane := Basis(Vector3.BACK,roll)
	var local_target := plane.inverse()*target
	var d := Vector2(local_target.y,local_target.z).length()
	var l1 := v1.length(); var l2 := v2.length()
	var dc := clampf(d,absf(l1-l2)+0.00001,l1+l2-0.00001)
	var theta := atan2(local_target.z,local_target.y)
	var beta := acos(clampf((l1*l1+dc*dc-l2*l2)/(2.0*l1*dc),-1.0,1.0))
	var cross := v1.y*v2.z-v1.z*v2.y
	var aa := theta-(beta if cross>=0.0 else -beta)
	var r1 := plane*Basis(Vector3.RIGHT,aa-atan2(v1.z,v1.y))
	var joint := origin+r1*v1
	var end := origin+target*(dc/maxf(d,0.00000001))
	var vv := plane.inverse()*(end-joint)
	var r2 := plane*Basis(Vector3.RIGHT,atan2(vv.z,vv.y)-atan2(v2.z,v2.y))
	transforms[a]=Transform3D(r1,origin)
	transforms[b]=Transform3D(r2,joint)
	transforms[c]=Transform3D(rlow,joint+r2*v2)
	return absf(d-dc)*UNIT

func apply_pose() -> void:
	for i: int in range(transforms.size()):
		var p: int = Data.PARENTS[i]
		var local := transforms[p].affine_inverse()*transforms[i] if p>=0 else transforms[i]
		rig.set_bone_pose_position(i,local.origin*UNIT)
		rig.set_bone_pose_rotation(i,local.basis.get_rotation_quaternion())

func rest_foot(index: int) -> Vector3:
	return Vector3(pivots[LEGS[index][2]].x,0.0,6.5 if index<2 else -5.5)

func ground_at(point: Vector3,floor_at: Callable) -> float:
	if not precise_ground: return coarse_ground_y
	var value := -INF
	var basis := Basis(Vector3.UP,heading)
	for x: float in [-0.04,0.04]:
		for z: float in [-0.045,0.045]:
			value=maxf(value,float(floor_at.call(point+basis*Vector3(x,0,z))))
	return value

# Render-only body support for a candidate one-voxel step. Four hoof
# footprints share the vertical displacement; physics keeps its exact cell.
func terrain_support_y(at: Vector3,floor_at: Callable) -> float:
	var basis := Basis(Vector3.UP,heading)
	var total := 0.0
	for i: int in range(4):
		total+=ground_at(at+basis*(rest_foot(i)*UNIT),floor_at)
	return clampf(total*0.25,at.y-0.12,at.y+0.12)

func terrain_root_y(at: Vector3,previous_y: float,dt: float,floor_at: Callable) -> float:
	return move_toward(previous_y,terrain_support_y(at,floor_at),maxf(dt,0.0)*0.75)

# Candidate explicit ledge gait. Use the exact hoof extents and existing
# IK chains, pitch the torso around its authored pivot, then lower the
# body by 3 cm for reach. No modification of source mesh or flat gait.
# Distance-keyed non-looping terrain clips. Same approved skin/rig, separate
# front/rear foot placements on the lower and upper tread.
const TERRAIN_CLIPS := ["step_up","step_down"]
const TERRAIN_HALF_SPAN := 0.70

func terrain_pose(name: String,at: Vector3,origin: Vector3,yaw: float,ground: Callable,base_gait: String="walk") -> void:
	if name not in TERRAIN_CLIPS or not GAITS.has(base_gait): return
	heading=yaw; rotation.y=yaw
	var basis := Basis(Vector3.UP,yaw)
	var inv := basis.inverse()
	var progress := (inv*(at-origin)).z
	var profile: Array=GAITS[base_gait]
	var stride := float(profile[0])*float(profile[2])*UNIT
	var duty := float(profile[1])
	var cycle := progress/stride
	var wave := TAU*cycle
	var contacts: Array[Vector4]=[]
	for i: int in range(4):
		var u := fposmod(cycle+float(profile[4][i]),1.0)
		var rest := rest_foot(i)*UNIT
		rest.z+=stride*duty*0.5
		contacts.append(Step.gait_contact(progress,rest,u,stride,duty,float(profile[3])*UNIT,origin,basis,0.05,0.075,ground))
	var front := (contacts[0].w+contacts[1].w)*0.5
	var rear := (contacts[2].w+contacts[3].w)*0.5
	var left := (contacts[0].w+contacts[2].w)*0.5
	var right := (contacts[1].w+contacts[3].w)*0.5
	var pitch := -atan2(front-rear,0.55)*1.3+deg_to_rad(float(profile[6]))*cos(wave)
	var roll := clampf(atan2(right-left,0.25),-0.16,0.16)
	var neck := -deg_to_rad(4.0 if base_gait=="walk" else (6.0 if base_gait=="trot" else 9.0))*cos(wave-1.0)
	var lift := ((front+rear)*0.5-at.y)/UNIT-float(profile[5])+0.10*sin(wave*2.0)
	var angles := {1:Vector3(pitch,0,roll),4:Vector3(neck,0,0),5:Vector3(-neck*0.8-pitch*0.7,0,0),6:Vector3(0,-0.055*sin(wave),0),7:Vector3(0,0.055*sin(wave),0),8:Vector3(0,0.09*sin(wave),0)}
	fk(angles,lift)
	# Keep the authored stride, adjust torso height for exact two-bone
	# reach on the split levels. No iterations and no leg scaling.
	var lower := -2.4; var upper := 2.4
	for i: int in range(4):
		var chain: Array=LEGS[i]
		var a: int=chain[0]; var b: int=chain[1]; var c: int=chain[2]
		var parent: int=Data.PARENTS[a]
		var hip := transforms[parent]*(pivots[a]-pivots[parent])
		var sole := Vector3(contacts[i].x,contacts[i].y,contacts[i].z)
		var goal := inv*(sole-at)/UNIT
		var min_y := INF
		for row: Array in Data.FEET[i]: min_y=minf(min_y,float(row[1])-pivots[c].y)
		goal.y-=min_y
		goal.z-=(rest_foot(i)-pivots[c]).z
		var horizontal := Vector2(goal.x-hip.x,goal.z-hip.z).length_squared()
		var l1 := pivots[a].distance_to(pivots[b]); var l2 := pivots[b].distance_to(pivots[c])
		var max_v := sqrt(maxf(0.0,pow(l1+l2-0.0001,2)-horizontal))
		var min_v := sqrt(maxf(0.0,pow(absf(l1-l2)+0.0001,2)-horizontal))
		lower=maxf(lower,goal.y+min_v-hip.y)
		upper=minf(upper,goal.y+max_v-hip.y)
	var correction := clampf(0.0,lower,upper) if lower<=upper else clampf((lower+upper)*0.5,-2.4,2.4)
	for i: int in range(transforms.size()): transforms[i].origin.y+=correction
	reach_error=0.0
	for i: int in range(4):
		var point := Vector3(contacts[i].x,contacts[i].y,contacts[i].z)
		last_points[i]=point
		reach_error=maxf(reach_error,solve_leg(i,inv*(point-at)/UNIT,0.0))
	apply_pose()

func ledge_pose(at: Vector3,origin: Vector3,yaw: float,floor_at: Callable) -> void:
	heading=yaw; rotation.y=yaw
	var basis := Basis(Vector3.UP,yaw)
	var progress := (basis.inverse()*(at-origin)).z
	var contacts: Array[Vector4]=[]
	for i: int in range(4):
		contacts.append(Step.contact(progress,rest_foot(i)*UNIT,i%2,origin,basis,0.05,0.075,floor_at,Step.STRIDE,0.04))
	var front := (contacts[0].w+contacts[1].w)*0.5
	var rear := (contacts[2].w+contacts[3].w)*0.5
	# Account for load transfer between the two sides as well as the
	# fore/rear height difference. Avoid over-folding the short foreleg.
	var left := (contacts[0].w+contacts[2].w)*0.5
	var right := (contacts[1].w+contacts[3].w)*0.5
	var pitch := -atan2(front-rear,0.55)*1.3
	var roll := clampf(atan2(right-left,0.25),-0.06,0.06)
	var lift := ((front+rear)*0.5-at.y-0.03)/UNIT
	fk({1:Vector3(pitch,0,roll)},lift)
	reach_error=0.0
	for i: int in range(4):
		var point := Vector3(contacts[i].x,contacts[i].y,contacts[i].z)
		last_points[i]=point
		var local := basis.inverse()*(point-at)/UNIT
		reach_error=maxf(reach_error,solve_leg(i,local,0.0))
	apply_pose()

func settling() -> bool:
	for value: float in settle_u:
		if value>=0.0: return true
	return false

func reset_motion(at: Vector3,floor_at: Callable) -> void:
	last_position=at
	initialized=true
	var basis := Basis(Vector3.UP,heading)
	for i: int in range(4):
		anchors[i]=at+basis*(rest_foot(i)*UNIT)
		anchors[i].y=ground_at(anchors[i],floor_at)
		takeoff[i]=anchors[i]; landing[i]=anchors[i]; planted[i]=true
		last_points[i]=anchors[i]; settle_u[i]=-1.0

# Distance/velocity driven runtime, preserving V03 gait phases, amplitudes and IK.
# The four-second authored acceleration/stop demo is NOT looped in the game.
func advance(at: Vector3,dt: float,clip: String,floor_at: Callable,precise: bool=true) -> void:
	# Distant calm actors use their already validated level cell support.
	# Keep stride phase and the same authored geometry; do not perform
	# repeated fine voxel queries at the reduced pose rate.
	if death_time<0.0:
		coarse_ground_y=at.y
		if precise_ground!=precise:
			precise_ground=precise
			reset_motion(at,floor_at)
	if not initialized: reset_motion(at,floor_at)
	if death_time>=0.0:
		death_time=minf(1.8,death_time+dt)
		death_pose(death_time)
		return
	clock+=dt
	var velocity := (at-last_position)/maxf(dt,0.0001)
	velocity.y=0.0
	last_position=at
	var speed := velocity.length()
	if speed>0.02:
		heading=rotate_toward(heading,atan2(velocity.x,velocity.z),dt*5.5)
	rotation.y=heading
	var basis := Basis(Vector3.UP,heading)
	var wanted := clip if clip in GAITS else ("run" if speed>0.85 else ("trot" if speed>0.43 else "walk"))
	if speed>0.02:
		if amount<0.001: phase=float(GAITS[wanted][1])*0.5
		gait=wanted
	var profile: Array = GAITS[gait]
	var period: float = profile[0]
	var duty: float = profile[1]
	var old_phase := phase
	phase+=dt/period*clampf(speed/(float(profile[2])*UNIT),0.0,C.DEER_ESCAPE_ADULT/C.DEER_RUN+0.15 if gait=="run" else 1.8)
	amount=move_toward(amount,1.0 if speed>0.02 else 0.0,dt*4.0)
	graze=move_toward(graze,1.0 if clip in ["graze","graze_enter","drink","drink_enter"] and speed<0.02 else 0.0,dt*1.6)
	var e := _smooth_step(graze)
	var wave := TAU*phase
	var pitch := amount*deg_to_rad(float(profile[6]))*cos(wave)+0.28*e
	var neck := -amount*deg_to_rad(4.0 if gait=="walk" else (6.0 if gait=="trot" else 9.0))*cos(wave-1.0)
	var idle := (1.0-amount)*(1.0-e)
	var angles := {1:Vector3(pitch,0,0),2:Vector3(0.43*e,0,0),4:Vector3(neck+0.85*e+0.025*idle*sin(clock*2.0),0.07*idle*sin(clock*1.7),0),5:Vector3(-neck*0.8-pitch*0.7*(1.0-e)+0.48*e+0.028*e*sin(clock*12.0)-0.02*idle*sin(clock*2.0),0.1*idle*sin(clock*1.7),0),6:Vector3(0,-0.055*sin(clock*5.0),-0.075*sin(clock*4.0+0.5)),7:Vector3(0,0.055*sin(clock*5.0),0.075*sin(clock*4.0+0.5)),8:Vector3(0,0.09*sin(clock*4.0),0.07*sin(clock*3.0))}
	fk(angles,-float(profile[5])*amount+0.10*amount*sin(wave*2.0)-2.85*e)
	reach_error=0.0
	for i: int in range(4):
		var offset: float = profile[4][i]
		var u := fposmod(phase+offset,1.0)
		var before := fposmod(old_phase+offset,1.0)
		var on_ground := u<duty
		var rest := at+basis*(rest_foot(i)*UNIT)
		var tilt := 0.0
		var point := anchors[i]
		if speed<=0.02:
			# Never slide a planted world-space anchor. Reposition with a short
			# deliberate swing; complete any raised feet before lifting a new one.
			rest.y=ground_at(rest,floor_at)
			if settle_u[i]<0.0 and (not planted[i] or (not settling() and anchors[i].distance_to(rest)>0.035)):
				settle_u[i]=0.0; settle_start[i]=last_points[i]; settle_end[i]=rest
			if settle_u[i]>=0.0:
				settle_u[i]=minf(1.0,settle_u[i]+dt/0.22)
				var f := settle_u[i]
				point=settle_start[i].lerp(settle_end[i],_smooth_step(f))
				point.y=maxf(point.y,ground_at(point,floor_at))+0.035*pow(sin(PI*f),2)
				planted[i]=false
				if f>=1.0:
					anchors[i]=settle_end[i]; point=anchors[i]; planted[i]=true; settle_u[i]=-1.0
			else:
				point=anchors[i]
		elif on_ground:
			settle_u[i]=-1.0
			if not planted[i]: anchors[i]=landing[i]
			anchors[i].y=ground_at(anchors[i],floor_at)
			point=anchors[i]; planted[i]=true
		else:
			settle_u[i]=-1.0
			if planted[i] or u<before:
				takeoff[i]=last_points[i]
				planted[i]=false
			# Phase advances by distance, so use nominal stride rather than
			# transient instantaneous speed to predict the mid-stance anchor.
			landing[i]=rest+velocity.normalized()*float(profile[2])*UNIT*period*(1.0-u+duty*0.5)
			landing[i].y=ground_at(landing[i],floor_at)
			var f := clampf((u-duty)/(1.0-duty),0.0,1.0)
			point=takeoff[i].lerp(landing[i],_smooth_step(f))
			point.y=maxf(point.y,ground_at(point,floor_at))+float(profile[3])*UNIT*amount*pow(sin(PI*f),2)
			tilt=deg_to_rad(-13.0 if i<2 else -10.0)*sin(TAU*f)*sin(PI*f)*amount
		last_points[i]=point
		var local := basis.inverse()*(point-at)/UNIT
		reach_error=maxf(reach_error,solve_leg(i,local,tilt))
	apply_pose()

func die() -> void:
	if death_time<0.0: death_time=0.0

# V01 collapse, exact approved 91-degree roll and geometry-based ground lift.
func death_pose(t: float) -> void:
	var shock := sin(PI*_smooth_step(t/0.24)) if t<0.24 else 0.0
	var c := _smooth_step((t-0.18)/0.72); var f := _smooth_step((t-0.58)/0.88)
	var s := _smooth_step((t-1.46)/0.30); var r := _smooth_step((t-1.1)/0.65)
	fk({1:Vector3(0.12*c*(1.0-0.65*f),0,0),4:Vector3(0.12*shock+0.38*c-0.18*r,0,0.08*f),5:Vector3(-0.09*shock+0.12*c-0.20*r,0,-0.10*f),6:Vector3(0,0,-0.35*c),7:Vector3(0,0,0.35*c),8:Vector3(0.19*c,0,0)},-3.45*c)
	for i: int in range(4):
		var foot := rest_foot(i)
		foot.z=6.5-1.7*c if i<2 else -5.5+1.6*c
		foot.y=0.25*f if i%2==1 else 0.0
		solve_leg(i,foot,0.0)
	var rot := Basis(Vector3.BACK,deg_to_rad(91.0)*f+deg_to_rad(2.0)*sin(PI*s))
	var center := transforms[1].origin
	for i: int in range(transforms.size()):
		var tr := transforms[i]
		transforms[i]=Transform3D(rot*tr.basis,rot*(tr.origin-center)+center+Vector3(-2.4*f,0,0))
	var low := INF
	for row: Array in Data.VERTICES:
		var v := Vector3(row[0],row[1],row[2]); var result := Vector3.ZERO
		for j: int in range(4):
			var weight := float(row[12+j])/65535.0
			if weight<=0.0: continue
			var bone: int = row[8+j]
			result+=(transforms[bone]*(v-pivots[bone]))*weight
		low=minf(low,result.y)
	for i: int in range(transforms.size()):
		var tr := transforms[i]
		tr.origin.y-=low
		transforms[i]=tr
	apply_pose()
