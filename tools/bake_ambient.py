#!/usr/bin/env python3
"""Verify approved ambient source archive and runtime bank byte equality."""
import hashlib,json,pathlib,zipfile
root=pathlib.Path(__file__).resolve().parent.parent
archive=root/'tools/TAMU_cevre_yuzme_kaynak.zip'
assert hashlib.sha256(archive.read_bytes()).hexdigest()=='cebdd1394ad035208646468e65f0e19495d605fcc747b875bebd4cf733ccc23d'
with zipfile.ZipFile(archive) as z:
    assert z.testzip() is None
    bank=z.read('o01_ambient.zip')
    report=json.loads(z.read('ambient_validation.json'))
assert hashlib.sha256(bank).hexdigest()=='210b566ac438b5f382a916bb2fd8bea74d9ea8d93ad1a98551ed813bb3715a9e'
assert (root/'voxel3d/data/o01_ambient.zip').read_bytes()==bank
assert len(report)==27 and sum(x['frames'] for x in report)==4510
assert all(not x['bad'] and x['reach']<=.006 and x['sole']<=.001 and x['slide']<=.001 and x['loop']<=1e-6 for x in report)
print('O01_AMBIENT_OK 9 4510')
