extends VoxelGeneratorScript
const S = preload("res://voxel3d/scale.gd")
const Rules = preload("res://voxel3d/world_rules.gd")
const CHANNEL: int = VoxelBuffer.CHANNEL_COLOR
const SIDE: int = S.VOXEL_HALF*2
const PATH: int = 7
const WET: int = 4
var cave: bool = false
var legacy: bool = false
var roof_levels := PackedByteArray()
var rock_types := PackedByteArray()
var fluid_levels := PackedInt32Array()
var generation_ms: int = 0
var voxel_origin := Vector2i.ZERO
var edits: Dictionary = {}
var hills := FastNoiseLite.new()
var ridges := FastNoiseLite.new()
var biome := FastNoiseLite.new()
var base_levels := PackedByteArray()
var land_types := PackedByteArray()
var river_phase: float
var river_centers := PackedFloat32Array()
var river_widths := PackedFloat32Array()
# Cached immutable arrays, constructed only on the main thread during configure.
static var cached: Dictionary = {}

func configure(seed_number: int, is_cave: bool, delta: Dictionary = {}, use_legacy: bool = false, sector: Vector2i=Vector2i.ZERO) -> void:
	cave = is_cave
	legacy = use_legacy
	voxel_origin=Vector2i.ZERO if legacy else sector*S.SECTOR_VOXELS
	edits = delta.duplicate(true)
	var cache_key := "%d:%d:%d:%d:%d" % [seed_number,int(cave),int(legacy),voxel_origin.x,voxel_origin.y]
	if cached.has(cache_key):
		var record: Array = cached[cache_key]
		base_levels=record[0]
		land_types=record[1]
		river_centers=record[2]
		river_widths=record[3]
		if not legacy:
			roof_levels=record[4]
			rock_types=record[5]
			fluid_levels=record[6]
		return
	if not legacy:
		configure_v4(seed_number)
		if cached.size()>=6: cached.clear()
		cached[cache_key]=[base_levels,land_types,river_centers,river_widths,roof_levels,rock_types,fluid_levels]
		return
	hills.seed = seed_number
	hills.noise_type = FastNoiseLite.TYPE_PERLIN
	hills.frequency = 0.055
	hills.fractal_type = FastNoiseLite.FRACTAL_FBM
	hills.fractal_octaves = 3
	hills.domain_warp_enabled = true
	hills.domain_warp_amplitude = 4.0
	hills.domain_warp_frequency = 0.035
	ridges.seed = seed_number + 11
	ridges.noise_type = FastNoiseLite.TYPE_SIMPLEX
	ridges.frequency = 0.085
	ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridges.fractal_octaves = 2
	biome.seed = seed_number + 23
	biome.noise_type = FastNoiseLite.TYPE_CELLULAR
	biome.frequency = 0.065
	river_phase = float(posmod(seed_number,997))*0.013
	base_levels.resize(SIDE*SIDE)
	land_types.resize(SIDE*SIDE)
	river_centers.resize(SIDE)
	river_widths.resize(SIDE)
	for z: int in range(SIDE):
		var mz := (float(z-S.VOXEL_HALF)+0.5)*S.VOXEL_M
		river_centers[z]=8.1+1.65*sin(mz*0.19+river_phase)+0.65*sin(mz*0.41+river_phase*0.7)
		river_widths[z]=1.35+0.26*sin(mz*0.23+river_phase)
		for x: int in range(SIDE):
			var mx := (float(x-S.VOXEL_HALF)+0.5)*S.VOXEL_M
			var idx := z*SIDE+x
			var h := hills.get_noise_2d(mx,mz)
			if cave:
				base_levels[idx]=S.MAX_HEIGHT if maxf(absf(mx),absf(mz))>28.0 else clampi(roundi(8.0+h*3.0),6,10)
				if maxf(absf(mx),absf(mz))<3.0: base_levels[idx]=8
				land_types[idx]=5
				continue
			var ridge := ridges.get_noise_2d(mx,mz)
			var land := clampf(10.0+h*5.0+(ridge-0.4)*2.0,7.0,14.0)
			# Small irregular clearing, not a raised circular island.
			var clearing := maxf(absf(mx+0.45)*0.86,absf(mz-0.25))
			land=lerpf(10.0,land,smoothstep(3.5,7.5,clearing))
			var d := absf(mx-river_centers[z])-river_widths[z]
			var bed := 3.5+0.45*sin(mz*0.37+river_phase)
			var elevation := lerpf(bed,land,smoothstep(-0.12,1.7,d))
			base_levels[idx]=clampi(roundi(elevation),2,S.MAX_HEIGHT)
			var path_center := river_centers[z]-6.6+0.5*sin(mz*0.31+river_phase)
			var path_width := 0.57+0.12*sin(mz*0.44+river_phase)
			if absf(mx-path_center)<path_width and d>1.8:
				land_types[idx]=PATH
			elif d<1.25:
				land_types[idx]=WET if d<0.15 else 3
			elif ridge>0.72 and h>0.18 and clearing>6.0:
				land_types[idx]=3
			else:
				land_types[idx]=6 if biome.get_noise_2d(mx,mz)<-0.38 else 1
	# Retain only the two usual maps plus a bounded set of alternate test seeds.
	if cached.size()>=6: cached.clear()
	cached[cache_key]=[base_levels,land_types,river_centers,river_widths]

# Worker-owned arrays; never mutate the static main-thread cache.
func configure_uncached(seed_number: int,is_cave: bool,delta: Dictionary,sector: Vector2i) -> void:
	cave=is_cave
	legacy=false
	edits=delta.duplicate(true)
	voxel_origin=sector*S.SECTOR_VOXELS
	configure_v4(seed_number)

func inside(p: Vector2i) -> bool:
	return S.valid_voxel(p)

func index_of(p: Vector2i) -> int:
	return (p.y+S.VOXEL_HALF)*SIDE+p.x+S.VOXEL_HALF

func base_height(p: Vector2i) -> int:
	return int(base_levels[index_of(p)]) if inside(p) else 0

func height_at(p: Vector2i) -> int:
	if not inside(p): return 0
	return clampi(base_height(p)+int(edits.get(S.key(S.nav_from_voxel(p)),0)),1,height_limit())

func surface_type(p: Vector2i,h: int) -> int:
	if not inside(p): return 0
	if not legacy: return int(land_types[index_of(p)])
	if cave: return 5
	if h<=S.WATER_HEIGHT: return WET
	var material := int(land_types[index_of(p)])
	return 3 if material==WET else material

func type_at(p: Vector2i,y: int,h: int) -> int:
	if y<0 or y>=h or not inside(p): return 0
	if not legacy: return v4_type(p,y,h)
	if y==0: return 3
	if y<h-1: return 3 if cave else 2
	return surface_type(p,h)

func _get_used_channels_mask() -> int:
	return 1 << CHANNEL

func _generate_block(buffer: VoxelBuffer,origin: Vector3i,lod: int) -> void:
	var size := buffer.get_size()
	if lod!=0 or origin.y>=height_limit() or origin.y+size.y<=0: return
	for z: int in range(size.z):
		for x: int in range(size.x):
			var p := Vector2i(origin.x+x,origin.z+z)
			if not inside(p): continue
			var h := height_at(p)
			var top := surface_type(p,h)
			if not legacy:
				fill_v4_column(buffer,origin,size,x,z,p,h)
				continue
			for y: int in range(maxi(0,-origin.y),mini(size.y,h-origin.y)):
				var gy := origin.y+y
				var material := v4_type(p,gy,h) if not legacy else (3 if gy==0 else (top if gy==h-1 else (3 if cave else 2)))
				buffer.set_voxel(material,x,y,z,CHANNEL)

# The approved 20 cm lattice is unchanged. Sample the expensive 5-octave
# erosion at globally aligned 40 cm points, interpolate heights onto the lattice,
# and resolve water/strata/materials at every 20 cm column. No local normalization.
func configure_v4(seed_number: int) -> void:
	var start := Time.get_ticks_msec()
	# The demo used 1337; map the existing game seed to that seed without changing save identity.
	var rules := Rules.new(posmod(seed_number-20261205+1337,65521))
	base_levels.resize(SIDE*SIDE)
	land_types.resize(SIDE*SIDE)
	roof_levels.resize(SIDE*SIDE)
	rock_types.resize(SIDE*SIDE)
	fluid_levels.resize(SIDE*SIDE)
	fluid_levels.fill(Rules.NO_FLUID)
	if cave:
		for z: int in range(SIDE):
			for x: int in range(SIDE):
				var i := z*SIDE+x
				var mx := (float(x-S.VOXEL_HALF+voxel_origin.x)+0.5)*S.VOXEL_M
				var mz := (float(z-S.VOXEL_HALF+voxel_origin.y)+0.5)*S.VOXEL_M
				var c := rules.cave_column(mx,mz)
				var open := c.y-c.x>=8
				base_levels[i]=c.x if open else Rules.CAVE_CUT
				roof_levels[i]=c.y if open else 0
				land_types[i]=c.z if open else 25
				var rock := rules.rock_at(mx,mz)
				rock_types[i]=5 if rock==3 else rock
				# Wall ore belongs to the exposed rock volume, not scattered props.
				if not open and c.z>=17 and c.z<=21: rock_types[i]=c.z
				if open and c.w!=Rules.NO_FLUID: fluid_levels[i]=c.w
	else:
		# Global grid, including a sample on both sides for slope and interpolation.
		var n := (SIDE>>1)+3
		var samples := PackedVector4Array()
		samples.resize(n*n)
		for z: int in range(n):
			for x: int in range(n):
				samples[z*n+x]=rules.raw((x*2-S.VOXEL_HALF-2+voxel_origin.x)*S.VOXEL_M,(z*2-S.VOXEL_HALF-2+voxel_origin.y)*S.VOXEL_M)
		rules.prepare_water(Rect2(Vector2(voxel_origin-Vector2i(S.VOXEL_HALF,S.VOXEL_HALF))*S.VOXEL_M,Vector2.ONE*SIDE*S.VOXEL_M).grow(1.0))
		for z: int in range(SIDE):
			for x: int in range(SIDE):
				var i := z*SIDE+x
				var mx := (float(x-S.VOXEL_HALF+voxel_origin.x)+0.5)*S.VOXEL_M
				var mz := (float(z-S.VOXEL_HALF+voxel_origin.y)+0.5)*S.VOXEL_M
				var ix := (x+2)>>1
				var iz := (z+2)>>1
				var tx := (float(x%2)+0.5)*0.5
				var tz := (float(z%2)+0.5)*0.5
				var a := samples[iz*n+ix]
				var b := samples[iz*n+ix+1]
				var c := samples[(iz+1)*n+ix]
				var d := samples[(iz+1)*n+ix+1]
				var raw := a.lerp(b,tx).lerp(c.lerp(d,tx),tz)
				var slope := Vector2(lerpf(b.x-a.x,d.x-c.x,tz),lerpf(c.x-a.x,d.x-b.x,tx)).length()/0.4
				var f := rules.water_at(mx,mz,raw.x)
				# Preserve a dry, walkable tutorial clearing around the existing resources.
				var clearing := 1.0-smoothstep(5.0,9.0,Vector2(mx,mz).length())
				f.x=lerpf(f.x,1.2,clearing)
				if clearing>0.99: f.y=-1000000.0
				var material := rules.surface_material(mx,mz,f.x,f.y,f.z,raw.z,raw.w,raw.y,slope)
				if clearing>0.99: material=7 if absf(mz)<0.45 and mx>2.0 else 1
				var h := clampi(roundi((f.x+Rules.DATUM)/S.VOXEL_M),2,Rules.MAX_Y-1)
				var w := Rules.NO_FLUID if f.y < -1000.0 else clampi(roundi((f.y+Rules.DATUM)/S.VOXEL_M),1,Rules.MAX_Y-1)
				if material==23 and w>h:
					h=w
					w=Rules.NO_FLUID
				base_levels[i]=h
				land_types[i]=material
				rock_types[i]=rules.rock_at(mx,mz)
				fluid_levels[i]=w
	generation_ms=Time.get_ticks_msec()-start
	print("TAMU_WORLDGEN_V4 ", "cave" if cave else "surface", " ", generation_ms, " ms")

func height_limit() -> int:
	return S.MAX_HEIGHT if legacy else (Rules.CAVE_CUT if cave else Rules.MAX_Y)

func cave_clearance(p: Vector2i) -> int:
	if not inside(p): return 0
	if legacy: return 100
	return int(roof_levels[index_of(p)])-base_height(p)

func fluid_at(p: Vector2i,h: int) -> int:
	if not inside(p): return Rules.NO_FLUID
	if legacy: return S.WATER_HEIGHT if not cave and h<=S.WATER_HEIGHT else Rules.NO_FLUID
	var level := int(fluid_levels[index_of(p)])
	if not cave and level==Rules.NO_FLUID and h<Rules.SEA and surface_type(p,h)!=23:
		level=Rules.SEA
	return level if level!=Rules.NO_FLUID and absi(level)>h else Rules.NO_FLUID

func v4_type(p: Vector2i,y: int,h: int) -> int:
	if y<0 or y>=h or not inside(p): return 0
	var i := index_of(p)
	var top := int(land_types[i])
	var rock := int(rock_types[i])
	if y==h-1: return top
	if cave:
		# Ore bands follow height/depth instead of turning the entire wall into ore.
		if rock>=17 and rock<=21:
			return rock if posmod(y+floori(float(p.x+p.y+voxel_origin.x+voxel_origin.y)/12.0),9)<3 else 5
		return rock
	if top in [1,6,7,8,22,24] and y>=h-4: return 24 if top in [22,24] else 2
	if top in [4,9,10,11,23] and y>=h-4: return 9 if top==4 else (11 if top==23 else top)
	return rock

# Actual full squared-noise tunnel volume query, independent of the isometric
# cutaway renderer. The overhead span is intentionally omitted from the
# gameplay mesh; the original ceiling is retained for clearance and future view modes.
func full_cave_type(p: Vector2i,y: int) -> int:
	if not cave or legacy or not inside(p) or y<0: return 0
	var h := base_height(p)
	var roof := int(roof_levels[index_of(p)])
	if roof==0: return int(rock_types[index_of(p)])
	if y<h: return v4_type(p,y,h)
	return int(rock_types[index_of(p)]) if y>=roof else 0

# Most columns are one rock interval and at most four topsoil cells.
# Avoid per-voxel script calls in the native block worker.
func fill_v4_column(buffer: VoxelBuffer, origin: Vector3i, size: Vector3i, x: int, z: int, p: Vector2i, h: int) -> void:
	var lo := maxi(0,-origin.y)
	var hi := mini(size.y,h-origin.y)
	if hi<=lo: return
	var rock := int(rock_types[index_of(p)])
	var upper := clampi(h-origin.y-(1 if cave else 4),lo,hi)
	if upper>lo:
		if cave and rock>=17 and rock<=21:
			for y: int in range(lo,upper):
				buffer.set_voxel(v4_type(p,origin.y+y,h),x,y,z,CHANNEL)
		else:
			buffer.fill_area(rock,Vector3i(x,lo,z),Vector3i(x+1,upper,z+1),CHANNEL)
	for y: int in range(upper,hi):
		buffer.set_voxel(v4_type(p,origin.y+y,h),x,y,z,CHANNEL)
