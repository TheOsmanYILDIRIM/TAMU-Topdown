"""Convert the three approved B01–B03 material-ID sheets into a packed atlas.
Requires Python, numpy, Pillow, OpenCV. RGB = luminance, live mask, dry/stem mask;
A = silhouette coverage. Eight pixel gutters, nearest valid RGB dilation.
"""
from pathlib import Path
import sys
import cv2
import numpy as np
from PIL import Image

root=Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).parent
out=Path(sys.argv[2]) if len(sys.argv)>2 else root.parent/'vegetation_atlas.png'
result=np.zeros((384,640,4),np.uint8)
for family,name in enumerate(('B01_source.png','B02_source.png','B03_source.png')):
    atlas=np.asarray(Image.open(root/name).convert('RGBA'))
    rgb=atlas[:,:,:3].astype(np.float32)
    live=np.ones(atlas.shape[:2],bool) if family==0 else rgb[:,:,1]>=rgb[:,:,0]
    value=rgb.mean(axis=2) if family==0 else np.maximum(rgb[:,:,0],rgb[:,:,1])
    opaque=atlas[:,:,3]>=155
    ranges=[np.percentile(value[opaque & m],[3,97]) if np.any(opaque&m) else (0,255) for m in (live,~live)]
    for i in range(5):
        x0=i*atlas.shape[1]//5; x1=(i+1)*atlas.shape[1]//5
        a=atlas[:,x0:x1]; m=live[:,x0:x1]; v=value[:,x0:x1]
        n,labels,stats,_=cv2.connectedComponentsWithStats((a[:,:,3]>=155).astype(np.uint8),8)
        keep=np.zeros(n,np.uint8);keep[1:]=stats[1:,cv2.CC_STAT_AREA]>=25
        alpha=keep[labels].astype(np.float32)
        ys,xs=np.where(alpha>0); assert len(xs)>0
        crop=np.s_[ys.min():ys.max()+1,xs.min():xs.max()+1]
        d=np.zeros_like(v)
        for mask,(lo,hi) in zip((m,~m),ranges):d[mask]=np.clip((v[mask]-lo)/max(1,hi-lo),0,1)
        # Area resampling of premultiplied material data avoids black alpha fringes.
        packed=np.dstack([d,m.astype(np.float32),(~m).astype(np.float32),np.ones_like(d)])*alpha[:,:,None]
        small=cv2.resize(packed[crop],(112,112),interpolation=cv2.INTER_AREA)
        coverage=small[:,:,3]; small[:,:,:3]/=np.maximum(coverage[:,:,None],1e-6)
        tile=np.zeros((128,128,4),np.float32);tile[8:120,8:120]=small
        # Extend closest valid material into transparent texels, including gutter.
        valid=tile[:,:,3]>.01
        _,near=cv2.distanceTransformWithLabels((~valid).astype(np.uint8),cv2.DIST_L2,5,labelType=cv2.DIST_LABEL_PIXEL)
        lookup=np.zeros((near.max()+1,3),np.float32);lookup[near[valid]]=tile[valid,:3]
        tile[~valid,:3]=lookup[near[~valid]]
        result[family*128:(family+1)*128,i*128:(i+1)*128]=np.rint(np.clip(tile,0,1)*255).astype(np.uint8)
        assert np.any(coverage>.5) and np.any(coverage<.1)
        print(name,i+1,'coverage',round(float((coverage>.5).mean()),3),'aspect',round((xs.max()-xs.min()+1)/(ys.max()-ys.min()+1),2))
Image.fromarray(result,'RGBA').save(out,optimize=True)
print(out, out.stat().st_size)
