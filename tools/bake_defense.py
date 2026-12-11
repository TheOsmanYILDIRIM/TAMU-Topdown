#!/usr/bin/env python3
"""Generate the native defense extension from the canonical rig source archive.
The committed bank is checked against this same sampler in CI.
"""
import argparse, hashlib, json, pathlib, sys, tempfile, zipfile, shutil, io
import numpy as np
ROOT=pathlib.Path(__file__).resolve().parent.parent
SOURCE_HASH='c4bab67ac54729bade3d4181bef59baa78385c57ae2d12cf30015045be87bebf'

def canon(a):
    x=np.round(np.asarray(a,dtype=float),6);x[x==0]=0
    assert np.isfinite(x).all();return x.tolist()

def generate(d):
    meshes=[];lookup={};clips={}
    for kind,duration in d.SHOTS:
        frames=[]
        for i in range(round(duration*60)+1):
            s=d.sample_defense(kind,i/60);a=s['pose'];props=[]
            for b in s['props']:
                key=b['name']
                if key not in lookup:
                    lookup[key]=len(meshes);meshes.append({'tag':key,'v':canon(d.BV*b['half']),'t':d.BT.tolist(),'c':list(b['color'])})
                props.append([lookup[key],canon(b['c']),canon(d.R.from_matrix(b['basis']).as_quat())])
            frames.append({'p':canon(a.pelvis),'q':canon(d.R.from_matrix(a.q).as_quat()),'r':[0,0,0],'f':s['planted'],'props':props})
        clips[kind]={'duration':duration,'loop':False,'source':'rebuilt_defense','root_motion':False,'contact':None,'frames':frames}
    return {'schema':2,'fps':60,'joints':d.JOINTS,'meshes':meshes,'clips':clips}

def main():
    p=argparse.ArgumentParser();p.add_argument('--check',action='store_true');p.add_argument('--local',action='store_true');args=p.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        lab=pathlib.Path(tmp)
        if args.local:
            lab=pathlib.Path(__file__).resolve().parent;out=lab/'o01_defense.zip'
        else:
            archive=ROOT/'tools/TAMU_crafting_insaat_tasima_kod.zip'
            assert hashlib.sha256(archive.read_bytes()).hexdigest()==SOURCE_HASH
            with zipfile.ZipFile(archive) as z:
                for name in ('work_actions.py','mesh.b64'):z.extract(name,lab)
            shutil.copyfile(ROOT/'tools/defense_actions.py',lab/'defense_actions.py');out=ROOT/'voxel3d/data/o01_defense.zip'
        sys.path.insert(0,str(lab));import defense_actions as d
        reports=d.audit_defense((30,60,120));assert all(not r['bad'] and r['error']<.006 and r['sole']<.001 and r['slide']<.001 for r in reports),reports
        bank=generate(d)
        if args.check:
            with zipfile.ZipFile(out) as z:old=json.loads(z.read('actions.json'))
            # Cross-platform rounding may differ in the last decimal; compare
            # values and quaternion orientation with tolerance, not ZIP metadata.
            def equal(a,b):
                if isinstance(a,dict):return isinstance(b,dict) and a.keys()==b.keys() and all(equal(a[k],b[k]) for k in a)
                if isinstance(a,list):return isinstance(b,list) and len(a)==len(b) and all(equal(x,y) for x,y in zip(a,b))
                if isinstance(a,(int,float)) and not isinstance(a,bool):return isinstance(b,(int,float)) and abs(a-b)<=2e-6
                return a==b
            assert equal(old,bank),'Committed defense bank differs from sampler'
        else:
            with zipfile.ZipFile(out,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=9) as z:
                info=zipfile.ZipInfo('actions.json',(2026,12,11,0,0,0));info.compress_type=zipfile.ZIP_DEFLATED;z.writestr(info,json.dumps(bank,separators=(',',':'),allow_nan=False),compresslevel=9)
        print('O01_DEFENSE_OK',len(bank['clips']),sum(r['frames'] for r in reports),hashlib.sha256(out.read_bytes()).hexdigest(),flush=True)
if __name__=='__main__':main()
