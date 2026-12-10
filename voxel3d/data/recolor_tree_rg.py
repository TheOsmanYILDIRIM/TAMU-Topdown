"""Reproduce approved TAMU willow and birch summer RGBA foliage, no resampling.
Dependencies: pillow, numpy, scipy. Red=wood, green=foliage; preserve alpha.
"""
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt

root = Path(__file__).parent
for species in ("willow", "birch"):
    a = np.array(Image.open(root / f"{species}_RG.png").convert("RGBA"))
    r, g = a[:, :, 0].astype(float), a[:, :, 1].astype(float)
    visible = a[:, :, 3] > 0
    frac = g / np.maximum(r + g, 1)
    intensity = np.maximum(r, g)
    leaf = np.array([119,140,74] if species == "willow" else [91,124,54])
    stem = np.array([111,88,52] if species == "willow" else [105,88,63])
    base = frac[:,:,None]*leaf + (1-frac[:,:,None])*stem
    mid = frac*(132 if species == "willow" else 140) + (1-frac)*(138 if species == "willow" else 167)
    col = np.clip(base*(intensity/np.maximum(mid,1))[:,:,None],0,255)
    out = a.copy()
    out[:,:,:3] = np.rint(col).astype("uint8")
    ix = distance_transform_edt(~visible,return_distances=False,return_indices=True)
    out[~visible,:3] = out[ix[0][~visible],ix[1][~visible],:3]
    assert np.array_equal(out[:,:,3], a[:,:,3])
    Image.fromarray(out).save(root / f"{species}_leaf.png")
