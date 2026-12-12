# TAMU — Merkezi canlı ve ekosistem geliştirme planı

- Dal: `experiment/voxel-3d`
- Başlangıç: 2026-12-12
- Durum: Aşama 1 tamamlandı; Aşama 2 uygulaması CI başarılı, bilinmeyen biyoloji ve tam yeni tür kabulü açık; Aşama 3 ortak arazi/hareket başladı.
- Mevcut kanonik proje görevi: `tamu-topdown-bootstrap`. Bu dosya geliştirme kontrol listesi; ayrı Beyin görevi değildir.
- Son güncelleme: 2026-12-12

## 0. Başlangıç durumu ve değişmez kararlar

- [x] Merkezi MobRuntime ECS-Lite V2: `mob_runtime.gd`, `mob_config.gd`; mevcut düşman, Orman Geyiği, Kabuk Sırtı ve İz Avcısı bağlı.
- [x] PackedArray zamanlayıcı, yaşlanan öncelik, mekânsal indeks, yerel tehdit olayları, kamera görüş alanı, 5 Hz sakin uzak otobur adımları ve en fazla iki mob rota işçisi.
- [x] Godot regresyonları ve Android paket CI: kod commit `b454675bf974f242915cfcaab83de4505281b929`, [Actions 48970371374](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48970371374). 128 yapay aktör zamanlayıcı testi, 4 karar ve 16 poz üst sınırı; en az 5 karar/aktör/180 adım. İz Avcısı gerçek sahne 20 s: 42 karar, 100 komşu kontrolü, sürü alarmı doğrulandı. [Android paketi](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48970371374/artifacts/16615461327) (süreli artifact). Bunlar fiziksel telefon FPS kanıtı değildir.
- [ ] Cihaz performansı ve gerçek kalabalık 3D sahne ölçümü.
- Mevcut ECS-Lite korunur; yeni ECS motoru, paralel HP/save otoritesi veya her moba ayrı process/pathfinding kurulmaz. Godot 4, typed GDScript, Compatibility ve Android hedefi.
- İzometrik sınırlı görüş alanında canlılar gerçek 3D kalır. Animasyonlu impostor kapsam dışı; ancak ölçülmüş çizim darboğazı ve yeni kullanıcı onayıyla tekrar değerlendirilebilir. Ağaç impostorları değişmez.
- Kritik savaş, yakın avcı/av, hasar ve oyuncu etkileşimi doğru kalır. Uzak simülasyon zaman korur, geçerli hareketi ve kimliği kaybetmez; uydurma ölüm veya anlık ışınlama yok. Kullanıcı onaylı geometri ve animasyonlar korunur.

## 1. Hazır sistemleri araştırma ve seçme — İLK İŞ

- [x] Sohbetteki ön aday listesi.
- [x] 11 dış adayın gerçek commit, lisans ve ilgili kaynak dosyaları doğrulandı; Godot API incelendi. Engine of Ecosystem erişim/lisans doğrulanamadığı için elendi.
- [x] Hazır kod, uyarlanacak algoritma ve mimari referans ayrı değerlendirildi.
- [x] Godot 4/Compatibility/Android, bağımlılık ve mevcut MobRuntime/HPA/save uyumu açısından statik eleme yapıldı; gerçek bellek/işlem ölçümü aşama 6–7.
- [x] Her ihtiyaç için seçilen yaklaşım ve reddedilen alternatifin gerekçesi aşağıda kayıtlı. Kod veya asset alımından önce lisans/atıf koşullarını doğrula; belirsiz lisanslı kodu kopyalama.

Aşağıdaki bağlantılar önceki araştırmanın adaylarıdır; henüz sabit commit, lisans, gerçek kaynak kodu ve mobil uyumluluk düzeyinde kabul edilmiş değildir. Bu aşamada hiçbir dış paket eklenmedi.

| Aday | İncelenecek özellik | Olası kullanım |
|---|---|---|
| [TerraFirmaCraft](https://github.com/TerraFirmaCraft/TerraFirmaCraft) | Hayvan biyolojisi, yaş, üreme, beslenme, tür davranışları | Algoritma uyarlaması |
| [Untamed Wilds](https://www.curseforge.com/minecraft/mc-mods/untamedwilds) | Sürü savunması, avcı, doğal nüfus | Algoritma uyarlaması; gerçek kaynak repo bulunacak |
| [Lithium](https://github.com/CaffeineMC/lithium) | Olay tabanlı algılama, mekânsal indeks, AI maliyeti | Mimari referans |
| [Animalia](https://github.com/ElCeejo/animalia) | Voxel dünyasında hayvan tanımı, davranış, doğum | Algoritma uyarlaması |
| [Creatura](https://github.com/ElCeejo/creatura) | Tekrar kullanılabilir mob tanımı, hareket ve davranış sağlayıcıları | Algoritma/API referansı |
| [Veloren](https://github.com/veloren/veloren) | RTSim, bölgesel simülasyon, canlı yaşam döngüsü | Mimari referans |
| [Cataclysm DDA](https://github.com/CleverRaven/Cataclysm-DDA) | Aktif alan dışı yaratık grupları, tekrar etkinleştirme | Mimari referans |
| [Godot Quadruped Animation](https://github.com/TheBogdichHD/procedural-animation-godot) | Dört ayaklı arazi uyumu ve prosedürel IK | Teknik referans |
| [GD Object Pool](https://github.com/aviorstudio/gd-object-pool) | Node/nesne havuzu | Entegrasyon adayı |
| [Godot Object Pool](https://github.com/godot-addons/godot-object-pool) | Havuzlama alternatifi | Entegrasyon adayı; bağlantı doğrulanacak |
| [GECS](https://github.com/csprance/gecs) | Bileşen, tür/sağlayıcı kayıt tasarımı | Mimari referans; tam ECS geçişi yok |
| [Engine of Ecosystem](https://github.com/plasticlife-art/animals) | Godot sürü, avcı, ekosistem simülasyonu | Prototip referansı |
| [Godot özel performans sayaçları](https://docs.godotengine.org/en/stable/tutorials/scripting/debug/custom_performance_monitors.html) | Profiler, ölçülebilir özel sayaçlar | Yerleşik motor özelliği |

İlk derin inceleme önceliği Lithium, TerraFirmaCraft, Untamed Wilds; sonra Animalia/Creatura, Veloren/RTSim, Cataclysm, dört ayaklı hareket, havuz ve GECS. Java/Lua/Rust/C++ sistemlerini körlemesine taşımak yerine düşük maliyetli yöntemleri GDScript'e uyarlamak hedeflenir.

Araştırma kaydı (her aday için doldur): kaynak URL + sabit commit/tag; lisans/atıf; dosya/sınıf; incelenen mekanizma; bağımlılık ve maliyet; doğrudan al / uyarla / referans / reddet; karar gerekçesi; küçük doğrulama prototipi ve sonucu. Ön tarama = kod incelemesi veya entegrasyon onayı değildir.


### Aşama 1 — doğrulanmış kaynak incelemesi ve seçim (2026-12-12)

Başlangıç HEAD `908f1ac0893e55447e6a3bd8bedefea33257fc08`. MobRuntime blob `73fd2a9ccc61d1f15fcded80c63cbef0879e1e12`, mob_config blob `e72b45b781b281b1569effe6baec0b5c9a61248a`: authoritative kayıt referansları, PackedArray zamanlama, 8 m bucket, group/threat cache, 4 karar/tick, 16 poz/frame, 1 rota isteği/tick ve 2 worker zaten mevcut; korunur.

| Kaynak / sabit commit | Lisans (dosyadan okundu) | Gerçek kaynak ve mekanizma | Karar, maliyet ve uyum |
|---|---|---|---|
| [TerraFirmaCraft @ 8dbb10c](https://github.com/TerraFirmaCraft/TerraFirmaCraft/tree/8dbb10c75b783e54e988e5e3449f299912f31e6a) | EUPL-1.2; LICENSE.txt | [Kaynak](https://github.com/TerraFirmaCraft/TerraFirmaCraft/blob/8dbb10c75b783e54e988e5e3449f299912f31e6a/src/main/java/net/dries007/tfc/config/animals/MammalConfig.java): Gebelik süresi/yavru sayısı config; Mammal.java gebelik zamanı; PackPredatorAi.java lider algısı, alarm, yetişkin takibi. | Özgün GDScript tür tanımı ve mutlak oyun zamanı olayları; Java/Minecraft brain, NBT alınmaz. |
| [Lithium @ f39020c](https://github.com/CaffeineMC/lithium/tree/f39020c03c35f919b0b35b142538466c02619a49) | LGPL-3.0; LICENSE.md | [Kaynak](https://github.com/CaffeineMC/lithium/blob/f39020c03c35f919b0b35b142538466c02619a49/common/src/main/java/net/caffeinemc/mods/lithium/mixin/ai/task/memory_changes/BehaviorMixin.java): Bellek değişim sayacıyla koşul sonucu cache; SectionedEntityMovementTracker.java değişmeyen bölüm kontrolü. | Mimari referans: hücre/tehdit/engel revision ve yerel cache; Java mixin/FastUtil reddedildi, mevcut indeks korunur. |
| [Untamed Wilds @ 0168fdb](https://github.com/RayTrace082/untamedwilds/tree/0168fdbbf7a8a5ba4b6ee485c5794d087cf26a66) | GPL-3.0; LICENSE.md | [Kaynak](https://github.com/RayTrace082/untamedwilds/blob/0168fdbbf7a8a5ba4b6ee485c5794d087cf26a66/src/main/java/untamedwilds/entity/ai/target/HuntMobTarget.java): Açlık, yaş, can ve hedef geçerliliğiyle av kapısı; ProtectChildrenTarget.java yavru yakınındaki tehdit, SmartAvoidGoal.java uzaklaşma. CurseForge resmi kaynak bağlantısı doğrulandı; incelenen master güncel release iddiası değil. | Özgün TAMU koruyucu/yavru ayrışması, tek geçişte yerel av seçimi, süre sınırı. Forge/Citadel, her moba tarama/rota ve GPL kodu alınmaz. |
| [Animalia @ 5895f40](https://github.com/ElCeejo/animalia/tree/5895f403fd43a9464e06b3675af3495f50565a3f) | MIT; LICENSE (ElCeejo 2022) | [Kaynak](https://github.com/ElCeejo/animalia/blob/5895f403fd43a9464e06b3675af3495f50565a3f/mobs/reindeer.lua): Tür, hitbox, hız, animasyon, sürü/otlama bayrağı, utility listesi; api/mob_ai.lua sürü merkezi ve hareket. | Tür verisi + az durumlu profil; sürü merkezi grup başına. Lua/Minetest/Creatura per-entity döngüsü yok. |
| [Creatura @ 4eb507c](https://github.com/ElCeejo/creatura/tree/4eb507cf2433f0787691f560842deea79a1666f4) | MIT; LICENSE (ElCeejo 2022) | [Kaynak](https://github.com/ElCeejo/creatura/blob/4eb507cf2433f0787691f560842deea79a1666f4/mob_meta.lua): Hareket, dönüş, hasar/iyileşme, güvenli konum ve animasyon API. | Provider ortak arayüzü ve arazi doğrulama; Lua motoru, ikinci HP veya ayrı nav alınmaz. |
| [Veloren RTSim @ 07f35ca](https://github.com/veloren/veloren/tree/07f35cafed15fbde2e313130aa97eeb37f5967d5) | GPL-3.0; LICENSE | [Kaynak](https://github.com/veloren/veloren/blob/07f35cafed15fbde2e313130aa97eeb37f5967d5/rtsim/src/rule/simulate_npcs.rs): Tick event, Loaded ayrımı, hareket ve nüfus üyeliği. | Mimari referans: tam/seyrek/bölgesel temsil, tek kimlik ve elapsed-time; Rust dünya altyapısı ve GPL kodu yok. |
| [Cataclysm DDA @ 8b6e9e3](https://github.com/CleverRaven/Cataclysm-DDA/tree/8b6e9e358182718fdff94537f35c56cc32fd41ad) | CC BY-SA 3.0; LICENSE.txt (ayrı font lisansları) | [Kaynak](https://github.com/CleverRaven/Cataclysm-DDA/blob/8b6e9e358182718fdff94537f35c56cc32fd41ad/src/mongroup.h): MonsterGroup tanımı ile mongroup örneği ayrı; uzak grubu boşalt/yeniden etkinleştir, population. | Grup üyeliği ve birey kaydı ayrı; kimlik, HP, yaş, leş korunur. C++ ve lisanslı kod yok. |
| [Quadruped IK @ 30cf8b9](https://github.com/TheBogdichHD/procedural-animation-godot/tree/30cf8b96274970e76cce893edf398e2c0e4ab150) | MIT; LICENSE (TheBogdichHD 2025) | [Kaynak](https://github.com/TheBogdichHD/procedural-animation-godot/blob/30cf8b96274970e76cce893edf398e2c0e4ab150/components/gait_controller.gd): Çapraz pati çiftleri ve adım tamamlanma; step_ray.gd zemin temas noktası/normal. LibIK bağımlılığı. | Yakın mesafe terrain IK teknik referansı; onaylı rig korunur, her mob process/await döngüsü ve LibIK alınmaz. Android doğrulanmadı. |
| [GD Object Pool @ ae012b9](https://github.com/aviorstudio/gd-object-pool/tree/ae012b927bc3276e100ffcefa517f9cfc778825e) | MIT; LICENSE (Avior Studio 2026) | [Kaynak](https://github.com/aviorstudio/gd-object-pool/blob/ae012b927bc3276e100ffcefa517f9cfc778825e/addon/src/object_pool_module.gd): GDScript türüne göre anahtar, boyut sınırı, reset contract, sayaçlar. | Hazır kod adayı: aşama 6'da basit bounded LIFO ile A/B; şimdilik kurulmaz. Kimlik/HP/save ayrı, rig reset ve duplicate-return testi şart. |
| [Godot Object Pool @ f56435f](https://github.com/godot-addons/godot-object-pool/tree/f56435f119754367b06cfeaea99d557d9b2c63d9) | MIT; LICENSE (rgrams 2016) | [Kaynak](https://github.com/godot-addons/godot-object-pool/blob/f56435f119754367b06cfeaea99d557d9b2c63d9/addons/godot-object-pool/pool.gd): Alive/dead dictionary-array; eski setget, scene.instance(), set_pause_mode. | Reddedildi: doğrudan Godot 4 uyumsuz, migration ve ön tahsis gereksiz. |
| [GECS @ 8d2d2b2](https://github.com/csprance/gecs/tree/8d2d2b2ddc21b2825712e17419192cedca3d4dd3) | CC0-1.0; addons/gecs/LICENSE | [Kaynak](https://github.com/csprance/gecs/blob/8d2d2b2ddc21b2825712e17419192cedca3d4dd3/addons/gecs/ecs/world.gd): Archetype sorgu cache, cache_version, component/entity indeksleri. | Registry/cache invalidation referansı; tam ECS, ağ/debug altyapısı, çift kayıt yok. |
| [Engine of Ecosystem](https://github.com/plasticlife-art/animals) | Doğrulanamadı | Kamu README: Godot 4.6, 2D deterministic tick, grid, sürü ve telemetry. Connector repo/tree erişimi başarısız, sabit commit/kod/lisans kanıtı yok. | Elendi; README düzeyinde fikir dışında kullanım yok. 2D demo mevcut 3D runtime yerine geçmez. |
| [Godot Performance API 4.6 belge](https://docs.godotengine.org/en/4.6/classes/class_performance.html) | Yerleşik API; dış kod alınmıyor | add_custom_monitor, get_custom_monitor, FPS/bellek/draw-call göstergeleri. | Doğrudan yerleşik özellik; debug/profiling açıkken toplu sayaç. 4.7.2/Android testi aşama 7. |

**Seçilen yaklaşım:**
- A2: Animalia/Creatura veri+provider ve TFC zaman tabanlı biyoloji; stable species/individual/group ID, tek kayıt/save, mevcut biyoloji kanonu. GECS kurulmaz.
- A3: mevcut HPA, geçerli hücre ve ortak hareket profili; yakın terrain/pati örnekleme, uzak basit hareket. Onaylı rig ve animasyon korunur.
- A4: tek av/leş otoritesi; yerel tehdit → koruyucu/yavru kapısı → açsa uygun yerel hedef → zaman sınırı/geri çekilme. Ölü/ayrılmış birey savunma üyeliğinden çıkar, leş tüketimi atomik. Doğum mutlak oyun zamanı ve habitat kapasitesiyle sınırlı.
- A5: sakin etkileşim dışı gruplara Veloren/Cataclysm esinli proxy; birey ID/HP/yaş korunur. Tehdit yaklaşınca kotayla etkinleştir, yasal hareketi doğrula; uzak savaş/ölüm uydurma yok.
- A6: Lithium benzeri değişiklik revision'ları yalnız ölçülen tarama darboğazında. Avior MIT havuzu, yerel bounded LIFO karşısında ölçüm adayı; kazanım yoksa paket yok. Havuz görsel/çarpışma, authoritative kayıt değil.
- A7: Godot monitor ve mevcut sayaçlar; aynı seed/kamera, 25–500 senaryo, fiziksel cihaz. Dış ECS veya animasyonlu impostor yok.

**Bağımsız sentetik yöntem kontrolü:** Code Mode JavaScript; oyun kodu veya FPS benchmark değil. 500 aktör, 25×20 grid 4 m aralık, 8 m bucket/yarıçap: brute-force ve 3×3 komşu bucket sonuçları her aktör için eşit, 250000 vs 15792 aday karşılaştırması (bu düzende 15.83× daha az). 120 tick/2 revision değişikliği → 3 koşul hesabı. 30 ayrı ID/HP/yaş, 20×0.2 s ortak grup saati → 4 s ve kayıtlar birebir korundu. Dört av kapısı (aç+korunan, aç+ayrılmış, tok, ölü) geçti. Kapasite 10, nüfus 9, b1/b1/b2 doğum olayları → tek doğum, nüfus 10. Bunlar yöntem fixture'ları; upstream paket, gerçek Godot, arazi, IK, havuz veya Android performans testi değildir. Havuz/IK prototipleri ilgili aşamada kaynak alınmadan önce.

**Teslim sınırı:** Dış kod/asset/addon/bağımlılık eklenmedi. EUPL/LGPL/GPL/CC BY-SA yalnız fikir/mimari referansı, MIT/CC0 kaynak aktarılırsa ilgili lisans ve atıf korunacak. Sadece yaşayan plan değişti, runtime/test/APK yok, CI tetiklenmesi talep edilmedi. Aşama 1 araştırma ve yaklaşım seçimi tamamlandı; sıradaki aşama 2 provider/ID/save envanteri. Kanonik görev revizyon 39 okundu; tam vault snapshot/DirectSync write-back doğrulanmadığından Beyin güncellenmedi, yeni görev açılmadı.

### Kullanıcı onayı — özgün, mobil odaklı uygulama (2026-12-12)

Hazır projeler zorunlu bağımlılık değildir. Animalia/Creatura, TerraFirmaCraft ve Untamed Wilds yaklaşımını örnek alarak özgün ve daha dar TAMU GDScript sağlayıcıları yaz; Veloren/Cataclysm bölgesel simülasyon ve Lithium değişiklik tabanlı optimizasyon tekniklerini referans al. GECS veya genel amaçlı AI/ECS motoru kurma; mevcut ECS-Lite, Godot native araçları ve tek authoritative HP/save korunur. Quadruped IK yalnız matematiksel teknik referansıdır. Nesne havuzunda önce kendi küçük, sınırlı LIFO çözümümüz; dış paket ancak karşılaştırmalı ölçümde anlamlı üstünlük ve lisans uyumu gösterirse. Genel kapsamda upstream'den daha kaliteli olma garantisi yok; üstünlük aynı senaryo ve fiziksel Android ölçümüyle doğrulanır.

## 2. Merkezi tür ve nüfus kayıt sistemi

Öncelik: çok yüksek. Bağımlılık: aşama 1 seçimi. Referans: Animalia, Creatura, GECS.

- [x] Mevcut türe özel sayıları, singleton İz Avcısı varsayımını ve save/leş ID sınırlarını envanterle.
- [ ] Tek veri tanımı: stable species_id, yaşam süresi/büyüme/beslenme, boyut/ağırlık/hız/tırmanma, görme/koku/işitme, davranış profili, sosyal yapı, biyom/su/sıcaklık, model/animasyon, bölgesel kapasite/üreme koşulları. Özgün TAMU biyoloji kanonunu koru; bilinmeyen değerleri kanon ilan etme.
- [ ] Merkezi registry, spawn/despawn ve kararlı birey/grup ID üretimi. Tür tanımı ile birey durumu ayrı; tek authoritative kayıt.
- [ ] Genel save doğrulama ve eski kayıtlara uyum; yeni tür eklerken game.gd/save validator değiştirme zorunluluğu kaldır.
- [ ] Mevcut üç biyolojik türü ve legacy düşmanı regresyonla taşı; birden fazla İz Avcısı ve ayrı sürüler.
- [ ] Test: aynı kimliğin iki kez oluşmaması, tür bazlı limitler, eski kayıt açma, ölüm/leş, bölge geçişi, yeni test türü yalnız kayıt sağlayıcısıyla eklenmesi.

**A2 başlangıç uygulaması (2026-12-12):** mob_config.gd mevcut 2 geyik/5 Kabuk Sırtı/1 İz Avcısı ile legacy düşmanı katalogda tanımlar; mevcut HP tuning sabitleri korunur. Stable ilk birey kimliği, bölge/slot doğrulaması ve leş limitleri tek yardımcıda; game.gd eski sabit tür whitelist'ini kaldırır ve mevcut V3/V4 formatını korur. Hunting leş restore yönlendirmesi sağlayıcının tür kimliğine bağlandı (node adından bağımsız). MobRuntime kaynakları tür etiketi ve isteğe bağlı canlı nüfus sayımı taşır; HP kopyalanmaz. GdScript testleri mevcut mob_runtime_test.gd içine eklendi; bu commit yazımında CI henüz doğrulanmadı. Envanter: singleton spawn/render C05_ID, Kabuk sürü ev merkezi ve alarmı, geyik group_snapshot, region removed/carcasses kayıtları; canlı yaş/HP/konum kalıcı değil. Yeni tür, çoklu avcı/sürü, genel spawn/despawn ve kalıcı birey şeması henüz açık. Bilinmeyen biyoloji ve kapasite değeri icat edilmedi. Beyin görev revizyon 39 okundu; tam kanonik snapshot doğrulanmadan yazma yapılmadı.

**A2 devam — çoklu avcı:** Önceki commit `37b0379c23b9cf821c225fd2c1697b7f32f3005e`, [Actions 48977340403](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48977340403): gerçek Godot import + headless regresyon adımı başarılı olarak geri okundu; diğer CI adımları devam ediyordu. İz Avcısı spawn/render tekil ID'den çıkarıldı; eski varsayılan 1 korunuyor. İkinci slot isteğe bağlı bölge `mob_counts` haritasıyla etkinleşir; 2 teknik doğrulama sınırı, biyolojik kapasite değil. Eksik eski alan varsayılanı değiştirmez; leş limitleri etkin slot sayısına bağlıdır. Grup ID üretim yardımcısı eklendi; ayrı sürü yönetimi ve canlı HP/yaş/konum save'i henüz açık. Gerçek Godot testine ikinci avcı, tekrar spawn reddi, ayrı ölüm ve görsel döngü kontrolleri eklendi; yeni commit CI kanıtı bekleniyor. Kullanıcı onaylı varsayılan sahne yoğunluğu ve mevcut kayıt kimlikleri korunuyor.

**A2 devam — grup sağlayıcıları:** Tür kataloğu her otobur için en çok iki mevcut boyutlu sürüye izin veren teknik test sınırı taşır. Eski varsayılan sürüler (2 ve 5 üye) değişmedi; bölgesel `mob_counts` ile isteğe bağlı ek sürü. Birey slotu grup ve üye indeksinden türetilir; eski ID değişmez. Her grup kendi alarm/merkez/rutin verisini taşır; aynı MobRuntime bütçeleri, yakın indeks ve Hunting leş/hasar otoritesi kullanılır. Leş restore ve oyuncu hasarı sabit node yerine stable grup sağlayıcısına yönlenir. Grup araması ve gerçek mob/ölüm/izolasyon fixture'ları eklendi; arazi uygun değilse yeni sürü zorla yerleştirilmez. Yeni CI henüz tamamlanmadı. Canlı birey durumu/yaş/konum ve genel spawn/despawn hâlâ açık; yeni biyolojik değer eklenmedi.

**A2 devam — birey kaydı:** `82b4e0f` ve `d8c8629` için gerçek Godot import/headless (çoklu avcı ve sürü fixture'ları dahil) CI adımları başarılı; tam workflow ayrı kontrol edilir. V4 bölgesel `mob_state` sürüm 1: stable ID, son güvenli nav hücresi, sağlık, geyik ihtiyaçları/ev konumu, Kabuk Sırtı yaş sınıfı/zırh/ortak ev ve avcı kalan tokluk süresi. Eski V4 alanı yoksa özgün spawn, V3 değiştirilmedi. Kaydet/yükle ve bölge geçişinde mevcut canlı kayıtları korunur; geçersiz hücreye zorlama yok, bloke kayıt Node/AI olmadan dormant olarak korunur ve bölge yeniden kurulurken denenir. Anlık rota/poz/hasar windup transient; hücre içi interpolasyon ve zaman içindeki biyolojik yaş ilerlemesi bu aşamada yok. Veri doğrulaması canlı kayıtları uygulamadan önce çalışır; tek HP otoritesi korunur. Headless fixture'lar + gerçek V4 kayıt testi eklendi; bu commit için CI henüz doğrulanmadı. Dinamik doğum/ölümle yeni slot tahsisi, genel spawn/despawn API ve yeni tür yalnız sağlayıcıyla ekleme kabulü hâlâ açık.

**A2 devam — katalog sağlayıcı ve yaşam döngüsü:** `c1623da` [48978498742](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48978498742) gerçek Godot import/headless adımı başarılı (V4 canlı save fixture dahil). Otobur sağlayıcıları katalog script yolu/seed/grup ayarından kurulur; saldırı, XP, etiket, runtime ve leş yönlendirmesi ortak sağlayıcı arayüzündedir. Eski typed alias'lar regresyon uyumu için korunur. MobRuntime açık spawn/hibernate/wake işlemlerini aynı authoritative dictionary üzerinden yürütür; ölü/duplicate/kapasite dışı ID reddi, güvenli sabit hücre ve aktif savaş/tehdit kapısı. Otomatik bölgesel simülasyon henüz yapılmaz. Dış paket yok. Orijinal TAMU-K-K `b2668ec6` mob_policy kaynaklarından geyik timid/bravery .18, Kabuk Sırtı defensive/bravery .75; bestiary kaynaklarından dere kenarı ve derin orman habitatı kaydedildi. Mevcut tuning ve kaynak görünümü korunur. Bilinmeyen yaşam süresi, üreme, ağırlık, sıcaklık gibi değerler uydurulmadı; aşama 4 biyoloji verisi açık. Yeni provider scheduler fixture, native C05 suspend/wake/duplicate/aktif savaş regresyonu eklendi; bu commit'in CI'ı henüz açık. Dinamik doğum ve otomatik LOD aşama 4–5, gerçek cihaz aşama 7.

**A2 güvenlik ve son kabul kontrolleri:** `7c53bcd` [48978977677](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48978977677) gerçek Godot import/headless regresyon adımı başarılı. Sürüye ait ev konumu başarısız/duplicate restore ile değişmez; dormant üyeler ortak evini korur. Merkezi hibernation bekleyen hedef/kenar varsa reddedilir. Gerçek V4 smoke testine ikinci avcıyı merkezden oluşturma, kapasite sınırı ve kayıt/yükleme eklendi. Yeni commit testleri henüz doğrulanmadı. Varsayılan dünya yoğunluğu değişmedi.

**A2 katalog tamamlayıcı:** `220b351` [48979329846](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48979329846) gerçek Godot import/headless adımı başarılı; merkezi ikinci avcı spawn/save ve grup ev güvenliği dahil. Avcı oluşturma artık katalog `spawn_method` üzerinden, ortak Hunting kaynağındaki tür sayımı gerçek species_id üzerinden. Zırh yaş döngüsü, plaka sınırları ve tokluk sınırı katalogdan doğrulanır; canlı kapasite leş kapasitesinden bağımsız. Yeni tür mevcut profile ait kendi parametrelerini taşıyabilir; yeni davranış/model için sağlayıcı implementasyonu yine gerekir. Sentetik farklı zırh profili, gerçek iki avcı sayımı regresyonları eklendi. Son commit CI henüz açık; bilinmeyen biyoloji değerleri A4 kararlarına bırakıldı. Legacy düşman mevcut oyun otoritesinde, otomatik hibernation dışında kalır.

Kabul: eski gameplay/save korunur; kayıt ve nüfus işlemleri merkezi; sabit tür/birey whitelist koduna bağımlılık kalmaz.

**A2 doğrulama:** `2ce7a5d8b6e2b84e7bba39aa16abc8a5d6e80e58` [48979749158](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48979749158) tam workflow başarılı. Mevcut türler ve merkezî registry/ID/spawn-save regresyonları geçti. Yeni türün gerçek model/sağlayıcı entegrasyonu ve bilinmeyen biyolojik parametreler açık; sentetik profil testi gerçek yeni tür değildir.

## 3. Ortak hareket ve arazi uyumu

Öncelik: çok yüksek. Bağımlılık: 2. Referans: prosedürel dört ayaklı hareket ve mevcut HPA*.

- [ ] Türün footprint, basamak/eğim, su ve açıklık profiline göre ortak geçilebilirlik.
- [ ] Güvenli basamak ve eğim hareketi; gövde hizası, yakın patilerde gerçek arazi IK, uzaklarda basit hareket.
- [ ] Yerel dört komşu seçimlerini koru; gerektiğinde sınırlı HPA* yardımı. Takılıp kalan hedef için yeniden karar/geri çekilme.
- [ ] Sürü ve avcı ortak rezervasyon/çarpışma kurallarını kullanır; oyuncu rotası mob kotasından bağımsız kalır.
- [ ] Test: düz/eğim/basamak/dar geçit, engel değişimi, 30/60 FPS, yakın/uzak geçiş, pati kayması/gömülme, canlı mesh çakışması ve gerçek oyun görünümü.

**A3 başlangıç:** Mevcut onaylı türlerin düz arazi profili (geyik/avcı 0, Kabuk Sırtı 1 nav hücresi yarıçapı), su, relief ve basamak sınırı katalogda. Revision cache'li ortak terrain site/edge kontrolü, fine voxel desteği, canlı oyuncu/aktör/hedef/kenar/kısa rota rezervasyonu eklendi. Geyik, Kabuk Sırtı, İz Avcısı canlı hareketi ortak kapıya bağlı; başlangıç yerleştirme davranışı korunmaya çalışıldı. Henüz yeni basamak/eğim animasyonu açılmadı: Kabuk Sırtı baked mesh, geyik/avcı mevcut IK yetenekleri ayrı ölçülmeli. Oyuncu HPA ve genel avcı yolu değişmedi. Sentetik Godot dar geçit/su/revision/rezervasyon testleri eklendi; bu commit CI açık. Fiziksel cihaz ve görsel kabul açık.

**A3 HPA desteği:** İz Avcısı önce dört komşu yerel seçim; üç ilerlemeyen seçimden sonra en fazla bir ortak kota isteğiyle mevcut asenkron HPA işçisi. En fazla dört kenarlık prefix, gerçek tür/rezervasyon doğrulaması, değişen revision/hedef ve iki saniyelik süre sınırında iptal, üç saniyelik yeniden istek aralığı. Oyuncunun ayrı kanalı ve iki mob worker sınırı korunuyor. Sentetik fixture istek kotası, ilk kenar ve engel revision iptali; gerçek HPA altyapısı mevcut oyun regresyonlarından doğrulanacak. Otobur yerel seçimleri değişmedi. Yeni CI açık.

**A3 yakın arazi prototipi:** `725979d` [48982193357](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48982193357) gerçek Godot import/headless kapısı başarılı. Geyiğin mevcut analitik bacak IK'si ve onaylı mesh'i kullanılarak dört gerçek toynak örnekli yumuşak görsel gövde desteği eklendi; fiziksel hücre ve mesh geometri değişmedi. 20 cm çıkış/iniş, 30/60 Hz, gerçek kemik dönüşümleri ve toynak köşe ölçümü (reach error, penetration, root speed) loglanır. Yalnız sonlu değer/gövde hızı/son konum kontrolü bu prototip kapısıdır; pati kalitesi metrikleri görülmeden kabul edilmez. Canlı profil henüz düz; Kabuk Sırtı baked mesh ve İz Avcısı ayrı IK doğrulaması açık. HPA commit ve bu commit CI ayrı doğrulanacak.

**A3 devam — çapraz güvenlik ve rig ölçümü:** `b170632` [48982448864](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48982448864) ve `3aac8ee` [48982576933](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48982576933) gerçek Godot import/headless adımları başarılı. HPA'nın çapraz kenarları iki yan hücrenin tür/su/basamak ve canlı rezervasyon kapısından geçer; iki geniş footprint toplam yarıçapı kullanır. Yeni C05 30/60 Hz çıkış/iniş teşhisi gerçek skin pati vertex'lerini, reach ve anchor sapmasını ölçer. Kabuk Sırtı baked shader örneklenmiş destek ayaklarının basamağı iki yükseklikte tuttuğu kareleri ölçer; bu gerçek bağımsız bacak IK değildir. Yeni testler ve tüm ölçüm değerlerinin logdan geri okunması açık. Canlı düz profil korunur.

**A3 yakın/uzak render:** Geyiğin uzak, sakin pose güncellemesinde doğrulanmış düz hücre yüksekliği kullanılır; pahalı 4 toynak köşe örneklemeleri kaldırılır. Aynı mesh, gait, faz ve bacak çözümü korunur; yakın/tehdit durumuna dönüşte gerçek arazi ankrajları tekrar kurulur. C05 zaten yakın detay/uzak authored pose ayrımına sahip; Kabuk Sırtı mevcut GPU animasyonu korunur. Gerçek rig fixture'ı 120 yakın/uzak pozda terrain sorgu sayısı ve yakın uyanışı ölçer. Yeni commit CI açık; bu test fiziksel cihaz FPS ölçümü değildir.

**A3 doğrulanmış ölçümler ve yeni kontrollü adım:** `3aac8ee`, `f7638d3`, `86e8941` [48982576933](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48982576933), [48983284226](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48983284226), [48983392003](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48983392003) masaüstü ve Android workflow'ları başarılı. Geyik önceki yumuşak root denemesi 30/60 Hz'de 0.180 m gömülme, 0.175 m maksimum reach hatası; C05 0.200 m gömülme, 0.066 m reach; Kabuk Sırtı 99 split-support kare, 0.200 m relief. Bunlar basamak kalite başarısızlığı, yeşil teşhis testi basamak onayı değildir. Geyik düz yakın 120 pozda 2484 terrain sorgusu, uzak 0; gerçek Android donanım FPS değil. Yeni `mob_step.gd` sabit destek noktası, yüksel-yatay-iniş kontrollü kısa adım, gerçek toynak örnekleri, ön/arka yük yüksekliğiyle gövde pitch ve 4 cm crouch. Mevcut rig ile aday 20 cm çıkış/iniş 30/60 Hz için 5 mm reach/gömülme kapısı eklendi. Ayrı matematiksel prototip sagittal iki-kemik mesafe sınırında sıfır aşım verdi; gerçek Godot testi henüz açık. Canlı kullanım ve görsel onay yapılmadı. Düz gait ve mevcut model değişmez.

**A3 ortak basamak adayının ikinci türü ve görsel teslim:** C05'in 480 pati vertex'inden tek seferde gerçek taban ölçüsü; ortak temas örnekleyicisinde türe göre stride; ön/arka yük ile gövde pitch, sınırlandırılmış analitik ek crouch, onaylı native kemik/skin. 30/60 Hz tanı ölçümü eklenir; 5 mm kalite kabulü henüz doğrulanmadı. Godot Compatibility renderer'da geyik ve avcının 20 cm çıkış/inişleri 600 kare, 30 FPS, 640x360 bağımsız rig sahnesi olarak video artifact üretilir. Bu oyun sahnesi/cihaz FPS kanıtı değil; canlı hareketi açmadan görsel onay için. Kabuk Sırtı vertex-baked ayağa özgü çözüm açık. CI henüz açık.

**CI düzeltmesi:** `4d07f66` [48984869069](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48984869069) GDScript global `ease` isim çakışması nedeniyle import başarısız. Yardımcı fonksiyon `contact_ease` olarak değiştirildi; kalite kapıları aynen korundu. Yeniden CI doğrulaması gerekli.

**Kontrollü adım ölçümü / düzeltme:** `5057683` [48985188602](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48985188602) derleme başarılı, strict geyik testi başarısız: gömülme <0.00000006 m (önceki 0.180 m'den iyileşme), fakat reach 0.02545 m. 5 mm kapısı değiştirilmedi. Gerçek bacak boylarıyla iki yönlü analitik tarama, ön/arka pitch ve küçük yan roll, 3 cm crouch, stagger 0.04 ile sıfır öngörülen reach aşımı; yeni Godot doğrulaması gerekli. Diğer adaylar ve video bu hata nedeniyle henüz çalışmadı.

**A3 tek basamak arazi kapısı:** Ortak MobRuntime içinde revision-cache'li `ledge_span`: yalnız cardinal, tam 1 voxel yükseklik farkı, düz yaklaşma/çıkış, türün yan footprint genişliği boyunca aynı iki seviye, ince su kontrolü, mevcut nav kenarları. Dört hücrelik geçiş geometrisi ve üç hedef hücre, gerçek canlı rezervasyonlar ayrı ve anlık. Çapraz/çok basamak/asimetrik geniş koridor ve engel edit'i reddedilir. Henüz canlı macro hareketi etkin değildir; gerçek rig ve görsel kabul tamamlandıktan sonra aynı kapı kullanılacak. Kabuk Sırtı'nın 35 cm bacak erişiminde mevcut ortak temas denemesinin kaynak ölçülü matematik taraması yaklaşık %29 uzama/kısalma öngördü; bu nedenle mevcut GPU rig zorlanmadı, özel kısa bacak geçişi gerekecek. Yeni CI açık.

**A3 gerçek kabul kanıtı:** `5210b77` [48985579650](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48985579650) ve `2e4dbcf` [48985812432](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48985812432) gerçek Godot import/headless adımları başarılı. Geyiğin kontrollü basamak 30/60 Hz çıkış/inişinde 5 mm reach/gömülme kapısı geçti; önceki düz animasyon ve runtime regresyonları da geçti. C05 kontrollü adayın finite teşhis testi geçti, kesin geometri kalite ölçümü açık. [Gerçek Godot Compatibility rig önizleme](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48985579650/artifacts/16621781900) ZIP bütünlüğü, MP4 640x360/30 FPS/600 kare/20 saniye doğrulandı; 20 örnek kare açılıp görsel incelendi. Bu bağımsız model/rig sahnesi; canlı gameplay veya fiziksel Android kanıtı değil. Tek basamak yaklaşma/çıkış kapısı testleri geçti. Kullanıcı görsel onayı, gerçek oyun macro-edge entegrasyonu, C05 kalite kapısı ve Kabuk Sırtı özel hareketi açık. Her iki yeni workflow'un tam Android sonucu bu kayıt anında açık. Beyin kanonik snapshot yazımı doğrulanmadı.

**Kullanıcı yön değişikliği (12 Aralık):** Yavaş, özel basamak gait'i görsel olarak reddedildi. Mevcut walk/trot/run/gallop/charge fazları gerçek yatay mesafe ile ilerlemeye devam edecek; hız zorla düşürülmeyecek. Aday `AdaptiveGait` yalnız önceden hesaplanmış en fazla 2 riser için sabit maliyetli yükseklik eğrisi (hızla önden hazırlık, hızlı iniş/çıkışta küçük arc) kullanır. Yeni A*/raycast/fizik/ayak çözücüsü yok; mevcut yakın IK yalnız normal gait ve önceden önbelleklenmiş floor verisi ile, hızlı geçişte mevcut uzak/air pose kullanılır. `adaptive_span` yalnız rota seçimi için hazır, cache revision'a bağlı; en çok 2 ardışık 20 cm basamak, düz iniş, su/engel/footprint ve mevcut travel kapıları. Kabuk Sırtı aday sınırı 1 basamak. 360 örnekte ek dünya sorgusu sıfır olmalı. Üç türün walk ve normal hızlı gait'leri gerçek katalog hızlarında, tek/çift basamak çıkış/iniş, 810 kare 30 FPS önizlemesi. Eski yavaş gait canlıya açılmadı; eski 5 mm regresyon testi korunur. Yeni aday henüz kalite/visual kabulü görmedi, gerçek oyuna entegrasyon öncesi güvenli iniş/çarpışma ve ayak vertex ölçümleri gerekli.

**Normal gait doğrulama:** Ayrı headless ölçüm aynı video fixture'ını gerçek geyik toynak köşeleri, C05 rigid paw vertex'leri ve Kabuk GPU atlasından gerçek sole vertex'leri ile 9 senaryoda yürütür. Hız kaybı 0.001 m/s üstü veya sonlu olmayan pose hata sayılır. 5 mm geometri kalite bilgisi ayrıca loglanır; aday bu sınırı geçmeden oyun profilini açmayacağız. Ölçüm kodu yalnız test/preview, üretim hesabı değildir. Eski yavaş adımın 5 mm strict kapısı kaldırılmadı. Yeni CI açık.

**Normal gait ara doğrulama:** `4826633` duplicate fixture değişkeni nedeniyle import hatası verdi; `8897546` [48987005901](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48987005901) gerçek Godot import/headless başarılı. İki riser koridoru, cache hit ve 360 yükseklik örneğinde ek terrain/navigation sorgusu sıfır, edit ile geçersiz kılma fixture'ları geçti. [Yeni video artifact](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48987005901/artifacts/16622670307) indirildi, ZIP ve MP4 640×360/30 FPS/810 kare/27 saniye doğrulandı. Örnek karelerde hızlı geçişte özellikle inişte ayakların havada fazla kalabildiği görülüyor; görsel kabul değildir. `9460e15` [48987183953](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48987183953) gerçek vertex temas ölçümü ve Android CI henüz açık. Canlı geçiş etkinleştirilmedi; fiziksel cihaz/Beyin senkronizasyonu açık.

**Kullanıcı kararı — özel çıkış/iniş animasyonları:** Root-only normal gait görsel olarak reddedildi; ön/arka ayak farklı seviyeye gerçek temas etmeli. Geyik ve C05 mevcut native temas/IK çözümünü `step_up/step_down` mesafe tabanlı clip arayüzüne taşıdı; Kabuk Sırtı için kaynak UV/mesh ve mevcut GPU atlası korunarak offline iki yeni clip, bağımsız taban hedefleri ve gövde pitch ile bake edilir. 20 cm, normal tırıs ve hızlı gait katalog hızları, iki yön, 12 senaryo; actual sole penetrasyon/reach ve farklı seviyede eşzamanlı temas kareleri loglanır. 5 mm kabul ve görsel onay ayrı; henüz canlı hareket açılmaz. İki basamak/atlama ayrı onaylı varyant olarak açık. AGENTS.md yeni kara canlıları/karakterler için iki animasyonu zorunlu kılar; katalog CI gerçek visual script contract'ını denetler. Önceki yavaş/normal gait kanıtı geçmişte korunur; yeni aday bu turn'de CI bekler.

**Kabuk Sırtı temas düzeltmesi:** Onaylı UV vertex verisi üzerinde ayrı kaynak taraması alt bacağın yaklaşık 9.4 cm risere girebildiğini buldu. Alt 20 cm bacak bölgesi tabanla birlikte rijit kalır, üst bağlantı yumuşak geçer; inişte kuyruk ucu ayrıca kaldırılır, clip uzunluğu 2.30 m. Kaynak verisiyle ayrı 281 örnek/yön taramasında gömülme sıfır; deformasyon edge-ratio yaklaşık 0.57–1.65 (nihai doğal görünüm onayı değil). Resmî bake 481 örnek/yön ve tüm gerçek vertex'lerle 5 mm çarpışma kapısı uygular, deformasyon oranını loglar. GPU'da yeni per-frame deformasyon hesabı yok; yalnız önceden baked pose örneği. CI ve render yeniden doğrulanmalı.

**Kullanıcı görsel reddi — normal gait kaynaklı V4:** Önceki ortak kısa adım iki bacağı gereksiz eşzamanlı kaldırıyordu. Geyik artık kendi GAITS walk/run mesafe döngüsü (0.33/0.644 m), duty ve dört farklı phase offset'i; C05 onaylı native walk/trot/gallop bone bank'ından ilk yüklemede gerçek touchdown, duty ve temas konumu, stride = nominal speed × duration. Orijinal gövde/baş/kuyruk döngüsü korunur. Yalnız basamağı kesen swing yükselme/iniş zamanı ayarlanır; destek tabanı kenardan uzaklaştırılır, gövde pitch ve bounded analitik reach correction uygulanır. Eski kısa-adım regresyon fixture'ı silinmedi, yeni preview gerçek walk/run hız ve kaynak stride ile. Kabuk bake hata kökü (`p` geçici klasör Path'i audit progress değişkeniyle gölgelenmiş) giderildi; önceki bake tüm kaynak vertex'lerinde sıfır gömülme, fakat leg edge ratio 0.27–1.65 idi; şekil kalitesi açık. Yeni aday canlıya açılmadı; CI, geometri ve görsel onay gerekli.

**C05 kaynak birebir cadence:** `animations_approved.zip:feline.py` doğrulandı: walk period 1.22 s / stride 1.04 m / duty .54 / 4 ayrı touchdown (0,.2,.5,.7); gallop period .60 / stride 1.32 m / duty .30. Bunlar doğrudan mevcut resmî bake'ten metadata olarak çıkarılır; yuvarlanmış frame tahmini kullanılmaz. Native swing x/z, lateral hareket ve flight yüksekliği mevcut pose bank'ından alınır; tek riser için düşey düzeltme ve footprint kenar düzeltmesi uygulanır. Orijinal 34 clip/skin/kemik verisi değişmez. Testte exact stride ve dört touchdown kontrolü eklendi, preview gerçek toynak mesh köşelerinden destek ölçer ve gövde hızı gerçek torso transform'undan alınır (Kabuk sole proxy ayrı). Önceki özel kısa adım/başarılı ama görsel reddedilen sonuçlar kabul sayılmaz.

**V5 doğrulama:** `ec49186` [48989912724](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48989912724) resmî bake, Godot import/headless ve dedicated terrain clip ölçüm adımları başarılı. [V5 gerçek Godot video](https://github.com/TheOsmanYILDIRIM/TAMU-Topdown/actions/runs/48989912724/artifacts/16622892937) ZIP bütünlüğü ve MP4 640×360, 30 FPS, 1072 kare, 35.733 s doğrulandı; 71 örnek kare incelendi. Geyik kaynak walk/run fazı ve C05 exact 1.04/1.32 m stride uygulanıyor. Testin sonlu değer/hız ve mevcut regresyon başarısı, tüm adayların 5 mm kalite kabulü anlamına gelmez; ayrıntılı metriklerin job tamamlandıktan sonra geri okunması, kullanıcı görsel kabulü, canlı entegrasyon ve fiziksel cihaz açık. Android tam sonucu ve Beyin senkronizasyonu henüz doğrulanmadı. Kabuk bake path gölgeleme hatası giderildi.

**V5 kullanıcı görsel onayı ve canlı entegrasyon:** Kullanıcı 12 Aralık'ta `ec49186` V5 videosunu onayladı. Üç native tür için tek cardinal 20 cm riser, tür bazında yaklaşma/çıkış uzunluğu ve tam footprint cache; gerçek provider seçiminde aday macro-edge, mevcut düz edge/HPA/player nav değişmez. Canlı kayıt kendi HP/hücre/target otoritesini korur; geçişte transient rezervasyon alanı diğer mob ve yapı/dig edit'lerine kapalı, oyuncu rota sistemi etkilenmez. Hazırlanmış floor profilinden sabit maliyetli ilerleme, render mevcut pose bütçesinde V5 terrain_pose, bitişte normal gait. Geçişte save son ulaşılan düz başlangıç hücresini korur, hibernate yasak; ölüm rezervasyonu bırakır. Önden/arkadan gerçek 20 cm tek basamak; çift riser, düzensiz eğim ve yeni atlama varyantları bu onayın dışında. Dışarıdan engel revizyonu korunan koridoru geçiş sırasında bozarsa hareket durur; normal oyuncu edit'i engellenir. Üç tür/iki yön, gerçek root ve rezervasyon serbest bırakma, 500 tick'e kadar fixture ve ek geometri sorgusu sıfır testi eklendi. Bu commit CI/Android ve gerçek cihaz açık.

**Canlı provider kabul fixture'ı:** Gerçek World alt sınıfında deterministik 20 cm basamak, orijinal World edit/placement kapıları, üç gerçek provider spawn/rota seçim/tick/render, iki yön exact landing/rezervasyon temizliği ve terrain pose kullanımı test edilir. Oyuncu rezervasyon içine sonradan girerse bir sonraki hücreye ilerleme durur; oyuncu HPA etkilenmez. Kabuk retreat macro rotasının her ara hücresinde tehlike azalması korunur. C05 hedef basamağın yakınında ise tüm macro yol üzerindeki en yakın hücreyle skorlar; normal edge seçimini bozmaz. V5 kaynak animasyon CI logunda 12 senaryonun tamamı 5 mm geometri ve mixed-support kapısından geçti; mevcut full Android sonucu ve bu canlı entegrasyon CI açık.

Kabul: mevcut animasyon ve düz zemin kalitesi gerilemez; geçersiz hücreye giriş olmaz; kullanıcı onaylı yeni arazi hareketi.

## 4. Doğal ekosistem ve yaşam döngüsü

Öncelik: yüksek. Bağımlılık: 2–3. Referans: TerraFirmaCraft, Untamed Wilds, Animalia.

- [ ] Ortak az durumlu davranış: açlık→besin, susuzluk→su, tehlike→kaçma/savunma, güvenlik→sürü, yorgunluk→dinlenme, uygun koşul→üreme. Her tür yalnız ilgili özellikleri kullanır; ağır genel utility sistemi yok.
- [ ] Mevcut Kabuk Sırtı savunması ve İz Avcısı sürü baskısı/yavru ayırma davranışını genelleştir. Yavru koruyucu yakınsa hasar yok; ayrılınca kovala; süre sınırı/geri çekilme.
- [ ] Gerçek dünyada yavru ayırma ve başarılı av senaryoları, farklı başlangıç düzenleri ve engeller; başarısız av da mümkün olmalı.
- [ ] Doğum, büyüme, yaş, nüfus dengesi ve doğal ölüm; habitat/kapasite sınırları. Sınırsız üreme yok.
- [ ] Leş miktarı, beslenme, ses/koku ve diğer avcı/leşçil rekabeti ortak Hunting otoritesinde; ölüm veya tüketim iki kez işlenmez.
- [ ] Test: uzun oyun zamanı, sürü savunması/kaçış, doğum-ölüm-tüketim, kaydet/yükle, bölge değişimi ve nüfus sınırları.

Kabul: oyuncuya bağlı olmayan doğal yaşam; ölçülebilir düşük karar maliyeti; mevcut avlanma/leş kayıtlarında regresyon yok.

## 5. Bölgesel simülasyon

Öncelik: yüksek. Bağımlılık: 2–4. Referans: Veloren RTSim, Cataclysm DDA.

- [ ] Yakın alan: tam bireysel; kamera dışı: seyrek bireysel; uzak ve sakin: bölgesel sürü proxy; aktif olmayan bölge: oyun zamanına bağlı sınırlı güncelleme.
- [ ] Tek grup durumu ile ihtiyaç, yön, rutin ve nüfus güncellemesi; her birey için Node/IK/rota çalıştırma.
- [ ] Stable ID, sağlık, yaş, ölüm/leş, sürü üyeliği ve geçen oyun süresini kayıpsız koru; simülasyon ayrıntısı değişince konum ve temas tutarlı olsun.
- [ ] Avcı/oyuncu/tehdit yaklaşırken kontrollü etkinleştirme; güvenli yerleşim, yığılma/ışınlama yok.
- [ ] Sınırlı güncelleme süresi, histerezis ve kare başına etkinleştirme kotası; birikmiş işleri tek karede yapma.
- [ ] Test: yüzlerce uzak birey, geçiş ve geri dönüş, oyun zamanı sıçraması, save/load, tehdit yaklaşımı ve kaynak kullanımı.

Kabul: sakin uzak 30 bireylik sürü örneğinde 30 ayrı fizik/poz/rota işi çalışmaz; aktif etkileşimler doğru kalır.

## 6. Bellek ve işlem optimizasyonu

Öncelik: yüksek; Node havuzu orta. Bağımlılık: 2 ve 5. Referans: Lithium, nesne havuzu adayları.

- [ ] Profiler ile gerçek darboğazı tespit et; per-tick tüm kayıt/spatial hash taramasını ve tekrarlı yerel sorguları ölç, gerekiyorsa değişen hücreleri indeksle.
- [ ] Spawn/despawn havuzu: Node, collision, mesh, rig; havuzdan dönen nesnede eski hedef/kimlik/ankraj/sağlık kalmasın. Sınırlı ön ısıtma ve bellek üst sınırı.
- [ ] Ortak mesh, materyal, doku ve animasyon verisi; görünmeyen poz ve gereksiz IK yok. Animasyonlu impostor yapılmayacak.
- [ ] Mevcut adaptif CPU bütçesi, yerel olay, navigation worker üst sınırı ve adalet; ölçümde gerekirse iyileştir.
- [ ] Test: tekrarlı yükle/boşalt, bölge değişimi, bellek sızıntısı, havuz kimliği, GC/takılma ve işlem süresi.

Kabul: ölçülmüş fayda; yeni paket yalnız mevcut basit çözümden daha yararlı ve lisansı uygun ise eklenir.

## 7. Performans ve teslim doğrulaması

Her aşamada küçük regresyon; son aşamada kapsamlı karşılaştırma.

- [ ] Önce mevcut V2 ile aynı senaryo/seed üzerinde temel ölçüm.
- [ ] 25, 50, 100, 250, 500 canlılık sentetik zamanlayıcı, gerçek 3D kalabalık ve uzak grup senaryolarını ayrı ölç. Bunlar kapasite garantisi değil test hedefi.
- [ ] CPU AI/fizik/pose/rota süresi, GPU/render süresi, FPS, p95/p99 kare süresi, ani takılma, bellek, sıcaklık/uzun oturum ve nüfus tutarlılığı.
- [ ] Yerleşik Godot profiler ve HUD sayaçları; test donanımı, seed, kamera, aktör dağılımı, render ayarı ve ölçüm süresi kaydedilsin.
- [ ] Mevcut regresyonlar, gerçek Godot Compatibility testleri, APK paket/bütünlük kontrolü; fiziksel Android cihazında ayrıca doğrulama.
- [ ] Ölçülen cihaz kapasitesine göre bölgesel nüfus ve bütçe profillerini ayarla; gerçek kanıt olmadan 60 FPS veya 500 canlı garantisi verme.

## İlerleme güncelleme sözleşmesi

Bu dosya tek yaşayan uygulama planıdır. Her ilgili çalışma oturumunun başında oku. Aşama 1 tamamlanmadan dış sistem seçilmiş/kopyalanmış sayılmaz. İlerledikçe mevcut maddeleri güncelle; ayrı paralel plan üretme. Her aşamada durum, seçilen kaynak/commit/lisans, değişen dosyalar, test sonucu, kod commit ve Actions/artifact bağlantısı, kalan engel ve sıradaki iş burada kayıtlı olsun. [x] yalnız ilgili kabul kanıtı varsa; kaynak, yerel test, CI, paket ve cihaz kabulü ayrı. Kullanıcı onayı gereken değişiklikler açık kalır. Plan ve ilgili uygulama değişiklikleri aynı güvenli GitHub commit'inde güncellenir; test sonrasında doğrulama kaydı eklenir ve geri okunur. Mevcut SESSION_HANDOFF ve kanonik Beyin göreviyle uyum korunur, mükerrer görev/receipt açılmaz.

| Tarih | İş | Durum / kanıt | Sonraki iş |
|---|---|---|---|
| 2026-12-12 | ECS-Lite V2 başlangıç doğrulaması | Godot ve Android paket başarılı, b454675 / 48970371374; fiziksel cihaz açık | Hazır sistem incelemesi |
| 2026-12-12 | Aşama 1 ön liste ve yol haritası | Adaylar kayıtlı; kod/lisans seçimi henüz açık | Aday repo ve kaynak dosyalarını doğrula, karşılaştır, seç |
| 2026-12-12 | Aşama 1 kaynak/karar incelemesi | 11 sabit kaynak/lisans, 1 Godot API, 1 elenen aday; 5 sentetik yöntem kontrolü; dış kod yok | Aşama 2: provider/ID/save envanteri ve merkezi registry |

| 2026-12-12 | Kullanıcı onayı + A2 başlangıç | Özgün mobil kod kararı; katalog/ilk ID/leş doğrulama ve nüfus sayımı, CI açık | Genel spawn/despawn, çoklu sürü/avcı, birey save ve gerçek regresyon |
