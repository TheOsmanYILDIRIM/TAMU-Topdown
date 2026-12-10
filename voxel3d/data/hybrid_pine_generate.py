from pathlib import Path
import numpy as np, json, struct
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from collections import deque
ROOT=Path(__file__).resolve().parent
import sys
V=int(sys.argv[1]) if len(sys.argv)>1 else 1
P=ROOT/f"cam_{V:02d}"
P.mkdir(exist_ok=True)
UNIT=.05
rng=np.random.default_rng(41+V*31)
wood=set();parts=[];placements=[]
# Shared exact bark and approved channel texture. The GLB uses a baked palette, RG remains editable.
from material import make_leaf, mipmaps, filtered
leaf,wood_mask=make_leaf()
bark=Image.open(ROOT/'bark.png').convert('RGBA')
def line(a,b):
 a=np.array(a,int);b=np.array(b,int);d=b-a;n=max(abs(d));p=a.copy();out=[tuple(p)]
 for i in range(1,n+1):
  q=np.rint(a+d*i/n).astype(int)
  for k in sorted(range(3),key=lambda k:-abs(d[k])):
   while p[k]!=q[k]:p[k]+=int(np.sign(q[k]-p[k]));out.append(tuple(p))
 return out
def part(name,cells,parent='trunk'):
 cells=set(cells)-wood;wood.update(cells);parts.append(dict(id=name,parent=parent,cells=[list(map(int,p)) for p in sorted(cells)]))
# Trunk: 25 cm at ground, taper to one voxel at the leader.
trunk=set()
# Each variation is an independently authored integer-grid tree, not a scaled mesh.
configs={
 1:dict(name='Geniş taç',height=94,tiers=[(27,28,7,1.22),(41,24,7,1.13),(55,18,6,.96),(68,13,5,.80),(79,8,4,.63),(88,4,3,.43)],trunk=5,lean=1,rise=.14,inner=.73),
 2:dict(name='Uzun ve dar',height=112,tiers=[(35,20,6,1.08),(50,17,6,.98),(65,14,6,.86),(80,11,5,.72),(94,7,4,.55),(106,4,3,.40)],trunk=5,lean=1,rise=.26,inner=.80),
 3:dict(name='Kompakt ve sık',height=77,tiers=[(19,20,7,1.06),(31,17,7,.98),(43,13,6,.83),(55,9,5,.69),(66,6,4,.53),(73,3,3,.37)],trunk=4,lean=0,rise=.12,inner=.70),
 4:dict(name='Asimetrik',height=100,tiers=[(29,25,7,1.14),(44,22,7,1.04),(59,17,6,.91),(73,12,5,.74),(86,7,4,.57),(95,4,3,.41)],trunk=5,lean=3,rise=.17,inner=.73),
 5:dict(name='Olgun katmanlı',height=108,tiers=[(36,28,8,1.25),(52,23,7,1.11),(68,18,6,.96),(82,12,5,.79),(94,8,4,.64),(103,4,3,.43)],trunk=6,lean=1,rise=.10,inner=.68)
}
cfg=configs[V];H=cfg['height']
def stem_x(z): return int(round(cfg['lean']*max(0,(z/H-.48)/.52)))
for z in range(H):
 f=z/H;w=max(1,cfg['trunk']-int(f*cfg['trunk']));w=max(w,2) if f<.86 else w
 x=stem_x(z);y=0
 for i in range(-(w//2),-(w//2)+w):
  for j in range(-(w//2),-(w//2)+w):trunk.add((i+x,j+y,z))
 if z>0 and stem_x(z)!=stem_x(z-1):trunk.add((stem_x(z-1),0,z))
part('trunk',trunk,None)
for i,(dx,dy) in enumerate([(1,0),(-1,0),(0,1),(0,-1)]):
 part('root_%d'%i,line((dx,dy,2),(dx*4,dy*4,0)))
def cluster(p,d,h,w,phase,parent):
 p=np.asarray(p,float);d=np.asarray(d,float);d/=np.linalg.norm(d);anchor=(p+.5)*UNIT-d*.018
 placements.append(dict(id=f'leaf_{len(placements):02}',parent=parent,anchor_m=anchor.tolist(),axis=d.tolist(),height_m=h,width_m=w,planes=2,rotation_rad=phase))
# Six regular but subtly staggered conifer tiers. Low radial shoots create
# readable boughs, rather than randomly pointing foliage in every direction.
for t,(z,rad,n,h) in enumerate(cfg['tiers']):
 for i in range(n):
  a=2*np.pi*i/n+t*.38+rng.uniform(-.045,.045);r=rad*rng.uniform(.94,1.06)*(1+.18*np.cos(a-.8) if V==4 else 1);zz=z+int(rng.integers(-1,2));d=np.array([np.cos(a),np.sin(a),0]);start=np.array([stem_x(zz),0,zz]);mid=np.rint(d*r*.40+start+[0,0,1]).astype(int);tip=np.rint(d*r*.84+start+[0,0,-1+t//3]).astype(int);name=f'branch_{t}_{i}';cells=line(start,mid)+line(mid,tip)
  if t<2:cells += [(x,y,k-1) for x,y,k in cells[:max(2,len(cells)//4)]]
  part(name,cells)
  # One outer sprig and one inner overlapping sprig, both along the same ray.
  # Axis moderately rises; the broad sprig and horizontal plane form a layered fan.
  p=np.rint(start*.48+mid*.52).astype(int);p=np.array(min(cells,key=lambda v:sum((np.array(v)-p)**2)))
  cluster(p,d*.70+[0,0,cfg["inner"]],h*.91,h*.91,.0,name)
  p=np.rint(mid*.8+tip*.2).astype(int);p=np.array(min(cells,key=lambda v:sum((np.array(v)-p)**2)))
  cluster(p,d*.98+[0,0,cfg["rise"]+.045*t],h*1.20,h*.98,.0,name)
# One apex; align collar close to leader.
cluster((stem_x(H-1),0,H-1),[.02,-.02,1],.58 if V!=3 else .48,.38,.0,'trunk')
# Validate unique, face-connected wood and anchored foliage.
seen={next(iter(wood))};q=deque(seen)
while q:
 p=q.popleft()
 for d in [(1,0,0),(-1,0,0),(0,1,0),(0,-1,0),(0,0,1),(0,0,-1)]:
  v=tuple(x+y for x,y in zip(p,d))
  if v in wood and v not in seen:seen.add(v);q.append(v)
assert seen==wood,(len(seen),len(wood))
for c in placements:
 p=(np.array(c['anchor_m'])+np.array(c['axis'])*.018)/UNIT-.5
 assert tuple(np.rint(p).astype(int)) in wood
meshes=[dict(p=[],n=[],uv=[],idx=[]),dict(p=[],n=[],uv=[],idx=[])]
def quad(i,pts,n,uv):
 m=meshes[i];k=len(m['p']);m['p'].extend(pts);m['n'].extend([n]*4);m['uv'].extend(uv);m['idx'].extend([k,k+1,k+2,k,k+2,k+3])
faces=[((1,0,0),[(1,0,0),(1,1,0),(1,1,1),(1,0,1)]),((-1,0,0),[(0,1,0),(0,0,0),(0,0,1),(0,1,1)]),((0,1,0),[(1,1,0),(0,1,0),(0,1,1),(1,1,1)]),((0,-1,0),[(0,0,0),(1,0,0),(1,0,1),(0,0,1)]),((0,0,1),[(0,0,1),(1,0,1),(1,1,1),(0,1,1)]),((0,0,-1),[(0,1,0),(1,1,0),(1,0,0),(0,0,0)])]
for v in sorted(wood):
 for n,ps in faces:
  if tuple(np.array(v)+n) in wood:continue
  p=np.array(ps)+v;u=p[:,1] if n[0] else p[:,0];vv=p[:,2] if not n[2] else p[:,1];quad(0,p*.05,n,np.stack([u/8,-vv/12],axis=1))
for c in placements:
 a=np.array(c['anchor_m']);d=np.array(c['axis']);b=np.cross(d,[0,1,0]);b/=np.linalg.norm(b);o=np.cross(d,b);w=c['width_m'];h=c['height_m']
 for k in range(2):
  t=c['rotation_rad']+k*np.pi/2;u=b*np.cos(t)+o*np.sin(t);quad(1,[a-u*w*.5,a+u*w*.5,a+u*w*.5+d*h,a-u*w*.5+d*h],np.cross(u,d),[(0,1),(1,1),(1,0),(0,0)])
# Export self-contained GLB with two material surfaces, binary cutout and double-sided foliage.
blob=bytearray();views=[];accessors=[]
def view(b,target=None):
 while len(blob)%4:blob.append(0)
 off=len(blob);blob.extend(b);v={'buffer':0,'byteOffset':off,'byteLength':len(b)}
 if target:v['target']=target
 views.append(v);return len(views)-1
def acc(a,typ,comp,target):
 a=np.asarray(a,dtype='<f4' if comp==5126 else '<u4');v=view(a.tobytes(),target);r={'bufferView':v,'componentType':comp,'count':len(a),'type':typ}
 if target==34962 and typ=='VEC3':r.update(min=a.min(0).tolist(),max=a.max(0).tolist())
 accessors.append(r);return len(accessors)-1
primitives=[]
for i,m in enumerate(meshes):
 p=np.array(m['p'])[:,[0,2,1]]*[1,1,-1];n=np.array(m['n'])[:,[0,2,1]]*[1,1,-1]
 primitives.append({'attributes':{'POSITION':acc(p,'VEC3',5126,34962),'NORMAL':acc(n,'VEC3',5126,34962),'TEXCOORD_0':acc(m['uv'],'VEC2',5126,34962)},'indices':acc(m['idx'],'SCALAR',5125,34963),'material':i})
images=[{'bufferView':view((ROOT/f).read_bytes()),'mimeType':'image/png'} for f in ['bark.png','leaf.png']]
while len(blob)%4:blob.append(0)
g={'asset':{'version':'2.0','generator':'TAMU hybrid tree prototype'},'scene':0,'scenes':[{'nodes':[0]}],'nodes':[{'mesh':0,'name':'TAMU hybrid tree'}],'meshes':[{'primitives':primitives}],'buffers':[{'byteLength':len(blob)}],'bufferViews':views,'accessors':accessors,'images':images,'samplers':[{'magFilter':9729,'minFilter':9987,'wrapS':10497,'wrapT':10497},{'magFilter':9729,'minFilter':9987,'wrapS':33071,'wrapT':33071}],'textures':[{'source':i,'sampler':i} for i in range(2)],'materials':[{'name':'Bark','pbrMetallicRoughness':{'baseColorTexture':{'index':0},'metallicFactor':0,'roughnessFactor':1}},{'name':'Leaf cards','doubleSided':True,'alphaMode':'MASK','alphaCutoff':.5,'pbrMetallicRoughness':{'baseColorTexture':{'index':1},'metallicFactor':0,'roughnessFactor':1}}]}
j=json.dumps(g,separators=(',',':')).encode();j+=b' '*((-len(j))%4);(P/'tree.glb').write_bytes(struct.pack('<4sII',b'glTF',2,12+8+len(j)+8+len(blob))+struct.pack('<I4s',len(j),b'JSON')+j+struct.pack('<I4s',len(blob),b'BIN\0')+blob)
(P/'geometry.json').write_text(json.dumps({'name':cfg['name'],'voxel_size_m':.05,'up_axis':'Z','wood_voxels':[list(map(int,v)) for v in sorted(wood)],'wood_parts':parts,'leaf_clusters':placements},indent=2))

print(V,cfg["name"],len(wood),len(placements),np.ptp(np.concatenate([np.array(m["p"]) for m in meshes]),axis=0))
