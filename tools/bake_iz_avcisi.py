#!/usr/bin/env python3
"""Compile the exact C05 UV mesh and accepted pose algorithms into native Godot skin data.
Torso quads are split at the source 5 cm planes, not remeshed or recolored.
"""
import argparse, hashlib, json, math, sys, tempfile, zipfile
from pathlib import Path
import numpy as np
from scipy.spatial.transform import Rotation
ROOT=Path(__file__).resolve().parents[1]
MODEL='bd3232441a4d9203c4c96cb9c080a5bb469b0350e5ff4b5b1377bba3eb673f27'
ANIM='62d4512d62c0f4be8745c63ee1511e112f706e5556ae1f7e3a61a8cea9ed1cc3'

def checked(path,sha):
 assert hashlib.sha256(path.read_bytes()).hexdigest()==sha,path
 return zipfile.ZipFile(path)

def quad_strips(v,uv,torso):
 # Quad corners are cyclic. Each nonconstant z edge is on the source grid.
 if not torso or np.ptp(v[:,2])<1e-8: return [(v,uv)]
 if abs(v[1,2]-v[0,2])<1e-8: v=np.roll(v,-1,axis=0);uv=np.roll(uv,-1,axis=0)
 assert abs(v[0,2]-v[3,2])<1e-8 and abs(v[1,2]-v[2,2])<1e-8
 n=round(abs(v[1,2]-v[0,2])/.05);assert n>=1
 out=[]
 for i in range(n):
  a=i/n;b=(i+1)/n
  def sub(q):return np.array([q[0]*(1-a)+q[1]*a,q[0]*(1-b)+q[1]*b,q[3]*(1-b)+q[2]*b,q[3]*(1-a)+q[2]*a])
  out.append((sub(v),sub(uv)))
 return out

def bake(source,out):
 with tempfile.TemporaryDirectory() as d:
  p=Path(d)
  with checked(source/'animations_approved.zip',ANIM) as z:
   for name in z.namelist():
    assert Path(name).name==name; (p/name).write_bytes(z.read(name))
  sys.path.insert(0,str(p))
  import old as a, feline as f, behavior as b, locomotion as loc, route, turn_pose
  with checked(source/'source_v04.zip',MODEL) as z:
   j=json.loads(z.read('iz_avcisi.json'));mesh=json.loads(z.read('runtime512/projection_mesh.json'));skin=z.read('runtime512/projection_atlas.webp')
  assert set(j['parts'])==set(a.KEYS)==set(mesh)
  for k,v in j['parts'].items():
   assert a.CELLS[k]=={tuple(c[:3]):a.NAMES.index(c[3]) for c in v['cells']},k
   assert np.allclose(a.ORIG[k],np.array(v['origin_grid'])*.05) and np.allclose(a.BAS[k],v['basis']),k
  planes=sorted({int(round(a.rest('torso',v)[2]/.05)) for q in mesh['torso']['quads'] for v in q['vertices']})
  planes=list(range(min(planes),max(planes)+1)); keys=a.KEYS+['spine_%d'%z for z in planes]; plane_index={z:len(a.KEYS)+i for i,z in enumerate(planes)}
  verts=[];uvs=[];bones=[];norms=[];indices=[];source_quads=0;source_area=0.;out_area=0.
  for k,m in mesh.items():
   for q in m['quads']:
    source_quads+=1; v=np.array([a.rest(k,x) for x in q['vertices']]); uv=np.array(q['uv_px'],dtype=float)/512
    area=np.linalg.norm(np.cross(v[1]-v[0],v[3]-v[0])); source_area+=area
    for w,u in quad_strips(v,uv,k=='torso'):
     n=np.cross(w[1]-w[0],w[3]-w[0]);ar=np.linalg.norm(n);assert ar>1e-9;out_area+=ar;n/=ar
     base=len(verts);verts.extend(w.tolist());uvs.extend(u.tolist());norms.extend([n.tolist()]*4)
     bones.extend([plane_index[round(x[2]/.05)] if k=='torso' else a.KEYS.index(k) for x in w]);indices.extend([base,base+2,base+1,base,base+3,base+2])
  assert source_quads==982 and abs(source_area-out_area)<1e-7 and np.min(uvs)>=0 and np.max(uvs)<=1
  specs=[('idle',3.,True,0.,lambda t:a.pose('idle',t)),('listen',2.6,False,0.,lambda t:a.pose('listen',t))]
  specs += [(m,v[0],True,v[1]/v[0],lambda t,m=m:f.pose(m,t)) for m,v in f.GAITS.items()]
  specs += [(m,d,m in ('limp','backstep','swim','sleep'),-.28 if m=='backstep' else .30 if m=='limp' else 0.,lambda t,m=m:b.pose(m,t)) for m,d in b.DUR.items()]
  specs += [(r.name,r.duration,False,2.2,lambda t,r=r:turn_pose.pose(r,t)) for r in route.ROUTES]
  assert len(specs)==34
  clips={};frames=[];contacts=[];legdata=[];support=[];max_error=0.;min_y=0.;vp=np.asarray(verts);bp=np.asarray(bones)
  for key,(ns,A,B,C,paw) in a.LEGS.items():legdata.append({'kind':key[0],'side':key[1],'bones':[keys.index(k) for k in ns],'a':A.tolist(),'b':B.tolist(),'c':C.tolist(),'paw':paw.tolist()})
  for mode,duration,loop,speed,pose in specs:
   count=math.ceil(duration*60)+1; start=len(frames);clips[mode]={'start':start,'count':count,'duration':duration,'loop':loop,'speed':speed}
   for t in np.linspace(0,duration,count):
    D,C,_=pose(float(t));RR,TT=[],[]
    for k in a.KEYS:
     R,T=D[k];RR.append(R);TT.append(T)
    R,T=D['torso']; archmode=mode if mode in f.GAITS else 'gallop' if mode in [r.name for r in route.ROUTES] else None
    for z in planes:
     v=np.array([0.,0.,z*.05]);q=f.spine_map(v,archmode,t) if archmode else v
     RR.append(R);TT.append(T+R@(q-v))
    RR=np.array(RR);TT=np.array(TT);quat=Rotation.from_matrix(RR).as_quat(); data=np.concatenate([quat,TT],axis=1).astype('<f4');assert np.isfinite(data).all()
    # Verify generated bone transforms against the approved mathematical pose.
    true=np.einsum('nij,nj->ni',RR[bp],vp)+TT[bp];roundtrip=np.einsum('nij,nj->ni',Rotation.from_quat(data[:,:4]).as_matrix()[bp],vp)+data[:,4:][bp]
    max_error=max(max_error,float(np.max(np.abs(true-roundtrip))));min_y=min(min_y,float(true[:,1].min()))
    frames.append(data.tobytes());contacts.append([C[k][0].tolist() for k in a.LEGS]);support.append([bool(C[k][1]) for k in a.LEGS])
  assert max_error<1e-5 and min_y>-.002,(max_error,min_y)
  # Keep the exact authored gait parameters, not 60 Hz rounded phase
  # estimates. Contacts are sole centres measured from the true rigid skin.
  terrain_gaits={}
  for name in ('walk','trot','gallop'):
   period,stride,duty,lift=f.GAITS[name]
   terrain_legs=[]
   for key,leg in zip(a.LEGS,legdata):
    phase=f.PHASES[name][key]
    bone=leg['bones'][-1]
    v=vp[bp==bone];lo=v.min(axis=0);hi=v.max(axis=0)
    sole=np.array([(lo[0]+hi[0])*.5,lo[1],(lo[2]+hi[2])*.5])
    D,_,_=f.pose(name,phase*period)
    R,T=D[keys[bone]]
    terrain_legs.append({'phase':phase,'duty':duty,'anchor':(R@sole+T).tolist()})
   terrain_gaits[name]={'stride':stride,'period':period,'legs':terrain_legs}
  meta={'version':1,'terrain_gaits':terrain_gaits,'model_sha256':MODEL,'animation_sha256':ANIM,'keys':keys,'source_cells':3641,'source_quads':source_quads,'vertices':verts,'normals':norms,'uv':uvs,'bones':bones,'indices':indices,'clips':clips,'legs':legdata,'contacts':contacts,'support':support,'frames':len(frames),'pose_error_m':max_error,'min_y_m':min_y}
  out.parent.mkdir(parents=True,exist_ok=True)
  with zipfile.ZipFile(out,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=6) as z:
   for name,raw in [('manifest.json',json.dumps(meta,separators=(',',':')).encode()),('poses.f32',b''.join(frames)),('skin.webp',skin)]:
    info=zipfile.ZipInfo(name,(2026,12,12,0,0,0));info.compress_type=zipfile.ZIP_DEFLATED;z.writestr(info,raw)
  print('C05_BAKE_OK',len(clips),len(frames),len(keys),len(indices)//3,max_error,min_y,out.stat().st_size)
if __name__=='__main__':
 p=argparse.ArgumentParser();p.add_argument('--source',type=Path,default=ROOT/'tools/iz_avcisi');p.add_argument('--output',type=Path,default=ROOT/'voxel3d/data/iz_avcisi_animation.zip');args=p.parse_args();bake(args.source,args.output)
