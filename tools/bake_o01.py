#!/usr/bin/env python3
"""Bake approved editable O01 sources to one compact native pose bank.
No external animations. Never changes canonical mesh or gameplay position.
Run: python tools/bake_o01.py [--emit-transfer] (numpy scipy numba Pillow).
"""
import argparse, base64, hashlib, json, math, pathlib, sys, tempfile, zipfile, io
import numpy as np
from scipy.spatial.transform import Rotation
ROOT=pathlib.Path(__file__).resolve().parent.parent
FPS=60
OUT=ROOT/'voxel3d/data/o01_actions.zip'
SOURCES={'TAMU_O01_onayli_animasyon_kaynak.zip':'b43f39d038e769577a569690396b243ffc6bb11f269daea79793af7657c2012d','TAMU_crafting_insaat_tasima_kod.zip':'c4bab67ac54729bade3d4181bef59baa78385c57ae2d12cf30015045be87bebf'}
JOINTS=['pelvis','torso','head','arm_l','elbow_l','wrist_l','leg_l','knee_l','ankle_l','arm_r','elbow_r','wrist_r','leg_r','knee_r','ankle_r']

def verify_archive(name):
    p=ROOT/'tools'/name
    if hashlib.sha256(p.read_bytes()).hexdigest()!=SOURCES[name]:raise ValueError(f'Unexpected source hash: {p}')
    return zipfile.ZipFile(p)

def arr(x):
    a=np.asarray(x,dtype=float)
    if not np.isfinite(a).all():raise ValueError('Non-finite pose')
    return np.round(a,6).tolist()

class Baker:
    def __init__(self):self.meshes=[];self.mesh_cache={};self.clips={}
    def prop(self,v,tr,c,tag):
        # Every authored prop is a rigid mesh (boxes/steel geometry). Preserve
        # exact vertices/topology with a stable reference shape and rigid transform.
        v=np.asarray(v,float);tr=np.asarray(tr,int);center=v.mean(0);local=v-center
        key=(str(tag),tuple(tr.ravel()),tuple(np.asarray(c,dtype=int).ravel()),len(v))
        candidates=self.mesh_cache.setdefault(key,[])
        for index,rest in candidates:
            u,_,vt=np.linalg.svd(rest.T@local);mat=u@vt
            if np.linalg.det(mat)<0:u[:,-1]*=-1;mat=u@vt
            if np.max(np.abs(rest@mat-local))<2e-5:
                return [index,arr(center),arr(Rotation.from_matrix(mat.T).as_quat())]
        index=len(self.meshes);candidates.append((index,local.copy()));self.meshes.append({'tag':str(tag),'v':arr(local),'t':tr.tolist(),'c':np.asarray(c,dtype=int).tolist()});return [index,arr(center),[0,0,0,1]]
    def frame(self,a,s,props=True):
        root=s.get('root',0.)
        if np.isscalar(root):root=[0,0,float(root)]
        elif len(root)==2:root=[float(root[0]),0,float(root[1])]
        return {'p':arr(list(a.rig.pos[0])),'q':arr([[q.x,q.y,q.z,q.w] for q in a.rig.rot]),'r':arr(root),'f':[bool(x) for x in s.get('contacts',s.get('planted',[True,True]))],'props':[self.prop(*p) for p in s.get('props',[]) if props]}
    def add(self,name,duration,fn,actor,loop=False,contact=None,source='approved',root_motion=False):
        frames=[]
        for i in range(round(duration*FPS)+1):
            a=actor();s=fn(a,i/FPS);frames.append(self.frame(a,s));
        self.clips[name]={'duration':duration,'loop':loop,'source':source,'root_motion':root_motion,'contact':contact,'frames':frames}
        print('BAKED',name,len(frames),flush=True)
    def work(self,bank):
        # Exact source poses. Convert the source box records to shared meshes.
        corners=np.array([[-1,-1,-1],[1,-1,-1],[1,1,-1],[-1,1,-1],[-1,-1,1],[1,-1,1],[1,1,1],[-1,1,1]])
        tr=np.array([[0,2,1],[0,3,2],[4,5,6],[4,6,7],[0,1,5],[0,5,4],[1,2,6],[1,6,5],[2,3,7],[2,7,6],[3,0,4],[3,4,7]])
        assert bank['joints']==JOINTS and bank['fps']==FPS
        for name,clip in bank['clips'].items():
            frames=[]
            for f in clip['frames']:
                props=[]
                for p in f['props']:
                    # Preview bench/board/beam are scenery, not inventory props.
                    tag=p['name']
                    if tag.startswith('bench_') or tag in ['board','beam']:continue
                    v=(corners*np.asarray(p['half']))@Rotation.from_quat(p['q']).as_matrix().T+np.asarray(p['c'])
                    color=[145,105,65] if tag!='hammer_head' else [140,150,153]
                    props.append(self.prop(v,tr,color,tag))
                frames.append({'p':arr(f['pelvis']),'q':arr(f['q']),'r':arr(f['root']),'f':f['planted'],'props':props})
            self.clips[name]={'duration':clip['duration'],'loop':clip['loop'],'source':'rebuilt_work','root_motion':name=='carry','contact':None,'frames':frames}
            print('BAKED',name,len(frames),flush=True)

def main():
    parser=argparse.ArgumentParser();parser.add_argument('--emit-transfer',action='store_true');args=parser.parse_args()
    b=Baker()
    with tempfile.TemporaryDirectory(prefix='tamu-o01-') as tmp:
        lab=pathlib.Path(tmp)
        with verify_archive('TAMU_O01_onayli_animasyon_kaynak.zip') as z:z.extractall(lab)
        sys.path.insert(0,tmp)
        import mobends_grounded_preview as gait
        import mobends_actions as actions
        import mobility
        import tools_actions as tools
        import tools_impact as impact
        import sword_actions as sword
        # These source functions use the approved archive's real canonical rig.
        for kind,speed,sign in [('walk',.65,1),('walk',1.4,1),('run',2.475,1),('run',4.5,1),('strafe',.65,1),('strafe',.65,-1),('strafe',1.4,1),('strafe',1.4,-1),('strafe',2.475,1),('strafe',2.475,-1),('strafe',4.5,1),('strafe',4.5,-1)]:
            name=f'{kind}_{str(speed).replace(".","p")}' + (('_r' if sign>0 else '_l') if kind=='strafe' else '')
            def fn(a,t,k=kind,s=speed,d=sign):
                _,_,_,feet,contacts,err,_=gait.solve(a,k,t,d,s,**gait.options(k,s));return {'contacts':contacts}
            # 60 samples per normalized phase; runtime uses live distance phase.
            b.add(name,1.,fn,gait.A,True)
        for name,duration,fn,_ in actions.SHOTS:b.add(name,duration,fn,actions.A,root_motion=name=='crouch')
        for name,sign,duration,_ in mobility.SHOTS:
            label=('dodge_right' if sign>0 else 'dodge_left') if name=='side' else name
            b.add(label,duration,lambda a,t,n=name,s=sign:mobility.movement(a,t,n,s),mobility.A,root_motion=True)
        for name in ['axe','pick','hammer']:
            b.add(name,impact.cycle_time(name),lambda a,t,n=name:impact.action(a,t,n),impact.A,contact=impact.contact_time(name))
        b.add('pickup',2.4,lambda a,t:tools.pose(a,t,'pickup'),tools.A,contact=1.08)
        for name,duration,_ in sword.SHOTS:b.add(name,duration,lambda a,t,n=name:sword.action(a,t,n),sword.A,contact=sword.CONTACT[name])
        # Recovered farming is not byte-identical to the old preview. Rerun
        # the original mesh audits before accepting it into the pose bank.
        import shutil
        shutil.copyfile(ROOT/'tools/farming_front_recovered.py',lab/'farming_front_recovered.py')
        import farming_front_recovered as farming
        reports=farming.audit((30,60,120))
        if any(r['bad'] for r in reports):
            print('FARM_RECOVERY_REJECTED',[(r['kind'],r['fps'],r['bad']) for r in reports if r['bad']],flush=True)
        else:
            for name,duration,_ in farming.SHOTS:b.add('farm_'+name,duration,lambda a,t,n=name:farming.pose_farm(a,t,n),farming.A,source='recovered_farm')
        shutil.copyfile(ROOT/'tools/ranged_recovered.py',lab/'ranged_recovered.py')
        import ranged_recovered as ranged
        for name,duration in ranged.SHOTS:
            reports=ranged.audit(name,duration,(30,60,120,240) if name=='spear' else (30,60,120))
            if any(row['bad'] or row['error']>0.006 or row['sole']>0.001 or row['slide']>0.001 for row in reports):
                print('RANGED_RECOVERY_REJECTED',name,flush=True)
            else:
                b.add(name,duration,ranged.bow_pose if name=='bow' else ranged.spear_pose,ranged.A,source='recovered_ranged')
        with verify_archive('TAMU_crafting_insaat_tasima_kod.zip') as z:b.work(json.loads(z.read('work_clips.json')))
    bank={'schema':2,'fps':FPS,'joints':JOINTS,'sources':SOURCES,'meshes':b.meshes,'clips':b.clips}
    raw=json.dumps(bank,separators=(',',':'),ensure_ascii=True,allow_nan=False).encode()
    buffer=io.BytesIO()
    with zipfile.ZipFile(buffer,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=9) as z:
        info=zipfile.ZipInfo('actions.json',(2026,12,11,0,0,0));info.compress_type=zipfile.ZIP_DEFLATED;z.writestr(info,raw,compresslevel=9)
    data=buffer.getvalue();OUT.parent.mkdir(parents=True,exist_ok=True);OUT.write_bytes(data)
    with zipfile.ZipFile(OUT) as z:assert json.loads(z.read('actions.json'))==bank
    print('O01_BANK_OK',len(b.clips),len(b.meshes),len(data),hashlib.sha256(data).hexdigest(),flush=True)
    if args.emit_transfer:
        content=base64.b64encode(data).decode();print('O01_TRANSFER_START',len(content),flush=True)
        for i in range(0,len(content),4096):print('O01_B64:'+content[i:i+4096],flush=True)
        print('O01_TRANSFER_END',flush=True)
if __name__=='__main__':main()
