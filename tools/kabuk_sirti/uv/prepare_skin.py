"""Convert an AI-painted RGBA atlas to the native 256 square runtime atlas.
Usage: python prepare_skin.py painted.png output.png
The four authoring islands and feature positions must stay unchanged.
"""
from pathlib import Path
import json, sys
import numpy as np
from PIL import Image
P=Path(__file__).parent
layout=json.loads((P/'uv_layout.json').read_text())
def prepare(input_path, output_path):
    im=Image.open(input_path).convert('RGBA')
    if im.width!=im.height or im.width not in (256,512,1024):raise ValueError('Expected square 256, 512 or 1024 PNG.')
    a=np.array(im.resize((256,256),Image.Resampling.NEAREST));mask=np.array(Image.open(P/'skin_guide_256.png'))[:,:,3]>0
    if np.any(a[:,:,3][mask]<250):raise ValueError('Missing or transparent pixels inside required UV islands. Align to original mask first.')
    outside=int(np.count_nonzero((a[:,:,3]>0)&~mask));a[~mask]=0;a[:,:,3][mask]=255
    for label,(x0,y0,x1,y1) in layout['runtime_patches'].items():
        x,y=layout['source_samples'][label];a[y0:y1,x0:x1]=a[y,x]
    Image.fromarray(a).save(output_path,optimize=True)
    print('Runtime 256x256; pixels outside author islands removed:',outside)
if __name__=='__main__':
    if len(sys.argv)!=3:raise SystemExit(__doc__)
    prepare(*sys.argv[1:])
