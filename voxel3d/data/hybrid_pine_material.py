from pathlib import Path
from PIL import Image
import numpy as np
P=Path(__file__).resolve().parent

def resize_rgba(a,size):
    # Pillow uses premultiplied alpha for RGBA resize, avoiding dark edge fringes.
    return np.asarray(Image.fromarray(a.astype(np.uint8),'RGBA').resize(size,Image.Resampling.LANCZOS))

def sample_linear(t,u,v,repeat=False):
    h,w=t.shape[:2]; x=u*w-.5;y=v*h-.5
    x0=np.floor(x).astype(int);y0=np.floor(y).astype(int);fx=(x-x0)[...,None];fy=(y-y0)[...,None]
    ix=lambda a:a%w if repeat else np.clip(a,0,w-1)
    iy=lambda a:a%h if repeat else np.clip(a,0,h-1)
    return (t[iy(y0),ix(x0)]*(1-fx)+t[iy(y0),ix(x0+1)]*fx)*(1-fy)+(t[iy(y0+1),ix(x0)]*(1-fx)+t[iy(y0+1),ix(x0+1)]*fx)*fy

def make_leaf():
    source=Image.open(P/'pine_RG_original.png').convert('RGBA')
    rg=np.array(source.resize((768,1024),Image.Resampling.LANCZOS));Image.fromarray(rg).save(P/'pine_RG.png')
    r,g=rg[:,:,0].astype(float),rg[:,:,1].astype(float);mask=r/np.maximum(r+g,1)
    detail=np.clip(1+.48*(g/128-1),.65,1.30)
    # Preserve the approved V2 leaf base color; soften high-frequency contrast only.
    needles=detail[...,None]*np.array([76,96,64])
    bark=np.asarray(Image.open(P/'bark.png').convert('RGB'),dtype=float)
    yy,xx=np.mgrid[:1024,:768];u=(xx+.5)/768;v=(yy+.5)/1024
    # Same RGB bark asset as main trunk; nominal card width .8 m, length 1.08 m.
    # Branch UV scale is .4 m horizontal and .6 m vertical, matching trunk mapping at nominal size.
    bark_rgb=sample_linear(bark,u*2,v*1.8,True)
    rgb=needles*(1-mask[...,None])+bark_rgb*mask[...,None]
    out=np.empty_like(rg);out[:,:,:3]=np.clip(np.rint(rgb),0,255);out[:,:,3]=rg[:,:,3]
    Image.fromarray(out).save(P/'leaf.png');return out,mask

def mipmaps(a):
    a=np.asarray(a,dtype=np.uint8); levels=[]
    while True:
        f=a.astype(np.float32);f[:,:,:3]*=f[:,:,3:4]/255;levels.append(f)
        h,w=a.shape[:2]
        if h==1 and w==1:break
        a=resize_rgba(a,(max(1,w//2),max(1,h//2)))
    return levels

def filtered(levels,uv,uv_tri,screen_tri,repeat=False):
    # UV derivative per screen pixel, standard footprint-based mip selection.
    s=screen_tri[:,:2]; du=uv_tri[1:]-uv_tri[0];ds=s[1:]-s[0]
    deriv=np.linalg.solve(ds,du)*np.array([levels[0].shape[1],levels[0].shape[0]])
    lod=float(np.clip(np.log2(max(1.,np.linalg.norm(deriv[0]),np.linalg.norm(deriv[1]))),0,len(levels)-1))
    i=int(lod);f=lod-i
    pix=sample_linear(levels[i],uv[...,0],uv[...,1],repeat)
    if f>0 and i+1<len(levels):pix=pix*(1-f)+sample_linear(levels[i+1],uv[...,0],uv[...,1],repeat)*f
    pix[:,:,:3]/=np.maximum(pix[:,:,3:4]/255,1e-5)
    return pix
