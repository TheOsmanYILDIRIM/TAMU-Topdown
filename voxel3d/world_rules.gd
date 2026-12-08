# SPDX-License-Identifier: MPL-2.0
# Advanced Terrain Erosion Filter / Phacelle Noise © 2025 Rune Skovbo Johansen.
# C# adaptation © 2026 Luke Mitchell; gradient derivatives © 2017 Inigo Quilez (MIT).
# Scalar GDScript port of the approved TAMU_sonsuz_dunya.html experiment.
# https://github.com/lpmitchell/AdvancedTerrainErosion
# https://www.shadertoy.com/view/wXcfWn
# https://mozilla.org/MPL/2.0/
# MIT components: Clay John © 2020, Fewes © 2023, Rune Skovbo Johansen © 2025,
# Luke Mitchell © 2026. Permission is hereby granted, free of charge, to any person
# obtaining a copy of this software and associated documentation files (the
# "Software"), to deal in the Software without restriction, including without
# limitation the rights to use, copy, modify, merge, publish, distribute, sublicense,
# and/or sell copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software. THE SOFTWARE IS PROVIDED "AS IS",
# WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO
# THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
# NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE
# FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT,
# TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR
# THE USE OR OTHER DEALINGS IN THE SOFTWARE.
extends RefCounted
const KX: float = 1.0/PI
const KY: float = 0.36787944117144233
const EPS: float = 0.0000000001
const G: float = 48.0
const UNIT: float = 0.2
const DATUM: float = 12.0
const SEA: int = 60
const NO_FLUID: int = -32768
const MAX_Y: int = 224
const CAVE_CUT: int = 35
# Stable existing 1..7 IDs, new materials 8..24, cut-face 25. Water/lava are non-solid.
const COLORS: Array[Color] = [
	Color("#697344"),Color("#74563e"),Color("#73756d"),Color("#615744"),Color("#52545e"),Color("#4d6241"),Color("#8c7250"),
	Color("#979054"),Color("#986c50"),Color("#b5a37b"),Color("#969287"),Color("#918b83"),Color("#494d50"),Color("#a5a18b"),
	Color("#a48a65"),Color("#626e4d"),Color("#36393a"),Color("#87654e"),Color("#66877a"),Color("#769fa6"),
	Color("#36343e"),Color("#d8dedb"),Color("#94bac4"),Color("#747773"),Color("#000000")]
var seed_value: int
var tunnel := FastNoiseLite.new()
var vertical := FastNoiseLite.new()
var opening := FastNoiseLite.new()
var geology := FastNoiseLite.new()
var minerals := FastNoiseLite.new()
var wetness := FastNoiseLite.new()
var edges: Array[Vector4] = []
var edge_levels: Array[Vector3] = []
var lakes: Array[Vector4] = []
var node_cache: Dictionary = {}
var out_cache: Dictionary = {}
var flow_cache: Dictionary = {}

func _init(seed_number: int = 1337) -> void:
	seed_value=seed_number
	for noise: FastNoiseLite in [tunnel,vertical,opening,geology,minerals,wetness]:
		noise.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.fractal_type=FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves=2
	tunnel.seed=seed_number+83017
	tunnel.frequency=0.047
	tunnel.fractal_gain=0.22
	tunnel.domain_warp_enabled=true
	tunnel.domain_warp_amplitude=3.5
	tunnel.domain_warp_frequency=0.025
	vertical.seed=seed_number+83018
	vertical.frequency=0.032
	opening.seed=seed_number+83019
	opening.frequency=0.021
	geology.seed=seed_number+911
	geology.frequency=0.027
	minerals.seed=seed_number+912
	minerals.frequency=0.16
	wetness.seed=seed_number+913
	wetness.frequency=0.042

static func sat(v: float) -> float:
	return clampf(v,0.0,1.0)

static func fract(v: float) -> float:
	return v-floorf(v)

static func erosion_ease(v: float) -> float:
	return 1.0-pow(1.0-sat(v),2.0)

static func smooth_start(t: float,s: float) -> float:
	return t-0.5*s if t>=s else 0.5*t*t/s

static func hash2(x: float,y: float,s: int) -> Vector2:
	x=(x+float(s)*0.06711056)*KX+KY
	y=(y+float(s)*0.00583715)*KY+KX
	var t := fract(x*y*(x+y))
	return Vector2(2.0*fract(16.0*KX*t)-1.0,2.0*fract(16.0*KY*t)-1.0)

static func noised(x: float,y: float,s: int) -> Vector3:
	var ix := floorf(x)
	var iy := floorf(y)
	var fx := x-ix
	var fy := y-iy
	var a := hash2(ix,iy,s)
	var b := hash2(ix+1.0,iy,s)
	var c := hash2(ix,iy+1.0,s)
	var d := hash2(ix+1.0,iy+1.0,s)
	var va := a.x*fx+a.y*fy
	var vb := b.x*(fx-1.0)+b.y*fy
	var vc := c.x*fx+c.y*(fy-1.0)
	var vd := d.x*(fx-1.0)+d.y*(fy-1.0)
	var u := fx*fx*fx*(fx*(fx*6.0-15.0)+10.0)
	var v := fy*fy*fy*(fy*(fy*6.0-15.0)+10.0)
	var du := 30.0*fx*fx*(fx*(fx-2.0)+1.0)
	var dv := 30.0*fy*fy*(fy*(fy-2.0)+1.0)
	var q := va-vb-vc+vd
	return Vector3(va+u*(vb-va)+v*(vc-va)+u*v*q,a.x+u*(b.x-a.x)+v*(c.x-a.x)+u*v*(a.x-b.x-c.x+d.x)+du*(v*q+vb-va),a.y+u*(b.y-a.y)+v*(c.y-a.y)+u*v*(a.y-b.y-c.y+d.y)+dv*(u*q+vc-va))

static func fbm(x: float,y: float,s: int) -> Vector3:
	var n := Vector3.ZERO
	var f := 3.0
	var a := 1.0
	for i: int in range(3):
		var v := noised(x*f,y*f,s)
		n+=Vector3(v.x,v.y*f,v.z*f)*a
		a*=0.1
		f*=2.0
	return n*0.125

static func phacelle(x: float,y: float,dx: float,dy: float,s: int) -> Vector4:
	var ix := floorf(x)
	var iy := floorf(y)
	var fx := x-ix
	var fy := y-iy
	var sx := -dy*0.7*TAU
	var sy := dx*0.7*TAU
	var cosine := 0.0
	var sine := 0.0
	var total := 0.0
	for i: int in range(-1,3):
		for j: int in range(-1,3):
			var r := hash2(ix+i,iy+j,s)
			var vx := fx-i-r.x*0.5
			var vy := fy-j-r.y*0.5
			var w := maxf(0.0,exp(-2.0*(vx*vx+vy*vy))-0.01111)
			if w==0.0: continue
			var angle := vx*sx+vy*sy+0.25*TAU
			cosine+=cos(angle)*w
			sine+=sin(angle)*w
			total+=w
	cosine/=maxf(total,EPS)
	sine/=maxf(total,EPS)
	var magnitude := maxf(0.5,sqrt(cosine*cosine+sine*sine))
	return Vector4(cosine/magnitude,sine/magnitude,sx,sy)

static func erosion(x: float,y: float,n: Vector3,s: int) -> Vector3:
	var h := n.x
	var dx := n.y
	var dy := n.z
	var fade := clampf((h-0.5)/(0.125*0.3),-1.0,1.0)
	var original := h
	var strength := 0.14*0.15
	var freq := 1.0/(0.15*0.7)
	var sl := maxf(sqrt(dx*dx+dy*dy),EPS)
	var round_mult := 1.0
	var round_input := lerpf(0.0,0.1,sat(fade+0.5))*0.1
	var mask := erosion_ease(smooth_start(sl*1.25,round_input*1.25))
	var ridge_mask := erosion_ease(sl*2.8)
	var ridge_fade := fade
	var gx := dx/sl*0.7
	var gy := dy/sl*0.7
	for i: int in range(5):
		var length := sqrt(gx*gx+gy*gy)
		var p := phacelle(x*freq,y*freq,gx/length if length>EPS else 0.0,gy/length if length>EPS else 0.0,s)
		var px := -p.z*freq
		var py := -p.w*freq
		var sloping := absf(p.y)
		gx+=signf(p.y)*px*strength*0.5
		gy+=signf(p.y)*py*strength*0.5
		var gully := p.x
		var faded := lerpf(fade,gully*0.5,mask)
		h+=faded*strength
		dx+=p.y*px*0.5*mask*strength
		dy+=p.y*py*0.5*mask*strength
		fade=faded
		var rounding := lerpf(0.0,0.1,sat(p.x+0.5))*round_mult
		mask=(1.0-pow(1.0-sat(mask),1.5))*erosion_ease(smooth_start(sloping*1.25,rounding*1.25))
		ridge_fade=lerpf(ridge_fade,gully,ridge_mask)
		ridge_mask*=erosion_ease(sloping*1.5)
		strength*=0.5
		freq*=2.0
		round_mult*=2.0
	return Vector3(h,ridge_fade*(1.0-ridge_mask),h-original)

func macro(x: float,z: float) -> Vector4:
	var s := seed_value
	var c := noised(x/820.0,z/820.0,s+101).x*1.3+noised(x/260.0,z/260.0,s+109).x*0.48+noised(x/96.0,z/96.0,s+117).x*0.13
	var land := c*2.5+0.02
	var ridge := sat((noised(x/220.0,z/220.0,s+51).x+0.08)*2.7)
	var t := sat(0.53+noised(x/540.0,z/540.0,s+93).x*1.55+noised(x/145.0,z/145.0,s+99).x*0.3)
	var m := sat(0.53+noised(x/450.0,z/450.0,s+231).x*1.7+noised(x/115.0,z/115.0,s+235).x*0.4)
	return Vector4(land*(13.0 if land<0.0 else 22.0),ridge,t,m)

func raw(x: float,z: float) -> Vector4:
	var a := macro(x,z)
	var land := a.x/(13.0 if a.x<0.0 else 22.0)
	var u := x/64.0
	var v := z/64.0
	var n := fbm(u,v,seed_value)*0.5+Vector3(0.5,0,0)
	var e := erosion(u,v,n,seed_value)
	var amp := 48.0+72.0*a.y*sat((land+0.12)*2.0)
	var coast := sat(absf(land)/0.15)*0.8+0.2
	return Vector4(a.x+(e.x-0.5)*amp*coast,e.z*amp*coast,a.z,a.w)

static func hash_coord(x: int,z: int,s: int) -> float:
	var n := ((x*374761393)^(z*668265263)^(s*1274126177)) & 0xffffffff
	n=((n^(n>>13))*1274126177)&0xffffffff
	return float(n^(n>>16))/4294967296.0

func node(p: Vector2i) -> Vector3:
	if not node_cache.has(p):
		var x := (p.x+0.5)*G+(hash_coord(p.x,p.y,seed_value+1)-0.5)*G*0.32
		var z := (p.y+0.5)*G+(hash_coord(p.x,p.y,seed_value+2)-0.5)*G*0.32
		node_cache[p]=Vector3(x,z,macro(x,z).x)
	return node_cache[p]

func outgoing(p: Vector2i) -> Vector2i:
	if out_cache.has(p): return out_cache[p]
	var a := node(p)
	var best := p
	var grade := 0.002
	for z: int in range(-1,2):
		for x: int in range(-1,2):
			if x==0 and z==0: continue
			var q := p+Vector2i(x,z)
			var b := node(q)
			var g := (a.z-b.z)/Vector2(a.x-b.x,a.y-b.y).length()
			if g>grade:
				grade=g
				best=q
	out_cache[p]=best
	return best

func flow(p: Vector2i,depth: int) -> int:
	if depth==0: return 1
	var key := Vector3i(p.x,p.y,depth)
	if flow_cache.has(key): return int(flow_cache[key])
	var count := 1
	for z: int in range(-1,2):
		for x: int in range(-1,2):
			if x==0 and z==0: continue
			var q := p+Vector2i(x,z)
			if outgoing(q)==p: count+=flow(q,depth-1)
	flow_cache[key]=count
	return count

func add_edge(a: Vector3,b: Vector3,w: float,area: Rect2) -> void:
	var bounds := Rect2(Vector2(minf(a.x,b.x),minf(a.y,b.y)),Vector2(absf(a.x-b.x),absf(a.y-b.y))).grow(w+2.1)
	if not bounds.intersects(area): return
	edges.append(Vector4(a.x,a.y,b.x,b.y))
	edge_levels.append(Vector3(a.z,b.z,w))

func prepare_water(area: Rect2) -> void:
	edges.clear()
	edge_levels.clear()
	lakes.clear()
	node_cache.clear()
	out_cache.clear()
	flow_cache.clear()
	for j: int in range(floori(area.position.y/G)-2,floori(area.end.y/G)+3):
		for i: int in range(floori(area.position.x/G)-2,floori(area.end.x/G)+3):
			var p := Vector2i(i,j)
			var a := node(p)
			var q := outgoing(p)
			var f := flow(p,3)
			if f<3 or a.z<0.3: continue
			if q!=p:
				var b := node(q)
				var w := minf(2.2,0.45+sqrt(float(f))*0.23)
				var mid := (a+b)*0.5+Vector3((hash_coord(i,j,seed_value+9)-0.5)*9.0,(hash_coord(i,j,seed_value+10)-0.5)*9.0,0)
				add_edge(a,mid,w,area)
				add_edge(mid,b,w,area)
			elif f>=5:
				var radius := minf(9.0,2.0+f*0.6)
				if area.grow(radius+1.0).has_point(Vector2(a.x,a.y)): lakes.append(Vector4(a.x,a.y,radius,a.z))

func water_at(x: float,z: float,h: float) -> Vector3:
	var w := 0.0 if h<0.0 else -1000000.0
	var dist := absf(h)
	var p := Vector2(x,z)
	for i: int in range(edges.size()):
		var e := edges[i]
		var levels := edge_levels[i]
		var a := Vector2(e.x,e.y)
		var v := Vector2(e.z,e.w)-a
		var t := sat((p-a).dot(v)/maxf(v.length_squared(),EPS))
		var d := p.distance_to(a+v*t)
		var r := levels.z
		if d>r+2.0: continue
		var level := maxf(0.0,clampf(lerpf(levels.x,levels.y,t)-0.35,h-1.4,h+0.18))
		var bed := level-maxf(0.24,r*0.35)
		h=lerpf(h,minf(h,bed),1.0-sat((d-r)/(r+1.2)))
		if d<r and h<level: w=maxf(w,level)
		dist=minf(dist,d-r)
	for lake: Vector4 in lakes:
		var d := p.distance_to(Vector2(lake.x,lake.y))
		if d>lake.z+1.0: continue
		var level := lake.w-0.25
		h=lerpf(h,minf(h,level-0.8),1.0-sat((d-lake.z)/(lake.z+1.0)))
		if d<lake.z and h<level: w=maxf(w,level)
		dist=minf(dist,d-lake.z)
	if h<0.0: w=maxf(0.0,w)
	return Vector3(h,w,dist)

func rock_at(x: float,z: float) -> int:
	var g := geology.get_noise_2d(x,z)
	if g< -0.35: return 13
	if g< -0.12: return 12
	if g>0.34: return 15
	if g>0.15: return 14
	return 3

func surface_material(x: float,z: float,h: float,w: float,dist: float,t: float,m: float,erosion_delta: float,slope: float) -> int:
	t=sat(t-maxf(0.0,h)*0.018)
	var rock := rock_at(x,z)
	if w>h:
		if t<0.12 and w-h<0.8: return 23
		return 11 if w-h>1.6 else 10
	if t<0.19: return 22 if slope<1.4 else rock
	if dist<1.1 and h<1.6: return 4 if m>0.72 else (9 if m>0.55 else 10)
	if slope>1.42 or erosion_delta< -0.43:
		return 16 if m>0.78 and slope<2.0 else rock
	if t<0.32: return 24
	if t>0.74 and m<0.35: return 10
	if m<0.32: return 8
	return 6 if m>0.57 else 1

# Zylann Voxel Tools: N(x,z)^2 + ((y-H)/R)^2 < T.
# Evaluate the two intersections once per column; all voxel spans are then cheap.
# Source: https://voxel-tools.readthedocs.io/en/latest/procedural_generation/#caves-with-graph-generator
# Returns floor, full ceiling (not the camera cut), material and fluid level.
func cave_column(x: float,z: float) -> Vector4i:
	var n := tunnel.get_noise_2d(x,z)
	var o := opening.get_noise_2d(x,z)
	var t := clampf(0.078+o*0.16,0.009,0.22)
	var v := vertical.get_noise_2d(x,z)
	var center := 4.0+v*1.1
	var radius := 9.5
	var half_span := radius*sqrt(maxf(0.0,t-n*n))
	var floor_m := maxf(1.0,center-half_span)
	var ceiling_m := center+half_span
	# Deterministic starter chamber for the existing portal/tutorial, blended into the noise field.
	var spawn := 1.0-smoothstep(4.5,8.5,Vector2(x,z).length())
	floor_m=lerpf(floor_m,1.6,spawn)
	ceiling_m=lerpf(ceiling_m,6.0,spawn)
	var floor_y := clampi(roundi(floor_m/UNIT),1,CAVE_CUT)
	var ceiling_y := clampi(roundi(ceiling_m/UNIT),floor_y,64)
	var material := rock_at(x,z)
	if material==3: material=5
	var wet := wetness.get_noise_2d(x,z)
	var ore := minerals.get_noise_2d(x,z)
	if wet>0.40: material=16
	elif wet>0.28 and ore>0.05 and floor_m<1.8: material=11
	elif wet>0.25 and ore< -0.05 and floor_m<1.8: material=9
	elif ore>0.45: material=20
	elif ore>0.24: material=19
	elif ore< -0.45: material=17
	elif ore< -0.24: material=18
	elif wet< -0.42: material=21
	# Basins only; do not flood the entrance or narrow corridors.
	var fluid := NO_FLUID
	if spawn==0.0 and ceiling_y-floor_y>=11 and floor_y<9:
		if wet>0.23: fluid=9
		elif wet< -0.23: fluid=-9
	return Vector4i(floor_y,ceiling_y,material,fluid)
