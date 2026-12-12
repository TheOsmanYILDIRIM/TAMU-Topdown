extends RefCounted
## Candidate controlled single-riser traversal, not the ordinary gait.
## All contact coordinates are world metres. The caller owns heading/root.
const STRIDE := 0.20
const SWING := 0.50
const LIFT := 0.025

static func contact_ease(value: float) -> float:
	var u := clampf(value,0.0,1.0)
	return u*u*(3.0-2.0*u)

static func support(point: Vector3,basis: Basis,half_width: float,half_length: float,floor_at: Callable) -> float:
	var y := -INF
	for x: float in [-half_width,half_width]:
		for z: float in [-half_length,half_length]:
			y=maxf(y,float(floor_at.call(point+basis*Vector3(x,0,z))))
	return y

# x/y/z = desired sole centre, w = interpolated load height for body pitch.
# A crossing foot rises before translating and lowers only after its entire
# footprint clears the riser. Endpoints remain fixed throughout stance.
static func contact(progress: float,offset: Vector3,side: int,origin: Vector3,basis: Basis,half_width: float,half_length: float,floor_at: Callable,stride: float=STRIDE,stagger: float=0.08) -> Vector4:
	var phase := (progress+offset.z+stride*0.5)/stride
	var n := floorf(phase)
	var u := phase-n
	var start := (1.0-SWING)*0.5+(stagger if side==1 else -stagger)
	var f := contact_ease((u-start)/SWING)
	var z := n*stride-stride*0.5
	var a := origin+basis*Vector3(offset.x,0,z)
	var b := a+basis*Vector3(0,0,stride)
	var g := support(a,basis,half_width,half_length,floor_at)
	var h := support(b,basis,half_width,half_length,floor_at)
	var point := a.lerp(b,contact_ease((f-0.25)/0.50))
	var top := maxf(g,h)+LIFT
	if f<0.25: point.y=lerpf(g,top,contact_ease(f/0.25))
	elif f>0.75: point.y=lerpf(top,h,contact_ease((f-0.75)/0.25))
	else: point.y=top
	return Vector4(point.x,point.y,point.z,lerpf(g,h,f))

# Lightweight normal-gait adaptation. Prepared only when a new terrain
# corridor is selected. Sampling never calls terrain, physics or navigation.
# At most two known risers. The authored gait is driven by actual distance.
class AdaptiveGait extends RefCounted:
	var origin := Vector3.ZERO
	var forward := Vector3.FORWARD
	var base_height := 0.0
	var risers := PackedVector2Array()
	var windows := PackedVector3Array()
	var start := 0.0
	var finish := 0.0
	var arc := 0.0
	var fast := false

	func prepare(at: Vector3,heading: Vector3,height: float,changes: PackedVector2Array,speed: float,front: float,rear: float,air: bool) -> bool:
		risers.clear(); windows.clear(); arc=0.0; fast=false
		if changes.size()>2 or not is_finite(height) or speed<0.0 or front<=0.0 or rear<=0.0: return false
		origin=at; forward=heading.normalized(); base_height=height
		var previous := -INF
		for change: Vector2 in changes:
			if not change.is_finite() or change.x<=previous or absf(change.y)>0.201 or absf(change.y)<0.199: return false
			previous=change.x
		risers=changes.duplicate(); fast=air and speed>0.6
		var pad := clampf(speed*0.18,0.08,0.38)
		for change: Vector2 in risers:
			var a := change.x-front-pad if change.y>0.0 else change.x+rear
			var b := change.x-front if change.y>0.0 else change.x+rear+pad
			if not fast:
				a=change.x-front-pad*0.5; b=change.x+rear+pad*0.5
			windows.append(Vector3(a,1.0/maxf(b-a,0.001),change.y))
		if not risers.is_empty():
			start=risers[0].x-front-pad
			finish=risers[-1].x+rear+pad
			arc=minf(0.075,speed*0.035) if fast else 0.0
		return true

	func progress(at: Vector3) -> float:
		return (at-origin).dot(forward)

	func floor_at(at: Vector3) -> float:
		var p := progress(at); var h := base_height
		for change: Vector2 in risers:
			if p>=change.x: h+=change.y
		return h

	func crossing(p: float) -> bool:
		return not risers.is_empty() and p>start and p<finish

	func height_at(p: float) -> float:
		var h := base_height
		for w: Vector3 in windows:
			var u := clampf((p-w.x)*w.y,0.0,1.0)
			h+=w.z*u*u*(3.0-2.0*u)
		if fast and crossing(p):
			var u := (p-start)/(finish-start)
			h+=arc*16.0*u*u*(1.0-u)*(1.0-u)
		return h

# Retarget the normal gait's actual stride, touchdown phase and duty.
# Touchdown locations are fixed in world space for the entire stance.
# Only a swing crossing the riser has its vertical trajectory modified.
static func tread_anchor(z: float,half_length: float) -> float:
	if absf(z)>=half_length+0.005: return z
	return (half_length+0.005)*(1.0 if z>=0.0 else -1.0)

static func gait_contact(progress: float,offset: Vector3,u: float,stride: float,duty: float,lift: float,origin: Vector3,basis: Basis,half_width: float,half_length: float,floor_at: Callable,native_sole: Vector3=Vector3.INF) -> Vector4:
	var z := progress+offset.z-u*stride
	var za := tread_anchor(z,half_length)
	var zb := tread_anchor(z+stride,half_length)
	var a := origin+basis*Vector3(offset.x,0,za)
	var b := origin+basis*Vector3(offset.x,0,zb)
	var g := support(a,basis,half_width,half_length,floor_at)
	if u<duty:
		return Vector4(a.x,g,a.z,g)
	var h := support(b,basis,half_width,half_length,floor_at)
	var f := clampf((u-duty)/maxf(0.001,1.0-duty),0.0,1.0)
	# Native feline curves include lateral excursion, flight and continuous
	# swing velocity. Keep them, instead of imposing a generic short step.
	var authored := native_sole.is_finite()
	var q := clampf((progress+native_sole.z-z)/stride,0.0,1.0) if authored else contact_ease(f)
	var point := a.lerp(b,q)
	if authored: point+=basis*Vector3(native_sole.x-offset.x,0,0)
	var y := lerpf(g,h,q)
	if h>g+0.001:
		var cutoff := clampf((-half_length-za)/maxf(zb-za,0.001),0.001,1.0)
		y=lerpf(g,h,contact_ease(q/cutoff))
	elif g>h+0.001:
		var cutoff := clampf((half_length-za)/maxf(zb-za,0.001),0.0,0.999)
		y=lerpf(g,h,contact_ease((q-cutoff)/(1.0-cutoff)))
	point.y=y+(maxf(0.0,native_sole.y) if authored else lift*pow(sin(PI*f),2))
	return Vector4(point.x,point.y,point.z,lerpf(g,h,q))
