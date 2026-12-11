TAMU Kabuk Sırtı V02 – Rotated Voxel (yerel model denemesi)

V01 gövde hücreleri birebir korunmuştur; zırhın 14 bağımsız parçası düz yerel tamsayı ızgarasında yeniden oluşturulmuştur. Her plakanın basis (3x3 ortonormal dönüş) ve origin_grid değerleri vardır. Dünya konumu = 0.05 * (basis @ local_coordinate + origin_grid). Matrisler ölçek veya kesme içermez. Her küp 5 cm kenarlıdır. Üst üste binen kiremit benzeri plakaların bağlantı kesişimleri tasarımın bir parçasıdır; tüm animasyon pozlarında çakışma testi yapılmadı. Yalnız zırh değiştirildi, gövde ve bacaklar V01 ile aynıdır.

build.py: numpy, pillow, numba ile gerçek yüzey mesh ve derinlik tamponlu önizlemeleri üretir. make_viewer.py: aynı gerçek mesh'i bağımlılıksız HTML/WebGL görüntüleyicisine dönüştürür. python build.py && python make_viewer.py
kabuk_sirti_rotated.json: düzenlenebilir yerel voxel hücreleri, dönüşler ve greedy quad verisi. v01_source.json: önceki gerçek kaynak. Dönmüş yerel ızgaralar global tamsayı VOX biçiminde kayıpsız temsil edilemediğinden tek global VOX dışa aktarılmadı. GLB yok. Geçici palet, henüz UV/skin, rig/animasyon ve Godot entegrasyonu yok.
