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
