extends RefCounted
# HPA*: connected subregions and border portals, refined with local A*.
# No scene tree, generator calls, physics or shared mutable graph.
const S = preload("res://voxel3d/scale.gd")
const WIDTH := S.NAV_HALF*2
const COUNT := WIDTH*WIDTH
const SIDE := S.VOXEL_HALF*2
const DIRS: Array[Vector2i] = [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.DOWN,Vector2i.UP,Vector2i(1,1),Vector2i(-1,-1),Vector2i(1,-1),Vector2i(-1,1)]
const INF := 1000000000
const CLUSTER := 8 # 6.4 metres, matches native mesh block footprint
var hierarchy: Dictionary = {}
var build_usec := 0
var abstract_expanded := 0
var mode := "lazy-cold"
var prefix := PackedVector2Array()
var first_usec := 0
var started_usec := 0
var stream_prefix := false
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

func _init(snapshot: Dictionary, index: Dictionary = {}) -> void:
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
	hierarchy=index
	if not index.is_empty():
		edge_cache=index.edges
		cell_cache=index.cells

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

func solve(from: Vector2i, targets: Array[Vector2i], publish_first: bool = false) -> PackedVector2Array:
	started_usec=Time.get_ticks_usec()
	stream_prefix=publish_first
	expanded=0
	abstract_expanded=0
	result=direct_route(from,targets)
	if not result.is_empty(): mode="direct"
	elif not hierarchy.is_empty():
		mode="HPA*"
		result=hierarchical_route(from,targets)
	else:
		mode="lazy-cold"
		result=search(from,targets)
	elapsed_usec=Time.get_ticks_usec()-started_usec
	return result

func search(from: Vector2i, targets: Array[Vector2i], component: int = -1) -> PackedVector2Array:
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
			if component>=0 and int(hierarchy.labels[v])!=component: continue
			if closed[v]!=0: continue
			var cost := costs[u]+(10 if k<4 else 14)
			if cost>=costs[v] or not edge(p,k): continue
			costs[v]=cost
			parents[v]=u
			push(heap,Vector2i((cost+heuristic(q,goals))*4096-mini(cost,4095),v))
	return PackedVector2Array()

static func cluster_id(p: Vector2i) -> Vector2i:
	return Vector2i((p.x+S.NAV_HALF)/CLUSTER,(p.y+S.NAV_HALF)/CLUSTER)

static func octile(a: Vector2i,b: Vector2i) -> int:
	var d := (a-b).abs()
	return 10*maxi(d.x,d.y)+4*mini(d.x,d.y)

# One revision-scoped worker builds the abstract graph before queries need it.
# Four-connected components suffice: every legal diagonal requires both
# orthogonal corridors. Keep every legal cardinal border portal, not a sample.
func build_hierarchy() -> void:
	var start := Time.get_ticks_usec()
	var labels := PackedInt32Array()
	labels.resize(COUNT)
	labels.fill(-1)
	var reps := PackedInt32Array()
	var neighbors: Dictionary = {}
	var portals: Dictionary = {}
	for i: int in range(COUNT):
		if i%32==0 and is_cancelled(): return
		if labels[i]>=0 or not passable(cell(i)): continue
		var comp := reps.size()
		reps.append(i)
		var region := cluster_id(cell(i))
		var queue := PackedInt32Array([i])
		var cursor := 0
		labels[i]=comp
		while cursor<queue.size():
			var u := queue[cursor]
			cursor+=1
			var p := cell(u)
			for k: int in range(4):
				var q := p+DIRS[k]
				if not S.valid_nav(q) or cluster_id(q)!=region: continue
				var v := id(q)
				if labels[v]>=0 or not edge(p,k): continue
				labels[v]=comp
				queue.append(v)
		neighbors[comp]=PackedInt32Array()
	for i: int in range(COUNT):
		if i%32==0 and is_cancelled(): return
		if labels[i]<0: continue
		var p := cell(i)
		for k: int in [0,2]:
			var q := p+DIRS[k]
			if not S.valid_nav(q) or cluster_id(p)==cluster_id(q): continue
			var v := id(q)
			var a := labels[i]
			var b := labels[v]
			if b<0 or not edge(p,k): continue
			var key := Vector2i(a,b)
			var reverse := Vector2i(b,a)
			if not portals.has(key):
				portals[key]=PackedVector2Array()
				portals[reverse]=PackedVector2Array()
				var an: PackedInt32Array=neighbors[a]
				var bn: PackedInt32Array=neighbors[b]
				an.append(b)
				bn.append(a)
				neighbors[a]=an
				neighbors[b]=bn
			var forward: PackedVector2Array=portals[key]
			var back: PackedVector2Array=portals[reverse]
			forward.append(Vector2(i,v))
			back.append(Vector2(v,i))
			portals[key]=forward
			portals[reverse]=back
	# Global connected-component labels provide O(1) unreachable rejection.
	var connected := PackedInt32Array()
	connected.resize(reps.size())
	connected.fill(-1)
	for i: int in range(reps.size()):
		if connected[i]>=0: continue
		var queue := PackedInt32Array([i])
		connected[i]=i
		var cursor := 0
		while cursor<queue.size():
			var u := queue[cursor]
			cursor+=1
			for v: int in neighbors[u]:
				if connected[v]>=0: continue
				connected[v]=i
				queue.append(v)
	if is_cancelled(): return
	hierarchy={"labels":labels,"reps":reps,"neighbors":neighbors,"portals":portals,"connected":connected,"edges":edge_cache,"cells":cell_cache}
	build_usec=Time.get_ticks_usec()-start

# Safe straight line with adjacent 8-way steps, no corner cutting.
func direct_route(from: Vector2i,targets: Array[Vector2i]) -> PackedVector2Array:
	if not passable(from): return PackedVector2Array()
	var nearest := INF
	var target := from
	for q: Vector2i in targets:
		if passable(q) and octile(from,q)<nearest:
			nearest=octile(from,q)
			target=q
	if nearest==INF: return PackedVector2Array()
	var delta := target-from
	var steps := maxi(absi(delta.x),absi(delta.y))
	var route := PackedVector2Array([Vector2(from)])
	var p := from
	for i: int in range(1,steps+1):
		var q := from+Vector2i((Vector2(delta)*float(i)/float(steps)).round())
		var k := DIRS.find(q-p)
		if k<0 or not edge(p,k): return PackedVector2Array()
		route.append(Vector2(q))
		p=q
	return route

# Abstract A* on connected cluster components. All adjacency links represent
# real portals; refinement is bounded to one cluster at a time.
func abstract_route(start: int, goals: Array[Vector2i]) -> PackedInt32Array:
	var labels: PackedInt32Array=hierarchy.labels
	var reps: PackedInt32Array=hierarchy.reps
	var connected: PackedInt32Array=hierarchy.connected
	var neighbors: Dictionary=hierarchy.neighbors
	var accepted: Array[Vector2i]=[]
	var goal_ids := PackedByteArray()
	goal_ids.resize(reps.size())
	for q: Vector2i in goals:
		if not passable(q): continue
		var c := labels[id(q)]
		if c<0 or connected[c]!=connected[start]: continue
		accepted.append(cell(reps[c]))
		goal_ids[c]=1
	if accepted.is_empty(): return PackedInt32Array()
	var costs := PackedInt32Array()
	var parents := PackedInt32Array()
	var closed := PackedByteArray()
	costs.resize(reps.size())
	costs.fill(INF)
	parents.resize(reps.size())
	parents.fill(-1)
	closed.resize(reps.size())
	var heap: Array[Vector2i]=[]
	costs[start]=0
	push(heap,Vector2i(heuristic(cell(reps[start]),accepted)*4096,start))
	while not heap.is_empty():
		if is_cancelled(): return PackedInt32Array()
		var u := pop(heap).y
		if closed[u]!=0: continue
		closed[u]=1
		abstract_expanded+=1
		if goal_ids[u]!=0:
			var route := PackedInt32Array()
			while u>=0:
				route.append(u)
				u=parents[u]
			route.reverse()
			return route
		for v: int in neighbors[u]:
			if closed[v]!=0: continue
			var cost := costs[u]+octile(cell(reps[u]),cell(reps[v]))
			if cost>=costs[v]: continue
			costs[v]=cost
			parents[v]=u
			push(heap,Vector2i((cost+heuristic(cell(reps[v]),accepted))*4096-mini(cost,4095),v))
	return PackedInt32Array()

func publish_prefix(path: PackedVector2Array) -> void:
	if not stream_prefix or path.size()<2 or first_usec>0: return
	mutex.lock()
	prefix=path.duplicate()
	first_usec=maxi(1,Time.get_ticks_usec()-started_usec)
	mutex.unlock()

func take_prefix() -> PackedVector2Array:
	mutex.lock()
	var output := prefix
	prefix=PackedVector2Array()
	mutex.unlock()
	return output

func hierarchical_route(from: Vector2i,targets: Array[Vector2i]) -> PackedVector2Array:
	if not passable(from): return PackedVector2Array()
	var labels: PackedInt32Array=hierarchy.labels
	var comp := labels[id(from)]
	if comp<0: return PackedVector2Array()
	var coarse := abstract_route(comp,targets)
	if coarse.is_empty(): return PackedVector2Array()
	var path := PackedVector2Array([Vector2(from)])
	var p := from
	var final_goals: Array[Vector2i]=[]
	for q: Vector2i in targets:
		if S.valid_nav(q) and labels[id(q)]==coarse[-1]: final_goals.append(q)
	if final_goals.is_empty(): return PackedVector2Array()
	for i: int in range(coarse.size()-1):
		if is_cancelled(): return PackedVector2Array()
		var a := coarse[i]
		var b := coarse[i+1]
		var options: PackedVector2Array=hierarchy.portals[Vector2i(a,b)]
		var best := INF
		var entry := p
		var exit := p
		for pair: Vector2 in options:
			var u := cell(int(pair.x))
			var v := cell(int(pair.y))
			var score := octile(p,u)+heuristic(v,final_goals)
			if score<best:
				best=score
				entry=u
				exit=v
		var local := search(p,[entry],a)
		if local.is_empty(): return PackedVector2Array()
		for j: int in range(1,local.size()): path.append(local[j])
		path.append(Vector2(exit))
		p=exit
		publish_prefix(path)
	var tail := search(p,final_goals,coarse[-1])
	if tail.is_empty(): return PackedVector2Array()
	for j: int in range(1,tail.size()): path.append(tail[j])
	return path
