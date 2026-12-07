extends VoxelGeneratorScript
const S = preload("res://voxel3d/scale.gd")
const CHANNEL: int = VoxelBuffer.CHANNEL_COLOR
const SIDE: int = S.VOXEL_HALF*2
const PATH: int = 7
const WET: int = 4
var cave: bool = false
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

func configure(seed_number: int, is_cave: bool, delta: Dictionary = {}) -> void:
	cave = is_cave
	edits = delta.duplicate(true)
	var cache_key := "%d:%d" % [seed_number,int(cave)]
	if cached.has(cache_key):
		var record: Array = cached[cache_key]
		base_levels=record[0]
		land_types=record[1]
		river_centers=record[2]
		river_widths=record[3]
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

func inside(p: Vector2i) -> bool:
	return S.valid_voxel(p)

func index_of(p: Vector2i) -> int:
	return (p.y+S.VOXEL_HALF)*SIDE+p.x+S.VOXEL_HALF

func base_height(p: Vector2i) -> int:
	return int(base_levels[index_of(p)]) if inside(p) else 0

func height_at(p: Vector2i) -> int:
	if not inside(p): return 0
	return clampi(base_height(p)+int(edits.get(S.key(S.nav_from_voxel(p)),0)),1,S.MAX_HEIGHT)

func surface_type(p: Vector2i,h: int) -> int:
	if not inside(p): return 0
	if cave: return 5
	if h<=S.WATER_HEIGHT: return WET
	var material := int(land_types[index_of(p)])
	return 3 if material==WET else material

func type_at(p: Vector2i,y: int,h: int) -> int:
	if y<0 or y>=h or not inside(p): return 0
	if y==0: return 3
	if y<h-1: return 3 if cave else 2
	return surface_type(p,h)

func _get_used_channels_mask() -> int:
	return 1 << CHANNEL

func _generate_block(buffer: VoxelBuffer,origin: Vector3i,lod: int) -> void:
	var size := buffer.get_size()
	if lod!=0 or origin.y>=S.MAX_HEIGHT or origin.y+size.y<=0: return
	for z: int in range(size.z):
		for x: int in range(size.x):
			var p := Vector2i(origin.x+x,origin.z+z)
			if not inside(p): continue
			var h := height_at(p)
			var top := surface_type(p,h)
			for y: int in range(maxi(0,-origin.y),mini(size.y,h-origin.y)):
				var gy := origin.y+y
				var material := 3 if gy==0 else (top if gy==h-1 else (3 if cave else 2))
				buffer.set_voxel(material,x,y,z,CHANNEL)
