"""Combine the two flat authoring references/painted skins without moving any UV face.
Usage: python prepare_split.py body.png armor.png runtime.png
"""
from pathlib import Path
from PIL import Image
import numpy as np
import sys
from prepare_skin import prepare
P=Path(__file__).parent

def read(path,guide,size):
 im=Image.open(path).convert('RGBA');ref=Image.open(P/guide).convert('RGBA')
 if im.size!=ref.size:raise ValueError(f'Expected {ref.size} for {path}')
 a=np.array(im.resize((size,size),Image.Resampling.NEAREST));mask=np.array(ref.resize((size,size),Image.Resampling.NEAREST))[:,:,3]>0
 if np.any(a[:,:,3][mask]<250):raise ValueError(f'Missing opacity in {path}')
 a[~mask]=0;a[:,:,3][mask]=255
 return a
if __name__=='__main__':
 if len(sys.argv)!=4:raise SystemExit(__doc__)
 body=read(sys.argv[1],'body_reference_1024.png',256);armor=read(sys.argv[2],'armor_reference_512.png',128)
 body[150:198,136:248]=armor[40:88,8:120]
 import tempfile
 with tempfile.TemporaryDirectory() as d:
  f=Path(d)/'combined.png';Image.fromarray(body).save(f);prepare(f,sys.argv[3])
