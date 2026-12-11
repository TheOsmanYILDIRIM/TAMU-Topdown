# C05 — İz Avcısı V04

Kullanıcının son onaylı tasarımının düzenlenebilir kaynak arşivi: `source_v04.zip` (SHA256 `bd3232441a4d9203c4c96cb9c080a5bb469b0350e5ff4b5b1377bba3eb673f27`). 39 rijit parça, 3641 hücre, 5 cm küpler, 982 quad / 1964 üçgen. Y yukarı, +Z ileri. 512 ve 1024 atlaslar kendi UV mesh'leriyle kullanılmalı.

Arşivi bu üç özgün `painted_*.png` paftasıyla aynı geçici dizine açın; üretim ayrıntıları arşivde `README.md` ve `C05_ANIMATION.md`. PNG atlas kopyaları kayıpsız WebP'den geri üretilebilir. Paftalar değiştirilmedi; SHA256:
- üst: `624bde95ee556f320e44886cc90c16302ef9ccc9486dfe50db783a0d2286a3fa`
- yatay: `7505d3548971f140a5a5bf7385c057bb13aa0c1f0ab403e0df11e1cb692f99b5`
- alt: `edfbd08b6cfb754b56f0bd93f159b5949ef02552849982e1ea66ab1c42a4834f`

Kaynak arşivi dışında GLB/FBX/OBJ yok. Sonraki adım aynı geometri/UV korunarak native Godot rig ve animasyonları tasarlamak; eklem pivotları henüz sonlandırılmadı. Bu kaynak dizini runtime'a bağlanmaz; avcı davranışı, Godot renderı ve cihaz testi henüz yok.
