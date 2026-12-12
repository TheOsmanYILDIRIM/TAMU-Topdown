# TAMU — Merkezi canlı ve ekosistem geliştirme planı

- Dal: `experiment/voxel-3d`
- Başlangıç: 2026-12-12
- Durum: Aşama 1 — ön kaynak taraması kaydedildi; ayrıntılı inceleme açık.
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
- [ ] Adayların gerçek repo/commit, lisans ve ilgili kaynak dosyalarını doğrula.
- [ ] Her ihtiyaç için kullanıma hazır kod, uyarlanacak algoritma ve yalnız mimari referansı ayrı değerlendir.
- [ ] Godot 4/Compatibility/Android, bağımlılık, bellek ve işlem maliyeti, mevcut MobRuntime/HPA/save uyumu açısından adayları ele.
- [ ] Her ihtiyaç için seçilen yaklaşımı ve reddedilen alternatifin gerekçesini bu dosyaya kaydet. Kod veya asset alımından önce lisans/atıf koşullarını doğrula; belirsiz lisanslı kodu kopyalama.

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

## 2. Merkezi tür ve nüfus kayıt sistemi

Öncelik: çok yüksek. Bağımlılık: aşama 1 seçimi. Referans: Animalia, Creatura, GECS.

- [ ] Mevcut türe özel sayıları, singleton İz Avcısı varsayımını ve save/leş ID sınırlarını envanterle.
- [ ] Tek veri tanımı: stable species_id, yaşam süresi/büyüme/beslenme, boyut/ağırlık/hız/tırmanma, görme/koku/işitme, davranış profili, sosyal yapı, biyom/su/sıcaklık, model/animasyon, bölgesel kapasite/üreme koşulları. Özgün TAMU biyoloji kanonunu koru; bilinmeyen değerleri kanon ilan etme.
- [ ] Merkezi registry, spawn/despawn ve kararlı birey/grup ID üretimi. Tür tanımı ile birey durumu ayrı; tek authoritative kayıt.
- [ ] Genel save doğrulama ve eski kayıtlara uyum; yeni tür eklerken game.gd/save validator değiştirme zorunluluğu kaldır.
- [ ] Mevcut üç biyolojik türü ve legacy düşmanı regresyonla taşı; birden fazla İz Avcısı ve ayrı sürüler.
- [ ] Test: aynı kimliğin iki kez oluşmaması, tür bazlı limitler, eski kayıt açma, ölüm/leş, bölge geçişi, yeni test türü yalnız kayıt sağlayıcısıyla eklenmesi.

Kabul: eski gameplay/save korunur; kayıt ve nüfus işlemleri merkezi; sabit tür/birey whitelist koduna bağımlılık kalmaz.

## 3. Ortak hareket ve arazi uyumu

Öncelik: çok yüksek. Bağımlılık: 2. Referans: prosedürel dört ayaklı hareket ve mevcut HPA*.

- [ ] Türün footprint, basamak/eğim, su ve açıklık profiline göre ortak geçilebilirlik.
- [ ] Güvenli basamak ve eğim hareketi; gövde hizası, yakın patilerde gerçek arazi IK, uzaklarda basit hareket.
- [ ] Yerel dört komşu seçimlerini koru; gerektiğinde sınırlı HPA* yardımı. Takılıp kalan hedef için yeniden karar/geri çekilme.
- [ ] Sürü ve avcı ortak rezervasyon/çarpışma kurallarını kullanır; oyuncu rotası mob kotasından bağımsız kalır.
- [ ] Test: düz/eğim/basamak/dar geçit, engel değişimi, 30/60 FPS, yakın/uzak geçiş, pati kayması/gömülme, canlı mesh çakışması ve gerçek oyun görünümü.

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
