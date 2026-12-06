# TAMU — 3D voxel prototype

Isolated experiment branch; old 2D scene and main branch retained. Godot 4.7.2 Compatibility renderer; Android ARM64 target. Run bash voxel3d/install_voxel.sh, then open root project.godot. Voxel Tools 1.7 GDExtension, pinned archive SHA-256 in installer (MIT upstream). Native VoxelTerrain / VoxelMesherBlocky / VoxelStreamMemory with custom column generator. Godot FastNoiseLite Perlin FBM, simplex ridges, cellular biome and domain warp. FastNoise2 is not shipped in the GDExtension; no claim of SIMD/graph integration.

64×64 m finite pilot (320×320 terrain voxels, 20 cm per voxel), 0.8 m navigation cells (80×80), max height 3 m, one 20 cm layer of controlled excavation/fill per 0.8 m patch relative to original height; no tunnelling. Separate cave map. Native terrain meshes and collision; grid-based 3D navigation, tap/keyboard, separate decorative/interaction nodes. Existing Rubonnek inventory and quests, timed recipes, CodingQuests save manager, Survival Core Lite clock/needs. New isolated v2 scale save format, default slot 2 and separate Android application ID (old saves not imported or overwritten). Placeholder shapes and minimal controls only. One simple enemy and basic character level/strength. No final graphics, full mod loading, multiplayer, advanced schema discovery, animal AI, or verified mobile performance yet. The simple cabin uses roof hiding and one entry. Prototype constants are provisional.

## Phase 1: fine-scale portrait foundation

Godot world units are metres. `scale.gd` defines native voxel vs navigation/world transforms. Mesh blocks span 32 voxels (native data blocks remain 16); viewer distance is 30 m, tested through native mesh/collision capture. Navigation builds an AStar graph for the requested area with adaptive expansion and invalidates only on topology edits; enemy route recalculation is limited to 4 Hz or topology change. 540×960 portrait and temporary button layout; original final art, shader library, river generation, batching and renderer benchmarks remain later phases. Debug package uses a separate ID to retain the first pilot on device; no existing save migration attempted.

Phase 1 visibility: temporary metallic/cyan Core replaces capsule; camera-side canopy is hidden only when it obstructs the sight line, without changing interaction collision. Fine-column height discontinuities are checked along coarse navigation edges. Final model library and terrain/water shader work are still phase 2+.

## Phase 2: deterministic wilderness terrain and shaders

V3 terrain uses immutable packed height/material tables (320×320 each, 200 KiB per seed/map, bounded cache); seed-dependent continuous meandering channel, variable width, terraced banks, dirt path, cellular grass and rocky ridges. Flat starter area is a low irregular clearing. Water mesh uses wet-column row runs only, depth and shoreline vertex colors and a lightweight opaque animated shader; no screen/depth sampling, reflection or expensive post effects. Terrain shader uses shared vertex colors and world-space color variation, diffuse-only matte lighting. The cave remains separate and has no surface river. V3 save uses slot 3 and separate package ID to preserve earlier pilot worlds; v2 save is not silently applied to changed generation. Icon is temporary vector art. Bridge, final cave entrance, foliage mesh library, batching, final UI, and physical Android FPS remain future phases.

Phase 2 visual review: lowered warm diffuse/ambient exposure, toned down grass/path/water, replaced trigonometric terrain hash with arithmetic hash, and bounded portrait camera zoom. Capture waits for terrain collision under 25 screen samples before rendering. View distance increased to 38m to cover the camera footprint; device cost still needs measurement.

## Voxel model üretim sözleşmesi V2

**2026-12-06 — yeni üretim kararı.** Yeni nesne modelleri tamamen kübik voxel kaynak olarak üretilir; sabit duran nesneler için gerçek modelden bake edilen impostor performans katmanıdır. Bu bölüm, aşağıdaki 2026-12-05 tarihli kart tabanlı üretim ve 100 üçgen sınırını yeni modeller için yürürlükten kaldırır. Eski onaylar, testler, deneyler ve mevcut oyun görünümü geriye dönük değiştirilmez. Kaynak dosyası olmayan model yalnız konsept adayıdır.

### A. Ortak geometri ve sanat yönü

- Tek nesne küp kenarı: **0.05 m (5 cm)**; `TamuVoxelModels.V2_MODEL_UNIT` temel alınır (2026-12-06 kullanıcı onayı). Ağaç, kaya, bitki, bina, mobilya, alet, Core ve canlı aynı ölçüde küp kullanır. Küçük nesnede daha az, büyük nesnede daha çok hücre; model ailesi başına unit override, nonuniform scale, finer/coarser hücre veya rastgele model ölçeklemesi yok. Varyasyon gerekiyorsa aynı gridde farklı tamsayı hücre tarifleri oluşturulur. Farklı animasyon pozları/bake çözünürlüğü model voxel boyutunu değiştirmez. Mevcut 20 cm native arazi ve 80 cm navigation grid bu sözleşmenin dışındaki motor altyapısıdır, değiştirilmez. Standart ölçü yeni nesne üretimleri içindir; eski varlıklar onaylı geçiş sırasında uyarlanır. 20 cm arazi kenarı 4 model küpü, 80 cm navigation kenarı 16 model küpüdür. Eski `MODEL_UNIT=0.075` ve eski özel ölçekler, onaylı varlıkların fiziksel ölçülerini korumak için yalnız legacy tariflerde kalır; yeni model builder'ı açıkça `V2_MODEL_UNIT` kullanır. V2 kaynak onayından önce eski oyun görünümü değiştirilmez.
- Kaynak modelde yüzler gerçek eşit küpler, hücre koordinatları tamsayı, eksene hizalı, gizli iç yüzeyler kaldırılır, aynı düzlemde/materialde komşu yüzeyler greedy merge ile birleşebilir. Mesh üçgen sayısı kaynak hücrelerin kübik olmasını bozmaz. Düz yaprak kartı, silindir, eğri yüzey, tam nesne PNG'si veya nonvoxel mesh kaynak yerine geçmez.
- Kaynak voxel/üçgen sayısına sabit üst sınır **yoktur**. Say, raporla ve gerçek çalışma zamanı maliyetini ölç; onaylanan görünümü sabit sayı uğruna bozma. Legacy model test bütçeleri tarihsel regresyon kapsamıdır; yeni model kabul testi yalnız bütçe dolayısıyla reddetmemeli, fakat eski regresyon testleri körlemesine kaldırılmaz.
- Fısıltı Ormanı: doğal yarı gerçekçi oran, mat zeytin/çam yeşili, toprak/kabuk kahvesi, nötr gri taş, ölçülü turkuaz büyü. Kübik ama iri Minecraft benzeri yaprak kutuları ve rastgele renk gürültüsü yok; kontrollü asimetri, ayırt edilebilir silüet ve doğal yer teması. Mevcut ortak gri kabuk/taş/çimen detay haritalarını koru; malzeme rengi shader veya voxel paletiyle; yeni yüzey dokusu gerçekten gerekirse ayrı onay.
- Ağaç için önce yapraksız gövde/dal tasarımını onaylat; gereksiz ve simetrik dalları azalt, hafif asimetri; sonra dalların uçlarında ayrı, birbirine temas etmeyen voxel yaprak kümelerini oluştur. Her taç türünün kendi silüeti olmalı. Eski onaylı referanslar yeni kübik dile uyarlama girdisi, otomatik yeni voxel onayı değildir.

- **Modüler kaynak (2026-12-06 kullanıcı kararı):** Yeniden kullanılabilecek parçaları baştan ayrı voxel sahipliği, sabit parça ID'si, parent ilişkisi ve ortak 5 cm grid üzerinde tamsayı pivot ile tasarla. Ağaçta gövde/kök, her ana dal ve her yaprak kümesi ayrı; yaprak dökme, dal koparma ve başka modelde parça kullanımı aynı kaynakla mümkün olmalı. Statik görünüm/impostor için seçili parçalar tek mesh olarak bake edilebilir; animasyon veya hasatta bağımsız parçalar kullanılabilir. Onaylı geometrinin renk revizyonunda hücre konumları korunur. Kabuk ve yaprak paletinde doğal, tutarlı ton farkları; tek düz renk veya rastgele gürültü değil. Ortak gri detay dokusu korunur, model rengi ile uyumu görsel test edilir.

### B. Kaynak ve impostor ayrımı

- GPT Image yalnız görünüm belirlemek için kullanılır: tek model, nötr arka plan, ortografik izometrik, gerçek kübik şekiller, doğal oran ve aynı sanat dili, metin/zemin platformu/ekstra objeler yok. Onaylanan referansın gerçek dosya/bağlantı/kimliği ve mümkünse SHA-256 kaydedilir. Gerekirse aynı modelin ek açıları istenir. Görsel tek başına kod/model teslimi değildir.
- Kaynak, mevcut GDScript `TamuVoxelModels` tamsayı hücre tarifleriyle veya kayıpsız, düzenlenebilir voxel verisi ve deterministik GDScript okuyucusuyla üretilebilir. Mevcut `models.gd` cache/bake yolunu yeniden kullan. Onaylanan kaynak dosyasını, materyal bağlantılarını, pivot/zemin ve AABB ölçülerini kaydet. Animasyonlu modelde parçalar, pivot ve eklemler ayrıca tanımlanır. Zemin pivotu y=0, fizik/metre dönüşümü tek ölçüden. Önce kaynağı üret, sonra render.
- Sabit ağaç, kaya, çalı, bitki ve uygun sabit dekor: Godot Compatibility renderından bake edilen alpha-cutout RGBA impostor + gölge proxy, mümkün olan yerde MultiMesh. Referans PNG'yi impostor yapma. Kamera sabitse tek açılı bake; kamera dönüşü desteklenirse ölçülmüş çok açılı seçim/gerçek mesh gerekir. Gün/gece ve gölge farkı, alfa/mipmap, çözünürlük, pivot, ölçek, sıralama ve gizleme ayrıca incelenir. Mevcut çam benchmarkı prototiptir; oynanış entegrasyonu/cihaz performansı değildir.
- Kesim, devrilme, kırılma, hareketli parçalar ve canlılar: gerekince aynı kaynak modelin gerçek 3D mesh'i; geçişte konum, yön, ölçek, ışık ve silüet uyumlu olmalı. Yapılar gerektiğinde bölünmüş impostor/gerçek mesh (çatı, kapı, iç mekân gizleme) kullanır. Çarpışma, seçim, harvest, save ID ve navigasyon render yönteminden bağımsızdır. Eski model veya save davranışı izinsiz değişmez.
- Runtime bütçesi gerçek sahnede sabit oyun kamerası, temsilî yoğunluk, gölgeli/gölgesiz FPS, frametime, bellek, draw call ve impostor bake süresiyle değerlendirilir. Benchmark üst sınırı gerçek oyun FPS'i sayılmaz. GPU/cihaz testi yoksa açık kalır.

### C. Sohbet çalışma sözleşmesi

1. Başlangıçta `experiment/voxel-3d` güncel HEAD, AGENTS.md, bu belge, SESSION_HANDOFF.md içindeki model kuyruğu ve mevcut Avenox görevi `tamu-topdown-bootstrap` okunur. Başka sohbetin geçici ortamı/dosyası varmış gibi davranılmaz. Aynı anda yalnız bir yazıcı model ID'sini sahiplenir; çakışmayan tasarımlar paralel olabilir.
2. Kullanıcının seçtiği veya kuyruktaki ilk hazır ID için kendi kayıt satırını claim et, sohbet kimliği, başlangıç HEAD, event_id, doğrulanmış UTC (yoksa unknown), referans, yazma kapsamı, mevcut durum ve sonraki tek eylemi kaydet. Bağımlılık: ortak çam/meşe/sarı yapraklı dil görsel olarak sabitlenmeden diğer türlerin görsel standardı kesinleştirilmez; bağımsız hazırlık yapılabilir.
3. Konsept: referans üretimi için prompt hazırla, GPT Image ile görseli üret/incele, kullanıcının **açık görsel onayı** gelmeden model tasarımını onaylı diye işaretleme. Prompt, referans, onay mesajının gerçek özeti ve reddedilen ayrıntılar mevcut kayıt alanında tutulur. Konsept onayı model kodu onayı değildir.
4. Voxel kaynak taslağını kodla; gerçek Godot model orbit (48 kare/360°), normal oyun kamerası 540×960 ve gerekli yakın planı sun. Aynı ölçek/ışıkla referans karşılaştırması, küp ölçüsü, grid, pivot, kapalı hacim, materyal ve deterministik mesh/cache kontrolü yap. Kullanıcı model görünümünü açıkça onaylamadan üretim kodunu GitHub'a commit etme; yerel taslak/ZIP'i kullanıcıya ver, gerçek kalıcı dosya referansı varsa kayda ekle. Kalıcı dosya yoksa bunu yaz ve sonraki sohbette yeniden yüklenmesini iste; indirilebilir dosyayı doğrulamadan varmış gibi gösterme. Taslağın yeniden üretilebilmesi için ölçü, tarif, palet, parça yerleşimi ve son başarısız/başarılı iterasyonu kısa ama yeterli kaydet.
5. **Model onayı geldiğinde** onaylanan tam kaynak ve gerekli bağımlılıkları (gerçek veri, kod, doku varsa) yalnız ilgili model kapsamıyla GitHub'a aktar. Mevcut branch'i koru, önceden HEAD/blob kontrol et; aynı dosyayı değiştiren diğer sohbetle çakışmada eski kaynak üzerine yazma. Kod ve kendi handoff kaydı aynı committe; kayıt içinde commit için "bu teslim commit'i" + içerik blob SHA veya sonraki doğrulama commit'i kullan, öz-referanslı SHA uydurma. GitHub'dan tekrar açıp doğru branch, dosya SHA ve içerik doğrula. Model testi/CI uygun kapsamda çalıştır; çalışmayanı açık yaz, sırf yeşil sonuç için testleri zayıflatma.
6. Onaylı kaynak commit edildiğinde `source_committed`; gerçek dünyaya entegre edilip oyun/CI kontrolleri doğrulanınca `integrated`; cihaz ölçümü ayrı. Onay bekleyen model ya da engel varsa kapanırken bile handoff kaydı güncellenir. Yeni sohbet bu kayıttan tam kaldığı adımı sürdürür, yeniden konsept üretmez ve onaylı modeli başka bir model için değiştirmez. Hedef kayıt: [SESSION_HANDOFF.md](../SESSION_HANDOFF.md#voxel-model-üretim-kaydı). Mevcut Beyin görevi genel proje bağlamıdır; ikinci görev sistemi açılmaz. Sohbetler kendiliğinden çalışmaz veya birbirine mesaj göndermez.

### D. Model durumları ve teslim kapıları

`queued → claimed → concept_review → concept_approved → modeling → model_review → model_approved → source_committed → integrated`; engelde `blocked`, neden ve son sağlam durum yazılır. Sonraki her sohbette gerçek HEAD, gerçek kaynak ve kullanıcı onayı kontrol edilir. Görsel onay, teknik test, kaynak commit, runtime entegrasyonu ve gerçek Android ölçümü birbirinden bağımsız kanıtlardır. Onaysız eski kaynak silinmez. Sadece model kaynak onayı isteniyorsa motorun tamamını veya başka modelleri değiştirme.

### E. Referanstan voxel modele aktarım — A01 deneyiminden zorunlu iş akışı

2026-12-06, A01 V01–V08 kullanıcı geri bildirimleri. Bu kurallar yeni model ailelerine uygulanır; çamın biçimini başka türlere kopyalamak anlamına gelmez. Öncelik: onaylı referansın tanınabilir silüeti ve parça yapısı → gerçek eşit küp geometrisi ve yeniden kullanım → malzeme/renk sadakati → runtime optimizasyonu. Görsel onay, teknik doğrulama ve entegrasyon ayrı kapılardır.

**1. Referans hazırlama (kodlamadan önce)**

- İlk GPT Image isteminde tek nesne, nötr arka plan, ortografik/izometrik kamera, gerçek eksen hizalı eşit küpler, görünür basamaklar, mat malzeme ve okunabilir parça sınırları iste. Dekoratif zemin, mantar, taş, logo, bilgi panosu, yazı ve uydurma ölçü/voxel sayısı isteme. Oyun estetiğini ve nesneye özgü oranları belirt; 5 cm fiziksel grid motor sözleşmesinden gelir.
- Ana görünüm onaylandıktan sonra aynı referansı görsel girdi olarak kullanıp ön/arka/yan, üst/alt ve en çok örtülen parçaların yakın planlarını üret. Özellikle bağlantı, alt yüz ve katman ayrımını göster. Gerektiğinde patlatılmış görünüş veya tek izole parça için ayrı görseller iste. Aynı ağacı yeniden tasarlatan bağımsız konseptler üretme. Bir istekte çok sayıda küçük panel yerine okunabilir tek parça/görünüm tercih et.
- GPT Image görselleri aynı 3B modelden hesaplanan gerçek projeksiyonlar değildir. Perspektif, ışık, küp boyutları, parça sayısı ve yazılmış ölçüler birbiriyle çelişebilir. A01 paftalarında bu gerçekleşti. Öncelik orijinal onaylı görünüm; ek açılar yalnız şekli anlamaya yardımcıdır. Görselden fiziksel voxel ölçüsü veya kesin derinlik/koordinat çıkardığını iddia etme. Tutarsız ölçüleri kullanma; görünmeyen geometriyi gerekçeli varsayım olarak tasarla. Kullanıcı kabulü olmadan başka bir estetik seçme. Referans dosya kimliği/hash'i ve hangi sürümün onaylandığı kaydedilir; görsel saklanamıyorsa bu açıkça yazılır.

**2. Geometri aktarımı: önce parça, sonra bütün**

- Referansı koddan önce incele: silüet, yükseklik/genişlik oranı, negatif boşluk, yön, katman sırası, kalınlık, uç şekli, bağlantı, üst/alt yüz, düzenli/asimetrik bölgeler. Referansa ait bu özellikleri somut voxel kesit/koordinat tariflerine çevir. Kendi jenerik şekil algoritmanı referansın yerine koyma.
- Önce taşıyıcı iskeleti (ağaçta yapraksız gövde/dal) tasarla ve onaylat; sonra en temsilî/zor tek parçayı gerçek voxel verisiyle oluştur. Ön/yan/üst/alt ve orbit görüntülerini referans detayıyla karşılaştır, kullanıcıdan o parçaya açık kabul al. İlk parçanın şekli çözülemeden tüm modeli üretme veya aynı algoritmayı tekrar tekrar tüm nesneye uygulama. A01'de ilk başarılı yaklaşım V06 tek dal oldu.
- Organik nesnede küre/elipsoid dolgu, arazi/heightmap benzeri hacim, rastgele uç/noise, kalın düz raf ve tekrarlı simetrik katlar referans gerektirmedikçe kullanılmaz. A01 V02–V05 bu nedenle reddedildi; yalnız rastgeleliği kapatmak veya renk sayısını artırmak sorunu çözmedi. Çamın referansında dal boyunca kademeli incelme, düzenli ama birebir simetrik olmayan sıralar, boş alt merkez, aşağı sarkan küçük uçlar ve konik bütün silüeti esastır. Bu kurallar diğer türlere körlemesine uygulanmaz.
- Elle yazılmış tamsayı voxel kesit/katman tabloları veya açık hücre verisiyle tasarla. Büyük görünen bloklar birden çok gerçek 5 cm hücrenin birleşimi olabilir; grid veya fiziksel hücre boyutu değişmez. Onaylı temsilî parçayı diğer parçalara yön/uzunluk/katmanına göre tamsayı gridde varyasyonla uyarla. Onaylı örneği yeniden rastgele üretme; ilk parçanın hücre ve palet eşitliğini test et. Prosedürel teknik yalnız onaylı şekli koruyan yardımcı varyasyon/dağıtım işlerinde kullanılabilir.
- Ayrı sahiplik, parent, sabit ID ve pivot ilk taslaktan itibaren zorunlu. Ağaçta dalın kendi yaprağı bağlı, ayrı yaprak kümeleri temas etmez (A01'de 26-komşulukla kontrol edildi); tüm kaynak yüz komşuluğuyla bağlı. Parçanın tek başına kullanımını ve birleşik mesh yolunu kontrol et. Kullanıcı yalnız renk revizyonu istediyse geometri, pivot, parça kimlikleri ve ilgisiz renkleri bit düzeyinde koru.

**3. Renk ve aydınlatma**

- Referansın aydınlatılmış piksel rengini doğrudan malzeme rengi sanma. Paleti gölge/ışık etkisinden ayır; geometrik konuma bağlı, tutarlı materyal bölgeleri tanımla. Rastgele her hücreye renk atama veya bütün malzemeyi tek tona boyama; renk miktarı kalite ölçüsü değildir.
- A01'de yaprakların iç/alt bölgeleri koyu, dış/üst ve uçları açık yeşil; kahverengi kabukta kesintili boyuna damar, dal eksenini izleyen tonlar ve daha koyu dip işe yaradı. V08 kabuk revizyonu sekiz mat kahverengi tonla yapıldı; 6.432 hücrenin geometrisi ve 5.062 yaprak hücresinin rengi aynen korundu. Bu palet çama özgüdür, başka türlerin doğal materyal renklerini zorlamaz.
- Yüz yönü, ortam ışığı, gölge ve yerel örtülme önizlemede ayrı hesaplanır. Sahte ışığı vertex rengine kalıcı olarak gömme; renk düzeltmesini geometri düzeltmesi diye sunma. Aynı kamera/ışık/ölçekle önce-sonra ve referans karşılaştırması yap. Referansın eşit olmayan küpleri ve stüdyo ışığı nedeniyle tam piksel eşleşmesi garanti değildir; hedef gerçek 5 cm modelde kabul edilen görsel benzerliktir. Kullanıcı A01 V06'da bu sınırı kabul etti. Ortak gri detay dokuları ve Godot materyal/ışık testi ayrıca doğrulanır.

**4. Kabul ve teslim**

- Her iterasyonda gerçek düzenlenebilir hücre verisinden görüntü üret; GPT Image çıktısını kodlanmış model veya impostor diye sunma. 48 kare orbit, normal oyun kamerası ve gerekli yakın/alt/üst görünümleri incele. Python önizlemesi yalnız taslak görselidir; gerçek Godot renderı, headless mesh testi, CI ve Android cihaz testi farklı kanıtlardır.
- Kullanıcı reddettiğinde önce kök nedeni tespit et ve aynı yöntemi yeni parametrelerle tekrarlama. Onaylanmış parçaları/özellikleri koru. Tekil parça kabulü bütün model kabulü değildir; bütün görünümün açık onayı alınır. Kaynak hash'iyle tam onaylı veriyi commit et, yeniden üretip farklı bir modeli yükleme. Onaylı kaynak, test, kayıt ve mevcut runtime değiştirilmediyse bu durum ayrı belirtilir.
- A01 başarılı sıra: V01 iskelet kabulü → ek açı/izole dal referansları → V06 tek dal kabulü → V07 tam ağaç → V08 yalnız kabuk rengi → açık model onayı → aynı JSON blob'un GitHub'a aktarımı ve Godot model testi. Onaylı kaynak: `voxel3d/data/A01_pine.json`, adapter `voxel3d/data/a01_pine.gd`, kaynak commit `03f5e6a91b1b8af877b1adfb2a2c0d1af3160062`. Gerçek Godot oyun kamerası/ortak kabuk shaderı/impostor/Android entegrasyonu bu kabulün parçası olarak doğrulanmadı. Bu sıra öğrenilen yöntemi tanımlar; V01–V08 arasında başarısız bütün-ağaç denemelerini tekrarlamak gerekmiyor.

## Ağaç ve doğa varlıkları üretim standardı (tarihsel)

> **Tarihsel, yeni modeller için yürürlükten kalktı:** aşağıdaki 2026-12-05 kart tabanlı ağaç geometrisi ve 100 üçgen sınırı V2 ile superseded. Doku işleme, eski referanslar ve deney kanıtları korunur; çelişkide V2 geçerlidir.

**2026-12-05 — kullanıcı tarafından onaylanan yerel model iterasyonlarından çıkarılan bağlayıcı kurallar.** Bu bölüm aşama 3 için üretim rehberidir; uzak dalda aşağıdaki modellerin veya PNG dosyalarının entegre edildiğini iddia etmez. Önceki aşamaların çalışma ve kayıt şemaları korunur.

### 1. Yöntem ve öncelik

TAMU, sabit izometrik kameralı olsa da gerçek 3D voxel tabanlı bir mobil oyundur. Görsel hedef doğal, yarı gerçekçi, mat ve düşük geometrili bir orman; iri Minecraft yaprak küpleri veya düz sprite ağaçlar değildir. Öncelik sırası: referansa ve onaylanan silüete sadakat → her açıdan gerçek 3D hacim → görsel sadeleştirme ve Android bütçesi → varyasyon/dağıtım. Ağaçlar kodla, düzenlenebilir ölçüler ve elle tasarlanmış kümelerle oluşturulur; her varlığı tamamen prosedürel yapmaya çalışmak gerekmez. GPT Image burada yalnızca istenen konsept veya bağımsız doku üretimi içindir; kodla model istenmişse görsel üretimi model yerine teslim etme.

**Sert bütçe: ağaç başına toplam 100'den az üçgen (gövde + dallar + yapraklar; normal görünümdeki model).** Yalnızca yaprakları veya kart sayısını ölçme. Üretimde önce şekli bul, sonra onaylanmış şekli koruyarak sadeleştir. Daha önce onaylanmış türleri başka türü düzenlerken değiştirme.

### 2. Hatalar ve doğru çözümler

| Reddedilen yöntem | Neden yanlış | Uygulanacak yöntem |
|---|---|---|
| Yaprakları blok blok voxel/küp veya çok sayıda üçgenle modellemek | Doğal orman referansından uzak, gereksiz geometri | Yaprak ve ince dalların görünümü bağımsız alpha-cutout küme dokusundan gelir; gövde voxel karakterli düşük poligonlu mesh. |
| Tam ağaç resminin tepesini kesip tek karta koymak | 3D sanılan 2D sprite; yandan bakınca hacim yok | Sadece üretilmiş yaprak/ibre kümesi dokusunu kullan. Birden çok sabit, farklı yön/yükseklikte 3D yüzey; kamera billboard'u değil. Tek kart kuralı artık geçersiz. |
| Çam için geniş, akçaağaç benzeri yaprak | Türün silüeti ve yapısı yanlış | İbreli, sivri yaprak; ayrı dal kümeleri; konik taç. |
| Çamın tepesinde dikey çapraz kartlar veya çıplak sivri gövde | Tepeden ve yandan yapay görünüm | Tepede üç açılı ibre kümesi, gövde ucu tacın içine gömülü. |
| Geniş yapraklı tacı tek merkezden yatay açmak | Şemsiye görünümü | Farklı yükseklik ve azimutlarda, dal uçlarına bağlı altı ayrı asimetrik, yuvarlak yaprak kütlesi; merkez ile yan kümeler üst üste gelir. |
| Sırf üçgen düşürmek için dış taç silüetini veya küme düzenini değiştirmek | Görsel onayı bozar | Önce kavisli kartı ortalama bombe konumunda iki üçgenli quad'a indir; küme merkezleri, ölçüleri, yönleri korunur. Gereksiz gövde yüzeylerini ve dalları sadeleştir. |
| Yerde genişleyen kaba kök/kaide | Ağaç yere doğal oturmaz, voxel ölçeği bozulur | Düz, kompakt kare taban (onaylı geniş yapraklı örnekte 25 cm), hafif eğim ve yukarı daralma; kök çıkıntısı yok. Gövdeyi silindirik, parlak veya aşırı organik hale getirme. |
| Her ağaç için ayrı kabuk PNG'si | Görsel fark oyun ölçeğinde seçilemiyor, doku maliyeti artıyor | Ortak gri kabuk; renk ve tekrar ölçeği shader/UV ile ayarlanır. |
| Yalnız ön açı resmiyle onay almak | Kart kenarları, tepeler ve boşluklar gizlenebilir | Gerçek Godot 360° orbit GIF, normal oyun kamerası ve gerekli yakın plan A/B karşılaştırması. |

### 3. Onaylı model tarifleri ve bütçeler

| Tür | Geometri | Yaprak yerleşimi | Son toplam |
|---|---|---|---:|
| Çam | 6 yüzlü 5 halkalı gövde, 56 üçgen | 19 bağımsız eğimli quad, 38 üçgen (16 alt/orta + 3 eğimli tepe) | 94 |
| Geniş yapraklı | 4 yatay kare halka, 28 şaft + 9 dal üçgeni; 25 cm düz taban | 6 ayrı asimetrik küme, 30 quad, 60 üçgen | 97 |

Geniş yapraklı gelişimi: 374 üçgenli altı kümeli taç onaylandı; küme yerleşimlerini koruyarak 95 üçgene düşürüldü, daha sonra yalnız gövde voxel tarzına uyarlandı ve 97 üçgen oldu. Çamın 94 üçgenli açılı sürümü kullanıcı tarafından onaylandı. Bunlar yerel önizleme tarifleridir, uzak oyun entegrasyonu ayrı iştir.

Yaprakların normal yönlerini (ışıklandırma normalleri) yalnız quad yüzeyinin geometrik düzlemine bırakma: geniş yapraklı taçta dışa/yukarı yönelen elipsoid normal alanı, yüzeylerin tek tek düz görünmesini azaltır. Yaprak yüzeyleri hafif açılı ve şaşırtmalı olmalı; keskin koyu kart kenarları görülürse açı/normal/alpha kontrolü yap. Yakın planda kart yapısı tamamen yok olmuş sayılmaz. Gövde yüz normalleri voxel görünümünü korur. Şeffaf yaprak malzemesinde alpha scissor/cutout ve mipmap tercih et; gereksiz alpha blend katmanları, overdraw, ayrı materyal veya draw call yaratma. Ortak mesh/malzeme ve uygun toplu çizim uygulamaları cihazda ölçülerek kullanılmalı.

### 4. Doğrudan texture üretim reçetesi (GPT Image + teknik işleme)

Önce yalnızca gerekli dokuyu üret; bir türün tüm ağacını resmetmek model üretimi değildir. Konsept referansını ayrı tut. Aşağıdaki İngilizce promptlar sonraki varlıklar için tekrar kullanılabilir; bunlar son onaylardan türetilmiş üretim şablonlarıdır.

**Geniş yapraklı küme (şeffaf RGBA):**
```text
Create ONE game-ready foliage cluster texture for TAMU, a semi-realistic 3D isometric mobile survival RPG. A single compact, irregular, rounded mass of natural broad leaves and small overlapping branchlets, not a complete tree. Build the illusion of several overlapping foliage layers inside the same texture: deeper muted olive shadows, mid-layer leaves and subtly brighter yellow-green outer tips. Readable organic silhouette with small natural gaps and broken edges. Soft internal occlusion, no strong directional light or cast shadows. Clean real alpha transparency outside the cluster; no colored matte, fringe, border, ground, trunk, text, atlas or mockup. Square, high-resolution source (target 1536 x 1536 if available). Natural, restrained, semi-realistic game art, no blocky cubes, no isolated leaf icons, no excessive noise. Intended for repeated inclined alpha-cutout mesh cards arranged around a real 3D crown, not for a full-tree billboard.
```

**Çam/ibreli küme (şeffaf RGBA):**
```text
Create ONE game-ready conifer foliage cluster texture for TAMU, a semi-realistic 3D isometric mobile survival RPG. A natural compact cluster of pointed, slender evergreen needles on fine branchlets, with overlapping needle sprays and an irregular organic silhouette. Deep muted forest-green interior, subtle lighter olive-green needle tips, readable depth and gentle internal occlusion. NOT broad leaves, NOT an entire conical tree, NOT a full-tree silhouette. No main trunk, ground, baked cast shadows, harsh lighting, borders, labels, colored matte or mockup. True transparent alpha background, clean cutout edges. Square, high-resolution source (target 1536 x 1536 if available). Designed for several angled, camera-independent foliage cards distributed around a 3D trunk. No voxel leaf cubes.
```

**Ortak kabuk (gri detay haritası; mevcut onaylı kabuğu yeniden üretme, bu prompt yalnız yeni ortak doku gerçekten gerekirse):**
```text
Create a professional seamless grayscale tree bark detail texture for TAMU, a semi-realistic 3D isometric mobile survival game. NOT a colored bark texture; neutral grayscale surface detail to multiply over a shader-controlled trunk color. Fine predominantly vertical organic bark fibers, irregular narrow cracks, subtly layered weathered healthy bark. Neutral medium-gray base approximately RGB 128,128,128, moderate contrast, uniform detail density. Square 1536 x 1536 source, perfectly tileable on all four edges, flat orthographic surface scan, filled edge to edge. Completely grayscale, no directional lighting, cast shadows, perspective, large-scale brightness variation, transparency, text or borders. Avoid deep black cracks, oversized plates, exaggerated relief, wood planks, tree rings, moss, lichens, leaves, cartoon outlines and excessive noise.
```

**Çimen ve diğer gri detay dokuları (aynı yöntem):**
```text
Create a seamless neutral grayscale grass surface detail map for TAMU. Fine natural grass fibers and small organic texture variation, dense but readable at distant isometric mobile scale. Medium-gray neutral base around 128, moderate contrast and uniform density. Square 1536 x 1536 source, flat orthographic surface, repeatable on all four edges, completely grayscale. No colored grass, flowers, stones, terrain perspective, directional lighting, cast shadows, borders, labels or transparency. A detail multiplier for a shader-controlled grass base color, not a baked colored terrain material.
```

**Teknik işleme sırası:**
1. Orijinal üretim dosyasını sakla; gerçek boyutunu, alfa kanalını ve türünü oku (promptta istenen çözünürlük gerçek çıktı garantisi değildir). Yaprak dokusunda renkli saçakları/yanlış mat arka planı ve kesim sınırlarını kontrol et. Tam ağaç referansını kesip yaprak dokusu haline getirme.
2. Kabuk/çimen: tek kanal griye dönüştür, ortalamayı yaklaşık 128'e normalize et, dört kenarın tekrar sürekliliğini kontrol et/düzelt. Mipmap uyumlu olarak küçült ve az sayıda gri tona quantize et. Renk shader'da, gri detay etkisi %100; orta gri nötr çarpan olacak biçimde normalizasyon ve renk uzayı tutarlı olmalı. Normal map ve geometri kabartısı bu tarifte gerekli değil.
3. Yaprak: alfa korunarak küçült; paleti azalt (onaylı geniş yapraklı örnekte 63 opak renk + saydamlık). Yeniden örneklemede saydam piksel renk saçaklarını engelle; alpha scissor ile farklı mip seviyelerinde boşluk/silüet kontrolü yap. Gerekirse tür bazında ayrı palet kararı al.
4. 128/256/512 px gibi adayları aynı model, aynı ışık ve kamera ile karşılaştır. En küçük kabul edilebilir çözünürlük ve ton sayısını seç. Yüksek çözünürlük dosyasını doğrudan runtime'a koyma. Her doku için dosya boyutu, renk sayısı ve Godot Image formatını gerçekten ölç; paletli PNG'nin küçük disk boyutu otomatik olarak GPU'da paletli saklandığı anlamına gelmez.
5. Kabuk tekrar ölçeğini önceki 1.0×, 0.5×, yaklaşık 0.33× UV ile aynı gövde ve oyun kamerasında karşılaştır (daha küçük UV çarpanı daha iri desen). 0.5× çam önizlemesinde geçici varsayılan; ölçek tür/ölçü ile ayarlanabilir, nihai tüm türler için zorunlu tek değer olarak yorumlanmamalı.

| Runtime doku | Onaylı örnek çözünürlük | Renk/kanal | Kullanım |
|---|---:|---|---|
| Çimen | 256×256 | 7 gri ton, L8 | %100 detay; 2 m dünya koordinatı döşeme |
| Ortak kabuk | 128×128 | 6 gri ton, L8 | %100 detay; shader gövde rengi + ayarlanabilir UV |
| Geniş yapraklı taç | 256×256 | 63 opak renk + saydamlık; runtime RGBA8 | Alpha-cutout mesh kartları |
| İbreli taç | 256×256 | Azaltılmış renk paleti + alfa | Ayrı ibre kümesi dokusu; aynı kabuk |

Yerel ilk üç doku örneği toplam PNG boyutu 4,621,065 bayttan 53,279 bayta düştü; bu yaklaşık %98.8 dosya küçülmesidir, GPU bellek veya FPS ölçümü değildir. Diğer dokuların çözünürlük ve renk sayısı otomatik olarak aynı olmak zorunda değil; görsel A/B ile belirlenir.

### 5. Zorunlu kabul ve teslim kapısı

- Önceki onaylı modeli ve kaynak dokuları koru; sadece talep edilen tür/bölümü değiştir. Kod tabanlı mesh'in gerçek index/vertex verisinden üçgenleri say; toplam <100 otomatik kontrolü başarısızsa teslim hazır değil. Onaylanan yaprak yerleşimi, gövde tabanı ve ortak materyal değişmediyse bunu diff ile doğrula.
- Gerçek Godot Compatibility renderında aynı ışık, ölçek ve kamerayla eski/yeni en az dört farklı açıyı incele; 48 kare 360° kamera dönüş GIF'i sun (tek kare, yapay görsel ya da 2D perspektif simülasyonu değil). Gövde tabanı ve tepe için gerekirse yakın plan; 540×960 normal oyun kamerasında detay, taşma, yerle temas ve silüet kontrolü. Alpha delikleri, koyu kart kenarı ve şemsiye biçimini özellikle ara. Kullanıcı görsel onayı alındığında onaylı şekli koru.
- Geometri ve materyal kontrolleri, mevcut oynanış/çarpışma/görüş testleri ayrı; görsel test otomatik test yerine geçmez. CI, APK ve gerçek Android cihazında FPS/bellek/overdraw ölçümü ayrıca yapılır. Yalnızca yapılan ve kanıtı bulunan testi geçmiş olarak kaydet.
- Son yerel önizleme `TAMU-agaclar-voxel-govde-patch.zip` olarak teslim edildi; kanonik görev `tamu-topdown-bootstrap` revizyon 30 yerel 135/135 kontrol, 48 kare orbit ve gövde karşılaştırmasını kaydeder. Bu rehber commit'i model paketini uzak depoya eklemez, APK veya mobil FPS doğrulaması değildir. Sonraki model entegrasyonunda bu rehberi ve mevcut onaylı paketi esas al.


## Isolated pine rendering stress test (2026-12-06)

User-requested exception to the production <100-triangle tree budget: the approved V3 optimized pine (5,906 triangles, 63 closed components) is retained for **measurement only**. No existing gameplay tree, save, collision, or main-scene asset is replaced. Profile stations build a cached indexed ArrayMesh in GDScript; no GLB. Two shared opaque materials use grayscale foliage and existing bark detail. One MultiMesh draws the forest.

Open `res://voxel3d/pine_benchmark.tscn` with Godot or install the separately identified benchmark APK. Use **Gölgesiz test** and **Gölgeli test** to measure 0/16/32/64/128/256/512/1024/2048/4096 framed trees, 3 seconds warm-up and 5 seconds measured per step. Every tree fits the orthographic camera; zoom increases with density and the all-grove shadow distance increases for the stress pass. The scene is deliberately isolated (no gameplay, native terrain, AI, collision or physics); these are upper-bound rendering tests, not full-game FPS. Shadow coverage at large counts intentionally differs from the game’s 28 m limit. VSync is requested off; platform/driver may still limit FPS. Actual wall-clock frame counts and p95/p99/worst process frame times are logged. Render primitive/draw counters include passes where the renderer reports them; unavailable zero-valued counters are null. A stage below 5 FPS or above 2 s worst frame stops automatic progression; the next density can be measured manually. **LOGU KOPYALA** copies JSONL including device/GPU/API/resolution, actual triangle count, shadow mode, FPS, frame times, counters and largest tested stable 30/60 FPS count. Logs are also written to `user://pine_benchmark.jsonl`. Device runs are independent from the Xvfb software-renderer CI smoke check.


## User-approved fixed-camera impostor benchmark (2026-12-06)

Experimental exception to the earlier no-full-tree-card rule: the full approved V3 (13,496 triangles, 63 closed components, original profile points and triangulation) is retained as code-generated ArrayMesh for baking and dynamic felling. The benchmark scene replaces **every standing pine** with one camera-aligned two-triangle RGBA alpha-scissor quad, baked once at startup using the real Godot renderer. One shared texture and MultiMesh. A second light-aligned alpha-scissor quad per tree casts shadows only in the shadow pass. Both images are 384×512 with mipmaps. Fixed baked light, no per-pixel depth/normal reconstruction or dynamic lighting on the card, no camera rotation supported. Ground receives the shadow proxy; card-to-card shadows are not simulated. Felling button swaps exactly one standing impostor and shadow slot to a real 3D source mesh and animates it from the base; each new stage resets it. No gameplay/save/physics integration yet. All-framed counts and timing from the original test are retained, extended to 32768; zoom still changes with count. This is isolated rendering capacity, not dense fixed-zoom game performance. CI captures baked RGBA, shadow proxy, rendered scene and fall and tests clipboard and reset. Separate Android package ID to allow comparison alongside the old benchmark.
