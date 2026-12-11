from pathlib import Path
import json
import numpy as np
from PIL import Image
P=Path(__file__).parent
G=json.loads((P/'uv_layout.json').read_text())['groups']
# Source mask and all feature locations are from the actual mesh generator.
base=np.array(Image.open(P/'skin_guide_256.png').convert('RGBA'))
a=base.copy()
def mix(c,d,f):
 return np.asarray(c)*(1-f[...,None])+np.asarray(d)*f[...,None]
def face(g,k):
 x0,y0,x1,y1=G[g]['rects'][k]; y,x=np.mgrid[y0:y1,x0:x1];u=(x+.5-x0)/(x1-x0);v=(y+.5-y0)/(y1-y0)
 return a[y0:y1,x0:x1,:3],u,v,base[y0:y1,x0:x1,:3]
def put(dst,c):dst[:]=np.clip(np.round(c),0,255).astype('uint8')
# Torso: on this rotated net the front is at right, tail at left.
for k in G['body']['rects']:
 dst,u,v,src=face('body',k)
 if k=='0+': # dorsal face
  c=mix([117,77,51],[78,52,37],np.exp(-((v-.5)/.22)**2)*.8)
  c=mix(c,[153,103,65],np.clip((u-.7)/.3,0,1)*.40)
 elif k=='0-': # ventral
  c=mix([173,131,88],[223,188,135],np.sin(np.pi*v)*.8)
  c=mix(c,[110,73,47],np.clip((.18-u)/.18,0,1)*.65)
 elif k in ('2+','2-'):
  # The opposite side is flipped vertically by the cross net.
  h=v if k=='2+' else 1-v
  c=mix([104,65,43],[205,162,108],np.clip((.40-h)/.35,0,1))
  c=mix(c,[76,49,35],np.clip((.20-u)/.20,0,1)*.8)
  # Wide neck folds mark the front, not arbitrary symbols.
  neck=np.exp(-((u-.86)/.13)**2)*(.5+.5*np.cos((u-.8)*60+h*2))*.22
  c=mix(c,[62,42,30],neck)
 elif k=='1+': # front cap
  c=mix([125,82,54],[209,164,109],np.clip((.5-v)/.5,0,1))
  c=mix(c,[79,51,35],(.5+.5*np.cos(u*22))* .10)
 else: # rear cap
  c=mix([101,64,42],[72,46,33],np.exp(-((v-.5)/.32)**2)*.7)
 put(dst,c)
# Head: preserve every original face mark, including sample positions for fallback patches.
# Make top dark, jaw light, rear neck dark; keep the front nostrils and side eyes intact.
for k in G['head']['rects']:
 dst,u,v,src=face('head',k)
 if k=='1+': put(dst,mix([119,77,50],[151,103,64],u*0+v*.55))
 elif k=='1-': put(dst,mix([209,166,113],[179,130,84],u*0+v*.5))
 elif k=='2-': put(dst,mix([89,56,39],[151,100,62],v*.7))
 else:
  c=src.astype(float); # amplify existing eye/nostril/mouth marks; do not create new features
  dark=src.max(2)<85
  c[dark]=np.maximum(0,c[dark]*.70)
  put(dst,c)
# Leg: preserve exact hoof class regions, separate front toe faces and rear heel.
for k in G['leg']['rects']:
 dst,u,v,src=face('leg',k)
 gray=(src[:,:,0].astype(int)-src[:,:,2].astype(int)<31)&(src[:,:,1].astype(int)>85)
 c=src.astype(float)
 if k=='1+': c=mix([103,66,43],[144,94,59],u*.5)
 elif k=='1-':c=mix([88,80,69],[143,133,117],np.sin(np.pi*u)*.45)
 else:
  c=mix([119,77,49],[171,119,76],np.exp(-((v-.38)/.22)**2)*(.55 if k=='2+' else .22))
  c=mix(c,[83,54,37],v*.35)
  c[gray]=src[gray]
 put(dst,c)
# Armor: canonical +Y is root, -Y is free edge. +Z is outward surface,
# -Z inward. Dorsal shingles and flank use the same orientation; brow reversed in source.
# Use natural grain, a mossy root marking (reference only) and pale free edge.
for k in G['armor']['rects']:
 dst,u,v,src=face('armor',k)
 if k in ('2+','2-','0-','0+'):
  grain=(np.sin(u*23+v*3)+np.sin(u*41-v*2))*.5
  if k=='2+':
   c=mix([131,112,90],[186,157,114],np.clip((v-.65)/.35,0,1)*.85)
   c=mix(c,[100,112,55],np.clip((.34-v)/.34,0,1)*(.75+.15*grain))
   c=c+grain[...,None]*8
  elif k=='2-':
   c=mix([77,54,40],[120,88,61],v*.65)+grain[...,None]*4
  else:c=mix([102,87,65],[172,140,99],v*.85)+grain[...,None]*4
 elif k=='1+':c=mix([84,75,46],[112,119,65],np.sin(np.pi*u)*.65)
 else:c=mix([177,146,101],[203,174,128],np.sin(np.pi*u)*.65)
 put(dst,c)
# Keep fallback sample semantics and original face-specific pixels where needed.
# The guide itself is non-production; explicit preserved samples prevent accidental reassignment.
layout=json.loads((P/'uv_layout.json').read_text())
for label,(x,y) in layout['source_samples'].items():
 if label in ('eye','nose','mouth','hoof'):a[y,x,:3]=base[y,x,:3]
assert np.array_equal(a[:,:,3],base[:,:,3]);a[a[:,:,3]==0]=0
Image.fromarray(a).resize((1024,1024),Image.Resampling.NEAREST).save(P/'combined_reference_1024.png')
# Separate body and armor on centered square authoring canvases. The transfer
# rectangles are fixed and reversible: no resampling beyond integer nearest.
body=a.copy();body[150:198,136:248]=0
Image.fromarray(body).resize((1024,1024),Image.Resampling.NEAREST).save(P/'body_reference_1024.png')
armor=np.zeros((128,128,4),np.uint8);armor[40:88,8:120]=a[150:198,136:248]
Image.fromarray(armor).resize((512,512),Image.Resampling.NEAREST).save(P/'armor_reference_512.png')
restored=body.copy();restored[150:198,136:248]=armor[40:88,8:120]
assert np.array_equal(restored,a)
# Render reference using existing mesh/UV renderer, unchanged geometry.
import build_uv as b
b.runtime=b.make_runtime(a)
from PIL import ImageDraw,ImageFont
out=Image.new('RGB',(1400,860),'#313236')
for i,(view,mode) in enumerate([((-1.35,.65,1),'all'),((1.35,.65,-1),'all'),((-1.35,.65,1),'body'),((-1.35,.65,1),'armor')]):
 out.paste(b.render(view,mode),(i%2*700,i//2*430))
out.save(P/'reference_model_preview.png')
# restore exact original geometry-generated guide files from build_uv, which is imported above.
print('Exact alpha, split/recombine equality verified.')
