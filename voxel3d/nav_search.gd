extends RefCounted
# Pure-data lazy A*. No scene tree, generator calls, physics or shared mutable graph.
const S = preload("res://voxel3d/scale.gd")
const WIDTH := S.NAV_HALF*2
const COUNT := WIDTH*WIDTH
const SIDE := S.VOXEL_HALF*2
const DIRS: Array[Vector2i] = [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.DOWN,Vector2i.UP,Vector2i(1,1),Vector2i(-1,-1),Vector2i(1,-1),Vector2i(-1,1)]
const INF := 1000000000
var base: PackedByteArray
var roofs: PackedByteArray
var fluids: PackedInt32Array
var edits: PackedInt32Array
var blocked: PackedByteArray
var cave: bool
var legacy: bool
var limit: int
var revision: int
var edge_cache := PackedByteArray()
var cell_cache := PackedByteArray()
var expanded := 0
var elapsed_usec := 0
var result := PackedVector2Array()
var mutex := Mutex.new()
var cancelled := false
var thread := Thread.new()

func _init(snapshot: Dictionary) -> void:
	base=snapshot.base
	roofs=snapshot.roofs
	fluids=snapshot.fluids
	edits=snapshot.edits
	blocked=snapshot.blocked
	cave=snapshot.cave
	legacy=snapshot.legacy
	limit=snapshot.limit
	revision=snapshot.revision
	edge_cache.resize(COUNT*8)
	cell_cache.resize(COUNT)

func cancel() -> void:
	mutex.lock()
	cancelled=true
	mutex.unlock()

func is_cancelled() -> bool:
	mutex.lock()
	var value := cancelled
	mutex.unlock()
	return value

static func id(p: Vector2i) -> int:
	return (p.y+S.NAV_HALF)*WIDTH+p.x+S.NAV_HALF

static func cell(i: int) -> Vector2i:
	return Vector2i(i%WIDTH-S.NAV_HALF,int(i/WIDTH)-S.NAV_HALF)

static func voxel_index(p: Vector2i) -> int:
	return (p.y+S.VOXEL_HALF)*SIDE+p.x+S.VOXEL_HALF

func fine_height(p: Vector2i) -> int:
	var n := S.nav_from_voxel(p)
	return clampi(int(base[voxel_index(p)])+edits[id(n)],1,limit)

func fine_safe(p: Vector2i, h: int) -> bool:
	if legacy: return true
	var i := voxel_index(p)
	if cave and int(roofs[i])-int(base[i])<8: return false
	var f := fluids[i]
	return not (f<0 and f!=-32768 and -f>h)

func passable(p: Vector2i) -> bool:
	if not S.valid_nav(p): return false
	var i := id(p)
	if cell_cache[i]!=0: return cell_cache[i]==1
	var ok := blocked[i]==0
	if ok and cave and legacy: ok=absi(p.x)<35 and absi(p.y)<35
	if ok:
		var v := S.nav_sample(p)
		ok=fine_safe(v,fine_height(v))
	cell_cache[i]=1 if ok else 2
	return ok

func edge(p: Vector2i, k: int) -> bool:
	var d := DIRS[k]
	var q := p+d
	if not S.valid_nav(q): return false
	var key := id(p)*8+k
	var cached := edge_cache[key]
	if cached!=0: return cached==1
	var ok := passable(p) and passable(q)
	if ok and k>=4:
		var hx := 0 if d.x>0 else 1
		var hz := 2 if d.y>0 else 3
		ok=edge(p,hx) and edge(p,hz) and edge(p+DIRS[hx],hz) and edge(p+DIRS[hz],hx)
	if ok:
		var v := S.nav_sample(p)
		var previous := fine_height(v)
		if k<4 and absi(fine_height(S.nav_sample(q))-previous)>S.MAX_STEP:
			ok=false
		else:
			for j: int in range(1,S.NAV_VOXELS+1):
				var sample := v+d*j
				var h := fine_height(sample)
				if not fine_safe(sample,h) or absi(h-previous)>S.MAX_STEP:
					ok=false
					break
	edge_cache[key]=1 if ok else 2
	edge_cache[id(q)*8+(k^1)]=edge_cache[key]
	return ok

static func heuristic(p: Vector2i, goals: Array[Vector2i]) -> int:
	var best := INF
	for q: Vector2i in goals:
		var d := (q-p).abs()
		best=mini(best,10*maxi(d.x,d.y)+4*mini(d.x,d.y))
	return best

# Priority is integer octile distance; tie-break toward the goal.
static func push(heap: Array[Vector2i], item: Vector2i) -> void:
	var i := heap.size()
	heap.append(item)
	while i>0:
		var parent := (i-1)>>1
		if heap[parent].x<=item.x: break
		heap[i]=heap[parent]
		i=parent
	heap[i]=item

static func pop(heap: Array[Vector2i]) -> Vector2i:
	var first := heap[0]
	var last: Vector2i=heap.pop_back()
	if heap.is_empty(): return first
	var i := 0
	while i*2+1<heap.size():
		var child := i*2+1
		if child+1<heap.size() and heap[child+1].x<heap[child].x: child+=1
		if heap[child].x>=last.x: break
		heap[i]=heap[child]
		i=child
	heap[i]=last
	return first

func solve(from: Vector2i, targets: Array[Vector2i]) -> PackedVector2Array:
	var begin := Time.get_ticks_usec()
	expanded=0
	result=search(from,targets)
	elapsed_usec=Time.get_ticks_usec()-begin
	return result

func search(from: Vector2i, targets: Array[Vector2i]) -> PackedVector2Array:
	if not passable(from): return PackedVector2Array()
	var goals: Array[Vector2i] = []
	var goal_ids := PackedByteArray()
	goal_ids.resize(COUNT)
	for p: Vector2i in targets:
		if passable(p):
			goals.append(p)
			goal_ids[id(p)]=1
	if goals.is_empty(): return PackedVector2Array()
	var costs := PackedInt32Array()
	costs.resize(COUNT)
	costs.fill(INF)
	var parents := PackedInt32Array()
	parents.resize(COUNT)
	parents.fill(-1)
	var closed := PackedByteArray()
	closed.resize(COUNT)
	var heap: Array[Vector2i] = []
	var start := id(from)
	costs[start]=0
	push(heap,Vector2i(heuristic(from,goals)*4096,start))
	while not heap.is_empty():
		if expanded%32==0 and is_cancelled(): return PackedVector2Array()
		var u := pop(heap).y
		if closed[u]!=0: continue
		closed[u]=1
		expanded+=1
		if goal_ids[u]!=0:
			var reverse := PackedVector2Array()
			var cursor := u
			while cursor!=-1:
				reverse.append(Vector2(cell(cursor)))
				cursor=parents[cursor]
			reverse.reverse()
			return reverse
		var p := cell(u)
		for k: int in range(8):
			var q := p+DIRS[k]
			if not S.valid_nav(q): continue
			var v := id(q)
			if closed[v]!=0: continue
			var cost := costs[u]+(10 if k<4 else 14)
			if cost>=costs[v] or not edge(p,k): continue
			costs[v]=cost
			parents[v]=u
			push(heap,Vector2i((cost+heuristic(q,goals))*4096-mini(cost,4095),v))
	return PackedVector2Array()
