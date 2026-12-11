import numpy as np, math
from PIL import Image, ImageFont
from numba import njit
@njit(cache=True)
def raster(im,dep,pts,uv,shade,tex):
 h,w=dep.shape
 for i in range(len(pts)):
  for k in range(2):
   a,b,c=pts[i,0],pts[i,k+1],pts[i,k+2];ta,tb,tc=uv[i,0],uv[i,k+1],uv[i,k+2]
   den=(b[1]-c[1])*(a[0]-c[0])+(c[0]-b[0])*(a[1]-c[1])
   if abs(den)<1e-9:continue
   for yy in range(max(0,int(math.floor(min(a[1],b[1],c[1])))),min(h,int(math.ceil(max(a[1],b[1],c[1])))+1)):
    for xx in range(max(0,int(math.floor(min(a[0],b[0],c[0])))),min(w,int(math.ceil(max(a[0],b[0],c[0])))+1)):
     u=((b[1]-c[1])*(xx+.5-c[0])+(c[0]-b[0])*(yy+.5-c[1]))/den;v=((c[1]-a[1])*(xx+.5-c[0])+(a[0]-c[0])*(yy+.5-c[1]))/den
     if u>=-1e-7 and v>=-1e-7 and u+v<=1.0000001:
      z=u*a[2]+v*b[2]+(1-u-v)*c[2]
      if z>dep[yy,xx]:
       t=u*ta+v*tb+(1-u-v)*tc;ix=min(255,max(0,int(t[0])));iy=min(255,max(0,int(t[1])));dep[yy,xx]=z
       for ch in range(3):im[yy,xx,ch]=min(255,max(0,tex[iy,ix,ch]*shade[i]))
def render(world,norm,view,tex,w=440,h=300,scale=10):
 view=np.array(view,float);view/=np.linalg.norm(view);right=np.cross([0.,1,0],view);right/=np.linalg.norm(right);up=np.cross(view,right);p=world-np.array([.5,11,2]);coords=np.stack([w/2+p@right*scale,h/2+10-p@up*scale,p@view],axis=-1);vis=norm@view>1e-8;light=np.array([-.3,.85,.45]);light/=np.linalg.norm(light);shade=np.clip(.83+.28*(norm@light),.55,1.12);im=np.full((h,w,3),[46,55,57],np.uint8);depth=np.full((h,w),-1e9);raster(im,depth,coords[vis],UV[vis],shade[vis],tex);return Image.fromarray(im)
font='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';bold='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
def ft(n,b=False):return ImageFont.truetype(bold if b else font,n)
