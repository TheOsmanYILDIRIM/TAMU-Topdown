"""Rebuild the approved C02 skin from aligned, lossless authoring inputs.
Keep the existing UV layout and geometry. Moss material tags are retained for a future optional overlay, but all moss vertex tints are neutral.
Usage: python build_approved_skin.py [--check]
"""
from pathlib import Path
import json, sys, tempfile, subprocess
from PIL import Image
import numpy as np
P = Path(__file__).resolve().parent

def main():
    check = '--check' in sys.argv[1:]
    with tempfile.TemporaryDirectory() as tmp:
        png = Path(tmp) / 'runtime.png'
        subprocess.run([sys.executable, str(P/'prepare_split.py'), str(P/'approved_body_skin_1024.webp'), str(P/'approved_armor_skin_512.webp'), str(png)], check=True)
        atlas = Image.open(png).convert('RGBA')
        mesh = json.loads((P/'uv_mesh.json').read_text())
        count = 0
        for name, part in mesh.items():
            if name.startswith('armor'):
                for quad in part['quads']:
                    if quad['material'] in ('moss', 'moss_dark'):
                        quad['tint'] = [1., 1., 1.]
                        count += 1
        if count != 18:
            raise ValueError(f'Expected 18 moss tint overrides, found {count}; review mesh revision')
        payload = json.dumps(mesh, separators=(',', ':'))
        if check:
            assert np.array_equal(np.array(atlas), np.array(Image.open(P/'approved_runtime_skin_256.webp').convert('RGBA'))), 'Runtime pixels differ'
            assert payload == (P/'uv_mesh_no_moss.json').read_text(), 'Neutral mesh differs'
            for skin,guide in [('approved_body_skin_1024.webp','body_reference_1024.png'),('approved_armor_skin_512.webp','armor_reference_512.png')]:
                assert np.array_equal(np.array(Image.open(P/skin).convert('RGBA'))[:,:,3], np.array(Image.open(P/guide).convert('RGBA'))[:,:,3]), 'UV mask differs'
        else:
            atlas.save(P/'approved_runtime_skin_256.webp', lossless=True, exact=True, method=6)
            (P/'uv_mesh_no_moss.json').write_text(payload)
    print('Approved skin: 256px atlas, 18 neutral moss tints; UV and geometry unchanged.')

if __name__ == '__main__':
    main()
